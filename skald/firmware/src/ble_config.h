// Mode réglage en Bluetooth (BLE) : l'app mobile lit l'état de l'insigne,
// lui envoie ses réglages et quelques commandes.
// Protocole : skald/docs/protocole.md, section 3.
#pragma once

#include <Arduino.h>

class BleConfig {
public:
    // Allume le Bluetooth et annonce l'insigne sous le nom « Skald-XXXX ».
    void begin();

    // Éteint complètement le Bluetooth.
    void end();

    bool active() const { return active_; }

    // Vrai si un téléphone est connecté.
    bool connected() const;

    // Met à jour le JSON lu par l'app dans la caractéristique « État ».
    void setStatus(const String& json);

    // Renvoie true une seule fois quand l'app vient d'écrire des réglages (JSON).
    bool takeConfig(String& json);

    // Renvoie true une seule fois quand l'app vient d'envoyer une commande.
    bool takeCommand(String& command);

private:
    bool active_ = false;
};
