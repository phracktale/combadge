<?php

namespace App\Controller;

use App\Entity\Device;
use App\Repository\DeviceRepository;
use App\Repository\RecordingRepository;
use Doctrine\ORM\EntityManagerInterface;
use Symfony\Component\DependencyInjection\Attribute\Autowire;
use Symfony\Component\HttpFoundation\Request;
use Symfony\Component\HttpFoundation\Response;
use Symfony\Component\Routing\Attribute\Route;

class DeviceController extends WebController
{
    private const CSRF_TOKEN_ID = 'device';

    /** Clé de session du jeton qui vient d'être créé, le temps de l'afficher une fois. */
    private const NEW_TOKEN_SESSION_KEY = 'new_device_token';

    public function __construct(
        private readonly DeviceRepository $devices,
        private readonly EntityManagerInterface $entityManager,
        #[Autowire(env: 'DEFAULT_URI')]
        private readonly string $serverUrl,
    ) {
    }

    #[Route('/appareils', name: 'device_index', methods: ['GET'])]
    public function index(Request $request): Response
    {
        return $this->render('device/index.html.twig', [
            'devices' => $this->devices->findBy(['owner' => $this->getCurrentUser()], ['name' => 'ASC']),
            // remove() lit la valeur et l'efface : le jeton en clair n'est affiché qu'une fois.
            'new_token' => $request->getSession()->remove(self::NEW_TOKEN_SESSION_KEY),
            // Adresse à saisir dans l'app mobile avec le jeton (protocole § 3 : sans barre finale).
            'server_url' => rtrim($this->serverUrl, '/'),
            'name' => '',
            'name_error' => null,
        ]);
    }

    #[Route('/appareils', name: 'device_create', methods: ['POST'])]
    public function create(Request $request): Response
    {
        $this->checkCsrfToken($request, self::CSRF_TOKEN_ID);

        $name = trim($request->request->getString('name'));
        $nameError = match (true) {
            '' === $name => 'Indiquez un nom pour l\'appareil.',
            mb_strlen($name) > 100 => 'Le nom ne doit pas dépasser 100 caractères.',
            default => null,
        };

        if (null !== $nameError) {
            return $this->render('device/index.html.twig', [
                'devices' => $this->devices->findBy(['owner' => $this->getCurrentUser()], ['name' => 'ASC']),
                'new_token' => null,
                'server_url' => null,
                'name' => $name,
                'name_error' => $nameError,
            ], new Response(status: Response::HTTP_UNPROCESSABLE_ENTITY));
        }

        // Seule l'empreinte du jeton est enregistrée (voir Device).
        $token = Device::generateToken();
        $this->entityManager->persist(new Device($this->getCurrentUser(), $name, $token));
        $this->entityManager->flush();

        $request->getSession()->set(self::NEW_TOKEN_SESSION_KEY, ['device' => $name, 'token' => $token]);

        return $this->redirectToRoute('device_index');
    }

    /**
     * Révocation : une page de confirmation (GET), puis la suppression (POST).
     * Le jeton cesse aussitôt de fonctionner ; les enregistrements déjà reçus sont conservés.
     */
    #[Route('/appareils/{id}/supprimer', name: 'device_delete', requirements: ['id' => '\d+'], methods: ['GET', 'POST'])]
    public function delete(int $id, Request $request, RecordingRepository $recordings): Response
    {
        // Cloisonnement : l'appareil d'un autre utilisateur est introuvable (404).
        $device = $this->devices->findOneBy(['id' => $id, 'owner' => $this->getCurrentUser()]);
        if (null === $device) {
            throw $this->createNotFoundException('Appareil introuvable.');
        }

        if ($request->isMethod('GET')) {
            return $this->render('device/delete.html.twig', [
                'device' => $device,
                'recording_count' => $recordings->count(['device' => $device]),
            ]);
        }

        $this->checkCsrfToken($request, self::CSRF_TOKEN_ID);

        $this->entityManager->remove($device);
        $this->entityManager->flush();

        $this->addFlash('success', sprintf('L\'appareil « %s » a été révoqué et supprimé.', $device->getName()));

        return $this->redirectToRoute('device_index');
    }
}
