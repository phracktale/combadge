<?php

namespace App\Service;

use App\Entity\Recording;
use Doctrine\Bundle\DoctrineBundle\Attribute\AsEntityListener;
use Doctrine\ORM\Events;
use Symfony\Component\DependencyInjection\Attribute\Autowire;

/**
 * Fichiers audio des enregistrements.
 *
 * Chaque enregistrement est un fichier WAV écrit au fil des envois de l'insigne :
 * 44 octets d'en-tête réservés dès le premier morceau, puis le PCM brut. L'en-tête
 * n'est rempli qu'à la finalisation, quand la taille et la fréquence sont connues.
 *
 * Doctrine appelle delete() après chaque suppression d'un enregistrement : le fichier
 * audio disparaît donc toujours avec lui, d'où que vienne la suppression.
 */
#[AsEntityListener(event: Events::postRemove, method: 'delete', entity: Recording::class)]
class AudioStorage
{
    public const WAV_HEADER_SIZE = 44;

    public function __construct(
        #[Autowire(param: 'skald.storage_dir')]
        private readonly string $storageDir,
    ) {
    }

    public function getPath(Recording $recording): string
    {
        return $this->storageDir.'/'.$recording->getAudioPath();
    }

    /**
     * Nombre d'octets de PCM déjà reçus.
     */
    public function getPcmSize(Recording $recording): int
    {
        $path = $this->getPath($recording);
        clearstatcache(true, $path);

        return is_file($path) ? max(0, filesize($path) - self::WAV_HEADER_SIZE) : 0;
    }

    /**
     * Ajoute un morceau de PCM lu en flux, sans jamais le charger en entier en mémoire.
     *
     * Le morceau n'est écrit que si le fichier contient déjà exactement $offset octets
     * de PCM. Le verrou empêche deux envois simultanés du même morceau de se mélanger.
     *
     * @param resource $input flux du corps de la requête
     *
     * @return int|null nombre d'octets écrits, ou null si $offset ne correspond pas
     *
     * @throws \LengthException si le morceau dépasse $maxBytes (rien n'est conservé)
     */
    public function appendPcm(Recording $recording, int $offset, $input, int $maxBytes): ?int
    {
        $path = $this->getPath($recording);
        if (!is_dir(\dirname($path))) {
            mkdir(\dirname($path), 0o775, true);
        }

        $file = fopen($path, 'c+b');
        flock($file, \LOCK_EX);

        try {
            if (0 === fstat($file)['size']) {
                fwrite($file, str_repeat("\0", self::WAV_HEADER_SIZE));
            }

            $end = self::WAV_HEADER_SIZE + $offset;
            if (fstat($file)['size'] !== $end) {
                return null;
            }

            fseek($file, $end);
            $written = stream_copy_to_stream($input, $file, $maxBytes + 1);

            if ($written > $maxBytes) {
                ftruncate($file, $end);

                throw new \LengthException('Morceau trop volumineux.');
            }

            return $written;
        } finally {
            flock($file, \LOCK_UN);
            fclose($file);
        }
    }

    /**
     * Remplit l'en-tête WAV (PCM 16 bits, mono) : le fichier devient lisible tel quel.
     */
    public function writeWavHeader(Recording $recording, int $sampleRate): void
    {
        $pcmSize = $this->getPcmSize($recording);

        $header = pack(
            'A4VA4A4VvvVVvvA4V',
            'RIFF',
            36 + $pcmSize,   // taille du fichier moins les 8 premiers octets
            'WAVE',
            'fmt ',
            16,              // taille du bloc « fmt »
            1,               // format : PCM
            1,               // canaux : mono
            $sampleRate,
            $sampleRate * 2, // octets par seconde
            2,               // octets par échantillon
            16,              // bits par échantillon
            'data',
            $pcmSize,
        );

        $file = fopen($this->getPath($recording), 'r+b');
        fwrite($file, $header);
        fclose($file);
    }

    public function delete(Recording $recording): void
    {
        $path = $this->getPath($recording);
        if (is_file($path)) {
            unlink($path);
        }
    }
}
