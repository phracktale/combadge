// Firmware de l'insigne Skald — programme principal.
//
// La boucle fait toujours la même chose :
//   1. lire le capteur tactile ;
//   2. laisser la machine à états (skald::Controller) décider ;
//   3. appliquer au matériel le changement d'état éventuel ;
//   4. dormir un peu.
//
// Double tapotement : démarre l'enregistrement. Tapotement simple : l'arrête.

#include <Arduino.h>
#include <ArduinoJson.h>
#include <SD.h>
#include <esp_sleep.h>
#include <sys/time.h>

#include "battery_gauge.h"
#include "ble_config.h"
#include "config.h"
#include "controller.h"
#include "indicators.h"
#include "recorder.h"
#include "settings.h"
#include "touch_sensor.h"
#include "uploader.h"

using skald::Context;
using skald::Feedback;
using skald::State;

namespace {

const uint32_t kLoopDelayMs = 5;          // période de lecture du capteur, éveillé
const uint32_t kIdlePollMs = 30;          // période de lecture du capteur, en veille
const uint32_t kStayAwakeMs = 3000;       // reste éveillé après un contact
const uint32_t kBatteryPeriodMs = 5000;
const uint32_t kStatusPeriodMs = 1000;
const time_t kPlausibleEpoch = 1700000000;  // avant cette date, l'horloge n'est pas réglée

skald::ControllerConfig controllerConfig() {
    skald::ControllerConfig config;
    config.tap.doubleTapGapMs = kDoubleTapGapMs;
    return config;
}

Settings settings;
TouchSensor touch;
Indicators indicators;
Recorder recorder;
Uploader uploader;
BleConfig ble;
skald::BatteryGauge battery;
skald::Controller controller(controllerConfig());

int pendingCount = 0;           // enregistrements en attente d'envoi
uint32_t lastTouchMs = 0;
uint32_t lastBatteryMs = 0;
uint32_t lastStatusMs = 0;

// --- Petits outils ---------------------------------------------------------

const char* stateName(State state) {
    switch (state) {
        case State::Recording: return "recording";
        case State::Paused:    return "paused";
        case State::Syncing:   return "syncing";
        case State::Config:    return "config";
        default:               return "idle";
    }
}

// Heure courante, ou 0 si l'insigne ne la connaît pas encore.
uint32_t currentEpoch() {
    time_t now = time(nullptr);
    return now > kPlausibleEpoch ? static_cast<uint32_t>(now) : 0;
}

void setClock(uint32_t epoch) {
    if (epoch > kPlausibleEpoch) {
        timeval now = {};
        now.tv_sec = epoch;
        settimeofday(&now, nullptr);
    }
}

void measureBattery() {
#if SKALD_BATTERY_SENSE
    // Le pont diviseur donne la moitié de la tension de la batterie.
    battery.addSample(analogReadMilliVolts(kPinBatterySense) * 2);
#else
    battery.addSample(4200);
#endif
}

// Réglages déposés sur la carte dans /skald.json : on les enregistre puis on
// supprime le fichier, car il contient le mot de passe Wi-Fi.
void importConfigFile() {
    File file = SD.open("/skald.json", FILE_READ);
    if (!file) {
        return;
    }
    String json = file.readString();
    file.close();
    if (settings.saveLinkFromJson(json)) {
        SD.remove("/skald.json");
        Serial.println("Réglages importés depuis /skald.json");
    } else {
        Serial.println("Fichier /skald.json invalide : ignoré");
    }
}

String statusJson() {
    JsonDocument doc;
    doc["state"] = stateName(controller.state());
    doc["battery"] = battery.percent();
    doc["pending"] = pendingCount;
    doc["provisioned"] = settings.provisioned();
    doc["link"] = linkStatusName(uploader.linkStatus());
    doc["fw"] = SKALD_FIRMWARE_VERSION;
    String json;
    serializeJson(doc, json);
    return json;
}

// --- Application des changements d'état au matériel -------------------------

void onStateChange(State from, State to, uint32_t nowMs) {
    Serial.printf("État : %s -> %s\n", stateName(from), stateName(to));

    // Ce qu'il faut arrêter en quittant l'ancien état.
    if (from == State::Recording) {
        recorder.stop();
        pendingCount = Uploader::countPending();
    }
    if (from == State::Syncing || from == State::Config) {
        uploader.abort();  // envoi ou test de connexion en cours
    }
    if (from == State::Config) {
        ble.end();
    }

    // Ce qu'il faut démarrer en entrant dans le nouveau.
    if (to == State::Recording) {
        if (!recorder.start(settings.nextSequence(), currentEpoch())) {
            controller.onRecorderFailed(nowMs);
            to = controller.state();
        }
    } else if (to == State::Syncing) {
        uploader.startSync(battery.percent());
    } else if (to == State::Config) {
        ble.begin();
    }

    indicators.onStateChange(from, to, nowMs);
}

// --- Ce que demande l'app mobile --------------------------------------------

void handleBluetooth(uint32_t nowMs) {
    if (!ble.active()) {
        return;
    }

    bool statusChanged = false;
    String text;
    if (ble.takeConfig(text)) {
        uploader.abort();  // un test en cours lit les anciens réglages : on l'arrête d'abord
        if (settings.saveLinkFromJson(text)) {
            uploader.startTest(battery.percent());  // le résultat apparaît dans « link »
            statusChanged = true;
        } else {
            Serial.println("Réglages reçus invalides : ignorés");
        }
    }

    if (ble.takeCommand(text)) {
        if (text == "sync") {
            // Le Bluetooth va se couper : on laisse d'abord partir l'accusé de
            // réception de la commande, sinon l'app croit à une erreur.
            delay(300);
            controller.requestSync(nowMs);
        } else if (text.startsWith("time=")) {
            setClock(strtoul(text.c_str() + 5, nullptr, 10));
        } else if (text == "reset") {
            uploader.abort();
            settings.clearLink();
            statusChanged = true;
        }
    }

    // L'état est republié chaque seconde, et tout de suite après un changement
    // pour que l'app n'affiche pas un résultat périmé.
    if (statusChanged || nowMs - lastStatusMs >= kStatusPeriodMs) {
        lastStatusMs = nowMs;
        ble.setStatus(statusJson());
    }
}

// --- Ce que signalent l'enregistreur et l'envoi ------------------------------

void handleWorkers(uint32_t nowMs) {
    if (recorder.failed() && controller.state() == State::Recording) {
        controller.onRecorderFailed(nowMs);
    }

    bool success = false;
    if (uploader.takeFinished(success)) {
        pendingCount = Uploader::countPending();
        controller.onSyncFinished(success, nowMs);  // sans effet hors de l'état Syncing
    }
}

// --- Repos -------------------------------------------------------------------

void rest(uint32_t nowMs) {
#if SKALD_IDLE_SLEEP
    bool nothingToDo = controller.state() == State::Idle && !uploader.running() &&
                       !indicators.busy(nowMs) && nowMs - lastTouchMs >= kStayAwakeMs;
    if (nothingToDo) {
        // Veille légère : le processeur s'arrête, la mémoire est conservée et
        // le capteur tactile continue de mesurer. On se réveille une trentaine
        // de fois par seconde pour le lire, ce qui suffit à saisir un tapotement.
        esp_sleep_enable_timer_wakeup(kIdlePollMs * 1000ULL);
        esp_light_sleep_start();
        return;
    }
#endif
    delay(kLoopDelayMs);
}

#if SKALD_TOUCH_DIAGNOSTIC
// Affiche les mesures du capteur pour régler kTouchPressRatio (voir config.h).
void touchDiagnosticLoop() {
    while (true) {
        bool touched = touch.read(millis());
        Serial.printf("brut=%u repos=%.0f rapport=%.3f %s\n",
                      static_cast<unsigned>(touch.lastRaw()), touch.baseline(),
                      touch.lastRaw() / touch.baseline(), touched ? "DOIGT" : "");
        delay(100);
    }
}
#endif

}  // namespace

void setup() {
    Serial.begin(115200);
    Serial.setTxTimeoutMs(0);  // sans câble USB, les messages ne doivent rien ralentir
    setCpuFrequencyMhz(80);    // suffisant, et bien plus sobre que 240 MHz

    indicators.begin();
    touch.begin();
#if SKALD_TOUCH_DIAGNOSTIC
    touchDiagnosticLoop();
#endif

    settings.begin();
    recorder.begin(settings.key());
    uploader.begin(&settings);
    measureBattery();

    if (SD.begin(kPinSdChipSelect)) {
        importConfigFile();
        SD.mkdir("/rec");
        pendingCount = Uploader::countPending();
    } else {
        Serial.println("Carte microSD absente ou illisible");
        indicators.signal(Feedback::RecorderError, false, millis());
    }

#if SKALD_IDLE_SLEEP
    // Le capteur tactile doit rester alimenté pendant la veille légère.
    esp_sleep_pd_config(ESP_PD_DOMAIN_RTC_PERIPH, ESP_PD_OPTION_ON);
#endif

    Serial.printf("Skald %s prêt — %d enregistrement(s) en attente\n",
                  SKALD_FIRMWARE_VERSION, pendingCount);
}

void loop() {
    uint32_t nowMs = millis();

    if (nowMs - lastBatteryMs >= kBatteryPeriodMs) {
        lastBatteryMs = nowMs;
        measureBattery();
    }

    // 1. Le capteur tactile.
    bool touched = touch.read(nowMs);
    if (touch.active()) {
        lastTouchMs = nowMs;
    }

    // 2. La décision.
    Context context;
    context.provisioned = settings.provisioned();
    context.hasPendingFiles = pendingCount > 0;
    context.batteryLow = battery.isLow();
    context.bleConnected = ble.connected();

    State before = controller.state();
    controller.update(touched, nowMs, context);
    handleBluetooth(nowMs);
    handleWorkers(nowMs);
    State after = controller.state();

    // 3. Le matériel.
    if (after != before) {
        onStateChange(before, after, nowMs);
    }
    indicators.signal(controller.takeFeedback(), battery.isLow(), nowMs);
    indicators.update(nowMs);

    // 4. Le repos.
    rest(nowMs);
}
