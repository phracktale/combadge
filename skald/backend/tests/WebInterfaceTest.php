<?php

namespace App\Tests;

use App\Entity\Device;
use App\Entity\Recording;
use App\Entity\RecordingStatus;
use App\Entity\User;
use App\Message\ProcessRecording;
use Symfony\Bundle\FrameworkBundle\Console\Application;
use Symfony\Component\Console\Tester\CommandTester;
use Symfony\Component\PasswordHasher\Hasher\UserPasswordHasherInterface;

/**
 * Interface web : connexion, pages principales et actions sur ses propres données.
 */
class WebInterfaceTest extends AppTestCase
{
    private User $user;
    private Device $device;

    protected function setUp(): void
    {
        parent::setUp();
        $this->user = $this->createUser('thierry@example.org');
        $this->device = $this->createDevice($this->user);
    }

    public function testAnonymousVisitorIsSentToLogin(): void
    {
        $this->client->request('GET', '/enregistrements');
        self::assertResponseRedirects('/connexion');

        $this->client->request('GET', '/admin');
        self::assertResponseRedirects('/connexion');
    }

    public function testLoginWithForm(): void
    {
        // Le compte est créé comme en production, avec la commande console.
        $this->runCommand(['email' => 'nouveau@example.org', 'password' => 'un-bon-mot-de-passe']);

        // Mauvais mot de passe : retour au formulaire avec un message d'erreur.
        $this->client->request('GET', '/connexion');
        $this->client->submitForm('Se connecter', ['_username' => 'nouveau@example.org', '_password' => 'mauvais']);
        self::assertResponseRedirects('/connexion');
        $this->client->followRedirect();
        self::assertSelectorTextContains('[role="alert"]', 'Identifiants invalides.');

        // Bon mot de passe : arrivée sur la liste des enregistrements.
        $this->client->submitForm('Se connecter', ['_username' => 'nouveau@example.org', '_password' => 'un-bon-mot-de-passe']);
        self::assertResponseRedirects('/enregistrements');
        $this->client->followRedirect();
        self::assertResponseIsSuccessful();
        self::assertSelectorTextSame('h1', 'Enregistrements');

        // Déconnexion.
        $this->client->submitForm('Déconnexion');
        $this->client->request('GET', '/enregistrements');
        self::assertResponseRedirects('/connexion');
    }

    public function testMainPagesAreAccessibleOnceLoggedIn(): void
    {
        $recording = $this->createRecording($this->device);
        $this->client->loginUser($this->user);

        $pages = [
            '/enregistrements' => 'Enregistrements — Skald',
            '/enregistrements/'.$recording->getId() => 'Enregistrement n° 1 — Enregistrement — Skald',
            '/enregistrements/'.$recording->getId().'/supprimer' => 'Supprimer l\'enregistrement « Enregistrement n° 1 » — Skald',
            '/appareils' => 'Appareils — Skald',
            '/appareils/'.$this->device->getId().'/supprimer' => 'Révoquer l\'appareil « Insigne de test » — Skald',
        ];

        foreach ($pages as $url => $title) {
            $crawler = $this->client->request('GET', $url);

            self::assertResponseIsSuccessful($url);
            self::assertPageTitleSame($title);
            // Socle d'accessibilité commun à toutes les pages.
            self::assertSame('fr', $crawler->filter('html')->attr('lang'), $url);
            self::assertCount(1, $crawler->filter('h1'), $url);
            self::assertCount(1, $crawler->filter('main#contenu'), $url);
            self::assertSame('#contenu', $crawler->filter('a.skip-link')->attr('href'), $url);
            self::assertSame('noindex, nofollow', $crawler->filter('meta[name="robots"]')->attr('content'), $url);
        }

        $this->client->request('GET', '/');
        self::assertResponseRedirects('/enregistrements');
    }

    public function testAdminIsReservedToAdministrators(): void
    {
        $this->client->loginUser($this->user);
        $this->client->request('GET', '/admin');
        self::assertResponseStatusCodeSame(403);

        $this->createRecording($this->device);
        $this->client->loginUser($this->createUser('admin@example.org', ['ROLE_ADMIN']));
        foreach (['/admin/user', '/admin/device', '/admin/recording'] as $url) {
            $this->client->request('GET', $url);
            self::assertResponseIsSuccessful($url);
        }
    }

    public function testAdminCreatesUserWithHashedPassword(): void
    {
        $this->client->loginUser($this->createUser('admin@example.org', ['ROLE_ADMIN']));

        $crawler = $this->client->request('GET', '/admin/user/new');
        $this->client->submit($crawler->filter('form[name="User"]')->form([
            'User[email]' => 'nouvelle@example.org',
            'User[plainPassword]' => 'un-bon-mot-de-passe',
        ]));
        self::assertResponseRedirects();

        $user = $this->getEntityManager()->getRepository(User::class)->findOneBy(['email' => 'nouvelle@example.org']);
        self::assertNotSame('un-bon-mot-de-passe', $user->getPassword());
        self::assertTrue(static::getContainer()->get(UserPasswordHasherInterface::class)->isPasswordValid($user, 'un-bon-mot-de-passe'));
    }

    public function testSearchIsCaseInsensitiveAndCoversTitleSummaryAndTranscript(): void
    {
        $this->createProcessedRecording('rec-1', title: 'Réunion de lancement');
        $this->createProcessedRecording('rec-2', title: 'Point hebdo', summary: 'Préparation du LANCEMENT commercial.');
        $this->createProcessedRecording('rec-3', title: 'Entretien', transcript: 'On parle du lancement demain.');
        $this->createProcessedRecording('rec-4', title: 'Autre sujet');
        $this->client->loginUser($this->user);

        $crawler = $this->client->request('GET', '/enregistrements?q=Lancement');

        self::assertResponseIsSuccessful();
        self::assertCount(3, $crawler->filter('tbody tr'));
        self::assertSelectorTextContains('caption', '3 enregistrements pour « Lancement »');
        self::assertSelectorTextNotContains('tbody', 'Autre sujet');

        $this->client->request('GET', '/enregistrements?q=introuvable');
        self::assertSelectorTextContains('main', 'Aucun enregistrement ne contient « introuvable ».');
    }

    public function testListIsPaginated(): void
    {
        for ($i = 1; $i <= 25; ++$i) {
            $this->createRecording($this->device, 'rec-'.$i);
        }
        $this->client->loginUser($this->user);

        $crawler = $this->client->request('GET', '/enregistrements');
        self::assertCount(20, $crawler->filter('tbody tr'));

        $crawler = $this->client->clickLink('Page suivante');
        self::assertCount(5, $crawler->filter('tbody tr'));
        self::assertPageTitleSame('Enregistrements (page 2 sur 2) — Skald');

        $this->client->request('GET', '/enregistrements?page=3');
        self::assertResponseStatusCodeSame(404);
    }

    public function testRecordingPageShowsTranscriptWithLanguages(): void
    {
        $recording = $this->createProcessedRecording('rec-1', title: 'Réunion de lancement');
        $this->client->loginUser($this->user);

        $crawler = $this->client->request('GET', '/enregistrements/'.$recording->getId());

        self::assertSelectorTextSame('h1', 'Réunion de lancement');
        self::assertSelectorExists('audio[controls][src="/enregistrements/'.$recording->getId().'/audio"]');
        // Chaque horodatage est un vrai lien, utilisable sans JavaScript.
        self::assertSame('/enregistrements/'.$recording->getId().'/audio#t=3', $crawler->filter('.transcript a')->eq(1)->attr('href'));
        self::assertSame('3.2', $crawler->filter('.transcript a')->eq(1)->attr('data-seek'));
        // Les textes dans une autre langue que la page le signalent.
        self::assertSame('Hello everyone.', $crawler->filter('.transcript [lang="en"]')->first()->text());
        self::assertSelectorTextSame('p[lang="de"]', 'Hallo zusammen.');
    }

    public function testRenameTitleAndSpeakers(): void
    {
        $recording = $this->createProcessedRecording('rec-1', title: 'Réunion de lancement');
        $this->client->loginUser($this->user);

        $this->client->request('GET', '/enregistrements/'.$recording->getId());
        $this->client->submitForm('Renommer', ['title' => 'Comité de pilotage']);
        $this->client->followRedirect();
        self::assertSelectorTextContains('[role="status"]', 'Le titre a été modifié.');
        self::assertSelectorTextSame('h1', 'Comité de pilotage');

        $this->client->submitForm('Enregistrer les noms', ['speakers[S1]' => 'Thierry', 'speakers[S2]' => '']);
        $this->client->followRedirect();
        self::assertSelectorTextContains('.transcript', 'Thierry :');
        self::assertSelectorTextContains('.transcript', 'S2 :');
        self::assertSame(['S1' => 'Thierry'], $this->reloadRecording($recording->getId())->getSpeakerNames());
    }

    public function testExportTranscript(): void
    {
        $recording = $this->createProcessedRecording('rec-1', title: 'Réunion de lancement');
        $recording->setSpeakerNames(['S1' => 'Thierry']);
        $this->getEntityManager()->flush();
        $this->client->loginUser($this->user);

        $this->client->request('GET', '/enregistrements/'.$recording->getId().'/transcription');

        self::assertResponseIsSuccessful();
        self::assertResponseHeaderSame('Content-Type', 'text/plain; charset=UTF-8');
        self::assertResponseHeaderSame('Content-Disposition', 'attachment; filename=transcription-'.$recording->getId().'.txt');
        $text = $this->client->getResponse()->getContent();
        self::assertStringStartsWith("Réunion de lancement\n", $text);
        self::assertStringContainsString("\n[00:00] Thierry : Hello everyone.\n[00:03] S2 : Hi Thierry, shall we start?\n", $text);
    }

    public function testAudioSupportsRangeRequests(): void
    {
        $recording = $this->createRecording($this->device);
        $this->client->loginUser($this->user);

        $this->client->request('GET', '/enregistrements/'.$recording->getId().'/audio', server: ['HTTP_RANGE' => 'bytes=0-3']);

        self::assertResponseStatusCodeSame(206);
        self::assertResponseHeaderSame('Content-Type', 'audio/wav');
        self::assertResponseHeaderSame('Content-Range', 'bytes 0-3/32044');
        self::assertSame('RIFF', $this->client->getInternalResponse()->getContent());
    }

    public function testReprocessQueuesTheRecordingAgain(): void
    {
        $recording = $this->createRecording($this->device, status: RecordingStatus::Failed);
        $this->client->loginUser($this->user);

        $this->client->request('GET', '/enregistrements/'.$recording->getId());
        $this->client->submitForm('Relancer le traitement');

        $sent = static::getContainer()->get('messenger.transport.async')->getSent();
        self::assertCount(1, $sent);
        self::assertEquals(new ProcessRecording($recording->getId()), $sent[0]->getMessage());
        self::assertSame(RecordingStatus::Queued, $this->reloadRecording($recording->getId())->getStatus());

        // Tant que le traitement est en attente, le bouton n'est plus proposé.
        $this->client->followRedirect();
        self::assertSelectorNotExists('form[action$="/relancer"]');
    }

    public function testDeleteRemovesRecordingAndAudioFile(): void
    {
        $recording = $this->createRecording($this->device);
        $id = $recording->getId();
        $path = $this->getStorage()->getPath($recording);
        self::assertFileExists($path);
        $this->client->loginUser($this->user);

        // La page de confirmation ne supprime rien.
        $this->client->request('GET', '/enregistrements/'.$id.'/supprimer');
        self::assertFileExists($path);

        $this->client->submitForm('Supprimer définitivement');

        self::assertResponseRedirects('/enregistrements');
        self::assertNull($this->reloadRecording($id));
        self::assertFileDoesNotExist($path);
    }

    public function testModifyingActionsRequireCsrfToken(): void
    {
        $recording = $this->createRecording($this->device);
        $id = $recording->getId();
        $this->client->loginUser($this->user);

        $posts = [
            '/enregistrements/'.$id.'/titre',
            '/enregistrements/'.$id.'/locuteurs',
            '/enregistrements/'.$id.'/relancer',
            '/enregistrements/'.$id.'/supprimer',
            '/appareils',
            '/appareils/'.$this->device->getId().'/supprimer',
        ];

        foreach ($posts as $url) {
            $this->client->request('POST', $url, ['_token' => 'faux-jeton', 'title' => 'Piraté', 'name' => 'Pirate']);
            self::assertResponseStatusCodeSame(403, $url);
        }

        self::assertNull($this->reloadRecording($id)->getTitle());
        self::assertSame(1, $this->getEntityManager()->getRepository(Device::class)->count());
    }

    public function testDeviceTokenIsShownOnlyOnceAndWorks(): void
    {
        $this->client->loginUser($this->user);

        // Nom vide : le formulaire est réaffiché avec une erreur reliée au champ.
        $this->client->request('GET', '/appareils');
        $crawler = $this->client->submitForm('Ajouter l\'appareil', ['name' => '   ']);
        self::assertResponseStatusCodeSame(422);
        self::assertSame('true', $crawler->filter('#name')->attr('aria-invalid'));
        self::assertSelectorTextContains('#name-erreur', 'Indiquez un nom pour l\'appareil.');

        $this->client->submitForm('Ajouter l\'appareil', ['name' => 'Insigne du bureau']);
        $crawler = $this->client->followRedirect();

        self::assertSelectorTextContains('[role="status"]', 'le jeton ne sera plus jamais affiché');
        self::assertSelectorTextContains('[role="status"]', 'application mobile');
        self::assertSame('https://skald.test', $crawler->filter('[role="status"] code')->eq(0)->text());
        $token = $crawler->filter('[role="status"] code')->eq(1)->text();
        self::assertMatchesRegularExpression('/^[0-9a-f]{32}$/', $token);

        // Le jeton n'est pas en base en clair, et il ne s'affiche pas une seconde fois.
        $device = $this->getEntityManager()->getRepository(Device::class)->findOneBy(['name' => 'Insigne du bureau']);
        self::assertSame(hash('sha256', $token), $device->getUserIdentifier());
        $this->client->request('GET', '/appareils');
        self::assertSelectorTextNotContains('main', $token);

        // L'insigne peut s'en servir.
        $this->client->request('GET', '/api/device/ping', server: ['HTTP_AUTHORIZATION' => 'Bearer '.$token]);
        self::assertResponseIsSuccessful();
    }

    public function testRevokingDeviceInvalidatesTokenAndKeepsRecordings(): void
    {
        $recording = $this->createRecording($this->device);
        $this->client->loginUser($this->user);

        $this->client->request('GET', '/appareils/'.$this->device->getId().'/supprimer');
        self::assertSelectorTextContains('main', 'L\'enregistrement déjà reçu de cet appareil est conservé.');
        $this->client->submitForm('Révoquer et supprimer');
        self::assertResponseRedirects('/appareils');

        $this->client->request('GET', '/api/device/ping', server: ['HTTP_AUTHORIZATION' => 'Bearer '.self::DEVICE_TOKEN]);
        self::assertResponseStatusCodeSame(401);

        $recording = $this->reloadRecording($recording->getId());
        self::assertNotNull($recording);
        self::assertNull($recording->getDevice());
        self::assertFileExists($this->getStorage()->getPath($recording));
    }

    public function testDeletingUserRemovesAudioFiles(): void
    {
        $recording = $this->createRecording($this->device);
        $path = $this->getStorage()->getPath($recording);

        $entityManager = $this->getEntityManager();
        $entityManager->clear();
        $entityManager->remove($entityManager->find(User::class, $this->user->getId()));
        $entityManager->flush();

        self::assertFileDoesNotExist($path);
        self::assertSame(0, $entityManager->getRepository(Recording::class)->count());
        self::assertSame(0, $entityManager->getRepository(Device::class)->count());
    }

    private function createProcessedRecording(string $deviceRecordingId, string $title, ?string $summary = null, string $transcript = 'Hello everyone. Hi Thierry, shall we start?'): Recording
    {
        $recording = $this->createRecording($this->device, $deviceRecordingId);
        $recording->setTitle($title);
        $recording->setSummary($summary);
        $recording->setLanguage('en');
        $recording->setTranscriptText($transcript);
        $recording->setSegments([
            ['start' => 0.0, 'end' => 3.2, 'speaker' => 'S1', 'text' => 'Hello everyone.'],
            ['start' => 3.2, 'end' => 5.0, 'speaker' => 'S2', 'text' => 'Hi Thierry, shall we start?'],
        ]);
        $recording->setTranslation('Hallo zusammen.');
        $recording->setTranslationLanguage('de');
        $this->getEntityManager()->flush();

        return $recording;
    }

    /**
     * Exécute la commande app:user:create.
     *
     * @param array<string, mixed> $input
     */
    private function runCommand(array $input): void
    {
        $application = new Application(static::$kernel);
        $tester = new CommandTester($application->find('app:user:create'));
        $tester->execute($input);
        $tester->assertCommandIsSuccessful();
    }
}
