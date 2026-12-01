<?php

namespace App\Tests;

use App\Entity\Device;
use App\Entity\Recording;
use App\Entity\RecordingStatus;
use App\Message\ProcessRecording;
use App\Service\AudioStorage;

/**
 * API « appareil » : le test joue le rôle de l'insigne (docs/protocole.md, section 1).
 */
class DeviceApiTest extends AppTestCase
{
    private const AUTH = ['HTTP_AUTHORIZATION' => 'Bearer '.self::DEVICE_TOKEN];

    protected function setUp(): void
    {
        parent::setUp();
        $this->createDevice($this->createUser('thierry@example.org'));
    }

    public function testRequestWithoutValidTokenIsRejected(): void
    {
        $this->client->request('GET', '/api/device/ping');
        self::assertResponseStatusCodeSame(401);

        $this->client->request('GET', '/api/device/ping', server: ['HTTP_AUTHORIZATION' => 'Bearer jeton-inconnu']);
        self::assertResponseStatusCodeSame(401);

        $this->client->request('PUT', '/api/device/recordings/rec-1/chunk?offset=0', server: ['HTTP_AUTHORIZATION' => 'Bearer jeton-inconnu'], content: 'abcd');
        self::assertResponseStatusCodeSame(401);
        self::assertSame(0, $this->getEntityManager()->getRepository(Recording::class)->count());
    }

    public function testPingGivesTimeAndUpdatesDevice(): void
    {
        $this->client->request('GET', '/api/device/ping?battery=87&fw=1.0.0', server: self::AUTH);

        self::assertResponseIsSuccessful();
        $json = $this->json();
        self::assertEqualsWithDelta(time(), $json['time'], 5);
        self::assertSame('Insigne de test', $json['device']);

        $device = $this->getEntityManager()->getRepository(Device::class)->findOneBy([]);
        self::assertSame(87, $device->getBatteryPercent());
        self::assertSame('1.0.0', $device->getFirmwareVersion());
        self::assertNotNull($device->getLastSeenAt());
    }

    public function testFullUploadWithResumeProducesValidWav(): void
    {
        $pcm = random_bytes(96000); // 3 secondes à 16 kHz, 16 bits, mono
        $first = substr($pcm, 0, 40000);
        $second = substr($pcm, 40000);

        // Premier morceau.
        $this->putChunk('a1b2c3d4-000042', 0, $first);
        self::assertResponseStatusCodeSame(200);
        self::assertSame(['size' => 40000], $this->json());

        // Coupure réseau : l'insigne renvoie le même morceau. Le serveur lui indique où reprendre.
        $this->putChunk('a1b2c3d4-000042', 0, $first);
        self::assertResponseStatusCodeSame(409);
        self::assertSame(['size' => 40000], $this->json());

        // Finalisation prématurée : la taille annoncée ne correspond pas encore.
        $this->complete('a1b2c3d4-000042', ['size' => 96000, 'sample_rate' => 16000, 'started_at' => 1764600000]);
        self::assertResponseStatusCodeSame(409);
        self::assertSame(['size' => 40000], $this->json());

        // Reprise à la bonne position.
        $this->putChunk('a1b2c3d4-000042', 40000, $second);
        self::assertResponseStatusCodeSame(200);
        self::assertSame(['size' => 96000], $this->json());

        // Finalisation : mise en file de traitement.
        $this->complete('a1b2c3d4-000042', ['size' => 96000, 'sample_rate' => 16000, 'started_at' => 1764600000]);
        self::assertResponseStatusCodeSame(201);
        self::assertSame(['status' => 'queued'], $this->json());

        $sent = static::getContainer()->get('messenger.transport.async')->getSent();
        self::assertCount(1, $sent);
        self::assertInstanceOf(ProcessRecording::class, $sent[0]->getMessage());

        $recording = $this->getEntityManager()->getRepository(Recording::class)->findOneBy([]);
        self::assertSame($recording->getId(), $sent[0]->getMessage()->recordingId);
        self::assertSame(RecordingStatus::Queued, $recording->getStatus());
        self::assertSame(96000, $recording->getSizeBytes());
        self::assertSame(16000, $recording->getSampleRate());
        self::assertSame(3000, $recording->getDurationMs());
        self::assertSame(1764600000, $recording->getStartedAt()->getTimestamp());
        self::assertSame('thierry@example.org', $recording->getOwner()->getEmail());

        // Le fichier est un WAV valide qui contient exactement le PCM envoyé.
        $wav = file_get_contents($this->getStorage()->getPath($recording));
        self::assertSame(AudioStorage::WAV_HEADER_SIZE + 96000, \strlen($wav));
        $header = unpack('A4riff/VfileSize/A4wave/A4fmt/VfmtSize/vformat/vchannels/VsampleRate/VbyteRate/vblockAlign/vbits/A4data/VdataSize', $wav);
        self::assertSame([
            'riff' => 'RIFF', 'fileSize' => 36 + 96000, 'wave' => 'WAVE', 'fmt' => 'fmt', 'fmtSize' => 16,
            'format' => 1, 'channels' => 1, 'sampleRate' => 16000, 'byteRate' => 32000, 'blockAlign' => 2, 'bits' => 16,
            'data' => 'data', 'dataSize' => 96000,
        ], $header);
        self::assertSame($pcm, substr($wav, AudioStorage::WAV_HEADER_SIZE));
    }

    public function testCompleteIsIdempotent(): void
    {
        $this->putChunk('rec-1', 0, str_repeat('ab', 1000));
        $this->complete('rec-1', ['size' => 2000, 'sample_rate' => 16000, 'started_at' => null]);
        self::assertResponseStatusCodeSame(201);

        // Second appel (la réponse au premier s'est perdue) : 200, sans nouveau message.
        $this->complete('rec-1', ['size' => 2000, 'sample_rate' => 16000, 'started_at' => null]);
        self::assertResponseStatusCodeSame(200);
        self::assertSame(['status' => 'queued'], $this->json());
        self::assertCount(0, static::getContainer()->get('messenger.transport.async')->getSent());

        // Un morceau envoyé après la finalisation : l'insigne apprend que tout est déjà reçu.
        $this->putChunk('rec-1', 2000, 'abcd');
        self::assertResponseStatusCodeSame(409);
        self::assertSame(['size' => 2000, 'complete' => true], $this->json());

        $recording = $this->getEntityManager()->getRepository(Recording::class)->findOneBy([]);
        self::assertNull($recording->getStartedAt());
        self::assertSame(2000, $this->getStorage()->getPcmSize($recording));
    }

    public function testInvalidChunksAreRejected(): void
    {
        // Corps vide.
        $this->putChunk('rec-1', 0, '');
        self::assertResponseStatusCodeSame(400);

        // Position absente.
        $this->client->request('PUT', '/api/device/recordings/rec-1/chunk', server: self::AUTH, content: 'abcd');
        self::assertResponseStatusCodeSame(400);

        // Position en avance sur ce que le serveur a reçu.
        $this->putChunk('rec-1', 500, 'abcd');
        self::assertResponseStatusCodeSame(409);
        self::assertSame(['size' => 0], $this->json());

        // Morceau de plus de 8 Mo : refusé, et rien n'en est conservé.
        $this->putChunk('rec-1', 0, str_repeat('a', 8 * 1024 * 1024 + 1));
        self::assertResponseStatusCodeSame(413);

        $this->putChunk('rec-1', 0, 'abcd');
        self::assertResponseStatusCodeSame(200);
        self::assertSame(['size' => 4], $this->json());

        // Identifiant hors format.
        $this->putChunk('rec.1', 0, 'abcd');
        self::assertResponseStatusCodeSame(404);
    }

    public function testInvalidCompleteIsRejected(): void
    {
        $this->putChunk('rec-1', 0, 'abcd');

        $this->complete('rec-1', ['size' => 4]);
        self::assertResponseStatusCodeSame(400);

        $this->complete('rec-1', ['size' => '4', 'sample_rate' => 16000]);
        self::assertResponseStatusCodeSame(400);

        // Enregistrement dont le serveur n'a rien reçu : l'insigne doit tout envoyer.
        $this->complete('rec-inconnu', ['size' => 4, 'sample_rate' => 16000, 'started_at' => null]);
        self::assertResponseStatusCodeSame(409);
        self::assertSame(['size' => 0], $this->json());
    }

    public function testTwoDevicesMayUseTheSameRecordingId(): void
    {
        $this->createDevice($this->createUser('autre@example.org'), 'autre-jeton');

        $this->putChunk('rec-1', 0, 'abcd');
        self::assertResponseStatusCodeSame(200);

        $this->client->request('PUT', '/api/device/recordings/rec-1/chunk?offset=0', server: ['HTTP_AUTHORIZATION' => 'Bearer autre-jeton'], content: 'efgh');
        self::assertResponseStatusCodeSame(200);
        self::assertSame(['size' => 4], $this->json());
    }

    private function putChunk(string $recordingId, int $offset, string $pcm): void
    {
        $this->client->request(
            'PUT',
            sprintf('/api/device/recordings/%s/chunk?offset=%d', $recordingId, $offset),
            server: self::AUTH + ['CONTENT_TYPE' => 'application/octet-stream'],
            content: $pcm,
        );
    }

    /**
     * @param array<string, mixed> $body
     */
    private function complete(string $recordingId, array $body): void
    {
        $this->client->request(
            'POST',
            sprintf('/api/device/recordings/%s/complete', $recordingId),
            server: self::AUTH + ['CONTENT_TYPE' => 'application/json'],
            content: json_encode($body),
        );
    }

    /**
     * @return array<string, mixed>
     */
    private function json(): array
    {
        return json_decode($this->client->getResponse()->getContent(), true);
    }
}
