// Transforme la mesure brute du capteur capacitif en « doigt posé / non posé ».
//
// Sur l'ESP32-S3, la valeur brute AUGMENTE quand un doigt approche.
// Le filtre suit lentement la valeur au repos (qui dérive avec la température,
// l'humidité, la façon dont l'insigne est porté) et détecte un écart franc.
// Aucune dépendance matérielle : testable sur un PC.
#pragma once

#include <stdint.h>

namespace skald {

struct TouchFilterConfig {
    float pressRatio = 1.06f;      // doigt posé si brut > repos × 1,06
    float releaseRatio = 1.03f;    // doigt levé si brut < repos × 1,03 (hystérésis)
    float baselineAlpha = 0.01f;   // vitesse de suivi de la valeur au repos
    uint8_t confirmSamples = 2;    // mesures consécutives exigées pour changer d'état
    uint32_t stuckMs = 10000;      // « posé » plus longtemps : on réétalonne
};

class TouchFilter {
public:
    explicit TouchFilter(TouchFilterConfig config = TouchFilterConfig()) : config_(config) {}

    // Fixe la valeur au repos (à appeler au démarrage, sans doigt sur l'insigne).
    void calibrate(uint32_t raw);

    // Donne une nouvelle mesure ; renvoie true si un doigt est posé.
    bool update(uint32_t raw, uint32_t nowMs);

    bool touched() const { return touched_; }

    // Vrai dès que la dernière mesure dépasse le seuil d'appui, même si
    // l'appui n'est pas encore confirmé. Sert à ne pas s'endormir trop tôt.
    bool aboveThreshold() const { return aboveThreshold_; }

    float baseline() const { return baseline_; }

    // Seuil brut d'appui, utile pour programmer le réveil par le capteur.
    uint32_t pressThreshold() const { return static_cast<uint32_t>(baseline_ * config_.pressRatio); }

private:
    TouchFilterConfig config_;
    float baseline_ = 0;
    bool touched_ = false;
    bool aboveThreshold_ = false;
    uint8_t streak_ = 0;          // mesures consécutives contraires à l'état courant
    uint32_t touchedSinceMs_ = 0;
};

}  // namespace skald
