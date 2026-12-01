// Envoi des enregistrements au backend en Wi-Fi.
// Protocole : skald/docs/protocole.md, section 1.
//
// L'envoi tourne dans sa propre tâche pour que l'insigne reste réactif :
// un double tapotement l'interrompt et lance un enregistrement.
#pragma once

#include <Arduino.h>
#include <HTTPClient.h>
#include <WiFiClient.h>
#include <WiFiClientSecure.h>
#include <atomic>

#include "settings.h"

// Résultat du dernier essai de connexion (champ « link » de l'état Bluetooth).
enum class LinkStatus { Unknown, Testing, Ok, WifiFail, ServerFail, AuthFail };

const char* linkStatusName(LinkStatus status);

class Uploader {
public:
    void begin(Settings* settings);

    // Lance l'envoi de tous les enregistrements en attente.
    void startSync(uint8_t batteryPercent);

    // Lance un simple test : Wi-Fi + serveur + jeton, sans rien envoyer.
    void startTest(uint8_t batteryPercent);

    // Interrompt le travail en cours et attend son arrêt effectif.
    void abort();

    bool running() const { return running_; }

    // Renvoie true une seule fois quand un travail vient de se terminer ;
    // success indique s'il a abouti.
    bool takeFinished(bool& success);

    LinkStatus linkStatus() const { return linkStatus_; }

    // Nombre d'enregistrements présents sur la carte.
    static int countPending();

private:
    static void taskEntry(void* self);
    void start(bool testOnly, uint8_t batteryPercent);
    bool work();
    bool connectWifi();
    bool ping();
    bool uploadAll();
    bool uploadFile(const String& path);
    int request(const char* method, const String& path, const char* contentType,
                uint8_t* body, size_t length, String& response);

    Settings* settings_ = nullptr;
    WiFiClient plainClient_;
    WiFiClientSecure secureClient_;
    HTTPClient http_;
    uint8_t* chunk_ = nullptr;
    size_t chunkSize_ = 0;
    bool testOnly_ = false;
    uint8_t batteryPercent_ = 0;

    std::atomic<bool> running_{false};
    std::atomic<bool> abortRequested_{false};
    std::atomic<bool> finished_{false};
    std::atomic<bool> success_{false};
    std::atomic<LinkStatus> linkStatus_{LinkStatus::Unknown};
};
