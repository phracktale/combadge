# Skald — électronique et boîtier

Tout ce qu'il faut pour fabriquer l'insigne : liste des composants, câblage, boîtier
imprimable, montage.

> **État :** le câblage et le boîtier ont été conçus et contrôlés par calcul (pièces
> étanches, aucune collision avec les volumes des composants), mais **aucun exemplaire
> n'a encore été assemblé**. Mesurez vos composants au pied à coulisse avant d'imprimer :
> le modèle est paramétrique justement pour cela.

Il n'y a **pas de circuit imprimé** à faire fabriquer : le XIAO ESP32-S3 Sense embarque
déjà le lecteur de carte microSD et le chargeur de batterie. Il reste une quinzaine de
soudures fil à fil.

## Composants

| Rep. | Composant | Qté | Remarques |
|---|---|---|---|
| U1 | **Seeed Studio XIAO ESP32-S3 Sense** | 1 | avec sa carte d'extension (microSD) et son antenne. La caméra ne sert pas : retirez-la |
| MK1 | **Micro I2S : INMP441** (ou SPH0645) | 1 | voir [Quel micro ?](#quel-micro-) |
| — | Carte microSD | 1 | 8 à 32 Go, en FAT32 (c'est le format d'origine des cartes jusqu'à 32 Go). Un modèle « High Endurance » est un bon choix : l'insigne écrit en continu. 32 Go ≈ 270 heures |
| BT1 | Batterie LiPo 3,7 V **102535**, 850 mAh | 1 | 10 × 25 × 35 mm, **avec circuit de protection** |
| — | Cordon femelle JST PH 2,0 mm 2 broches | 1 | facultatif : garde la batterie débranchable (voir [La batterie](#la-batterie)) |
| SW1 | Interrupteur à glissière SS12D00 | 1 | corps 8,6 × 3,7 × 3,7 mm |
| D2 | LED rouge 3 mm | 1 | témoin d'enregistrement |
| D3 | LED verte 3 mm « classique » (≈ 2 V) | 1 | témoin d'état. Évitez les LED « vert pur » ou bleues (≈ 3 V), trop faibles sous 3,3 V |
| R3, R4 | Résistance 220 Ω | 2 | LED |
| R1, R2 | Résistance 220 kΩ | 2 | mesure de la batterie |
| C1 | Condensateur céramique 100 nF | 1 | facultatif, stabilise la mesure |
| — | Ruban de cuivre adhésif | 1 | un disque de 16 mm : la pastille tactile |
| M1 | Vibreur « pièce » 3 V, 10 × 2,7 mm | 1 | facultatif mais recommandé |
| Q1 | Transistor NPN 2N2222 (ou BC337) | 1 | pour le vibreur |
| R5 | Résistance 1 kΩ | 1 | pour le vibreur |
| D1 | Diode 1N4148 | 1 | pour le vibreur |
| — | Aimants néodyme 10 × 2 mm | 6 | 3 dans le couvercle, 3 dans la contre-plaque |
| — | Vis autotaraudeuses M2 × 8 mm, tête cylindrique | 3 | fermeture du boîtier |
| — | Fil souple fin (AWG 28–30), gaine thermorétractable, ruban Kapton, mousse adhésive double face 1 mm | | |

Sans vibreur, supprimez M1, Q1, R5 et D1 : le firmware fonctionne tel quel.

## Quel micro ?

Le firmware accepte trois micros. Les deux micros I2S se câblent de la même façon et
utilisent le même code : vous pouvez essayer l'un puis l'autre.

| Micro | Pour | Contre |
|---|---|---|
| **INMP441** *(conseillé pour commencer)* | I2S standard, réputé fonctionner sans réglage avec les ESP32 | rapport signal/bruit un peu inférieur (61 dB d'après sa fiche technique) |
| SPH0645 | meilleur rapport signal/bruit sur le papier (65 dB) | connu pour un décalage de synchronisation avec l'I2S du premier ESP32 ; je ne sais pas si l'ESP32-S3 est concerné. Si le son est déformé ou très faible, passez à l'INMP441 |
| Micro PDM d'origine de la carte Sense | aucun câblage | enfermé dans le boîtier, loin des ouïes ; ce boîtier n'a pas d'ouïes en face de lui |

Ces chiffres viennent des fiches techniques, citées de mémoire : je n'ai rien mesuré. Le
gain le plus sûr d'un micro externe est mécanique : il est plaqué contre la face avant,
juste derrière ses ouïes, dans une petite chambre fermée.

Le choix se fait dans `firmware/include/config.h` (`SKALD_MIC`). Par défaut : micro I2S.

Les deux modules ont les mêmes six broches sous des noms différents :

| Rôle | INMP441 | SPH0645 | Vers |
|---|---|---|---|
| Alimentation | VDD | 3V | 3V3 |
| Masse | GND | GND | GND |
| Choix de la voie | L/R | SEL | **GND** (voie gauche) |
| Horloge de mot | WS | LRCL | D2 |
| Horloge de bit | SCK | BCLK | D6 |
| Données | SD | DOUT | D7 |

## Câblage

![Schéma de câblage de l'insigne Skald](wiring.svg)

Le même câblage, en texte :

| De | Vers | Par |
|---|---|---|
| Batterie + (rouge) | pastille **BAT+** du XIAO | l'interrupteur SW1, en série |
| Batterie − (noir) | pastille **BAT−** du XIAO | fil direct |
| Pastille BAT+ | **D0** | R1 220 kΩ |
| **D0** | GND | R2 220 kΩ (et C1 100 nF en parallèle) |
| **D1** | pastille tactile en cuivre | un fil court, à l'écart des autres |
| **D2** | micro : WS (ou LRCL) | fil direct |
| **D6** | micro : SCK (ou BCLK) | fil direct |
| **D7** | micro : SD (ou DOUT) | fil direct |
| **3V3** | micro : VDD (ou 3V) | fil direct |
| GND | micro : GND **et** L/R (ou SEL) | fil direct |
| **D3** | anode de la LED rouge | R3 220 Ω ; cathode de la LED à GND |
| **D4** | anode de la LED verte | R4 220 Ω ; cathode de la LED à GND |
| **D5** | base de Q1 | R5 1 kΩ |
| Émetteur de Q1 | GND | fil direct |
| Collecteur de Q1 | fil − du vibreur | fil direct |
| Fil + du vibreur | **3V3** | fil direct ; D1 en parallèle du vibreur, anneau côté 3V3 |

À savoir :

- Les pastilles **BAT+** et **BAT−** sont **sous** la carte principale du XIAO.
- **D8, D9, D10** sont utilisées par le lecteur de carte microSD : n'y soudez rien.
- Avec le micro externe, **toutes les broches du XIAO sont prises**.
- Gardez les trois fils du micro (D2, D6, D7) courts et groupés, loin du fil de la
  pastille tactile : l'horloge du micro bat à 1 MHz et pourrait perturber le capteur.
- La batterie ne se recharge que si l'interrupteur est sur **marche** : c'est lui qui la
  relie au chargeur du XIAO.
- Sans le pont R1/R2, passez `SKALD_BATTERY_SENSE` à `0` dans le firmware.

### Pourquoi ces choix

- **Pont 220 kΩ + 220 kΩ** : la batterie monte à 4,2 V, l'entrée de l'ESP32 n'accepte
  que 3,3 V. Le pont divise par deux et ne consomme que 10 µA.
- **Transistor pour le vibreur** : il demande 60 à 90 mA, une broche de l'ESP32 n'en
  fournit que 40 au grand maximum. La diode absorbe la surtension à la coupure du moteur.
- **Pastille tactile sans composant** : l'ESP32-S3 mesure directement la capacité d'une
  broche. Un doigt qui approche, même à travers 1,2 mm de plastique, la fait varier.
- **Broche L/R du micro à la masse** : un bus I2S transporte deux voies. À la masse, le
  micro parle sur la voie gauche, celle que le firmware écoute.

## La batterie

Votre batterie a un connecteur JST PH 2,0 mm ; le XIAO n'a que deux pastilles à souder.
Deux façons de faire :

| Solution | Pour | Contre |
|---|---|---|
| **Souder un cordon femelle PH 2,0 au montage** *(conseillé)* | la batterie reste débranchable : plus sûr pendant les soudures, remplaçable | un cordon à acheter ; la travée de droite du boîtier est prévue pour le loger |
| Couper le connecteur et souder les fils | rien à acheter | définitif ; on coupe **un fil à la fois**, jamais les deux ensemble (court-circuit) |

Dans les deux cas, **vérifiez la polarité au multimètre** : le sens des connecteurs PH
n'est pas normalisé d'un vendeur à l'autre, et les couleurs des cordons peuvent être
inversées.

La charge se fait par la prise USB-C du XIAO. Son courant de charge est faible (de
l'ordre de 100 mA d'après mes souvenirs de la documentation Seeed, à vérifier) :
comptez une nuit pour une charge complète de 850 mAh.

## Boîtier

Modèle paramétrique : [`enclosure/skald_badge.scad`](enclosure/skald_badge.scad)
(OpenSCAD). Fichiers prêts à imprimer dans [`enclosure/stl/`](enclosure/stl/).

Dimensions de l'insigne fermé : **68,3 × 49,5 × 14,6 mm** (format « écusson »).

| Pièce | Fichier | Sens d'impression |
|---|---|---|
| Coque avant | `skald_tray.stl` | face visible sur le plateau |
| Couvercle arrière | `skald_lid.stl` | face extérieure sur le plateau (déjà retourné) |
| Contre-plaque aimantée | `skald_plate.stl` | à plat, logements des aimants vers le haut |

![Vue éclatée : coque, composants, couvercle, contre-plaque](enclosure/images/eclate.png)

| Intérieur de la coque | Face avant | Couvercle |
|---|---|---|
| ![Intérieur de la coque : en haut le logement du micro, la zone tactile, les LED, le vibreur et l'interrupteur ; en bas le XIAO à gauche et la batterie à droite](enclosure/images/tray_interieur.png) | ![Face avant : ouïes du micro, anneau gravé de la zone tactile, deux LED](enclosure/images/tray_face.png) | ![Couvercle : lèvre de centrage, trois logements d'aimants, trois trous de vis](enclosure/images/couvercle.png) |

L'intérieur, vu de derrière, couvercle ôté :

```
┌───────────────────────────────────────────────────┐
│ micro I2S    ( zone tactile )   LED   interrupteur │  bande du haut
│                                 LED   vibreur      │
├──────────┬────────────────────────────────┬────────┤
│   XIAO   │           batterie             │ fils   │
│  (USB ↓) │                                │        │
└──────────┴────────────────────────────────┴────────┘
```

La face avant porte, sur sa partie haute : les **ouïes du micro** (cinq fentes en forme
d'onde sonore), un **anneau gravé** qui marque la zone à tapoter, et les **deux LED**
(rouge en haut, verte en bas). L'anneau se sent sous le doigt : on trouve la zone sans
regarder. Le micro est en haut, au plus près de la bouche.

Le micro repose sur un petit cadre qui ferme une chambre au-dessus des ouïes. Son trou
d'écoute (sous la carte) doit tomber à l'intérieur de ce cadre de 10,5 × 9,5 mm : c'est
le cas d'un INMP441 rond, dont le trou est au centre. Pour un SPH0645, repérez le trou
sous la carte et faites glisser le module avant de le coller.

### Impression

- PLA ou PETG, buse de 0,4 mm, couches de 0,2 mm, 3 périmètres, remplissage 20 %.
- **Aucun support.**
- Si le couvercle force, augmentez `fit` (0,2 mm par défaut) et régénérez.

### Adapter le modèle

Les cotes des composants sont en tête du fichier `.scad`. Les plus importantes à vérifier
sur vos pièces :

| Paramètre | Valeur | À mesurer |
|---|---|---|
| `module_h` | 9,0 | épaisseur du XIAO + carte Sense, caméra retirée |
| `usb_z` | 4,7 | hauteur du centre de la prise USB-C au-dessus du fond intérieur de la coque, XIAO posé carte Sense vers le bas sur ses marches de 0,8 mm |
| `battery_l/w/t` | 37,0 / 25,5 / 10,2 | votre batterie, circuit de protection compris. **L'épaisseur fixe celle de l'insigne** |
| `mic_l/w` | 16,7 / 14,0 | le plus grand encombrement de vos modules micro |

Une batterie plus fine donne un insigne plus fin sans autre changement : avec une
402535 (4 mm), l'épaisseur est fixée par le XIAO et tombe à 14,3 mm.

```bash
cd skald/hardware/enclosure
openscad -D 'part="tray"'  -o stl/skald_tray.stl  skald_badge.scad
openscad -D 'part="lid"'   -o stl/skald_lid.stl   skald_badge.scad
openscad -D 'part="plate"' -o stl/skald_plate.stl skald_badge.scad
# Contrôle : le résultat doit être vide (aucun composant dans la matière).
openscad -D 'part="fitcheck"' -o /tmp/fit.stl skald_badge.scad
```

## Montage

Avant tout : **téléversez le firmware et essayez le montage sur la table**
(voir [`../firmware/README.md`](../firmware/README.md), « Première mise en route »).
Un boîtier fermé se débogue mal.

1. **Préparer le XIAO.** Retirez la caméra si elle est montée. Branchez l'antenne.
   Insérez la carte microSD.
2. **Coller la pastille tactile.** Découpez un disque de cuivre de 16 mm, collez-le dans
   le grand repère circulaire au fond de la coque. Soudez-y un fil de 6 cm. Recouvrez-le
   de Kapton.
3. **Poser le micro.** Soudez six fils de 6 cm sur le module, côté composants. Posez-le
   dans son logement, trou d'écoute vers la face avant, au-dessus des ouïes. Une goutte
   de colle sur deux coins, **jamais sur le trou**.
4. **Poser les LED.** Enfoncez chaque LED dans son fourreau jusqu'à la collerette : elle
   affleure la face avant. Rouge en haut, verte en bas. Soudez une résistance de 220 Ω
   sur chaque anode, sous gaine. Reliez les deux cathodes.
5. **Poser l'interrupteur** dans son logement, levier dans la fente. Une goutte de colle.
6. **Coller le vibreur** dans le petit repère circulaire. Câblez Q1, R5 et D1 « en l'air »,
   sous gaine.
7. **Souder le pont de mesure** R1/R2 (et C1) au plus près du XIAO.
8. **Souder les fils sur le XIAO** : D0 à D7, 3V3, GND, puis BAT+ et BAT− dessous
   (ou le cordon PH 2,0, à travers l'interrupteur).
9. **Placer le XIAO**, carte Sense vers la face avant, prise USB dans sa fenêtre. Il
   repose sur deux marches et bute contre deux ergots.
10. **Raccorder la batterie en dernier**, interrupteur sur arrêt, **polarité vérifiée au
    multimètre**.
11. **Poser la batterie** à plat dans son logement, fils vers la travée de droite. Le
    connecteur et le surplus de fil se rangent dans cette travée.
12. **Préparer le couvercle.** Collez trois aimants dans leurs logements, puis recouvrez-les
    de Kapton : un aimant nu toucherait les soudures du XIAO. Collez un carré de mousse en
    face du XIAO et un autre en face de la batterie : ils calent l'ensemble.
13. **Coller les trois autres aimants dans la contre-plaque, dans le sens qui attire le
    couvercle.** Vérifiez avant de coller.
14. **Fermer** avec les trois vis M2, sans forcer : elles taillent leur filet dans le plastique.

## Porter l'insigne

La contre-plaque se glisse sous le vêtement ; les aimants tiennent l'insigne à travers le
tissu. Prise USB vers le bas, interrupteur et micro vers le haut. L'insigne pèse une
cinquantaine de grammes (estimation) : sur un tissu fin ou glissant, il peut pivoter.

## Autonomie (estimations, à mesurer)

| Situation | Consommation estimée | Avec 850 mAh |
|---|---|---|
| Enregistrement | ≈ 50 mA | ≈ 17 h |
| Repos (veille légère) | ≈ 2 à 3 mA | ≈ 12 jours |
| Interrupteur sur arrêt | 0 | — |

Ces chiffres sont déduits des fiches techniques, pas mesurés. La carte microSD, qui
reste alimentée au repos, est le poste le plus incertain.

## Sécurité

- **Batterie LiPo** : ne la percez pas, ne la court-circuitez pas, n'utilisez qu'un modèle
  protégé. Ne laissez pas l'insigne en charge sans surveillance tant que le montage n'a
  pas fait ses preuves. Une batterie qui gonfle se remplace.
- **Aimants** : tenez l'insigne à distance d'un stimulateur cardiaque ou d'un défibrillateur
  implanté. Dans ce cas, remplacez la contre-plaque par une épingle collée au couvercle.
- **Consentement** : la LED rouge doit rester visible. Ne la masquez pas, ne la peignez pas.
  Voir la section « Éthique et conformité » du README de la plateforme.

## Limites connues

- Pas de circuit imprimé dédié ni de fichiers KiCad : le câblage est fil à fil.
- Le boîtier n'est pas étanche (ouïes du micro, fente de l'interrupteur).
- Il n'y a pas d'ouïes en face du micro d'origine de la carte Sense : ce boîtier est
  prévu pour un micro externe.
- Les cotes exactes des modules micro varient d'un fabricant à l'autre : mesurez les vôtres.
- Le levier de l'interrupteur dépasse de 2 mm environ.
