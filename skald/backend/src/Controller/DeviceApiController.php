<?php

namespace App\Controller;

use App\Entity\Device;
use App\Entity\Recording;
use App\Entity\RecordingStatus;
use App\Message\ProcessRecording;
use App\Repository\RecordingRepository;
use App\Service\AudioStorage;
use Doctrine\ORM\EntityManagerInterface;
use Symfony\Bundle\FrameworkBundle\Controller\AbstractController;
use Symfony\Component\HttpFoundation\JsonResponse;
use Symfony\Component\HttpFoundation\Request;
use Symfony\Component\HttpFoundation\Response;
use Symfony\Component\Messenger\MessageBusInterface;
use Symfony\Component\Routing\Attribute\Route;
use Symfony\Component\Security\Http\Attribute\CurrentUser;

/**
 * API « appareil » : l'insigne envoie ses enregistrements en Wi-Fi.
 * Contrat : docs/protocole.md, section 1.
 */
#[Route('/api/device')]
class DeviceApiController extends AbstractController
{
    /** Taille maximale d'un morceau : 8 Mo. */
    private const MAX_CHUNK_BYTES = 8 * 1024 * 1024;

    private const RECORDING_ID_FORMAT = '[A-Za-z0-9_-]{1,64}';

    public function __construct(
        private readonly EntityManagerInterface $entityManager,
        private readonly RecordingRepository $recordings,
        private readonly AudioStorage $storage,
    ) {
    }

    #[Route('/ping', methods: ['GET'])]
    public function ping(Request $request, #[CurrentUser] Device $device): JsonResponse
    {
        $device->setLastSeenAt(new \DateTimeImmutable());

        $battery = $request->query->get('battery');
        if (null !== $battery && ctype_digit($battery) && (int) $battery <= 100) {
            $device->setBatteryPercent((int) $battery);
        }

        $firmware = $request->query->get('fw');
        if (null !== $firmware && '' !== $firmware) {
            $device->setFirmwareVersion(mb_substr($firmware, 0, 32));
        }

        $this->entityManager->flush();

        return $this->json(['time' => time(), 'device' => $device->getName()]);
    }

    #[Route('/recordings/{id}/chunk', methods: ['PUT'], requirements: ['id' => self::RECORDING_ID_FORMAT])]
    public function chunk(string $id, Request $request, #[CurrentUser] Device $device): JsonResponse
    {
        $offset = $request->query->get('offset');
        if (null === $offset || !ctype_digit($offset)) {
            return $this->json(['error' => 'Le paramètre « offset » est obligatoire (entier positif ou nul).'], Response::HTTP_BAD_REQUEST);
        }
        $offset = (int) $offset;

        $recording = $this->recordings->findOneBy(['device' => $device, 'deviceRecordingId' => $id]);
        if (null === $recording) {
            $recording = new Recording($device, $id);
            $this->entityManager->persist($recording);
            $this->entityManager->flush();
        }

        if ($recording->isUploaded()) {
            return $this->json(['size' => $recording->getSizeBytes(), 'complete' => true], Response::HTTP_CONFLICT);
        }

        try {
            // Le corps est copié en flux vers le fichier : jamais chargé en entier en mémoire.
            $written = $this->storage->appendPcm($recording, $offset, $request->getContent(true), self::MAX_CHUNK_BYTES);
        } catch (\LengthException) {
            return $this->json(['error' => 'Morceau trop volumineux (8 Mo au maximum).'], Response::HTTP_REQUEST_ENTITY_TOO_LARGE);
        }

        if (null === $written) {
            // L'insigne reprendra l'envoi à la position indiquée.
            return $this->json(['size' => $this->storage->getPcmSize($recording)], Response::HTTP_CONFLICT);
        }

        if (0 === $written) {
            return $this->json(['error' => 'Le corps de la requête est vide.'], Response::HTTP_BAD_REQUEST);
        }

        $recording->setSizeBytes($offset + $written);
        $this->entityManager->flush();

        return $this->json(['size' => $recording->getSizeBytes()]);
    }

    #[Route('/recordings/{id}/complete', methods: ['POST'], requirements: ['id' => self::RECORDING_ID_FORMAT])]
    public function complete(string $id, Request $request, #[CurrentUser] Device $device, MessageBusInterface $bus): JsonResponse
    {
        $body = json_decode($request->getContent(), true);
        $size = $body['size'] ?? null;
        $sampleRate = $body['sample_rate'] ?? null;
        $startedAt = $body['started_at'] ?? null;

        if (!\is_int($size) || $size <= 0 || !\is_int($sampleRate) || $sampleRate <= 0 || (null !== $startedAt && !\is_int($startedAt))) {
            return $this->json(['error' => 'Corps JSON attendu : « size » et « sample_rate » (entiers positifs), « started_at » (entier ou null).'], Response::HTTP_BAD_REQUEST);
        }

        $recording = $this->recordings->findOneBy(['device' => $device, 'deviceRecordingId' => $id]);

        // Appel idempotent : l'enregistrement est déjà finalisé.
        if (null !== $recording && $recording->isUploaded()) {
            return $this->json(['status' => $recording->getStatus()->value]);
        }

        $received = null === $recording ? 0 : $this->storage->getPcmSize($recording);
        if (null === $recording || $size !== $received) {
            return $this->json(['size' => $received], Response::HTTP_CONFLICT);
        }

        $this->storage->writeWavHeader($recording, $sampleRate);

        $recording->setSizeBytes($size);
        $recording->setSampleRate($sampleRate);
        $recording->setDurationMs(intdiv($size * 1000, $sampleRate * 2));
        // setTimestamp() garde le fuseau horaire de PHP, celui dans lequel Doctrine relit les dates.
        $recording->setStartedAt(null === $startedAt ? null : (new \DateTimeImmutable())->setTimestamp($startedAt));
        $recording->setStatus(RecordingStatus::Queued);

        // Une seule transaction : pas d'enregistrement « en attente » sans message dans la file.
        // (wrapInTransaction() enregistre aussi les modifications ci-dessus.)
        $this->entityManager->wrapInTransaction(function () use ($bus, $recording): void {
            $bus->dispatch(new ProcessRecording($recording->getId()));
        });

        return $this->json(['status' => RecordingStatus::Queued->value], Response::HTTP_CREATED);
    }
}
