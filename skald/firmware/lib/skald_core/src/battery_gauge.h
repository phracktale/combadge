// Estime la charge d'une batterie LiPo d'après sa tension.
// Aucune dépendance matérielle : testable sur un PC.
#pragma once

#include <stdint.h>

namespace skald {

// Pourcentage (0–100) pour une tension en millivolts.
uint8_t batteryPercent(uint32_t millivolts);

class BatteryGauge {
public:
    static constexpr uint32_t kLowMillivolts = 3500;       // en dessous : batterie faible
    static constexpr uint32_t kRecoveredMillivolts = 3650; // au-dessus : plus faible

    // Donne une nouvelle mesure. Les mesures sont lissées, car la tension
    // chute brièvement à chaque écriture sur la carte ou émission radio.
    void addSample(uint32_t millivolts);

    uint32_t millivolts() const { return static_cast<uint32_t>(smoothed_); }
    uint8_t percent() const { return batteryPercent(millivolts()); }
    bool isLow() const { return low_; }

private:
    float smoothed_ = 0;
    bool hasSample_ = false;
    bool low_ = false;
};

}  // namespace skald
