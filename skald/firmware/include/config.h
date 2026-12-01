// Réglages du firmware Skald : broches, durées, options.
// C'est le seul fichier à modifier pour adapter l'insigne à votre montage.
#pragma once

#include <stdint.h>

#define SKALD_FIRMWARE_VERSION "1.1.0"

// ---------------------------------------------------------------------------
// Quel micro ?
// ---------------------------------------------------------------------------

#define SKALD_MIC_ONBOARD 0  // le micro PDM soudé sur la carte Sense (aucun câblage)
#define SKALD_MIC_I2S 1      // un micro I2S externe : INMP441 ou SPH0645

#define SKALD_MIC SKALD_MIC_I2S

// ---------------------------------------------------------------------------
// Broches (XIAO ESP32-S3 Sense). Voir skald/hardware/README.md pour le câblage.
// ---------------------------------------------------------------------------

constexpr int kPinBatterySense = 1;  // D0 / A0 : pont diviseur de la batterie
constexpr int kPinTouch = 2;         // D1 : pastille tactile (canal tactile T2)
constexpr int kPinRecordLed = 4;     // D3 : LED ROUGE, allumée pendant toute capture
constexpr int kPinStatusLed = 5;     // D4 : LED d'état (verte)
constexpr int kPinHaptic = 6;        // D5 : vibreur (facultatif)

// Micro I2S externe (INMP441 ou SPH0645) : les trois dernières broches libres.
constexpr int kPinI2sWordSelect = 3;  // D2 : WS (noté LRCL sur le SPH0645)
constexpr int kPinI2sClock = 43;      // D6 : SCK (noté BCLK sur le SPH0645)
constexpr int kPinI2sData = 44;       // D7 : SD (noté DOUT sur le SPH0645)

// Déjà câblées sur la carte d'extension « Sense » — ne pas réutiliser.
constexpr int kPinMicClock = 42;     // micro PDM d'origine : horloge
constexpr int kPinMicData = 41;      // micro PDM d'origine : données
constexpr int kPinSdChipSelect = 21; // carte microSD (SPI sur D8, D9, D10)

// ---------------------------------------------------------------------------
// Audio
// ---------------------------------------------------------------------------

constexpr uint32_t kSampleRate = 16000;  // 16 kHz mono 16 bits : le format natif de Whisper

// Amplification appliquée au micro (1 = aucune). Une voix à 50 cm doit donner
// un fichier nettement audible sans saturer : écoutez un essai et ajustez.
#if SKALD_MIC == SKALD_MIC_I2S
constexpr float kMicGain = 16;  // INMP441 et SPH0645 sortent un niveau très bas
#else
constexpr float kMicGain = 4;
#endif

// ---------------------------------------------------------------------------
// Capteur tactile
// ---------------------------------------------------------------------------

// Un doigt est détecté quand la mesure dépasse la valeur au repos de ce facteur.
// À travers 1,2 mm de plastique, l'écart est de l'ordre de 5 à 20 %.
// Trop de déclenchements parasites : augmentez. Tapotements ignorés : diminuez.
// Le mode diagnostic ci-dessous affiche les mesures pour régler cette valeur.
constexpr float kTouchPressRatio = 1.06f;
constexpr float kTouchReleaseRatio = 1.03f;

// Délai maximal entre les deux tapotements d'un double tapotement (ms).
// Augmentez-le si le geste vous semble trop exigeant.
constexpr uint32_t kDoubleTapGapMs = 450;

// ---------------------------------------------------------------------------
// Options
// ---------------------------------------------------------------------------

// 1 = les enregistrements sont chiffrés (AES-256) sur la carte microSD.
// Passez à 0 pour mettre au point : les fichiers .skr sont alors du PCM lisible.
#define SKALD_ENCRYPT_SD 1

// 1 = la tension de la batterie est mesurée (pont diviseur câblé sur D0).
// Passez à 0 si vous n'avez pas câblé le pont : la batterie ne sera jamais
// considérée comme faible et le niveau affiché sera 100 %.
#define SKALD_BATTERY_SENSE 1

// 1 = l'insigne se met en veille légère au repos (indispensable sur batterie).
// Passez à 0 pour mettre au point : la veille coupe la liaison série USB.
#define SKALD_IDLE_SLEEP 1

// 1 = affiche en continu les mesures du capteur tactile sur la liaison série,
// pour régler kTouchPressRatio. L'insigne ne fait rien d'autre dans ce mode.
#define SKALD_TOUCH_DIAGNOSTIC 0
