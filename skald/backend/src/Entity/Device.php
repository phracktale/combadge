<?php

namespace App\Entity;

use App\Repository\DeviceRepository;
use Doctrine\ORM\Mapping as ORM;
use Symfony\Component\Security\Core\User\UserInterface;

/**
 * Un insigne. Il s'authentifie sur l'API « appareil » avec un jeton dont seule
 * l'empreinte SHA-256 est conservée : c'est pourquoi il implémente UserInterface.
 */
#[ORM\Entity(repositoryClass: DeviceRepository::class)]
class Device implements UserInterface
{
    #[ORM\Id]
    #[ORM\GeneratedValue]
    #[ORM\Column]
    private ?int $id = null;

    #[ORM\Column(length: 100)]
    private string $name;

    #[ORM\ManyToOne(inversedBy: 'devices')]
    #[ORM\JoinColumn(nullable: false)]
    private User $owner;

    #[ORM\Column(length: 64, unique: true)]
    private string $tokenHash;

    #[ORM\Column(nullable: true)]
    private ?\DateTimeImmutable $lastSeenAt = null;

    #[ORM\Column(nullable: true)]
    private ?int $batteryPercent = null;

    #[ORM\Column(length: 32, nullable: true)]
    private ?string $firmwareVersion = null;

    #[ORM\Column]
    private \DateTimeImmutable $createdAt;

    public function __construct(User $owner, string $name, string $token)
    {
        $this->owner = $owner;
        $this->name = $name;
        $this->tokenHash = self::hashToken($token);
        $this->createdAt = new \DateTimeImmutable();
    }

    public static function generateToken(): string
    {
        // 128 bits d'aléa : impossible à deviner, et encore raisonnable à recopier.
        return bin2hex(random_bytes(16));
    }

    public static function hashToken(string $token): string
    {
        return hash('sha256', $token);
    }

    public function __toString(): string
    {
        return $this->name;
    }

    public function getId(): ?int
    {
        return $this->id;
    }

    public function getName(): string
    {
        return $this->name;
    }

    public function setName(string $name): void
    {
        $this->name = $name;
    }

    public function getOwner(): User
    {
        return $this->owner;
    }

    public function getLastSeenAt(): ?\DateTimeImmutable
    {
        return $this->lastSeenAt;
    }

    public function setLastSeenAt(?\DateTimeImmutable $lastSeenAt): void
    {
        $this->lastSeenAt = $lastSeenAt;
    }

    public function getBatteryPercent(): ?int
    {
        return $this->batteryPercent;
    }

    public function setBatteryPercent(?int $batteryPercent): void
    {
        $this->batteryPercent = $batteryPercent;
    }

    public function getFirmwareVersion(): ?string
    {
        return $this->firmwareVersion;
    }

    public function setFirmwareVersion(?string $firmwareVersion): void
    {
        $this->firmwareVersion = $firmwareVersion;
    }

    public function getCreatedAt(): \DateTimeImmutable
    {
        return $this->createdAt;
    }

    // --- UserInterface : identité de l'insigne sur l'API « appareil » ---

    public function getUserIdentifier(): string
    {
        return $this->tokenHash;
    }

    /**
     * @return list<string>
     */
    public function getRoles(): array
    {
        return ['ROLE_DEVICE'];
    }

    #[\Deprecated]
    public function eraseCredentials(): void
    {
        // Exigée par l'interface jusqu'à Symfony 8 ; rien à effacer.
    }
}
