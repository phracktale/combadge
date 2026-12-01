// Reconnaissance des gestes sur la surface tactile de l'insigne.
//
// Ce fichier ne dépend d'aucun matériel : on lui donne « doigt posé ou non »
// et l'heure courante, il répond quel geste vient d'être reconnu.
// Il est donc testable sur un PC (voir test/test_core).
#pragma once

#include <stdint.h>

namespace skald {

enum class Gesture {
    None,
    Tap,            // un tapotement bref
    DoubleTap,      // un second tapotement bref, juste après le premier
    LongPress,      // doigt maintenu (émis une fois, pendant l'appui)
    VeryLongPress,  // doigt maintenu très longtemps (émis une fois, pendant l'appui)
};

struct TapConfig {
    uint32_t minTapMs = 10;           // en dessous : parasite, ignoré
    uint32_t maxTapMs = 400;          // au-dessus : ce n'est plus un tapotement
    uint32_t doubleTapGapMs = 450;    // délai maximal entre deux tapotements
    uint32_t longPressMs = 1500;
    uint32_t veryLongPressMs = 4000;
};

class TapDetector {
public:
    explicit TapDetector(TapConfig config = TapConfig()) : config_(config) {}

    // À appeler régulièrement (toutes les 5 ms environ).
    // Renvoie le geste reconnu à cet instant, Gesture::None le plus souvent.
    //
    // Un double tapotement produit donc deux gestes successifs :
    // Tap (au relâchement du premier), puis DoubleTap (au relâchement du second).
    Gesture update(bool touched, uint32_t nowMs);

    // Oublie le premier tapotement en mémoire : le prochain tapotement
    // sera un Tap, jamais un DoubleTap.
    void reset();

private:
    Gesture onRelease(uint32_t nowMs);

    TapConfig config_;
    bool wasTouched_ = false;
    uint32_t pressStartMs_ = 0;
    bool longPressSent_ = false;
    bool veryLongPressSent_ = false;
    bool hasFirstTap_ = false;
    uint32_t firstTapReleaseMs_ = 0;
};

}  // namespace skald
