<?php

namespace App\Command;

use App\Entity\User;
use App\Repository\UserRepository;
use Doctrine\ORM\EntityManagerInterface;
use Symfony\Component\Console\Attribute\Argument;
use Symfony\Component\Console\Attribute\AsCommand;
use Symfony\Component\Console\Attribute\Option;
use Symfony\Component\Console\Command\Command;
use Symfony\Component\Console\Style\SymfonyStyle;
use Symfony\Component\PasswordHasher\Hasher\UserPasswordHasherInterface;

#[AsCommand(name: 'app:user:create', description: 'Crée un compte utilisateur.')]
class CreateUserCommand
{
    public function __construct(
        private readonly UserRepository $users,
        private readonly EntityManagerInterface $entityManager,
        private readonly UserPasswordHasherInterface $passwordHasher,
    ) {
    }

    public function __invoke(
        SymfonyStyle $io,
        #[Argument(description: 'Adresse e-mail, qui sert d\'identifiant de connexion')]
        string $email,
        #[Argument(description: 'Mot de passe (demandé sans être affiché s\'il est omis)')]
        ?string $password = null,
        #[Option(description: 'Donne le rôle d\'administrateur (accès à /admin)')]
        bool $admin = false,
    ): int {
        if (false === filter_var($email, \FILTER_VALIDATE_EMAIL)) {
            $io->error(sprintf('« %s » n\'est pas une adresse e-mail valide.', $email));

            return Command::FAILURE;
        }

        if (null !== $this->users->findOneBy(['email' => $email])) {
            $io->error(sprintf('Un compte existe déjà pour %s.', $email));

            return Command::FAILURE;
        }

        // Omettre le mot de passe évite de le laisser dans l'historique du shell.
        $password ??= $io->askHidden('Mot de passe');
        if (null === $password || mb_strlen($password) < User::PASSWORD_MIN_LENGTH) {
            $io->error(sprintf('Le mot de passe doit contenir au moins %d caractères.', User::PASSWORD_MIN_LENGTH));

            return Command::FAILURE;
        }

        $user = new User($email);
        $user->setPassword($this->passwordHasher->hashPassword($user, $password));
        $user->setRoles($admin ? ['ROLE_ADMIN'] : []);

        $this->entityManager->persist($user);
        $this->entityManager->flush();

        $io->success(sprintf('Compte %s créé pour %s.', $admin ? 'administrateur' : 'utilisateur', $email));

        return Command::SUCCESS;
    }
}
