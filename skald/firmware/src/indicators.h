// Retours donnés à la personne qui porte l'insigne : LED d'état et vibreur.
//
// La LED ROUGE n'est pas gérée ici, volontairement : elle appartient à
// l'enregistreur (recorder.cpp), qui l'allume avant de démarrer le micro et
// l'éteint après l'avoir coupé. Aucun autre code ne peut y toucher.
#pragma once

#include <Arduino.h>

#include "controller.h"
#include "pattern.h"

class Indicators {
public:
    void begin();

    // Motif de fond de la LED d'état selon l'état de l'insigne, et vibration
    // de confirmation quand un enregistrement démarre ou s'arrête.
    void onStateChange(skald::State from, skald::State to, uint32_t nowMs);

    // Signal ponctuel (tapotement reçu, refus, erreur…).
    void signal(skald::Feedback feedback, bool batteryLow, uint32_t nowMs);

    // Applique les motifs aux sorties. À appeler à chaque tour de boucle.
    void update(uint32_t nowMs);

    // Vrai tant qu'un motif est en cours (l'insigne ne doit pas s'endormir).
    bool busy(uint32_t nowMs);

private:
    skald::PatternPlayer statusLed_;
    skald::PatternPlayer haptic_;
};
