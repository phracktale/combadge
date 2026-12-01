<?php

namespace App\Controller;

use App\Entity\Recording;
use App\Entity\RecordingStatus;
use App\Message\ProcessRecording;
use App\Repository\RecordingRepository;
use App\Service\AudioStorage;
use Doctrine\ORM\EntityManagerInterface;
use Symfony\Component\HttpFoundation\BinaryFileResponse;
use Symfony\Component\HttpFoundation\HeaderUtils;
use Symfony\Component\HttpFoundation\Request;
use Symfony\Component\HttpFoundation\Response;
use Symfony\Component\Messenger\MessageBusInterface;
use Symfony\Component\Routing\Attribute\Route;

class RecordingController extends WebController
{
    private const CSRF_TOKEN_ID = 'recording';

    public function __construct(
        private readonly RecordingRepository $recordings,
        private readonly EntityManagerInterface $entityManager,
    ) {
    }

    #[Route('/', name: 'home', methods: ['GET'])]
    public function home(): Response
    {
        return $this->redirectToRoute('recording_index');
    }

    #[Route('/enregistrements', name: 'recording_index', methods: ['GET'])]
    public function index(Request $request): Response
    {
        $search = trim($request->query->getString('q'));
        $page = max(1, $request->query->getInt('page', 1));

        $recordings = $this->recordings->searchForOwner($this->getCurrentUser(), $search, $page);
        $pageCount = max(1, (int) ceil(\count($recordings) / RecordingRepository::PER_PAGE));

        if ($page > $pageCount) {
            throw $this->createNotFoundException('Cette page n\'existe pas.');
        }

        return $this->render('recording/index.html.twig', [
            'recordings' => $recordings,
            'search' => $search,
            'page' => $page,
            'page_count' => $pageCount,
        ]);
    }

    #[Route('/enregistrements/{id}', name: 'recording_show', requirements: ['id' => '\d+'], methods: ['GET'])]
    public function show(int $id): Response
    {
        return $this->render('recording/show.html.twig', [
            'recording' => $this->findOwnRecording($id),
        ]);
    }

    /**
     * Le fichier audio. BinaryFileResponse gère l'en-tête « Range » :
     * le lecteur du navigateur peut se positionner n'importe où.
     */
    #[Route('/enregistrements/{id}/audio', name: 'recording_audio', requirements: ['id' => '\d+'], methods: ['GET'])]
    public function audio(int $id, AudioStorage $storage): Response
    {
        $recording = $this->findOwnRecording($id);
        $path = $storage->getPath($recording);

        if (!$recording->isUploaded() || !is_file($path)) {
            throw $this->createNotFoundException('L\'audio n\'est pas disponible.');
        }

        $response = new BinaryFileResponse($path);
        $response->headers->set('Content-Type', 'audio/wav');

        return $response;
    }

    /**
     * Export de la transcription dans un fichier texte.
     */
    #[Route('/enregistrements/{id}/transcription', name: 'recording_export', requirements: ['id' => '\d+'], methods: ['GET'])]
    public function export(int $id): Response
    {
        $recording = $this->findOwnRecording($id);

        $response = $this->render('recording/export.txt.twig', ['recording' => $recording]);
        $response->headers->set('Content-Type', 'text/plain; charset=UTF-8');
        $response->headers->set('Content-Disposition', HeaderUtils::makeDisposition(
            HeaderUtils::DISPOSITION_ATTACHMENT,
            sprintf('transcription-%d.txt', $recording->getId()),
        ));

        return $response;
    }

    #[Route('/enregistrements/{id}/titre', name: 'recording_rename', requirements: ['id' => '\d+'], methods: ['POST'])]
    public function rename(int $id, Request $request): Response
    {
        $recording = $this->findOwnRecording($id);
        $this->checkCsrfToken($request, self::CSRF_TOKEN_ID);

        $title = mb_substr(trim($request->request->getString('title')), 0, 255);
        $recording->setTitle('' === $title ? null : $title);
        $this->entityManager->flush();

        $this->addFlash('success', 'Le titre a été modifié.');

        return $this->redirectToRoute('recording_show', ['id' => $id]);
    }

    #[Route('/enregistrements/{id}/locuteurs', name: 'recording_speakers', requirements: ['id' => '\d+'], methods: ['POST'])]
    public function renameSpeakers(int $id, Request $request): Response
    {
        $recording = $this->findOwnRecording($id);
        $this->checkCsrfToken($request, self::CSRF_TOKEN_ID);

        $submitted = $request->request->all('speakers');
        $names = [];
        foreach ($recording->getSpeakers() as $speaker) {
            $name = mb_substr(trim((string) ($submitted[$speaker] ?? '')), 0, 100);
            // Un champ laissé vide rend au locuteur son identifiant d'origine.
            if ('' !== $name) {
                $names[$speaker] = $name;
            }
        }
        $recording->setSpeakerNames($names);
        $this->entityManager->flush();

        $this->addFlash('success', 'Les noms des locuteurs ont été modifiés.');

        return $this->redirectToRoute('recording_show', ['id' => $id]);
    }

    #[Route('/enregistrements/{id}/relancer', name: 'recording_reprocess', requirements: ['id' => '\d+'], methods: ['POST'])]
    public function reprocess(int $id, Request $request, MessageBusInterface $bus): Response
    {
        $recording = $this->findOwnRecording($id);
        $this->checkCsrfToken($request, self::CSRF_TOKEN_ID);

        if (!$recording->canBeReprocessed()) {
            $this->addFlash('error', 'Le traitement est déjà en attente ou en cours.');

            return $this->redirectToRoute('recording_show', ['id' => $id]);
        }

        $recording->setStatus(RecordingStatus::Queued);
        $recording->setErrorMessage(null);
        // Une seule transaction : pas d'enregistrement « en attente » sans message dans la file.
        $this->entityManager->wrapInTransaction(function () use ($bus, $id): void {
            $bus->dispatch(new ProcessRecording($id));
        });

        $this->addFlash('success', 'Le traitement a été relancé. Le résultat apparaîtra ici dans quelques minutes.');

        return $this->redirectToRoute('recording_show', ['id' => $id]);
    }

    /**
     * Suppression définitive : une page de confirmation (GET), puis la suppression (POST).
     * Le fichier audio est effacé avec l'enregistrement (voir AudioStorage).
     */
    #[Route('/enregistrements/{id}/supprimer', name: 'recording_delete', requirements: ['id' => '\d+'], methods: ['GET', 'POST'])]
    public function delete(int $id, Request $request): Response
    {
        $recording = $this->findOwnRecording($id);

        if ($request->isMethod('GET')) {
            return $this->render('recording/delete.html.twig', ['recording' => $recording]);
        }

        $this->checkCsrfToken($request, self::CSRF_TOKEN_ID);
        $title = $recording->getDisplayTitle();

        $this->entityManager->remove($recording);
        $this->entityManager->flush();

        $this->addFlash('success', sprintf('L\'enregistrement « %s » et son fichier audio ont été définitivement supprimés.', $title));

        return $this->redirectToRoute('recording_index');
    }

    /**
     * Cloisonnement : un enregistrement qui n'appartient pas à l'utilisateur
     * connecté est introuvable (404), exactement comme s'il n'existait pas.
     */
    private function findOwnRecording(int $id): Recording
    {
        $recording = $this->recordings->findOneBy(['id' => $id, 'owner' => $this->getCurrentUser()]);

        if (null === $recording) {
            throw $this->createNotFoundException('Enregistrement introuvable.');
        }

        return $recording;
    }
}
