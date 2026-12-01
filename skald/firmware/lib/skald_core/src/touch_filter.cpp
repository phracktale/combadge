#include "touch_filter.h"

namespace skald {

void TouchFilter::calibrate(uint32_t raw) {
    baseline_ = static_cast<float>(raw);
    touched_ = false;
    aboveThreshold_ = false;
    streak_ = 0;
}

bool TouchFilter::update(uint32_t raw, uint32_t nowMs) {
    float value = static_cast<float>(raw);
    aboveThreshold_ = value > baseline_ * config_.pressRatio;

    if (!touched_) {
        if (aboveThreshold_) {
            streak_++;
            if (streak_ >= config_.confirmSamples) {
                touched_ = true;
                touchedSinceMs_ = nowMs;
                streak_ = 0;
            }
        } else {
            streak_ = 0;
            // Au repos : on suit doucement la dérive de la valeur.
            baseline_ += (value - baseline_) * config_.baselineAlpha;
        }
        return touched_;
    }

    // Un doigt est posé : on attend qu'il se lève franchement.
    if (value < baseline_ * config_.releaseRatio) {
        streak_++;
        if (streak_ >= config_.confirmSamples) {
            touched_ = false;
            streak_ = 0;
        }
    } else {
        streak_ = 0;
        // « Posé » depuis trop longtemps : ce n'est pas un doigt (goutte d'eau,
        // insigne plaqué contre quelque chose). On repart de cette valeur.
        if (nowMs - touchedSinceMs_ >= config_.stuckMs) {
            calibrate(raw);
        }
    }
    return touched_;
}

}  // namespace skald
