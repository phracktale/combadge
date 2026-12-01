<?php

namespace App\MessageHandler;

use App\Entity\RecordingStatus;
use App\Message\ProcessRecording;
use App\Repository\RecordingRepository;
use App\Service\AudioStorage;
use Doctrine\ORM\EntityManagerInterface;
use Symfony\Component\DependencyInjection\Attribute\Autowire;
use Symfony\Component\Messenger\Attribute\AsMessageHandler;
use Symfony\Component\Messenger\Exception\UnrecoverableMessageHandlingException;
use Symfony\Component\Mime\Part\DataPart;
use Symfony\Component\Mime\Part\Multipart\FormDataPart;
use Symfony\Contracts\HttpClient\Exception\DecodingExceptionInterface;
use Symfony\Contracts\HttpClient\Exception\TransportExceptionInterface;
use Symfony\Contracts\HttpClient\HttpClientInterface;

/**
 * Envoie l'audio au pipeline (protocole § 2.2) et enregistre son résultat.
 *
 * En cas d'échec, l'exception remonte à Messenger, qui réessaie plus tard ;
 * RecordingFailureListener marque l'enregistrement en échec quand il abandonne.
 */
#[AsMessageHandler]
class ProcessRecordingHandler
{
    public function __construct(
        private readonly RecordingRepository $recordings,
        private readonly EntityManagerInterface $entityManager,
        private readonly AudioStorage $storage,
        private readonly HttpClientInterface $httpClient,
        #[Autowire(env: 'PIPELINE_URL')]
        private readonly string $pipelineUrl,
        #[Autowire(env: 'PIPELINE_API_KEY')]
        private readonly string $pipelineApiKey,
        #[Autowire(env: 'int:PIPELINE_TIMEOUT')]
        private readonly int $pipelineTimeout,
        #[Autowire(env: 'SKALD_TRANSLATE_TO')]
        private readonly string $translateTo,
    ) {
    }

    public function __invoke(ProcessRecording $message): void
    {
        $recording = $this->recordings->find($message->recordingId);
        if (null === $recording) {
            // Supprimé entre-temps : plus rien à traiter.
            return;
        }

        $recording->setStatus(RecordingStatus::Processing);
        $recording->setErrorMessage(null);
        $this->entityManager->flush();

        $fields = ['audio' => DataPart::fromPath($this->storage->getPath($recording), 'audio.wav', 'audio/wav')];
        if ('' !== $this->translateTo) {
            $fields['translate_to'] = $this->translateTo;
        }
        $form = new FormDataPart($fields);

        try {
            $response = $this->httpClient->request('POST', rtrim($this->pipelineUrl, '/').'/v1/process', [
                'headers' => $form->getPreparedHeaders()->toArray() + ['X-Api-Key' => $this->pipelineApiKey],
                // Le fichier est envoyé en flux, sans être chargé en mémoire.
                'body' => $form->bodyToIterable(),
                // L'appel est synchrone : le pipeline peut rester silencieux plusieurs minutes.
                'timeout' => $this->pipelineTimeout,
            ]);
            $statusCode = $response->getStatusCode();
            $result = 200 === $statusCode ? $response->toArray() : [];
        } catch (TransportExceptionInterface $exception) {
            throw new \RuntimeException('L\'appel au pipeline a échoué : '.$exception->getMessage(), previous: $exception);
        } catch (DecodingExceptionInterface $exception) {
            throw new \RuntimeException('La réponse du pipeline n\'est pas du JSON valide.', previous: $exception);
        }

        if (200 !== $statusCode) {
            $error = match ($statusCode) {
                401 => 'Le pipeline a refusé la clé d\'API (PIPELINE_API_KEY).',
                422 => 'Le pipeline n\'a pas pu lire le fichier audio.',
                502 => 'Le moteur de transcription ou le fournisseur de LLM du pipeline a échoué.',
                default => sprintf('Le pipeline a répondu par une erreur (code HTTP %d).', $statusCode),
            };

            // Réessayer ne sert à rien si la requête elle-même est refusée (erreurs 4xx).
            throw $statusCode < 500 ? new UnrecoverableMessageHandlingException($error) : new \RuntimeException($error);
        }

        $recording->setLanguage($result['language'] ?? null);
        $recording->setSegments($result['segments'] ?? []);
        $recording->setTranscriptText($result['text'] ?? null);
        $recording->setSummary($result['summary'] ?? null);
        $recording->setTranslation($result['translation'] ?? null);
        $recording->setTranslationLanguage($result['translation_language'] ?? null);
        // Un titre déjà présent (saisi par l'utilisateur, par exemple) n'est pas remplacé.
        if (null === $recording->getTitle()) {
            $recording->setTitle($result['title'] ?? null);
        }
        $recording->setStatus(RecordingStatus::Done);
        $this->entityManager->flush();
    }
}
