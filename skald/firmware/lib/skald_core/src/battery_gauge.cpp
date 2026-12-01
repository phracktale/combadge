#include "battery_gauge.h"

#include <stddef.h>

namespace skald {

namespace {

struct Point {
    uint32_t millivolts;
    uint8_t percent;
};

// Courbe de décharge simplifiée d'une cellule LiPo, du plus chargé au plus vide.
const Point kCurve[] = {
    {4200, 100}, {4000, 80}, {3850, 55}, {3750, 30}, {3650, 10}, {3400, 0},
};
const size_t kCurveSize = sizeof(kCurve) / sizeof(kCurve[0]);

}  // namespace

uint8_t batteryPercent(uint32_t millivolts) {
    if (millivolts >= kCurve[0].millivolts) {
        return 100;
    }
    // Interpolation linéaire entre les deux points qui encadrent la tension.
    for (size_t i = 1; i < kCurveSize; i++) {
        const Point& high = kCurve[i - 1];
        const Point& low = kCurve[i];
        if (millivolts >= low.millivolts) {
            uint32_t span = high.millivolts - low.millivolts;
            uint32_t above = millivolts - low.millivolts;
            return static_cast<uint8_t>(low.percent + (high.percent - low.percent) * above / span);
        }
    }
    return 0;
}

void BatteryGauge::addSample(uint32_t millivolts) {
    if (!hasSample_) {
        smoothed_ = static_cast<float>(millivolts);
        hasSample_ = true;
    } else {
        smoothed_ += (static_cast<float>(millivolts) - smoothed_) * 0.2f;
    }

    // Hystérésis : une fois « faible », il faut remonter nettement pour ne plus l'être.
    if (smoothed_ < kLowMillivolts) {
        low_ = true;
    } else if (smoothed_ > kRecoveredMillivolts) {
        low_ = false;
    }
}

}  // namespace skald
