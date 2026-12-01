<?php

namespace App\Tests;

use App\Entity\Device;
use App\Entity\Recording;
use App\Entity\User;

/**
 * Cloisonnement : les données d'un utilisateur sont introuvables (404) pour un autre.
 */
class IsolationTest extends AppTestCase
{
    private User $intruder;
    private Device $device;
    private Recording $recording;

    protected function setUp(): void
    {
        parent::setUp();
        $owner = $this->createUser('thierry@example.org');
        $this->device = $this->createDevice($owner);
        $this->recording = $this->createRecording($this->device);
        $this->recording->setTitle('Entretien confidentiel');
        $this->getEntityManager()->flush();

        $this->intruder = $this->createUser('intrus@example.org');
    }

    public function testOtherUsersDataIsNotListed(): void
    {
        $this->client->loginUser($this->intruder);

        $this->client->request('GET', '/enregistrements');
        self::assertResponseIsSuccessful();
        self::assertSelectorTextNotContains('main', 'Entretien confidentiel');
        self::assertSelectorTextContains('main', 'Aucun enregistrement pour le moment.');

        $this->client->request('GET', '/enregistrements?q=confidentiel');
        self::assertSelectorTextNotContains('main', 'Entretien confidentiel');

        $this->client->request('GET', '/appareils');
        self::assertSelectorTextNotContains('main', 'Insigne de test');
    }

    public function testOtherUsersRecordingCannotBeRead(): void
    {
        $this->client->loginUser($this->intruder);
        $id = $this->recording->getId();

        foreach (['', '/audio', '/transcription', '/supprimer'] as $suffix) {
            $this->client->request('GET', '/enregistrements/'.$id.$suffix);
            self::assertResponseStatusCodeSame(404, $suffix);
        }
    }

    public function testOtherUsersDataCannotBeModified(): void
    {
        $this->client->loginUser($this->intruder);
        $id = $this->recording->getId();

        // Des jetons CSRF valides pour l'intrus, pris sur ses propres pages :
        // c'est bien le cloisonnement qui doit l'arrêter.
        $ownRecording = $this->createRecording($this->createDevice($this->intruder, 'jeton-intrus'));
        $crawler = $this->client->request('GET', '/enregistrements/'.$ownRecording->getId());
        $recordingToken = $crawler->filter('form[action$="/titre"] input[name="_token"]')->attr('value');
        $crawler = $this->client->request('GET', '/appareils');
        $deviceToken = $crawler->filter('form[action="/appareils"] input[name="_token"]')->attr('value');

        foreach (['/titre', '/locuteurs', '/relancer', '/supprimer'] as $suffix) {
            $this->client->request('POST', '/enregistrements/'.$id.$suffix, ['_token' => $recordingToken, 'title' => 'Piraté']);
            self::assertResponseStatusCodeSame(404, $suffix);
        }

        $this->client->request('POST', '/appareils/'.$this->device->getId().'/supprimer', ['_token' => $deviceToken]);
        self::assertResponseStatusCodeSame(404);

        $recording = $this->reloadRecording($id);
        self::assertSame('Entretien confidentiel', $recording->getTitle());
        self::assertNotNull($recording->getDevice());
        self::assertFileExists($this->getStorage()->getPath($recording));
    }
}
