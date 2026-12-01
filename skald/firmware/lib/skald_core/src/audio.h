// Mise en forme du son capté par le micro, avant écriture sur la carte.
// Aucune dépendance matérielle : testable sur un PC.
#pragma once

#include <stddef.h>
#include <stdint.h>

namespace skald {

// Pour chaque échantillon : retire la composante continue, amplifie, écrête.
//
// - La composante continue est un décalage constant du signal, sans intérêt
//   sonore. Elle est marquée sur le micro SPH0645 ; amplifiée, elle mangerait
//   toute la marge disponible. Un filtre passe-haut (≈ 13 Hz à 16 kHz) la retire.
// - L'écrêtage borne proprement les sons trop forts, au lieu de les laisser
//   « replier » en bruit.
class MicFilter {
public:
    explicit MicFilter(float gain) : gain_(gain) {}

    // À appeler au début de chaque enregistrement.
    void reset();

    // sample est à l'échelle 16 bits (de -32768 à 32767).
    int16_t process(float sample);

private:
    float gain_;
    float previousInput_ = 0;
    float previousOutput_ = 0;
};

// Micro PDM de la carte Sense : échantillons 16 bits, filtrés sur place.
void filterPcm16(MicFilter& filter, int16_t* samples, size_t count);

// Micro I2S externe (INMP441, SPH0645) : il livre des mots de 32 bits dont
// seuls les bits de poids fort sont utiles. On les ramène à 16 bits en les
// filtrant, sans perdre la finesse des bits supplémentaires.
void filterI2s32(MicFilter& filter, const int32_t* raw, int16_t* out, size_t count);

}  // namespace skald
