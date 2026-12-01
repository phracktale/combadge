#include "pattern.h"

namespace skald {

void PatternPlayer::setLoop(Pattern pattern, uint32_t nowMs) {
    loop_ = pattern;
    loopStartMs_ = nowMs;
}

void PatternPlayer::playOnce(Pattern pattern, uint32_t nowMs) {
    once_ = pattern;
    onceStartMs_ = nowMs;
    oncePlaying_ = true;
}

bool PatternPlayer::level(uint32_t nowMs) {
    if (oncePlaying_) {
        uint32_t elapsedMs = nowMs - onceStartMs_;
        if (elapsedMs < totalMs(once_)) {
            return levelAt(once_, elapsedMs);
        }
        oncePlaying_ = false;
        loopStartMs_ = nowMs;  // le motif de fond reprend à son début
    }

    uint32_t loopMs = totalMs(loop_);
    if (loopMs == 0) {
        return false;
    }
    return levelAt(loop_, (nowMs - loopStartMs_) % loopMs);
}

bool PatternPlayer::busy(uint32_t nowMs) {
    level(nowMs);  // met à jour la fin éventuelle du motif ponctuel
    return oncePlaying_ || totalMs(loop_) > 0;
}

uint32_t PatternPlayer::totalMs(const Pattern& pattern) {
    uint32_t total = 0;
    for (size_t i = 0; i < pattern.stepCount; i++) {
        total += pattern.stepsMs[i];
    }
    return total;
}

bool PatternPlayer::levelAt(const Pattern& pattern, uint32_t elapsedMs) {
    uint32_t stepEndMs = 0;
    for (size_t i = 0; i < pattern.stepCount; i++) {
        stepEndMs += pattern.stepsMs[i];
        if (elapsedMs < stepEndMs) {
            return i % 2 == 0;  // les étapes paires sont « allumé »
        }
    }
    return false;
}

}  // namespace skald
