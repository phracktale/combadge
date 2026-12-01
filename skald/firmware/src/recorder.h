// L'enregistreur : micro PDM → (chiffrement) → fichier sur la carte microSD.
//
// RÈGLE ÉTHIQUE, appliquée ici et nulle part ailleurs : la LED rouge est
// allumée AVANT que le micro ne démarre et éteinte APRÈS son arrêt.
// Il n'existe aucun réglage pour la désactiver.
#pragma once

#include <Arduino.h>
#include <SD.h>
#include <atomic>

#include "audio.h"
#include "config.h"
#include "pcm_cipher.h"

class Recorder {
public:
    // key : clé AES-256 de l'insigne (doit rester valide).
    void begin(const uint8_t* key);

    // Démarre un enregistrement dans /rec/<sequence>.skr.
    // startedAtEpoch : heure de début (0 si l'insigne ne connaît pas l'heure).
    // Renvoie false si la carte ou le micro refuse de démarrer.
    bool start(uint32_t sequence, uint32_t startedAtEpoch);

    // Arrête l'enregistrement et ferme le fichier. Sans effet si rien n'est en cours.
    void stop();

    bool isRecording() const { return recording_; }

    // Vrai si l'enregistrement s'est interrompu tout seul (carte pleine, retirée…).
    // Il faut alors appeler stop() pour tout remettre en ordre.
    bool failed() const { return failed_; }

private:
    static constexpr size_t kBlockSamples = 1024;  // 64 ms de son

    static void taskEntry(void* self);
    void captureLoop();
    size_t readBlock();
    bool startMicrophone();
    void stopMicrophone();

    const uint8_t* key_ = nullptr;
    File file_;
    PcmCipher cipher_;
    skald::MicFilter filter_{kMicGain};
    int16_t samples_[kBlockSamples];  // le son prêt à écrire
#if SKALD_MIC == SKALD_MIC_I2S
    int32_t raw_[kBlockSamples];      // les mots de 32 bits du micro I2S
#endif

    bool recording_ = false;
    std::atomic<bool> keepRunning_{false};
    std::atomic<bool> taskEnded_{true};
    std::atomic<bool> failed_{false};
};
