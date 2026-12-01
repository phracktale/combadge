<?php

namespace App\Tests;

use App\Entity\Recording;
use App\Entity\RecordingStatus;
use App\EventListener\RecordingFailureListener;
use App\Message\ProcessRecording;
use App\MessageHandler\ProcessRecordingHandler;
use App\Repository\RecordingRepository;
use Symfony\Component\HttpClient\MockHttpClient;
use Symfony\Component\HttpClient\Response\MockResponse;
use Symfony\Component\Messenger\Envelope;
use Symfony\Component\Messenger\Event\WorkerMessageFailedEvent;
use Symfony\Component\Messenger\Exception\HandlerFailedException;
use Symfony\Component\Messenger\Exception\UnrecoverableMessageHandlingException;

/**
 * Traitement d'un enregistrement par le pipeline, simulé avec MockHttpClient
 * (docs/protocole.md, section 2).
 */
class ProcessRecordingTest extends AppTestCase
{
    private Recording $recording;

    protected function setUp(): void
    {
        parent::setUp();
        $device = $this->createDevice($this->createUser('thierry@example.org'));
        $this->recording = $this->createRecording($device, status: RecordingStatus::Queued);
    }

    public function testSuccessStoresPipelineResult(): void
    {
        $request = [];
        $httpClient = new MockHttpClient(function (string $method, string $url, array $options) use (&$request): MockResponse {
            // Le corps est envoyé en flux : on le lit morceau par morceau pour l'inspecter.
            $body = '';
            while ('' !== $chunk = $options['body'](8192)) {
                $body .= $chunk;
            }
            $request = ['method' => $method, 'url' => $url, 'headers' => $options['normalized_headers'], 'body' => $body];

            return new MockResponse(json_encode([
                'language' => 'en',
                'duration' => 1.0,
                'segments' => [['start' => 0.0, 'end' => 1.0, 'speaker' => 'S1', 'text' => 'Hello everyone.']],
                'text' => 'Hello everyone.',
                'title' => 'Réunion de lancement',
                'summary' => 'Un bref salut.',
                'translation' => 'Bonjour à tous.',
                'translation_language' => 'fr',
            ]));
        });

        $this->createHandler($httpClient)(new ProcessRecording($this->recording->getId()));

        // La requête respecte le protocole : clé d'API, formulaire multipart, fichier WAV, langue de traduction.
        self::assertSame('POST', $request['method']);
        self::assertSame('http://pipeline.test/v1/process', $request['url']);
        self::assertSame(['X-Api-Key: cle-de-test'], $request['headers']['x-api-key']);
        self::assertStringStartsWith('Content-Type: multipart/form-data; boundary=', $request['headers']['content-type'][0]);
        self::assertStringContainsString('name="audio"', $request['body']);
        self::assertStringContainsString('RIFF', $request['body']);
        self::assertMatchesRegularExpression('/name="?translate_to"?\r\n(.*\r\n)*\r\nfr\r\n/', $request['body']);

        $recording = $this->reloadRecording($this->recording->getId());
        self::assertSame(RecordingStatus::Done, $recording->getStatus());
        self::assertSame('en', $recording->getLanguage());
        self::assertSame('Réunion de lancement', $recording->getTitle());
        self::assertSame('Un bref salut.', $recording->getSummary());
        self::assertSame('Hello everyone.', $recording->getTranscriptText());
        self::assertSame('Bonjour à tous.', $recording->getTranslation());
        self::assertSame('fr', $recording->getTranslationLanguage());
        self::assertSame('S1', $recording->getSegments()[0]['speaker']);
        self::assertNull($recording->getErrorMessage());
    }

    public function testTranscriptionAloneIsAccepted(): void
    {
        // Sans fournisseur de LLM, le pipeline renvoie null pour le titre, le résumé et la traduction.
        $httpClient = new MockHttpClient(new MockResponse(json_encode([
            'language' => 'fr', 'duration' => 1.0, 'segments' => [['start' => 0.0, 'end' => 1.0, 'speaker' => null, 'text' => 'Bonjour.']],
            'text' => 'Bonjour.', 'title' => null, 'summary' => null, 'translation' => null, 'translation_language' => null,
        ])));

        $this->createHandler($httpClient)(new ProcessRecording($this->recording->getId()));

        $recording = $this->reloadRecording($this->recording->getId());
        self::assertSame(RecordingStatus::Done, $recording->getStatus());
        self::assertNull($recording->getTitle());
        self::assertSame('Bonjour.', $recording->getTranscriptText());
        self::assertSame([], $recording->getSpeakers());
    }

    public function testPipelineFailureIsLeftToMessengerRetries(): void
    {
        $handler = $this->createHandler(new MockHttpClient(new MockResponse('{"detail": "boom"}', ['http_code' => 502])));

        try {
            $handler(new ProcessRecording($this->recording->getId()));
            self::fail('Le handler aurait dû lever une exception.');
        } catch (\RuntimeException $exception) {
            // Une erreur 502 doit pouvoir être retentée par Messenger.
            self::assertNotInstanceOf(UnrecoverableMessageHandlingException::class, $exception);
            self::assertStringContainsString('a échoué', $exception->getMessage());
        }

        self::assertSame(RecordingStatus::Processing, $this->reloadRecording($this->recording->getId())->getStatus());
    }

    public function testUnreachablePipelineIsLeftToMessengerRetries(): void
    {
        $handler = $this->createHandler(new MockHttpClient(new MockResponse('', ['error' => 'Connexion refusée'])));

        $this->expectException(\RuntimeException::class);
        $this->expectExceptionMessage('L\'appel au pipeline a échoué : Connexion refusée');

        $handler(new ProcessRecording($this->recording->getId()));
    }

    public function testRejectedRequestIsNotRetried(): void
    {
        $handler = $this->createHandler(new MockHttpClient(new MockResponse('{"detail": "illisible"}', ['http_code' => 422])));

        $this->expectException(UnrecoverableMessageHandlingException::class);
        $this->expectExceptionMessage('Le pipeline n\'a pas pu lire le fichier audio.');

        $handler(new ProcessRecording($this->recording->getId()));
    }

    public function testDeletedRecordingIsIgnored(): void
    {
        $httpClient = new MockHttpClient();

        $this->createHandler($httpClient)(new ProcessRecording(999));

        self::assertSame(0, $httpClient->getRequestsCount());
    }

    public function testRecordingIsMarkedFailedOnceRetriesAreExhausted(): void
    {
        $listener = static::getContainer()->get(RecordingFailureListener::class);
        $envelope = new Envelope(new ProcessRecording($this->recording->getId()));
        $error = new HandlerFailedException($envelope, [new \RuntimeException('Le pipeline a échoué.')]);

        // Messenger va réessayer : l'enregistrement retourne en file d'attente.
        $event = new WorkerMessageFailedEvent($envelope, 'async', $error);
        $event->setForRetry();
        $listener($event);

        $recording = $this->reloadRecording($this->recording->getId());
        self::assertSame(RecordingStatus::Queued, $recording->getStatus());
        self::assertSame('Le pipeline a échoué.', $recording->getErrorMessage());

        // Essais épuisés : l'échec est définitif et son motif est lisible.
        $listener(new WorkerMessageFailedEvent($envelope, 'async', $error));

        $recording = $this->reloadRecording($this->recording->getId());
        self::assertSame(RecordingStatus::Failed, $recording->getStatus());
        self::assertSame('Le pipeline a échoué.', $recording->getErrorMessage());
    }

    private function createHandler(MockHttpClient $httpClient): ProcessRecordingHandler
    {
        return new ProcessRecordingHandler(
            static::getContainer()->get(RecordingRepository::class),
            $this->getEntityManager(),
            $this->getStorage(),
            $httpClient,
            pipelineUrl: 'http://pipeline.test',
            pipelineApiKey: 'cle-de-test',
            pipelineTimeout: 60,
            translateTo: 'fr',
        );
    }
}
