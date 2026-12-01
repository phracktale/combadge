<?php

namespace App\Security;

use App\Entity\Device;
use App\Repository\DeviceRepository;
use Symfony\Component\HttpFoundation\JsonResponse;
use Symfony\Component\HttpFoundation\Request;
use Symfony\Component\HttpFoundation\Response;
use Symfony\Component\Security\Core\Authentication\Token\TokenInterface;
use Symfony\Component\Security\Core\Exception\AuthenticationException;
use Symfony\Component\Security\Core\Exception\CustomUserMessageAuthenticationException;
use Symfony\Component\Security\Http\Authenticator\AbstractAuthenticator;
use Symfony\Component\Security\Http\Authenticator\Passport\Badge\UserBadge;
use Symfony\Component\Security\Http\Authenticator\Passport\Passport;
use Symfony\Component\Security\Http\Authenticator\Passport\SelfValidatingPassport;

/**
 * Authentifie un insigne avec l'en-tête « Authorization: Bearer <jeton> » (protocole § 1).
 */
class DeviceTokenAuthenticator extends AbstractAuthenticator
{
    public function __construct(
        private readonly DeviceRepository $devices,
    ) {
    }

    public function supports(Request $request): ?bool
    {
        // Toute requête de l'API « appareil » doit porter un jeton.
        return true;
    }

    public function authenticate(Request $request): Passport
    {
        $header = $request->headers->get('Authorization', '');
        if (!str_starts_with($header, 'Bearer ') || '' === $token = trim(substr($header, 7))) {
            throw new CustomUserMessageAuthenticationException('Jeton absent.');
        }

        // Un jeton inconnu ou révoqué ne correspond à aucun appareil : l'authentification échoue.
        return new SelfValidatingPassport(new UserBadge(
            Device::hashToken($token),
            fn (string $tokenHash): ?Device => $this->devices->findOneBy(['tokenHash' => $tokenHash]),
        ));
    }

    public function onAuthenticationSuccess(Request $request, TokenInterface $token, string $firewallName): ?Response
    {
        return null;
    }

    public function onAuthenticationFailure(Request $request, AuthenticationException $exception): ?Response
    {
        return new JsonResponse(['error' => 'Jeton absent, inconnu ou révoqué.'], Response::HTTP_UNAUTHORIZED);
    }
}
