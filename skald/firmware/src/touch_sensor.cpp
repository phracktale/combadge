#include "touch_sensor.h"

#include "config.h"

namespace {

skald::TouchFilterConfig filterConfig() {
    skald::TouchFilterConfig config;
    config.pressRatio = kTouchPressRatio;
    config.releaseRatio = kTouchReleaseRatio;
    return config;
}

}  // namespace

TouchSensor::TouchSensor() : filter_(filterConfig()) {}

void TouchSensor::begin() {
    // Les premières mesures après la mise sous tension ne sont pas stables.
    for (int i = 0; i < 10; i++) {
        touchRead(kPinTouch);
        delay(10);
    }
    // Valeur au repos : moyenne de quelques mesures.
    uint32_t sum = 0;
    const int kSamples = 16;
    for (int i = 0; i < kSamples; i++) {
        sum += touchRead(kPinTouch);
        delay(5);
    }
    lastRaw_ = sum / kSamples;
    filter_.calibrate(lastRaw_);
}

bool TouchSensor::read(uint32_t nowMs) {
    lastRaw_ = touchRead(kPinTouch);
    return filter_.update(lastRaw_, nowMs);
}
