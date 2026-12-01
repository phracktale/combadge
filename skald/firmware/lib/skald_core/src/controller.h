// Le « cerveau » de l'insigne : une machine à états sans dépendance matérielle.
//
//   Idle ──double tapotement──► Recording ──tapotement──► Syncing ou Idle
//   Recording ──appui long──► Paused ──(5 min ou double tapotement)──► Recording
//   Idle ──appui très long──► Config (Bluetooth)
//
// Le programme principal lui donne l'état du capteur tactile et applique
// au matériel chaque changement d'état (voir src/main.cpp).
#pragma once

#include <stdint.h>

#include "tap_detector.h"

namespace skald {

enum class State {
    Idle,       // au repos, en veille légère
    Recording,  // capture en cours, LED rouge allumée
    Paused,     // « off the record » : capture suspendue, reprise automatique
    Syncing,    // envoi des enregistrements en Wi-Fi
    Config,     // mode réglage : Bluetooth actif
};

// Informations ponctuelles à signaler à la personne qui porte l'insigne,
// en plus des changements d'état.
enum class Feedback {
    None,
    Alive,          // tapotement simple au repos : « je suis allumé »
    Refused,        // enregistrement refusé (batterie trop faible)
    RecorderError,  // carte microSD absente, pleine ou en erreur
    SyncFailed,     // l'envoi n'a pas abouti (il sera retenté)
};

// Ce que la machine à états a besoin de savoir sur le reste du système.
struct Context {
    bool provisioned = false;      // Wi-Fi + serveur + jeton enregistrés
    bool hasPendingFiles = false;  // des enregistrements attendent d'être envoyés
    bool batteryLow = false;
    bool bleConnected = false;     // un téléphone est connecté
};

struct ControllerConfig {
    TapConfig tap;
    uint32_t startGuardMs = 700;                 // après le démarrage, tapotements ignorés
    uint32_t pauseDurationMs = 5UL * 60 * 1000;  // durée du « off the record »
    uint32_t configTimeoutMs = 3UL * 60 * 1000;  // mode réglage sans téléphone connecté
    uint32_t syncRetryMs = 15UL * 60 * 1000;     // nouvelle tentative d'envoi
};

class Controller {
public:
    explicit Controller(ControllerConfig config = ControllerConfig())
        : config_(config), detector_(config.tap) {}

    State state() const { return state_; }

    // À appeler à chaque tour de boucle avec l'état du capteur tactile.
    void update(bool touched, uint32_t nowMs, const Context& context);

    // Événements venus du matériel.
    void onRecorderFailed(uint32_t nowMs);              // l'enregistrement s'est arrêté sur une erreur
    void onSyncFinished(bool success, uint32_t nowMs);  // l'envoi est terminé
    void requestSync(uint32_t nowMs);                   // commande « sync » reçue en Bluetooth

    // Renvoie l'information à signaler, une seule fois.
    Feedback takeFeedback();

private:
    void onGesture(Gesture gesture, uint32_t nowMs, const Context& context);
    void onTick(uint32_t nowMs, const Context& context);
    void enter(State next, uint32_t nowMs);
    void startRecording(uint32_t nowMs, const Context& context);
    void stopRecording(uint32_t nowMs, const Context& context);

    ControllerConfig config_;
    TapDetector detector_;
    State state_ = State::Idle;
    Feedback feedback_ = Feedback::None;
    uint32_t stateSinceMs_ = 0;
    uint32_t lastSyncAttemptMs_ = 0;
    uint32_t lastBleActivityMs_ = 0;
    bool syncAttempted_ = false;
    bool configOffered_ = false;  // le mode réglage automatique n'est proposé qu'une fois
};

}  // namespace skald
