<?php

namespace App\Tests;

use App\Entity\Device;
use App\Entity\Recording;
use App\Entity\RecordingStatus;
use App\Entity\User;
use App\Service\AudioStorage;
use Doctrine\ORM\EntityManagerInterface;
use Doctrine\ORM\Tools\SchemaTool;
use Symfony\Bundle\FrameworkBundle\KernelBrowser;
use Symfony\Bundle\FrameworkBundle\Test\WebTestCase;
use Symfony\Component\Filesystem\Filesystem;

/**
 * Base des tests : chaque test démarre avec une base SQLite neuve et un stockage vide,
 * et dispose de quelques raccourcis pour créer des données.
 */
abstract class AppTestCase extends WebTestCase
{
    protected const DEVICE_TOKEN = 'jeton-de-test';

    protected KernelBrowser $client;

    protected function setUp(): void
    {
        $this->client = static::createClient();

        // Base neuve : le fichier SQLite est supprimé, puis le schéma recréé à partir des entités.
        $entityManager = $this->getEntityManager();
        (new Filesystem())->remove($entityManager->getConnection()->getParams()['path']);
        (new SchemaTool($entityManager))->createSchema($entityManager->getMetadataFactory()->getAllMetadata());

        (new Filesystem())->remove(static::getContainer()->getParameter('skald.storage_dir'));
    }

    /**
     * Le noyau redémarre entre deux requêtes : toujours redemander le service au conteneur courant.
     */
    protected function getEntityManager(): EntityManagerInterface
    {
        return static::getContainer()->get(EntityManagerInterface::class);
    }

    protected function getStorage(): AudioStorage
    {
        return static::getContainer()->get(AudioStorage::class);
    }

    /**
     * @param list<string> $roles
     */
    protected function createUser(string $email, array $roles = []): User
    {
        $user = new User($email);
        $user->setPassword('mot-de-passe-non-utilisable');
        $user->setRoles($roles);

        $this->getEntityManager()->persist($user);
        $this->getEntityManager()->flush();

        return $user;
    }

    protected function createDevice(User $owner, string $token = self::DEVICE_TOKEN): Device
    {
        $device = new Device($owner, 'Insigne de test', $token);

        $this->getEntityManager()->persist($device);
        $this->getEntityManager()->flush();

        return $device;
    }

    /**
     * Un enregistrement finalisé, avec un vrai fichier WAV d'une seconde de silence.
     */
    protected function createRecording(Device $device, string $deviceRecordingId = 'rec-000001', RecordingStatus $status = RecordingStatus::Done): Recording
    {
        $recording = new Recording($device, $deviceRecordingId);

        $pcm = fopen('php://memory', 'r+');
        fwrite($pcm, str_repeat("\0", 32000));
        rewind($pcm);
        $this->getStorage()->appendPcm($recording, 0, $pcm, 32000);
        $this->getStorage()->writeWavHeader($recording, 16000);

        $recording->setSizeBytes(32000);
        $recording->setSampleRate(16000);
        $recording->setDurationMs(1000);
        $recording->setStatus($status);

        $this->getEntityManager()->persist($recording);
        $this->getEntityManager()->flush();

        return $recording;
    }

    /**
     * Relit un enregistrement en base, après une requête qui a pu le modifier.
     */
    protected function reloadRecording(int $id): ?Recording
    {
        $this->getEntityManager()->clear();

        return $this->getEntityManager()->find(Recording::class, $id);
    }
}
