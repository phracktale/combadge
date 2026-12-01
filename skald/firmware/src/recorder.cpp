#include "recorder.h"

#include <driver/i2s.h>
#include <esp_random.h>

#include "config.h"
#include "rec_format.h"

namespace {

const i2s_port_t kI2sPort = I2S_NUM_0;

}  // namespace

void Recorder::begin(const uint8_t* key) {
    key_ = key;
    pinMode(kPinRecordLed, OUTPUT);
    digitalWrite(kPinRecordLed, LOW);
}

bool Recorder::start(uint32_t sequence, uint32_t startedAtEpoch) {
    if (recording_) {
        return true;
    }

    char path[32];
    snprintf(path, sizeof(path), "/rec/%06u.skr", static_cast<unsigned>(sequence));
    file_ = SD.open(path, FILE_WRITE);
    if (!file_) {
        return false;
    }

    // En-tête du fichier.
    skald::RecHeader header;
    header.encrypted = SKALD_ENCRYPT_SD;
    header.sampleRate = kSampleRate;
    header.startedAtEpoch = startedAtEpoch;
    uint8_t random[8];
    esp_fill_random(random, sizeof(random));
    skald::buildNonce(sequence, random, header.nonce);

    uint8_t headerBytes[skald::kRecHeaderSize];
    skald::encodeRecHeader(header, headerBytes);
    if (file_.write(headerBytes, sizeof(headerBytes)) != sizeof(headerBytes)) {
        file_.close();
        SD.remove(path);
        return false;
    }
    cipher_.begin(key_, header.nonce);

    // La LED rouge s'allume avant le micro.
    digitalWrite(kPinRecordLed, HIGH);
    if (!startMicrophone()) {
        digitalWrite(kPinRecordLed, LOW);
        file_.close();
        SD.remove(path);
        return false;
    }

    // La capture tourne dans sa propre tâche : une écriture lente sur la carte
    // ne doit pas empêcher de détecter le tapotement d'arrêt.
    failed_ = false;
    keepRunning_ = true;
    taskEnded_ = false;
    recording_ = true;
    xTaskCreate(taskEntry, "recorder", 8192, this, 5, nullptr);
    return true;
}

void Recorder::stop() {
    if (!recording_) {
        return;
    }
    keepRunning_ = false;
    while (!taskEnded_) {
        delay(5);
    }

    stopMicrophone();
    // La LED rouge s'éteint après le micro.
    digitalWrite(kPinRecordLed, LOW);

    file_.close();
    recording_ = false;
}

void Recorder::taskEntry(void* self) {
    static_cast<Recorder*>(self)->captureLoop();
    vTaskDelete(nullptr);
}

void Recorder::captureLoop() {
    uint32_t lastFlushMs = millis();
    bool firstBlock = true;

    while (keepRunning_) {
        size_t bytesRead = 0;
        i2s_read(kI2sPort, samples_, sizeof(samples_), &bytesRead, pdMS_TO_TICKS(200));
        if (bytesRead == 0) {
            continue;
        }
        if (firstBlock) {
            firstBlock = false;  // le micro produit un « clac » au démarrage : on le jette
            continue;
        }

        skald::applyGain(samples_, bytesRead / sizeof(int16_t), kMicGain);
        if (SKALD_ENCRYPT_SD) {
            cipher_.process(reinterpret_cast<uint8_t*>(samples_), bytesRead);
        }

        size_t written = file_.write(reinterpret_cast<uint8_t*>(samples_), bytesRead);
        if (written != bytesRead) {
            failed_ = true;  // carte pleine ou retirée
            break;
        }

        // Écriture régulière sur la carte : une coupure de courant fait perdre
        // au plus deux secondes.
        if (millis() - lastFlushMs >= 2000) {
            file_.flush();
            lastFlushMs = millis();
        }
    }

    taskEnded_ = true;
}

bool Recorder::startMicrophone() {
    i2s_config_t config = {};
    config.mode = static_cast<i2s_mode_t>(I2S_MODE_MASTER | I2S_MODE_RX | I2S_MODE_PDM);
    config.sample_rate = kSampleRate;
    config.bits_per_sample = I2S_BITS_PER_SAMPLE_16BIT;
    config.channel_format = I2S_CHANNEL_FMT_ONLY_LEFT;
    config.communication_format = I2S_COMM_FORMAT_STAND_I2S;
    config.dma_buf_count = 16;  // 16 × 1024 échantillons = 1 s de réserve
    config.dma_buf_len = 1024;

    i2s_pin_config_t pins = {};
    pins.mck_io_num = I2S_PIN_NO_CHANGE;
    pins.bck_io_num = I2S_PIN_NO_CHANGE;
    pins.ws_io_num = kPinMicClock;  // en PDM, l'horloge sort sur la broche « WS »
    pins.data_out_num = I2S_PIN_NO_CHANGE;
    pins.data_in_num = kPinMicData;

    if (i2s_driver_install(kI2sPort, &config, 0, nullptr) != ESP_OK) {
        return false;
    }
    if (i2s_set_pin(kI2sPort, &pins) != ESP_OK) {
        i2s_driver_uninstall(kI2sPort);
        return false;
    }
    return true;
}

void Recorder::stopMicrophone() {
    // Sans horloge, le micro PDM se met de lui-même en sommeil.
    i2s_driver_uninstall(kI2sPort);
}
