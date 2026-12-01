#include "recorder.h"

#include <driver/i2s.h>
#include <esp_random.h>

#include "config.h"
#include "rec_format.h"

namespace {

const i2s_port_t kI2sPort = I2S_NUM_0;

// Au démarrage, le micro produit un « clac » puis se stabilise : on jette
// les premiers blocs (ici 3 × 64 ms).
const int kDiscardedBlocks = 3;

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
    filter_.reset();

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
    int blocksToDiscard = kDiscardedBlocks;

    while (keepRunning_) {
        size_t count = readBlock();
        if (count == 0) {
            continue;
        }
        if (blocksToDiscard > 0) {
            blocksToDiscard--;
            continue;
        }

        uint8_t* bytes = reinterpret_cast<uint8_t*>(samples_);
        size_t length = count * sizeof(int16_t);
        if (SKALD_ENCRYPT_SD) {
            cipher_.process(bytes, length);
        }

        if (file_.write(bytes, length) != length) {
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

// Lit un bloc du micro et le met en forme dans samples_.
// Renvoie le nombre d'échantillons obtenus (0 si le micro n'a rien donné).
size_t Recorder::readBlock() {
    size_t bytesRead = 0;
#if SKALD_MIC == SKALD_MIC_I2S
    i2s_read(kI2sPort, raw_, sizeof(raw_), &bytesRead, pdMS_TO_TICKS(200));
    size_t count = bytesRead / sizeof(int32_t);
    skald::filterI2s32(filter_, raw_, samples_, count);
#else
    i2s_read(kI2sPort, samples_, sizeof(samples_), &bytesRead, pdMS_TO_TICKS(200));
    size_t count = bytesRead / sizeof(int16_t);
    skald::filterPcm16(filter_, samples_, count);
#endif
    return count;
}

bool Recorder::startMicrophone() {
    i2s_config_t config = {};
    config.sample_rate = kSampleRate;
    config.channel_format = I2S_CHANNEL_FMT_ONLY_LEFT;
    config.communication_format = I2S_COMM_FORMAT_STAND_I2S;
    config.dma_buf_count = 16;  // environ une seconde de réserve si la carte tarde
    config.dma_buf_len = 1024;

    i2s_pin_config_t pins = {};
    pins.mck_io_num = I2S_PIN_NO_CHANGE;
    pins.data_out_num = I2S_PIN_NO_CHANGE;

#if SKALD_MIC == SKALD_MIC_I2S
    // INMP441 / SPH0645 : I2S standard, un mot de 32 bits par échantillon.
    // Le micro parle sur la voie gauche quand sa broche L/R (ou SEL) est à la masse.
    config.mode = static_cast<i2s_mode_t>(I2S_MODE_MASTER | I2S_MODE_RX);
    config.bits_per_sample = I2S_BITS_PER_SAMPLE_32BIT;
    pins.bck_io_num = kPinI2sClock;
    pins.ws_io_num = kPinI2sWordSelect;
    pins.data_in_num = kPinI2sData;
#else
    // Micro PDM de la carte Sense.
    config.mode = static_cast<i2s_mode_t>(I2S_MODE_MASTER | I2S_MODE_RX | I2S_MODE_PDM);
    config.bits_per_sample = I2S_BITS_PER_SAMPLE_16BIT;
    pins.bck_io_num = I2S_PIN_NO_CHANGE;
    pins.ws_io_num = kPinMicClock;  // en PDM, l'horloge sort sur la broche « WS »
    pins.data_in_num = kPinMicData;
#endif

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
    // Sans horloge, le micro se met de lui-même en sommeil.
    i2s_driver_uninstall(kI2sPort);
}
