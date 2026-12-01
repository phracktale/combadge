// Joue des motifs marche/arrêt sans bloquer le programme : clignotements
// de la LED d'état et impulsions du vibreur.
//
// Un motif est une suite de durées en millisecondes, alternativement
// « allumé » puis « éteint » : {80, 120, 80} = bref, pause, bref.
#pragma once

#include <stddef.h>
#include <stdint.h>

namespace skald {

struct Pattern {
    const uint16_t* stepsMs;
    size_t stepCount;
};

// Le motif vide : sortie éteinte.
constexpr Pattern kNoPattern = {nullptr, 0};

class PatternPlayer {
public:
    // Motif de fond, répété en boucle (un motif vide = éteint).
    void setLoop(Pattern pattern, uint32_t nowMs);

    // Motif ponctuel, joué une fois par-dessus le motif de fond.
    void playOnce(Pattern pattern, uint32_t nowMs);

    // Niveau à appliquer maintenant à la sortie (true = allumé).
    bool level(uint32_t nowMs);

    // Vrai tant qu'un motif (ponctuel ou de fond) est en cours.
    bool busy(uint32_t nowMs);

private:
    static uint32_t totalMs(const Pattern& pattern);
    static bool levelAt(const Pattern& pattern, uint32_t elapsedMs);

    Pattern loop_ = kNoPattern;
    uint32_t loopStartMs_ = 0;
    Pattern once_ = kNoPattern;
    uint32_t onceStartMs_ = 0;
    bool oncePlaying_ = false;
};

}  // namespace skald
