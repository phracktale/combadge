// Tests de la logique de l'insigne, exécutés sur le PC : pio test -e native
#include <unity.h>

#include "battery_gauge.h"
#include "controller.h"
#include "pattern.h"
#include "rec_format.h"
#include "tap_detector.h"
#include "touch_filter.h"

using namespace skald;

void setUp() {}
void tearDown() {}

// ---------------------------------------------------------------------------
// Outils : un « doigt » simulé qui avance le temps par pas de 5 ms.
// ---------------------------------------------------------------------------

const uint32_t kStepMs = 5;

struct Finger {
    TapDetector detector;
    uint32_t nowMs = 1000;
    Gesture last = Gesture::None;  // dernier geste reconnu

    void hold(bool touched, uint32_t durationMs) {
        for (uint32_t elapsed = 0; elapsed < durationMs; elapsed += kStepMs) {
            nowMs += kStepMs;
            Gesture gesture = detector.update(touched, nowMs);
            if (gesture != Gesture::None) {
                last = gesture;
            }
        }
    }
    void tap(uint32_t durationMs = 80) {
        hold(true, durationMs);
        hold(false, kStepMs);
    }
    void wait(uint32_t durationMs) { hold(false, durationMs); }
};

// ---------------------------------------------------------------------------
// TapDetector
// ---------------------------------------------------------------------------

void test_single_tap() {
    Finger finger;
    finger.tap();
    TEST_ASSERT_TRUE(finger.last == Gesture::Tap);
}

void test_double_tap() {
    Finger finger;
    finger.tap();
    finger.wait(150);
    finger.tap();
    TEST_ASSERT_TRUE(finger.last == Gesture::DoubleTap);
}

void test_two_slow_taps_are_two_single_taps() {
    Finger finger;
    finger.tap();
    finger.wait(600);  // plus long que doubleTapGapMs
    finger.last = Gesture::None;
    finger.tap();
    TEST_ASSERT_TRUE(finger.last == Gesture::Tap);
}

void test_third_tap_starts_a_new_sequence() {
    Finger finger;
    finger.tap();
    finger.wait(100);
    finger.tap();  // DoubleTap
    finger.wait(100);
    finger.tap();
    TEST_ASSERT_TRUE(finger.last == Gesture::Tap);
}

void test_glitch_is_ignored() {
    Finger finger;
    finger.tap(5);  // 5 ms : parasite
    TEST_ASSERT_TRUE(finger.last == Gesture::None);
}

void test_medium_press_is_not_a_tap() {
    Finger finger;
    finger.tap(800);  // trop long pour un tapotement, trop court pour un appui long
    TEST_ASSERT_TRUE(finger.last == Gesture::None);
}

void test_long_then_very_long_press() {
    Finger finger;
    finger.hold(true, 1600);
    TEST_ASSERT_TRUE(finger.last == Gesture::LongPress);
    finger.hold(true, 2500);
    TEST_ASSERT_TRUE(finger.last == Gesture::VeryLongPress);
    finger.last = Gesture::None;
    finger.wait(50);  // relâcher ne produit aucun geste
    TEST_ASSERT_TRUE(finger.last == Gesture::None);
}

void test_reset_forgets_first_tap() {
    Finger finger;
    finger.tap();
    finger.detector.reset();
    finger.wait(100);
    finger.tap();
    TEST_ASSERT_TRUE(finger.last == Gesture::Tap);
}

void test_tap_detector_survives_clock_wraparound() {
    Finger finger;
    finger.nowMs = 0xFFFFFFFF - 100;  // millis() repasse par zéro après 49 jours
    finger.tap();
    finger.wait(150);
    finger.tap();
    TEST_ASSERT_TRUE(finger.last == Gesture::DoubleTap);
}

// ---------------------------------------------------------------------------
// TouchFilter
// ---------------------------------------------------------------------------

void test_touch_filter_detects_press_and_release() {
    TouchFilter filter;
    filter.calibrate(30000);
    TEST_ASSERT_FALSE(filter.update(30100, 0));
    TEST_ASSERT_FALSE(filter.update(33000, 5));  // première mesure haute : pas encore confirmé
    TEST_ASSERT_TRUE(filter.aboveThreshold());
    TEST_ASSERT_TRUE(filter.update(33000, 10));  // confirmé
    TEST_ASSERT_TRUE(filter.update(30200, 15));  // première mesure basse
    TEST_ASSERT_FALSE(filter.update(30200, 20)); // relâché
}

void test_touch_filter_ignores_single_spike() {
    TouchFilter filter;
    filter.calibrate(30000);
    TEST_ASSERT_FALSE(filter.update(40000, 0));
    TEST_ASSERT_FALSE(filter.update(30000, 5));
    TEST_ASSERT_FALSE(filter.update(30000, 10));
}

void test_touch_filter_follows_slow_drift() {
    TouchFilter filter;
    filter.calibrate(30000);
    uint32_t raw = 30000;
    uint32_t nowMs = 0;
    // La valeur au repos monte de 10 % très lentement : aucun appui détecté.
    for (int i = 0; i < 3000; i++) {
        raw += 1;
        nowMs += 5;
        TEST_ASSERT_FALSE(filter.update(raw, nowMs));
    }
    TEST_ASSERT_FLOAT_WITHIN(400, 33000, filter.baseline());
}

void test_touch_filter_recalibrates_when_stuck() {
    TouchFilter filter;
    filter.calibrate(30000);
    uint32_t nowMs = 0;
    filter.update(36000, nowMs += 5);
    TEST_ASSERT_TRUE(filter.update(36000, nowMs += 5));
    // « Posé » 10 s d'affilée : le filtre considère que c'est le nouveau repos.
    for (int i = 0; i < 2100; i++) {
        filter.update(36000, nowMs += 5);
    }
    TEST_ASSERT_FALSE(filter.touched());
    TEST_ASSERT_FLOAT_WITHIN(1, 36000, filter.baseline());
}

// ---------------------------------------------------------------------------
// Controller : les scénarios d'usage, du point de vue du doigt.
// ---------------------------------------------------------------------------

struct Badge {
    Controller controller;
    Context context;
    uint32_t nowMs = 1000;

    Badge() { context.provisioned = true; }

    void hold(bool touched, uint32_t durationMs) {
        for (uint32_t elapsed = 0; elapsed < durationMs; elapsed += kStepMs) {
            nowMs += kStepMs;
            controller.update(touched, nowMs, context);
        }
    }
    void tap() {
        hold(true, 80);
        hold(false, kStepMs);
    }
    void doubleTap() {
        tap();
        hold(false, 150);
        tap();
    }
    void wait(uint32_t durationMs) { hold(false, durationMs); }
    State state() const { return controller.state(); }
};

void test_double_tap_starts_recording() {
    Badge badge;
    badge.doubleTap();
    TEST_ASSERT_TRUE(badge.state() == State::Recording);
}

void test_single_tap_does_not_start_recording() {
    Badge badge;
    badge.tap();
    badge.wait(1000);
    TEST_ASSERT_TRUE(badge.state() == State::Idle);
    TEST_ASSERT_TRUE(badge.controller.takeFeedback() == Feedback::Alive);
}

void test_single_tap_stops_recording_and_syncs() {
    Badge badge;
    badge.doubleTap();
    badge.wait(5000);
    badge.tap();
    TEST_ASSERT_TRUE(badge.state() == State::Syncing);
}

void test_single_tap_stops_recording_without_sync_when_not_provisioned() {
    Badge badge;
    badge.context.provisioned = false;
    badge.wait(50);  // le mode réglage s'ouvre tout seul
    TEST_ASSERT_TRUE(badge.state() == State::Config);
    badge.doubleTap();
    TEST_ASSERT_TRUE(badge.state() == State::Recording);
    badge.wait(5000);
    badge.tap();
    TEST_ASSERT_TRUE(badge.state() == State::Idle);
}

void test_stop_is_immediate() {
    Badge badge;
    badge.doubleTap();
    badge.wait(5000);
    badge.hold(true, 80);
    badge.hold(false, kStepMs);  // un seul pas après le relâchement
    TEST_ASSERT_TRUE(badge.state() != State::Recording);
}

void test_third_tap_right_after_start_is_ignored() {
    Badge badge;
    badge.doubleTap();
    badge.wait(100);
    badge.tap();  // tapotement « de trop », dans la période de garde
    TEST_ASSERT_TRUE(badge.state() == State::Recording);
}

void test_double_tap_while_recording_only_stops() {
    Badge badge;
    badge.doubleTap();
    badge.wait(5000);
    badge.doubleTap();  // par habitude : doit arrêter, pas arrêter puis relancer
    badge.wait(1000);
    TEST_ASSERT_TRUE(badge.state() == State::Syncing);
}

void test_double_tap_interrupts_sync() {
    Badge badge;
    badge.doubleTap();
    badge.wait(5000);
    badge.tap();
    TEST_ASSERT_TRUE(badge.state() == State::Syncing);
    badge.wait(2000);
    badge.doubleTap();
    TEST_ASSERT_TRUE(badge.state() == State::Recording);
}

void test_long_press_pauses_then_auto_resumes() {
    Badge badge;
    badge.doubleTap();
    badge.wait(5000);
    badge.hold(true, 1600);
    TEST_ASSERT_TRUE(badge.state() == State::Paused);
    badge.wait(5UL * 60 * 1000 + 100);
    TEST_ASSERT_TRUE(badge.state() == State::Recording);
}

void test_double_tap_resumes_from_pause() {
    Badge badge;
    badge.doubleTap();
    badge.wait(5000);
    badge.hold(true, 1600);
    badge.wait(3000);
    TEST_ASSERT_TRUE(badge.state() == State::Paused);
    badge.doubleTap();
    TEST_ASSERT_TRUE(badge.state() == State::Recording);
}

void test_single_tap_ends_pause_for_good() {
    Badge badge;
    badge.doubleTap();
    badge.wait(5000);
    badge.hold(true, 1600);
    badge.wait(3000);
    badge.tap();
    badge.wait(1000);
    TEST_ASSERT_TRUE(badge.state() == State::Syncing);
}

void test_very_long_press_enters_and_leaves_config() {
    Badge badge;
    badge.hold(true, 4100);
    TEST_ASSERT_TRUE(badge.state() == State::Config);
    badge.wait(500);
    badge.hold(true, 4100);
    TEST_ASSERT_TRUE(badge.state() == State::Idle);
}

void test_config_times_out_without_phone() {
    Badge badge;
    badge.hold(true, 4100);
    badge.wait(3UL * 60 * 1000 + 100);
    TEST_ASSERT_TRUE(badge.state() == State::Idle);
}

void test_config_stays_open_while_phone_connected() {
    Badge badge;
    badge.hold(true, 4100);
    badge.context.bleConnected = true;
    badge.wait(10UL * 60 * 1000);
    TEST_ASSERT_TRUE(badge.state() == State::Config);
}

void test_sync_command_from_phone() {
    Badge badge;
    badge.hold(true, 4100);
    badge.controller.requestSync(badge.nowMs);
    TEST_ASSERT_TRUE(badge.state() == State::Syncing);
}

void test_low_battery_refuses_to_record() {
    Badge badge;
    badge.context.batteryLow = true;
    badge.doubleTap();
    TEST_ASSERT_TRUE(badge.state() == State::Idle);
    TEST_ASSERT_TRUE(badge.controller.takeFeedback() == Feedback::Refused);
}

void test_low_battery_stops_recording() {
    Badge badge;
    badge.doubleTap();
    badge.wait(5000);
    badge.context.batteryLow = true;
    badge.wait(50);
    TEST_ASSERT_TRUE(badge.state() == State::Idle);
}

void test_recorder_failure_returns_to_idle() {
    Badge badge;
    badge.doubleTap();
    badge.controller.onRecorderFailed(badge.nowMs);
    TEST_ASSERT_TRUE(badge.state() == State::Idle);
    TEST_ASSERT_TRUE(badge.controller.takeFeedback() == Feedback::RecorderError);
}

void test_pending_files_are_synced_at_boot_then_retried() {
    Badge badge;
    badge.context.hasPendingFiles = true;
    badge.wait(50);
    TEST_ASSERT_TRUE(badge.state() == State::Syncing);

    badge.controller.onSyncFinished(false, badge.nowMs);
    TEST_ASSERT_TRUE(badge.state() == State::Idle);
    TEST_ASSERT_TRUE(badge.controller.takeFeedback() == Feedback::SyncFailed);

    badge.wait(60UL * 1000);  // trop tôt pour réessayer
    TEST_ASSERT_TRUE(badge.state() == State::Idle);
    badge.wait(15UL * 60 * 1000);
    TEST_ASSERT_TRUE(badge.state() == State::Syncing);
}

void test_no_sync_without_pending_files() {
    Badge badge;
    badge.wait(20UL * 60 * 1000);
    TEST_ASSERT_TRUE(badge.state() == State::Idle);
}

// ---------------------------------------------------------------------------
// PatternPlayer
// ---------------------------------------------------------------------------

const uint16_t kTwoBlinks[] = {100, 100, 100};
const uint16_t kSlowBlink[] = {500, 500};

void test_pattern_plays_once_then_stops() {
    PatternPlayer player;
    player.playOnce({kTwoBlinks, 3}, 0);
    TEST_ASSERT_TRUE(player.level(50));
    TEST_ASSERT_FALSE(player.level(150));
    TEST_ASSERT_TRUE(player.level(250));
    TEST_ASSERT_FALSE(player.level(350));
    TEST_ASSERT_FALSE(player.busy(350));
}

void test_pattern_loops() {
    PatternPlayer player;
    player.setLoop({kSlowBlink, 2}, 0);
    TEST_ASSERT_TRUE(player.level(100));
    TEST_ASSERT_FALSE(player.level(600));
    TEST_ASSERT_TRUE(player.level(1100));
    TEST_ASSERT_TRUE(player.busy(1100));
}

void test_one_shot_has_priority_over_loop() {
    PatternPlayer player;
    player.setLoop({kSlowBlink, 2}, 0);
    player.playOnce({kTwoBlinks, 3}, 600);  // la boucle serait éteinte à 600 ms
    TEST_ASSERT_TRUE(player.level(650));
}

void test_empty_pattern_is_off() {
    PatternPlayer player;
    TEST_ASSERT_FALSE(player.level(123));
    TEST_ASSERT_FALSE(player.busy(123));
}

// ---------------------------------------------------------------------------
// BatteryGauge
// ---------------------------------------------------------------------------

void test_battery_percent_curve() {
    TEST_ASSERT_EQUAL_UINT8(100, batteryPercent(4250));
    TEST_ASSERT_EQUAL_UINT8(100, batteryPercent(4200));
    TEST_ASSERT_EQUAL_UINT8(80, batteryPercent(4000));
    TEST_ASSERT_EQUAL_UINT8(90, batteryPercent(4100));
    TEST_ASSERT_EQUAL_UINT8(10, batteryPercent(3650));
    TEST_ASSERT_EQUAL_UINT8(0, batteryPercent(3400));
    TEST_ASSERT_EQUAL_UINT8(0, batteryPercent(3000));
}

void test_battery_low_has_hysteresis() {
    BatteryGauge gauge;
    gauge.addSample(3900);
    TEST_ASSERT_FALSE(gauge.isLow());
    for (int i = 0; i < 50; i++) gauge.addSample(3450);
    TEST_ASSERT_TRUE(gauge.isLow());
    for (int i = 0; i < 50; i++) gauge.addSample(3600);  // remonte un peu : toujours faible
    TEST_ASSERT_TRUE(gauge.isLow());
    for (int i = 0; i < 50; i++) gauge.addSample(3800);
    TEST_ASSERT_FALSE(gauge.isLow());
}

// ---------------------------------------------------------------------------
// Format des fichiers
// ---------------------------------------------------------------------------

void test_rec_header_round_trip() {
    RecHeader header;
    header.encrypted = true;
    header.sampleRate = 16000;
    header.startedAtEpoch = 1764600000;
    const uint8_t random[8] = {1, 2, 3, 4, 5, 6, 7, 8};
    buildNonce(42, random, header.nonce);

    uint8_t bytes[kRecHeaderSize];
    encodeRecHeader(header, bytes);
    TEST_ASSERT_EQUAL_UINT8_ARRAY("SKR1", bytes, 4);

    RecHeader decoded;
    TEST_ASSERT_TRUE(decodeRecHeader(bytes, decoded));
    TEST_ASSERT_TRUE(decoded.encrypted);
    TEST_ASSERT_EQUAL_UINT32(16000, decoded.sampleRate);
    TEST_ASSERT_EQUAL_UINT32(1764600000, decoded.startedAtEpoch);
    TEST_ASSERT_EQUAL_UINT8_ARRAY(header.nonce, decoded.nonce, kNonceSize);
}

void test_rec_header_rejects_other_files() {
    uint8_t bytes[kRecHeaderSize] = {'R', 'I', 'F', 'F'};
    RecHeader decoded;
    TEST_ASSERT_FALSE(decodeRecHeader(bytes, decoded));
}

void test_nonce_counter_part_is_zero() {
    const uint8_t random[8] = {0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF};
    uint8_t nonce[kNonceSize];
    buildNonce(0xFFFFFFFF, random, nonce);
    const uint8_t zeros[4] = {0, 0, 0, 0};
    TEST_ASSERT_EQUAL_UINT8_ARRAY(zeros, nonce + 12, 4);
}

void test_ctr_counter_adds_block_index() {
    uint8_t nonce[kNonceSize] = {0};
    nonce[0] = 0xAA;
    uint8_t counter[kNonceSize];

    ctrCounterAt(nonce, 0, counter);
    TEST_ASSERT_EQUAL_UINT8_ARRAY(nonce, counter, kNonceSize);

    ctrCounterAt(nonce, 0x0102, counter);
    TEST_ASSERT_EQUAL_UINT8(0x01, counter[14]);
    TEST_ASSERT_EQUAL_UINT8(0x02, counter[15]);
    TEST_ASSERT_EQUAL_UINT8(0xAA, counter[0]);
}

void test_ctr_counter_propagates_carry() {
    uint8_t nonce[kNonceSize] = {0};
    nonce[15] = 0xFF;
    nonce[14] = 0xFF;
    uint8_t counter[kNonceSize];
    ctrCounterAt(nonce, 1, counter);
    TEST_ASSERT_EQUAL_UINT8(0x00, counter[15]);
    TEST_ASSERT_EQUAL_UINT8(0x00, counter[14]);
    TEST_ASSERT_EQUAL_UINT8(0x01, counter[13]);
}

void test_gain_saturates() {
    int16_t samples[] = {100, -100, 20000, -20000, 0};
    applyGain(samples, 5, 4);
    TEST_ASSERT_EQUAL_INT16(400, samples[0]);
    TEST_ASSERT_EQUAL_INT16(-400, samples[1]);
    TEST_ASSERT_EQUAL_INT16(32767, samples[2]);
    TEST_ASSERT_EQUAL_INT16(-32768, samples[3]);
    TEST_ASSERT_EQUAL_INT16(0, samples[4]);
}

// ---------------------------------------------------------------------------

int main() {
    UNITY_BEGIN();

    RUN_TEST(test_single_tap);
    RUN_TEST(test_double_tap);
    RUN_TEST(test_two_slow_taps_are_two_single_taps);
    RUN_TEST(test_third_tap_starts_a_new_sequence);
    RUN_TEST(test_glitch_is_ignored);
    RUN_TEST(test_medium_press_is_not_a_tap);
    RUN_TEST(test_long_then_very_long_press);
    RUN_TEST(test_reset_forgets_first_tap);
    RUN_TEST(test_tap_detector_survives_clock_wraparound);

    RUN_TEST(test_touch_filter_detects_press_and_release);
    RUN_TEST(test_touch_filter_ignores_single_spike);
    RUN_TEST(test_touch_filter_follows_slow_drift);
    RUN_TEST(test_touch_filter_recalibrates_when_stuck);

    RUN_TEST(test_double_tap_starts_recording);
    RUN_TEST(test_single_tap_does_not_start_recording);
    RUN_TEST(test_single_tap_stops_recording_and_syncs);
    RUN_TEST(test_single_tap_stops_recording_without_sync_when_not_provisioned);
    RUN_TEST(test_stop_is_immediate);
    RUN_TEST(test_third_tap_right_after_start_is_ignored);
    RUN_TEST(test_double_tap_while_recording_only_stops);
    RUN_TEST(test_double_tap_interrupts_sync);
    RUN_TEST(test_long_press_pauses_then_auto_resumes);
    RUN_TEST(test_double_tap_resumes_from_pause);
    RUN_TEST(test_single_tap_ends_pause_for_good);
    RUN_TEST(test_very_long_press_enters_and_leaves_config);
    RUN_TEST(test_config_times_out_without_phone);
    RUN_TEST(test_config_stays_open_while_phone_connected);
    RUN_TEST(test_sync_command_from_phone);
    RUN_TEST(test_low_battery_refuses_to_record);
    RUN_TEST(test_low_battery_stops_recording);
    RUN_TEST(test_recorder_failure_returns_to_idle);
    RUN_TEST(test_pending_files_are_synced_at_boot_then_retried);
    RUN_TEST(test_no_sync_without_pending_files);

    RUN_TEST(test_pattern_plays_once_then_stops);
    RUN_TEST(test_pattern_loops);
    RUN_TEST(test_one_shot_has_priority_over_loop);
    RUN_TEST(test_empty_pattern_is_off);

    RUN_TEST(test_battery_percent_curve);
    RUN_TEST(test_battery_low_has_hysteresis);

    RUN_TEST(test_rec_header_round_trip);
    RUN_TEST(test_rec_header_rejects_other_files);
    RUN_TEST(test_nonce_counter_part_is_zero);
    RUN_TEST(test_ctr_counter_adds_block_index);
    RUN_TEST(test_ctr_counter_propagates_carry);
    RUN_TEST(test_gain_saturates);

    return UNITY_END();
}
