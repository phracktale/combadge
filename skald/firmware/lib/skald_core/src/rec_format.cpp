#include "rec_format.h"

#include <string.h>

namespace skald {

namespace {

const char kMagic[4] = {'S', 'K', 'R', '1'};
const uint8_t kFlagEncrypted = 0x01;

void writeUint32(uint8_t* out, uint32_t value) {
    out[0] = value & 0xFF;
    out[1] = (value >> 8) & 0xFF;
    out[2] = (value >> 16) & 0xFF;
    out[3] = (value >> 24) & 0xFF;
}

uint32_t readUint32(const uint8_t* in) {
    return static_cast<uint32_t>(in[0]) | (static_cast<uint32_t>(in[1]) << 8) |
           (static_cast<uint32_t>(in[2]) << 16) | (static_cast<uint32_t>(in[3]) << 24);
}

}  // namespace

void encodeRecHeader(const RecHeader& header, uint8_t out[kRecHeaderSize]) {
    memset(out, 0, kRecHeaderSize);
    memcpy(out, kMagic, sizeof(kMagic));
    out[4] = header.encrypted ? kFlagEncrypted : 0;
    writeUint32(out + 8, header.sampleRate);
    writeUint32(out + 12, header.startedAtEpoch);
    memcpy(out + 16, header.nonce, kNonceSize);
}

bool decodeRecHeader(const uint8_t in[kRecHeaderSize], RecHeader& header) {
    if (memcmp(in, kMagic, sizeof(kMagic)) != 0) {
        return false;
    }
    header.encrypted = (in[4] & kFlagEncrypted) != 0;
    header.sampleRate = readUint32(in + 8);
    header.startedAtEpoch = readUint32(in + 12);
    memcpy(header.nonce, in + 16, kNonceSize);
    return true;
}

void buildNonce(uint32_t sequence, const uint8_t random[8], uint8_t nonce[kNonceSize]) {
    memset(nonce, 0, kNonceSize);
    writeUint32(nonce, sequence);
    memcpy(nonce + 4, random, 8);
}

void ctrCounterAt(const uint8_t nonce[kNonceSize], uint64_t blockIndex, uint8_t counter[kNonceSize]) {
    memcpy(counter, nonce, kNonceSize);
    // Addition « à la main », de l'octet de poids faible (le dernier) vers le premier.
    uint64_t carry = blockIndex;
    for (int i = kNonceSize - 1; i >= 0 && carry > 0; i--) {
        carry += counter[i];
        counter[i] = carry & 0xFF;
        carry >>= 8;
    }
}

void applyGain(int16_t* samples, size_t count, int gain) {
    for (size_t i = 0; i < count; i++) {
        int32_t amplified = static_cast<int32_t>(samples[i]) * gain;
        if (amplified > INT16_MAX) {
            amplified = INT16_MAX;
        } else if (amplified < INT16_MIN) {
            amplified = INT16_MIN;
        }
        samples[i] = static_cast<int16_t>(amplified);
    }
}

}  // namespace skald
