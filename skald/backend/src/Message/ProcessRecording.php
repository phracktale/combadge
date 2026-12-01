<?php

namespace App\Message;

/**
 * Demande de traitement d'un enregistrement par le pipeline (transcription, résumé, traduction).
 */
final class ProcessRecording
{
    public function __construct(
        public readonly int $recordingId,
    ) {
    }
}
