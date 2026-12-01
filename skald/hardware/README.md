# Skald — électronique et boîtier

Tout ce qu'il faut pour fabriquer l'insigne : liste des composants, câblage, boîtier
imprimable, montage.

> **État :** le câblage et le boîtier ont été conçus et contrôlés par calcul (pièces
> étanches, aucune collision avec les volumes des composants), mais **aucun exemplaire
> n'a encore été assemblé**. Mesurez vos composants au pied à coulisse avant d'imprimer :
> le modèle est paramétrique justement pour cela.

Il n'y a **pas de circuit imprimé** à faire fabriquer : le XIAO ESP32-S3 Sense embarque
déjà le micro, le lecteur de carte microSD et le chargeur de batterie. Il reste une
douzaine de soudures fil à fil.

## Composants

| Rep. | Composant | Qté | Remarques |
|---|---|---|---|
| U1 | **Seeed Studio XIAO ESP32-S3 Sense** | 1 | avec sa carte d'extension (micro + microSD) et son antenne. La caméra ne sert pas : retirez-la |
| — | Carte microSD | 1 | 8 à 32 Go, formatée en FAT32. Une heure d'enregistrement ≈ 115 Mo |
| BT1 | Batterie LiPo 3,7 V **402535**, 400 mAh | 1 | 4 × 25 × 35 mm, **avec circuit de protection** |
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
| — | Aimants néodyme 10 × 2 mm | 4 | 2 dans le couvercle, 2 dans la contre-plaque |
| — | Vis autotaraudeuses M2 × 8 mm, tête cylindrique | 2 | fermeture du boîtier |
| — | Fil souple fin (AWG 28–30), gaine thermorétractable, ruban Kapton, mousse adhésive double face 1 mm | | |

Budget indicatif : une trentaine d'euros, dont la moitié pour le XIAO (ordre de
grandeur non vérifié à la date de rédaction).

Sans vibreur, supprimez M1, Q1, R5 et D1 : le firmware fonctionne tel quel.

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
| **D3** | anode de la LED rouge | R3 220 Ω ; cathode de la LED à GND |
| **D4** | anode de la LED verte | R4 220 Ω ; cathode de la LED à GND |
| **D5** | base de Q1 | R5 1 kΩ |
| Émetteur de Q1 | GND | fil direct |
| Collecteur de Q1 | fil − du vibreur | fil direct |
| Fil + du vibreur | **3V3** | fil direct ; D1 en parallèle du vibreur, anneau côté 3V3 |

À savoir :

- Les pastilles **BAT+** et **BAT−** sont **sous** la carte principale du XIAO.
- **D8, D9, D10** sont utilisées par le lecteur de carte microSD : n'y soudez rien.
- Le micro et la carte microSD ne demandent aucun câblage.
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

## Boîtier

Modèle paramétrique : [`enclosure/skald_badge.scad`](enclosure/skald_badge.scad)
(OpenSCAD). Fichiers prêts à imprimer dans [`enclosure/stl/`](enclosure/stl/).

Dimensions de l'insigne fermé : **69,4 × 31,7 × 14,3 mm**.

| Pièce | Fichier | Sens d'impression |
|---|---|---|
| Coque avant | `skald_tray.stl` | face visible sur le plateau |
| Couvercle arrière | `skald_lid.stl` | face extérieure sur le plateau (déjà retourné) |
| Contre-plaque aimantée | `skald_plate.stl` | à plat, logements des aimants vers le haut |

![Vue éclatée : coque, composants, couvercle, contre-plaque](enclosure/images/eclate.png)

| Intérieur de la coque | Face avant | Couvercle |
|---|---|---|
| ![Intérieur de la coque : logement du XIAO à gauche, travée des LED et des vis au centre, zone de la batterie à droite](enclosure/images/tray_interieur.png) | ![Face avant : ouïes du micro, deux LED, anneau gravé de la zone tactile](enclosure/images/tray_face.png) | ![Couvercle : lèvre de centrage, deux logements d'aimants, deux trous de vis](enclosure/images/couvercle.png) |

La face avant porte, de gauche à droite : les **ouïes du micro** (cinq fentes en forme
d'onde sonore), les **deux LED** (rouge en haut, verte en bas) et un **anneau gravé**
qui marque la zone à tapoter. Cet anneau se sent sous le doigt : on trouve la zone sans
regarder.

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
| `usb_z` | 4,7 | hauteur du centre de la prise USB-C au-dessus du fond intérieur de la coque, XIAO posé micro vers le bas sur ses marches de 0,8 mm |
| `battery_l/w/t` | 36,5 / 25,5 / 4,5 | votre batterie, circuit de protection compris |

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
   le grand repère circulaire au fond de la coque. Soudez-y un fil de 5 cm. Recouvrez-le
   de Kapton.
3. **Poser les LED.** Enfoncez chaque LED dans son fourreau jusqu'à la collerette : elle
   affleure la face avant. Rouge en haut (côté interrupteur), verte en bas (côté USB).
   Soudez une résistance de 220 Ω sur chaque anode, sous gaine. Reliez les deux cathodes.
4. **Poser l'interrupteur** dans son logement, levier dans la fente. Une goutte de colle.
5. **Coller le vibreur** dans le petit repère circulaire. Câblez Q1, R5 et D1 « en l'air »,
   sous gaine.
6. **Souder le pont de mesure** R1/R2 (et C1) au plus près du XIAO.
7. **Souder les fils sur le XIAO** : D0, D1, D3, D4, D5, 3V3, GND, puis BAT+ et BAT− dessous.
8. **Placer le XIAO**, micro vers la face avant, prise USB dans sa fenêtre. Il repose sur
   deux marches et bute contre deux ergots.
9. **Souder la batterie en dernier**, interrupteur sur arrêt. **Vérifiez la polarité au
   multimètre avant de souder** : les couleurs des fils ne sont pas toujours fiables.
10. **Poser la batterie** sur ses deux nervures. Les fils et l'antenne passent dans le
    couloir libre, le long du bord bas.
11. **Préparer le couvercle.** Collez deux aimants dans leurs logements, puis recouvrez-les
    de Kapton : un aimant nu toucherait les soudures du XIAO. Collez un carré de mousse en
    face du XIAO et un autre en face de la batterie : ils calent l'ensemble.
12. **Coller les deux autres aimants dans la contre-plaque, dans le sens qui attire le
    couvercle.** Vérifiez avant de coller.
13. **Fermer** avec les deux vis M2, sans forcer : elles taillent leur filet dans le plastique.

## Porter l'insigne

La contre-plaque se glisse sous le vêtement ; les aimants tiennent l'insigne à travers le
tissu. Prise USB vers le bas, interrupteur vers le haut.

## Autonomie (estimations, à mesurer)

| Situation | Consommation estimée | Avec 400 mAh |
|---|---|---|
| Enregistrement | ≈ 50 mA | ≈ 8 h |
| Repos (veille légère) | ≈ 2 à 3 mA | ≈ 6 jours |
| Interrupteur sur arrêt | 0 | — |

Ces chiffres sont déduits des fiches techniques, pas mesurés. La carte microSD, qui
reste alimentée au repos, est le poste le plus incertain.

## Sécurité

- **Batterie LiPo** : ne la percez pas, ne la court-circuitez pas, n'utilisez qu'un modèle
  protégé. Ne laissez pas l'insigne en charge sans surveillance tant que le montage n'a
  pas fait ses preuves.
- **Aimants** : tenez l'insigne à distance d'un stimulateur cardiaque ou d'un défibrillateur
  implanté. Dans ce cas, remplacez la contre-plaque par une épingle collée au couvercle.
- **Consentement** : la LED rouge doit rester visible. Ne la masquez pas, ne la peignez pas.
  Voir la section « Éthique et conformité » du README de la plateforme.

## Limites connues

- Pas de circuit imprimé dédié ni de fichiers KiCad : le câblage est fil à fil.
- Le boîtier n'est pas étanche (ouïes du micro, fente de l'interrupteur).
- La position exacte du micro sous les ouïes n'a pas été vérifiée ; un espace de 0,8 mm
  entre la carte et la face avant laisse passer le son dans tous les cas.
- Le levier de l'interrupteur dépasse de 2 mm environ.
