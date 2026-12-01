#include "indicators.h"

#include "config.h"

using skald::Feedback;
using skald::Pattern;
using skald::State;

namespace {

// Durées en millisecondes : allumé, éteint, allumé…
const uint16_t kOneBlink[] = {60};
const uint16_t kThreeBlinks[] = {60, 120, 60, 120, 60};
const uint16_t kFiveBlinks[] = {60, 80, 60, 80, 60, 80, 60, 80, 60};
const uint16_t kTwoLongBlinks[] = {400, 200, 400};

// Motifs de fond de la LED d'état.
const uint16_t kPausedLoop[] = {100, 1900};       // un éclat toutes les 2 s
const uint16_t kSyncingLoop[] = {150, 150};       // clignotement rapide
const uint16_t kConfigLoop[] = {80, 120, 80, 720};  // double éclat chaque seconde

// Vibrations.
const uint16_t kBuzzStart[] = {70, 90, 70};  // deux impulsions : « ça enregistre »
const uint16_t kBuzzStop[] = {250};          // une impulsion longue : « c'est arrêté »
const uint16_t kBuzzPause[] = {70};
const uint16_t kBuzzProblem[] = {70, 90, 70, 90, 70};

template <size_t N>
Pattern pattern(const uint16_t (&steps)[N]) {
    return Pattern{steps, N};
}

}  // namespace

void Indicators::begin() {
    pinMode(kPinStatusLed, OUTPUT);
    pinMode(kPinHaptic, OUTPUT);
    digitalWrite(kPinStatusLed, LOW);
    digitalWrite(kPinHaptic, LOW);
}

void Indicators::onStateChange(State from, State to, uint32_t nowMs) {
    switch (to) {
        case State::Paused:
            statusLed_.setLoop(pattern(kPausedLoop), nowMs);
            break;
        case State::Syncing:
            statusLed_.setLoop(pattern(kSyncingLoop), nowMs);
            break;
        case State::Config:
            statusLed_.setLoop(pattern(kConfigLoop), nowMs);
            break;
        default:
            statusLed_.setLoop(skald::kNoPattern, nowMs);  // éteinte
            break;
    }

    if (to == State::Recording) {
        haptic_.playOnce(pattern(kBuzzStart), nowMs);
    } else if (to == State::Paused) {
        haptic_.playOnce(pattern(kBuzzPause), nowMs);
    } else if (from == State::Recording || from == State::Paused) {
        haptic_.playOnce(pattern(kBuzzStop), nowMs);
    }
}

void Indicators::signal(Feedback feedback, bool batteryLow, uint32_t nowMs) {
    switch (feedback) {
        case Feedback::None:
            break;
        case Feedback::Alive:
            // Un éclat : « je suis allumé ». Trois éclats : batterie faible.
            statusLed_.playOnce(batteryLow ? pattern(kThreeBlinks) : pattern(kOneBlink), nowMs);
            break;
        case Feedback::Refused:
            statusLed_.playOnce(pattern(kThreeBlinks), nowMs);
            haptic_.playOnce(pattern(kBuzzProblem), nowMs);
            break;
        case Feedback::RecorderError:
            statusLed_.playOnce(pattern(kFiveBlinks), nowMs);
            haptic_.playOnce(pattern(kBuzzProblem), nowMs);
            break;
        case Feedback::SyncFailed:
            statusLed_.playOnce(pattern(kTwoLongBlinks), nowMs);
            break;
    }
}

void Indicators::update(uint32_t nowMs) {
    digitalWrite(kPinStatusLed, statusLed_.level(nowMs) ? HIGH : LOW);
    digitalWrite(kPinHaptic, haptic_.level(nowMs) ? HIGH : LOW);
}

bool Indicators::busy(uint32_t nowMs) {
    return statusLed_.busy(nowMs) || haptic_.busy(nowMs);
}
