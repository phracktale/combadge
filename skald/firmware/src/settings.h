// Réglages conservés dans la mémoire interne de l'insigne (NVS) :
// connexion au serveur, clé de chiffrement, numéro du prochain enregistrement.
#pragma once

#include <Arduino.h>

#include "rec_format.h"

struct LinkSettings {
    String ssid;
    String pass;
    String url;    // adresse de base du backend, sans barre finale
    String token;  // jeton de l'appareil
};

class Settings {
public:
    // Charge les réglages. Au tout premier démarrage, génère la clé de
    // chiffrement et l'identifiant d'installation.
    void begin();

    // Vrai si l'insigne sait où et comment envoyer ses enregistrements.
    bool provisioned() const;
    const LinkSettings& link() const { return link_; }

    // Enregistre les réglages reçus en JSON (Bluetooth ou fichier /skald.json).
    // Renvoie false si le JSON est invalide ou incomplet.
    bool saveLinkFromJson(const String& json);
    void clearLink();

    const uint8_t* key() const { return key_; }
    uint32_t installId() const { return installId_; }

    // Numéro du prochain enregistrement (jamais réutilisé).
    uint32_t nextSequence();

private:
    LinkSettings link_;
    uint8_t key_[skald::kKeySize] = {0};
    uint32_t installId_ = 0;
};
