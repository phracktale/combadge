// La pastille tactile de l'insigne : lit le capteur capacitif de l'ESP32-S3
// et dit si un doigt est posé.
#pragma once

#include <Arduino.h>

#include "touch_filter.h"

class TouchSensor {
public:
    TouchSensor();

    // Étalonne le capteur. À appeler au démarrage, sans doigt sur l'insigne.
    void begin();

    // Lit le capteur ; renvoie true si un doigt est posé.
    bool read(uint32_t nowMs);

    // Vrai si la dernière mesure ressemble à un appui (même non confirmé).
    bool active() const { return filter_.aboveThreshold() || filter_.touched(); }

    uint32_t lastRaw() const { return lastRaw_; }
    float baseline() const { return filter_.baseline(); }

private:
    skald::TouchFilter filter_;
    uint32_t lastRaw_ = 0;
};
