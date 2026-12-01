<?php

namespace App\EventListener;

use App\Entity\RecordingStatus;
use App\Message\ProcessRecording;
use App\Repository\RecordingRepository;
use Doctrine\ORM\EntityManagerInterface;
use Symfony\Component\EventDispatcher\Attribute\AsEventListener;
use Symfony\Component\Messenger\Event\WorkerMessageFailedEvent;
use Symfony\Component\Messenger\Exception\HandlerFailedException;

/**
 * Après un traitement en échec : l'enregistrement repasse « en attente » si Messenger
 * va réessayer, ou « en échec » quand les essais sont épuisés. Dans les deux cas,
 * la raison est conservée pour être affichée à l'utilisateur.
 */
#[AsEventListener]
class RecordingFailureListener
{
    public function __construct(
        private readonly RecordingRepository $recordings,
        private readonly EntityManagerInterface $entityManager,
    ) {
    }

    public function __invoke(WorkerMessageFailedEvent $event): void
    {
        $message = $event->getEnvelope()->getMessage();
        if (!$message instanceof ProcessRecording) {
            return;
        }

        $recording = $this->recordings->find($message->recordingId);
        if (null === $recording) {
            return;
        }

        // Messenger enveloppe l'exception du handler : c'est son message qui nous intéresse.
        $error = $event->getThrowable();
        if ($error instanceof HandlerFailedException) {
            $error = $error->getPrevious() ?? $error;
        }

        $recording->setStatus($event->willRetry() ? RecordingStatus::Queued : RecordingStatus::Failed);
        $recording->setErrorMessage($error->getMessage());
        $this->entityManager->flush();
    }
}
