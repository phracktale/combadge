#include "audio.h"

namespace skald {

namespace {

// Plus ce coefficient est proche de 1, plus le filtre laisse passer les graves.
const float kHighPassPole = 0.995f;

}  // namespace

void MicFilter::reset() {
    previousInput_ = 0;
    previousOutput_ = 0;
}

int16_t MicFilter::process(float sample) {
    // Passe-haut du premier ordre : ne garde que ce qui varie.
    float highPassed = sample - previousInput_ + kHighPassPole * previousOutput_;
    previousInput_ = sample;
    previousOutput_ = highPassed;

    float amplified = highPassed * gain_;
    if (amplified > INT16_MAX) {
        return INT16_MAX;
    }
    if (amplified < INT16_MIN) {
        return INT16_MIN;
    }
    return static_cast<int16_t>(amplified);
}

void filterPcm16(MicFilter& filter, int16_t* samples, size_t count) {
    for (size_t i = 0; i < count; i++) {
        samples[i] = filter.process(samples[i]);
    }
}

void filterI2s32(MicFilter& filter, const int32_t* raw, int16_t* out, size_t count) {
    // Diviser par 65536 ramène un mot de 32 bits à l'échelle 16 bits,
    // en conservant sa partie fractionnaire.
    for (size_t i = 0; i < count; i++) {
        out[i] = filter.process(raw[i] / 65536.0f);
    }
}

}  // namespace skald
