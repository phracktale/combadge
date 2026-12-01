// Chiffrement AES-256-CTR des enregistrements.
//
// En mode CTR, chiffrer et déchiffrer sont la même opération, et l'on peut
// commencer à n'importe quelle position du fichier : c'est ce qui permet de
// reprendre un envoi interrompu sans tout relire.
#pragma once

#include <Arduino.h>
#include <mbedtls/aes.h>

#include "rec_format.h"

class PcmCipher {
public:
    PcmCipher();
    ~PcmCipher();

    // Prépare le chiffrement à partir de la position byteOffset des données.
    void begin(const uint8_t key[skald::kKeySize], const uint8_t nonce[skald::kNonceSize],
               uint64_t byteOffset = 0);

    // Chiffre (ou déchiffre) les données sur place.
    void process(uint8_t* data, size_t length);

private:
    mbedtls_aes_context aes_;
    uint8_t counter_[skald::kNonceSize];
    uint8_t streamBlock_[16];
    size_t blockOffset_ = 0;
};
