<?php

namespace App\Controller;

use App\Entity\User;
use Symfony\Bundle\FrameworkBundle\Controller\AbstractController;
use Symfony\Component\HttpFoundation\Request;

/**
 * Base des contrôleurs de l'interface web : ce qu'ils ont tous en commun.
 */
abstract class WebController extends AbstractController
{
    /**
     * L'utilisateur connecté (le pare-feu garantit qu'il y en a un).
     */
    protected function getCurrentUser(): User
    {
        $user = $this->getUser();
        \assert($user instanceof User);

        return $user;
    }

    /**
     * Refuse la requête si le formulaire ne porte pas le bon jeton CSRF (champ « _token »).
     */
    protected function checkCsrfToken(Request $request, string $tokenId): void
    {
        if (!$this->isCsrfTokenValid($tokenId, $request->request->getString('_token'))) {
            throw $this->createAccessDeniedException('Jeton CSRF invalide.');
        }
    }
}
