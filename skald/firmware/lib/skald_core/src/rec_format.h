// Format des fichiers d'enregistrement sur la carte microSD (.skr) et petits
// calculs associés. Voir skald/docs/protocole.md, section 4.
// Aucune dépendance matérielle : testable sur un PC.
#pragma once

#include <stddef.h>
#include <stdint.h>

namespace skald {

constexpr size_t kRecHeaderSize = 32;
constexpr size_t kNonceSize = 16;
constexpr size_t kKeySize = 32;  // AES-256

struct RecHeader {
    bool encrypted = false;
    uint32_t sampleRate = 16000;
    uint32_t startedAtEpoch = 0;  // 0 = heure inconnue
    uint8_t nonce[kNonceSize] = {0};
};

// Écrit l'en-tête dans un tampon de kRecHeaderSize octets.
void encodeRecHeader(const RecHeader& header, uint8_t out[kRecHeaderSize]);

// Lit un en-tête ; renvoie false si ce n'est pas un fichier Skald.
bool decodeRecHeader(const uint8_t in[kRecHeaderSize], RecHeader& header);

// Construit le nonce d'un fichier : le numéro de séquence garantit qu'il est
// unique, 8 octets d'aléa le rendent imprévisible, les 4 derniers octets
// (le compteur de blocs) restent à zéro.
void buildNonce(uint32_t sequence, const uint8_t random[8], uint8_t nonce[kNonceSize]);

// Compteur AES-CTR du bloc numéro blockIndex : nonce + blockIndex (entier de
// 128 bits, octet de poids fort en premier). Permet de déchiffrer à partir de
// n'importe quelle position du fichier, donc de reprendre un envoi interrompu.
void ctrCounterAt(const uint8_t nonce[kNonceSize], uint64_t blockIndex, uint8_t counter[kNonceSize]);

// Amplifie des échantillons 16 bits en écrêtant proprement (pas de repliement).
void applyGain(int16_t* samples, size_t count, int gain);

}  // namespace skald
