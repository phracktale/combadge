<?php

namespace App\Entity;

/**
 * Étapes de la vie d'un enregistrement, de l'envoi par l'insigne au résultat du pipeline.
 */
enum RecordingStatus: string
{
    case Uploading = 'uploading';
    case Queued = 'queued';
    case Processing = 'processing';
    case Done = 'done';
    case Failed = 'failed';

    /**
     * Libellé affiché dans l'interface.
     */
    public function label(): string
    {
        return match ($this) {
            self::Uploading => 'Envoi en cours',
            self::Queued => 'En attente',
            self::Processing => 'Traitement en cours',
            self::Done => 'Terminé',
            self::Failed => 'Échec',
        };
    }
}
