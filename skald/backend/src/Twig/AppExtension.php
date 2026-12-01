<?php

namespace App\Twig;

use Twig\Attribute\AsTwigFilter;

/**
 * Filtres Twig pour afficher les durées.
 */
class AppExtension
{
    /**
     * Durée lisible à partir de millisecondes : « 45 s », « 12 min 05 s », « 1 h 02 min ».
     */
    #[AsTwigFilter('duration')]
    public function formatDuration(int $milliseconds): string
    {
        $seconds = intdiv($milliseconds, 1000);
        $hours = intdiv($seconds, 3600);
        $minutes = intdiv($seconds % 3600, 60);

        if ($hours > 0) {
            return sprintf('%d h %02d min', $hours, $minutes);
        }

        if ($minutes > 0) {
            return sprintf('%d min %02d s', $minutes, $seconds % 60);
        }

        return sprintf('%d s', $seconds);
    }

    /**
     * Position dans l'audio à partir de secondes : « 02:05 », « 1:02:05 ».
     */
    #[AsTwigFilter('timecode')]
    public function formatTimecode(float $seconds): string
    {
        $seconds = (int) $seconds;
        $hours = intdiv($seconds, 3600);
        $rest = sprintf('%02d:%02d', intdiv($seconds % 3600, 60), $seconds % 60);

        return $hours > 0 ? $hours.':'.$rest : $rest;
    }
}
