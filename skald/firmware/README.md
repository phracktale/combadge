# Skald — firmware de l'insigne

Firmware C++ (PlatformIO, Arduino Core ESP32) pour le **XIAO ESP32-S3 Sense**.

> **État :** le firmware **compile** pour l'ESP32-S3 et sa logique est couverte par
> 49 tests exécutés sur PC. Il **n'a pas encore tourné sur un vrai insigne** :
> la première mise sous tension demandera des réglages (voir
> [Première mise en route](#première-mise-en-route) et [Ce qui reste à valider](#ce-qui-reste-à-valider-sur-le-matériel)).

## Les gestes

| Geste | Insigne au repos | Pendant l'enregistrement |
|---|---|---|
| **Deux tapotements rapides** | **démarre l'enregistrement** | — (arrête, comme un tapotement simple) |
| **Un tapotement** | un éclat vert : « je suis allumé » | **arrête l'enregistrement**, immédiatement |
| Appui long (1,5 s) | — | pause « off the record » de 5 min, reprise automatique |
| Appui très long (4 s) | ouvre le mode réglage (Bluetooth) | — |

Détails utiles :

- L'arrêt est **immédiat** : l'insigne n'attend pas de savoir si un second tapotement suit.
- Juste après le démarrage, les tapotements sont ignorés pendant 0,7 s : un troisième
  tapotement « de trop » n'arrête pas l'enregistrement.
- Un double tapotement fait par habitude pendant l'enregistrement **arrête** (il ne relance pas).
- Pendant une pause : un tapotement arrête pour de bon, deux tapotements reprennent tout de suite.
- Pendant un envoi Wi-Fi : deux tapotements interrompent l'envoi et enregistrent.
  **Enregistrer est toujours prioritaire.**

## Ce que l'insigne vous dit

| Signal | Signification |
|---|---|
| **LED rouge fixe** | le micro capte. Elle s'allume avant le micro et s'éteint après lui ; aucun réglage ne la désactive |
| Vibreur : 2 impulsions brèves | l'enregistrement a démarré |
| Vibreur : 1 impulsion longue | l'enregistrement est arrêté |
| Vibreur : 1 impulsion brève | pause |
| LED verte : 1 éclat | tapotement reçu, insigne au repos |
| LED verte : 3 éclats | batterie faible (enregistrement refusé ou arrêté) |
| LED verte : 5 éclats + 3 vibrations | problème de carte microSD (absente, pleine, retirée) |
| LED verte : clignotement rapide | envoi des enregistrements en cours |
| LED verte : 2 clignotements longs | l'envoi a échoué ; il sera retenté dans 15 min |
| LED verte : double éclat chaque seconde | mode réglage (Bluetooth actif) |
| LED verte : un éclat toutes les 2 s | pause « off the record » |

Dans le boîtier en pointe, les deux LED sont logées dans le **cœur lumineux** : c'est
lui qui s'allume en rouge pendant l'enregistrement et en vert pour les autres signaux.

Chaque information importante passe par **deux canaux** (lumière et vibration) : on n'a
pas besoin de regarder son insigne pour savoir qu'il enregistre.

## Compiler et téléverser

```bash
pip install platformio        # ou : uv tool install platformio
cd skald/firmware

pio test -e native            # tests de la logique, sur le PC, sans matériel
pio run                       # compile pour le XIAO ESP32-S3
pio run -t upload             # téléverse par USB
pio device monitor            # messages de l'insigne
```

Si le téléversement échoue : maintenez le bouton **B** (Boot) du XIAO enfoncé en
branchant le câble USB.

## Première mise en route

Faites ces essais **sur la table, avant de fermer le boîtier**.

1. **Régler le capteur tactile.** Dans `include/config.h`, passez
   `SKALD_TOUCH_DIAGNOSTIC` à `1`, téléversez, ouvrez le moniteur série. L'insigne
   affiche la mesure brute, la valeur au repos et leur rapport. Posez le doigt sur le
   cœur de l'insigne : notez le rapport obtenu (par exemple `1.12`).
   Réglez `kTouchPressRatio` à mi-chemin entre 1 et cette valeur (ici `1.06`), et
   `kTouchReleaseRatio` à la moitié de l'écart (ici `1.03`). Repassez le diagnostic à `0`.
2. **Garder la liaison série.** Tant que vous mettez au point, laissez
   `SKALD_IDLE_SLEEP` à `0` : la veille coupe la liaison USB.
3. **Essayer les gestes** et suivre les messages `État : idle -> recording`.
4. **Vérifier un fichier audio.** Avec `SKALD_ENCRYPT_SD` à `0`, les fichiers
   `/rec/*.skr` sont lisibles : 32 octets d'en-tête puis du PCM brut.
   `ffmpeg -f s16le -ar 16000 -ac 1 -skip_initial_bytes 32 -i 000001.skr essai.wav`
   Si le son est trop faible ou saturé, ajustez `kMicGain`. Si le fichier est muet,
   voir [Le micro](#le-micro).
5. **Remettre** `SKALD_ENCRYPT_SD` et `SKALD_IDLE_SLEEP` à `1` pour l'usage réel.

## Le micro

Le firmware accepte un micro I2S externe (INMP441 ou SPH0645, réglage par défaut) ou le
micro PDM d'origine de la carte Sense. Le choix se fait dans `include/config.h` :

```cpp
#define SKALD_MIC SKALD_MIC_I2S      // INMP441 ou SPH0645, sur D2, D6 et D7
#define SKALD_MIC SKALD_MIC_ONBOARD  // micro de la carte Sense, sans câblage
```

Les deux micros I2S utilisent le même code et le même câblage
(voir [`../hardware/README.md`](../hardware/README.md)).

Quel que soit le micro, chaque échantillon passe par le même traitement
(`lib/skald_core/src/audio.cpp`) :

1. un filtre passe-haut retire la **composante continue**, un décalage constant du
   signal, marqué sur le SPH0645 ;
2. le son est **amplifié** (`kMicGain` : 16 pour un micro I2S, 4 pour le micro d'origine) ;
3. les pointes trop fortes sont **écrêtées** proprement.

Un micro I2S livre des mots de 32 bits, dont 18 à 24 bits utiles. Ils sont ramenés à
16 bits **après** l'amplification : les sons faibles gardent leur finesse.

Si le fichier est muet avec un micro I2S :

- vérifiez que la broche L/R (INMP441) ou SEL (SPH0645) est bien à la masse ;
- sinon, remplacez `I2S_CHANNEL_FMT_ONLY_LEFT` par `I2S_CHANNEL_FMT_ONLY_RIGHT` dans
  `src/recorder.cpp` : selon les versions du pilote, les deux voies sont interverties.

## Relier l'insigne au serveur

Deux moyens, au choix :

- **L'app mobile** (voir `../mobile/`) : l'insigne neuf ouvre tout seul le mode réglage
  pendant 3 minutes ; ensuite, appui de 4 s au repos.
- **Sans app** : déposez un fichier `skald.json` à la racine de la carte microSD.
  L'insigne l'enregistre au démarrage puis **le supprime** (il contient le mot de passe Wi-Fi).

```json
{"ssid": "MaBox", "pass": "motdepasse", "url": "https://skald.example.org", "token": "jeton-de-l-appareil"}
```

Le jeton se crée dans l'interface web, page « Appareils ».

En `https://`, le serveur est vérifié avec le certificat racine de Let's Encrypt
(`include/root_ca.h`). Pour une autre autorité, remplacez ce certificat. Une adresse
en `http://` fonctionne sur un réseau local, mais le jeton et l'audio y circulent en clair.

## Comment c'est fait

```
lib/skald_core/     logique pure, sans matériel, testée sur PC
  tap_detector      reconnaît tapotement, double tapotement, appuis longs
  touch_filter      mesure brute du capteur → « doigt posé / levé »
  controller        la machine à états de l'insigne
  pattern           motifs de clignotement et de vibration
  battery_gauge     tension → pourcentage
  audio             mise en forme du son : composante continue, gain, écrêtage
  rec_format        format des fichiers .skr, compteur AES-CTR
src/                ce qui touche au matériel
  main.cpp          la boucle : capteur → décision → matériel → repos
  recorder          micro → mise en forme → chiffrement → carte microSD (et LED rouge)
  uploader          envoi Wi-Fi par morceaux, avec reprise
  ble_config        mode réglage Bluetooth
  settings          réglages en mémoire interne (NVS)
  indicators        LED d'état et vibreur
  touch_sensor      lecture du capteur capacitif
  pcm_cipher        AES-256-CTR
include/config.h    broches, durées, options : le seul fichier à adapter
test/test_core/     les 49 tests
```

Le principe : `main.cpp` lit le capteur, donne le résultat au `Controller`, et
n'agit sur le matériel que lorsque l'état change. Toute la logique des gestes vit dans
`lib/skald_core`, où elle se teste sans insigne.

Les échanges (Wi-Fi, Bluetooth, fichiers) sont décrits dans
[`../docs/protocole.md`](../docs/protocole.md).

## Ce qui reste à valider sur le matériel

Ces points sont écrits d'après la documentation d'Espressif et de Seeed, mais n'ont pas
pu être essayés ici :

| Point | Risque | Parade |
|---|---|---|
| Seuils du capteur tactile à travers le boîtier | tapotements ignorés ou parasites | étape 1 ci-dessus |
| **Veille légère** : le capteur tactile doit continuer à mesurer pendant la veille | tapotements manqués au repos | `SKALD_IDLE_SLEEP 0` (au prix de l'autonomie) |
| Voie du micro (`I2S_CHANNEL_FMT_ONLY_LEFT`) | fichier muet | essayer `ONLY_RIGHT` dans `recorder.cpp` (voir [Le micro](#le-micro)) |
| Micro SPH0645 avec l'I2S de l'ESP32-S3 | son déformé ou très faible | utiliser l'INMP441 |
| Horloge du micro (1 MHz) près du fil de l'électrode tactile | tapotements parasites pendant l'enregistrement | éloigner les fils, relever `kTouchPressRatio` |
| Appairage Bluetooth chiffré avec iOS et Android | réglage par l'app impossible | fichier `skald.json` sur la carte |
| Consommation réelle, autonomie | estimations seulement (voir `../hardware/`) | mesure au multimètre |

## Limites connues

- La clé de chiffrement est en mémoire interne **non chiffrée** : le chiffrement protège
  une carte microSD perdue ou retirée, pas un insigne complet tombé entre des mains
  outillées. Activer le chiffrement de la flash de l'ESP32 est une évolution possible.
- La LED rouge est pilotée par le firmware : un firmware modifié pourrait l'éteindre.
  Le code place cette règle au plus bas niveau (`recorder.cpp`) et n'offre aucune option,
  mais seule une liaison matérielle (LED branchée sur l'horloge du micro) serait
  inviolable. C'est une piste pour une future révision de la carte.
- L'insigne n'a pas d'horloge sauvegardée : après une coupure d'alimentation, l'heure
  des enregistrements est inconnue jusqu'au prochain contact avec le serveur ou l'app.
- Pas encore de mise à jour du firmware par les airs (OTA) : la mise à jour se fait par USB.
