#include "tap_detector.h"

namespace skald {

Gesture TapDetector::update(bool touched, uint32_t nowMs) {
    // Le doigt vient de se poser.
    if (touched && !wasTouched_) {
        wasTouched_ = true;
        pressStartMs_ = nowMs;
        longPressSent_ = false;
        veryLongPressSent_ = false;
        return Gesture::None;
    }

    // Le doigt est maintenu : on guette les appuis longs.
    if (touched) {
        uint32_t heldMs = nowMs - pressStartMs_;
        if (!longPressSent_ && heldMs >= config_.longPressMs) {
            longPressSent_ = true;
            hasFirstTap_ = false;
            return Gesture::LongPress;
        }
        if (!veryLongPressSent_ && heldMs >= config_.veryLongPressMs) {
            veryLongPressSent_ = true;
            return Gesture::VeryLongPress;
        }
        return Gesture::None;
    }

    // Le doigt vient de se lever.
    if (wasTouched_) {
        wasTouched_ = false;
        return onRelease(nowMs);
    }

    return Gesture::None;
}

Gesture TapDetector::onRelease(uint32_t nowMs) {
    uint32_t heldMs = nowMs - pressStartMs_;

    if (heldMs < config_.minTapMs) {
        return Gesture::None;  // parasite : on fait comme s'il n'avait pas existé
    }
    if (heldMs > config_.maxTapMs) {
        hasFirstTap_ = false;  // appui trop long : ce n'est pas un tapotement
        return Gesture::None;
    }

    // C'est un tapotement. Est-ce le second d'un double tapotement ?
    uint32_t gapMs = pressStartMs_ - firstTapReleaseMs_;
    if (hasFirstTap_ && gapMs <= config_.doubleTapGapMs) {
        hasFirstTap_ = false;
        return Gesture::DoubleTap;
    }

    hasFirstTap_ = true;
    firstTapReleaseMs_ = nowMs;
    return Gesture::Tap;
}

void TapDetector::reset() {
    hasFirstTap_ = false;
}

}  // namespace skald
