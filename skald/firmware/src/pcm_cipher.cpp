#include "pcm_cipher.h"

PcmCipher::PcmCipher() {
    mbedtls_aes_init(&aes_);
}

PcmCipher::~PcmCipher() {
    mbedtls_aes_free(&aes_);
}

void PcmCipher::begin(const uint8_t key[skald::kKeySize], const uint8_t nonce[skald::kNonceSize],
                      uint64_t byteOffset) {
    const size_t kBlockSize = 16;

    mbedtls_aes_setkey_enc(&aes_, key, skald::kKeySize * 8);
    skald::ctrCounterAt(nonce, byteOffset / kBlockSize, counter_);
    blockOffset_ = 0;

    // Si la position tombe au milieu d'un bloc, on avance jusqu'à elle.
    uint8_t skipped[kBlockSize] = {0};
    process(skipped, byteOffset % kBlockSize);
}

void PcmCipher::process(uint8_t* data, size_t length) {
    if (length == 0) {
        return;
    }
    mbedtls_aes_crypt_ctr(&aes_, length, &blockOffset_, counter_, streamBlock_, data, data);
}
