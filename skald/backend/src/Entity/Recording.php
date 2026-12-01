<?php

namespace App\Entity;

use App\Repository\RecordingRepository;
use Doctrine\DBAL\Types\Types;
use Doctrine\ORM\Mapping as ORM;

#[ORM\Entity(repositoryClass: RecordingRepository::class)]
#[ORM\UniqueConstraint(name: 'recording_device_id_unique', columns: ['device_id', 'device_recording_id'])]
class Recording
{
    #[ORM\Id]
    #[ORM\GeneratedValue]
    #[ORM\Column]
    private ?int $id = null;

    #[ORM\ManyToOne(inversedBy: 'recordings')]
    #[ORM\JoinColumn(nullable: false)]
    private User $owner;

    /**
     * Vide quand l'appareil a été révoqué : l'enregistrement reste à son propriétaire.
     */
    #[ORM\ManyToOne]
    #[ORM\JoinColumn(onDelete: 'SET NULL')]
    private ?Device $device;

    /**
     * Identifiant choisi par l'insigne (protocole § 1.2).
     */
    #[ORM\Column(length: 64)]
    private string $deviceRecordingId;

    #[ORM\Column(length: 16, enumType: RecordingStatus::class)]
    private RecordingStatus $status = RecordingStatus::Uploading;

    #[ORM\Column(nullable: true)]
    private ?\DateTimeImmutable $startedAt = null;

    #[ORM\Column(nullable: true)]
    private ?int $durationMs = null;

    #[ORM\Column(nullable: true)]
    private ?int $sampleRate = null;

    /**
     * Chemin du fichier WAV, relatif au dossier de stockage.
     */
    #[ORM\Column(length: 255)]
    private string $audioPath;

    /**
     * Taille de l'audio en octets de PCM (sans l'en-tête WAV).
     */
    #[ORM\Column(type: Types::BIGINT)]
    private int $sizeBytes = 0;

    #[ORM\Column(length: 8, nullable: true)]
    private ?string $language = null;

    #[ORM\Column(length: 255, nullable: true)]
    private ?string $title = null;

    #[ORM\Column(type: Types::TEXT, nullable: true)]
    private ?string $summary = null;

    #[ORM\Column(type: Types::TEXT, nullable: true)]
    private ?string $transcriptText = null;

    #[ORM\Column(type: Types::TEXT, nullable: true)]
    private ?string $translation = null;

    #[ORM\Column(length: 8, nullable: true)]
    private ?string $translationLanguage = null;

    /**
     * Segments renvoyés par le pipeline : start, end (secondes), speaker, text.
     *
     * @var list<array{start: float, end: float, speaker: ?string, text: string}>
     */
    #[ORM\Column(type: Types::JSON)]
    private array $segments = [];

    /**
     * Noms donnés aux locuteurs par l'utilisateur, par exemple {"S1": "Thierry"}.
     *
     * @var array<string, string>
     */
    #[ORM\Column(type: Types::JSON)]
    private array $speakerNames = [];

    #[ORM\Column(type: Types::TEXT, nullable: true)]
    private ?string $errorMessage = null;

    #[ORM\Column]
    private \DateTimeImmutable $createdAt;

    public function __construct(Device $device, string $deviceRecordingId)
    {
        $this->device = $device;
        $this->owner = $device->getOwner();
        $this->deviceRecordingId = $deviceRecordingId;
        $this->createdAt = new \DateTimeImmutable();
        // Nom de fichier aléatoire, rangé par mois pour éviter un dossier unique trop rempli.
        $this->audioPath = sprintf('%s/%s.wav', $this->createdAt->format('Y/m'), bin2hex(random_bytes(16)));
    }

    public function __toString(): string
    {
        return $this->getDisplayTitle();
    }

    public function getId(): ?int
    {
        return $this->id;
    }

    public function getOwner(): User
    {
        return $this->owner;
    }

    public function getDevice(): ?Device
    {
        return $this->device;
    }

    public function getDeviceRecordingId(): string
    {
        return $this->deviceRecordingId;
    }

    public function getStatus(): RecordingStatus
    {
        return $this->status;
    }

    public function setStatus(RecordingStatus $status): void
    {
        $this->status = $status;
    }

    /**
     * L'audio est complet : on peut l'écouter et le (re)traiter.
     */
    public function isUploaded(): bool
    {
        return RecordingStatus::Uploading !== $this->status;
    }

    /**
     * Le traitement ne peut être relancé que lorsqu'il n'est ni en attente ni en cours.
     */
    public function canBeReprocessed(): bool
    {
        return RecordingStatus::Done === $this->status || RecordingStatus::Failed === $this->status;
    }

    public function getStartedAt(): ?\DateTimeImmutable
    {
        return $this->startedAt;
    }

    public function setStartedAt(?\DateTimeImmutable $startedAt): void
    {
        $this->startedAt = $startedAt;
    }

    /**
     * Date à afficher : le début de l'enregistrement, ou à défaut sa réception
     * (l'insigne ne connaît pas toujours l'heure).
     */
    public function getDate(): \DateTimeImmutable
    {
        return $this->startedAt ?? $this->createdAt;
    }

    public function getDurationMs(): ?int
    {
        return $this->durationMs;
    }

    public function setDurationMs(?int $durationMs): void
    {
        $this->durationMs = $durationMs;
    }

    public function getSampleRate(): ?int
    {
        return $this->sampleRate;
    }

    public function setSampleRate(?int $sampleRate): void
    {
        $this->sampleRate = $sampleRate;
    }

    public function getAudioPath(): string
    {
        return $this->audioPath;
    }

    public function getSizeBytes(): int
    {
        return $this->sizeBytes;
    }

    public function setSizeBytes(int $sizeBytes): void
    {
        $this->sizeBytes = $sizeBytes;
    }

    public function getLanguage(): ?string
    {
        return $this->language;
    }

    public function setLanguage(?string $language): void
    {
        $this->language = $language;
    }

    public function getTitle(): ?string
    {
        return $this->title;
    }

    public function setTitle(?string $title): void
    {
        $this->title = $title;
    }

    /**
     * Titre à afficher, y compris quand le pipeline n'en a pas (encore) proposé.
     */
    public function getDisplayTitle(): string
    {
        return $this->title ?? 'Enregistrement n° '.$this->id;
    }

    public function getSummary(): ?string
    {
        return $this->summary;
    }

    public function setSummary(?string $summary): void
    {
        $this->summary = $summary;
    }

    public function getTranscriptText(): ?string
    {
        return $this->transcriptText;
    }

    public function setTranscriptText(?string $transcriptText): void
    {
        $this->transcriptText = $transcriptText;
    }

    public function getTranslation(): ?string
    {
        return $this->translation;
    }

    public function setTranslation(?string $translation): void
    {
        $this->translation = $translation;
    }

    public function getTranslationLanguage(): ?string
    {
        return $this->translationLanguage;
    }

    public function setTranslationLanguage(?string $translationLanguage): void
    {
        $this->translationLanguage = $translationLanguage;
    }

    /**
     * @return list<array{start: float, end: float, speaker: ?string, text: string}>
     */
    public function getSegments(): array
    {
        return $this->segments;
    }

    /**
     * @param list<array{start: float, end: float, speaker: ?string, text: string}> $segments
     */
    public function setSegments(array $segments): void
    {
        $this->segments = $segments;
    }

    /**
     * Identifiants des locuteurs présents dans la transcription (« S1 », « S2 »…).
     *
     * @return list<string>
     */
    public function getSpeakers(): array
    {
        $speakers = array_filter(array_column($this->segments, 'speaker'));

        return array_values(array_unique($speakers));
    }

    /**
     * @return array<string, string>
     */
    public function getSpeakerNames(): array
    {
        return $this->speakerNames;
    }

    /**
     * @param array<string, string> $speakerNames
     */
    public function setSpeakerNames(array $speakerNames): void
    {
        $this->speakerNames = $speakerNames;
    }

    /**
     * Nom à afficher pour un locuteur : celui donné par l'utilisateur, sinon son identifiant.
     */
    public function getSpeakerName(string $speaker): string
    {
        return $this->speakerNames[$speaker] ?? $speaker;
    }

    public function getErrorMessage(): ?string
    {
        return $this->errorMessage;
    }

    public function setErrorMessage(?string $errorMessage): void
    {
        $this->errorMessage = $errorMessage;
    }

    public function getCreatedAt(): \DateTimeImmutable
    {
        return $this->createdAt;
    }
}
