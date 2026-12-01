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
| SW1 | Interrupteur à glissière SS12D00 | 1 | corps 8,6 × 3,7 × 3,7 mm. C'est l'**interrupteur général** : sur arrêt, la batterie est débranchée et plus rien n'est alimenté |
| D2 | LED rouge 3 mm | 1 | témoin d'enregistrement : elle éclaire le cœur |
| D3 | LED verte 3 mm « classique » (≈ 2 V) | 1 | témoin d'état, dans le cœur elle aussi. Évitez les LED « vert pur » ou bleues (≈ 3 V), trop faibles sous 3,3 V |
| R3, R4 | Résistance 220 Ω | 2 | LED |
| R1, R2 | Résistance 220 kΩ | 2 | mesure de la batterie |
| C1 | Condensateur céramique 100 nF | 1 | facultatif, stabilise la mesure |
| — | Ruban de cuivre adhésif | 1 | un anneau de 19,5 mm (trou de 12,5 mm) avec une languette : l'électrode tactile |
| — | Un peu de filament **blanc ou translucide** | | pour le cœur lumineux (moins d'un gramme) |
| M1 | Vibreur « pièce » 3 V, 10 × 2,7 mm | 1 | facultatif mais recommandé |
| Q1 | Transistor NPN 2N2222 (ou BC337) | 1 | pour le vibreur |
| R5 | Résistance 1 kΩ | 1 | pour le vibreur |
| D1 | Diode 1N4148 | 1 | pour le vibreur |
| — | Accroche, au choix | | voir [Porter l'insigne](#porter-linsigne) : aimants, épingle ou cordon |
| — | Vis autotaraudeuses M2 × 8 mm, tête cylindrique | 4 | fermeture du boîtier |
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
| **D1** | électrode tactile (anneau de cuivre du cœur) | un fil court, à l'écart des autres |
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
- Gardez les trois fils du micro (D2, D6, D7) courts et groupés, loin du fil de
  l'électrode tactile : l'horloge du micro bat à 1 MHz et pourrait perturber le capteur.
- La batterie ne se recharge que si l'interrupteur est sur **marche** : c'est lui qui la
  relie au chargeur du XIAO.
- Sans le pont R1/R2, passez `SKALD_BATTERY_SENSE` à `0` dans le firmware.

### Pourquoi ces choix

- **Pont 220 kΩ + 220 kΩ** : la batterie monte à 4,2 V, l'entrée de l'ESP32 n'accepte
  que 3,3 V. Le pont divise par deux et ne consomme que 10 µA.
- **Transistor pour le vibreur** : il demande 60 à 90 mA, une broche de l'ESP32 n'en
  fournit que 40 au grand maximum. La diode absorbe la surtension à la coupure du moteur.
- **Électrode tactile sans composant** : l'ESP32-S3 mesure directement la capacité d'une
  broche. Un doigt qui approche, même à travers le plastique, la fait varier.
- **Broche L/R du micro à la masse** : un bus I2S transporte deux voies. À la masse, le
  micro parle sur la voie gauche, celle que le firmware écoute.

## La batterie

Votre batterie a un connecteur JST PH 2,0 mm ; le XIAO n'a que deux pastilles à souder.
Deux façons de faire :

| Solution | Pour | Contre |
|---|---|---|
| **Souder un cordon femelle PH 2,0 au montage** *(conseillé)* | la batterie reste débranchable : plus sûr pendant les soudures, remplaçable | un cordon à acheter ; le connecteur se loge dans la pointe du boîtier |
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

Dimensions de l'insigne fermé : **57,1 × 85,7 × 14,6 mm**.

![Face avant de l'insigne : silhouette en pointe, cœur à turbine cerclé d'un anneau, ondes gravées, ouïes du micro](enclosure/images/tray_face.png)

La forme est originale : une silhouette de voile, inspirée des insignes de
science-fiction sans en copier aucun. Sur la face avant :

- le **cœur lumineux**, une fenêtre ronde derrière une turbine à cinq pales. Il s'allume
  en **rouge pendant tout l'enregistrement**, en vert pour les autres signaux, et reste
  éteint au repos. **C'est lui que l'on tapote** ;
- un **anneau gravé** autour du cœur, qui marque la zone tactile et se sent sous le doigt ;
- des **ondes gravées** qui rayonnent depuis le cœur ;
- les **ouïes du micro**, cinq fentes en forme d'onde sonore.

| Pièce | Fichier | Matière | Sens d'impression |
|---|---|---|---|
| Coque avant | `skald_tray.stl` | couleur au choix | face visible sur le plateau |
| Couvercle arrière | `skald_lid.stl` | couleur au choix | face extérieure sur le plateau (déjà retourné) |
| Contre-plaque aimantée (accroche par aimants) | `skald_plate.stl` | couleur au choix | à plat, logements des aimants vers le haut |
| **Cœur lumineux** | `skald_core.stl` | **blanc ou translucide** | collerette sur le plateau |

Le boîtier se ferme par **quatre vis M2 × 8** : le couvercle a quatre trous traversants
à tête noyée, la coque quatre colonnes percées d'un avant-trou de 8,5 mm dans lequel la
vis taille son filet. Une lèvre, sous le couvercle, le centre dans la coque. Rien ne
s'intercale entre les deux pièces.

![Vue éclatée : coque, composants, couvercle, vis, contre-plaque](enclosure/images/eclate.png)

| Intérieur de la coque | Couvercle | Cœur lumineux |
|---|---|---|
| ![Intérieur de la coque : en haut le micro et la fenêtre du cœur, au milieu l'interrupteur et le vibreur, en bas le XIAO et la batterie](enclosure/images/tray_interieur.png) | ![Intérieur du couvercle : lèvre de centrage, trois logements d'aimants, quatre trous de vis](enclosure/images/couvercle.png) | ![Cœur lumineux : une collerette plate surmontée d'un fourreau pour les deux LED](enclosure/images/coeur.png) |

L'intérieur, vu de derrière, couvercle ôté :

```
            /\
           /  \            la pointe : vis, connecteur de la batterie
          /    \
┌────────┘      \
│ micro   ( cœur )│        le haut : micro, cœur lumineux tactile
├───────┬─┬───────┤
│inter. │ │       │
│vibreur│ │batte- │
├───────┤ │ rie   │        le bas : XIAO, couloir des fils, batterie debout
│ XIAO  │ │       │
│(USB ↓)│ │       │
└───────┴─┴───────┘
```

Vu de face, tout est inversé : le cœur est à gauche, les ouïes du micro à droite.

### Comment fonctionne le cœur

```
   extérieur
  ═══════╗  turbine  ╔═══════   face avant (1,2 mm)
  cuivre ║           ║ cuivre   anneau de cuivre, encastré dans la face
  ───────────────────────────   collerette blanche du cœur : le diffuseur
         │ LED   LED │          fourreau : il tient les deux LED
         └───────────┘
   intérieur
```

- **La lumière** : les deux LED (rouge et verte) sont enfilées côte à côte dans le
  fourreau. La collerette blanche, épaisse de 0,8 mm, diffuse leur lumière ; on la voit
  à travers la turbine.
- **Le toucher** : l'anneau de cuivre entoure la fenêtre, sous une épaisseur de plastique
  réduite à 0,8 mm. Un doigt posé sur le cœur déborde sur l'anneau et le déclenche.

Le doigt ne recouvre que le bord intérieur de l'anneau : le signal sera plus faible
qu'avec une pastille pleine. C'est le point le moins sûr de ce boîtier. Le firmware a un
mode diagnostic pour régler le seuil (voir son README) ; si la détection reste
capricieuse, tapotez à cheval sur le bord du cœur, ou baissez `kTouchPressRatio`.

Le micro repose sur un petit cadre qui ferme une chambre au-dessus des ouïes. Son trou
d'écoute (sous la carte) doit tomber à l'intérieur de ce cadre de 10,5 × 9,5 mm : c'est
le cas d'un INMP441 rond, dont le trou est au centre. Pour un SPH0645, repérez le trou
sous la carte et faites glisser le module avant de le coller.

### Impression

- PLA ou PETG, buse de 0,4 mm, couches de 0,2 mm, 3 périmètres, remplissage 20 %.
- **Aucun support.**
- Le **cœur** s'imprime en blanc, en « naturel » ou en translucide. Un filament opaque
  et sombre ne laisserait rien passer.
- Les gravures de la face (0,4 mm de profondeur, 0,6 mm de large) demandent une première
  couche soignée ; un plateau lisse les rend très nettes.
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

Pour l'accroche : `magnet_d`, `plate_magnet_t`, `pin_l`, `pin_w` et `cord_d`.

Côté style, trois réglages changent l'allure sans toucher au reste : `bulge` (le bombé
des arêtes du haut), `tip` (la position de la pointe) et `wave_step` (l'écart entre les
ondes gravées).

Après toute modification, un seul script régénère les quatre pièces et les données de la
visionneuse :

```bash
cd skald/hardware/enclosure
./build.sh
# Contrôle : le résultat doit être vide (aucun composant dans la matière).
openscad -D 'part="fitcheck"' -o /tmp/fit.stl skald_badge.scad
```

### Voir l'insigne en 3D

Le dossier [`enclosure/viewer/`](enclosure/viewer/) contient une visionneuse qui affiche
les quatre pièces assemblées et leurs vis : on fait tourner le modèle, on écarte les
pièces, on en masque, on allume le cœur.

```bash
cd skald/hardware/enclosure
python3 -m http.server 8000
# puis ouvrez http://localhost:8000/viewer/
```

- Elle lit directement les fichiers de `stl/` et les cotes d'assemblage de
  `viewer/poses.json`, tous produits par `build.sh` : **elle suit le modèle sans rien
  avoir à retoucher**.
- Elle a besoin d'un petit serveur local, comme ci-dessus : ouverte par un double-clic,
  le navigateur lui interdit de lire les fichiers voisins (elle l'explique à l'écran).
- Elle fonctionne hors ligne et n'appelle aucun service tiers : la bibliothèque
  [three.js](https://threejs.org) (licence MIT) est embarquée dans `viewer/vendor/`.
- Tout est utilisable au clavier : des boutons orientent la vue et la font tourner.

## Montage

Avant tout : **téléversez le firmware et essayez le montage sur la table**
(voir [`../firmware/README.md`](../firmware/README.md), « Première mise en route »).
Un boîtier fermé se débogue mal.

1. **Préparer le XIAO.** Retirez la caméra si elle est montée. Branchez l'antenne.
   Insérez la carte microSD.
2. **Préparer l'électrode.** Dans le ruban de cuivre, découpez un anneau de 19,5 mm de
   diamètre, percé d'un trou de 12,5 mm, en lui laissant une languette de 4 × 5 mm.
   Soudez un fil de 6 cm sur la languette.
3. **Coller l'électrode** au fond du logement rond de la coque, autour de la fenêtre,
   languette dans son encoche. Le cuivre ne doit pas déborder dans la fenêtre.
4. **Poser le cœur.** Collez la collerette du cœur blanc par-dessus l'anneau, fourreau
   vers l'intérieur : quelques points de colle sur le pourtour.
5. **Poser les LED.** Soudez une résistance de 220 Ω sur l'anode de chaque LED, sous
   gaine, et reliez les deux cathodes. Enfilez les deux LED côte à côte dans le fourreau,
   sans les enfoncer jusqu'au fond : 2 à 3 mm de recul donnent une lumière plus uniforme.
   Une goutte de colle les tient.
6. **Poser le micro.** Soudez six fils de 6 cm sur le module, côté composants. Posez-le
   dans son logement, trou d'écoute vers la face avant, au-dessus des ouïes. Une goutte
   de colle sur deux coins, **jamais sur le trou**.
7. **Poser l'interrupteur** dans son logement de la paroi gauche, levier dans la fente.
   Une goutte de colle.
8. **Coller le vibreur** dans le repère circulaire. Câblez Q1, R5 et D1 « en l'air »,
   sous gaine.
9. **Souder le pont de mesure** R1/R2 (et C1) au plus près du XIAO.
10. **Souder les fils sur le XIAO** : D0 à D7, 3V3, GND, puis BAT+ et BAT− dessous
    (ou le cordon PH 2,0, à travers l'interrupteur). Les fils montent vers le haut de
    l'insigne par le couloir, entre le XIAO et la batterie.
11. **Placer le XIAO**, carte Sense vers la face avant, prise USB dans sa fenêtre. Il
    repose sur deux marches et bute contre deux ergots.
12. **Raccorder la batterie en dernier**, interrupteur sur arrêt, **polarité vérifiée au
    multimètre**.
13. **Poser la batterie** debout dans son logement, fils vers le haut. Le connecteur et
    le surplus de fil se rangent dans la pointe.
14. **Préparer le couvercle.** Collez un carré de mousse en face du XIAO et un autre en
    face de la batterie : ils calent l'ensemble. Installez l'accroche choisie
    (voir [Porter l'insigne](#porter-linsigne)).
15. **Fermer** avec les quatre vis M2, sans forcer : elles taillent leur filet dans le plastique.

## Porter l'insigne

Le même couvercle accepte trois accroches. Elles ne s'excluent pas : vous pouvez en
préparer plusieurs et choisir le matin.

![Dos de l'insigne : couvercle fermé par quatre vis, empreinte de l'épingle au milieu](enclosure/images/dos.png)

| Accroche | Pour | Contre | Il faut |
|---|---|---|---|
| **Aimants** | rien ne perce le vêtement ; pose et retrait en une seconde ; insigne bien plaqué | glisse sur un tissu fin ou lisse ; à éviter avec un stimulateur cardiaque ; éloigner des cartes à piste magnétique | 3 aimants 12 × 2 mm (couvercle), 3 aimants 12 × 4 mm (contre-plaque), la pièce `skald_plate` |
| **Épingle** | tient sur tout tissu, même en mouvement ; aucun aimant | perce le tissu ; l'insigne est décollé de quelques millimètres | une épingle de broche à coller de 32 mm, de la colle époxy |
| **Cordon (pendentif)** | aucun contact avec le vêtement ; se porte sur n'importe quelle tenue | l'insigne se balance et peut se retourner : le micro capte les frottements ; il pend légèrement de travers | un cordon de 2 mm au plus |

Mon conseil : **les aimants au quotidien**. Le cordon peut rester en place en même
temps : il ne dépasse nulle part, et sert d'assurance si l'insigne se décroche.

### Aimants

Les trois aimants du couvercle se collent dans leurs logements, à l'intérieur. Recouvrez-les
de Kapton : un aimant nu toucherait les soudures du XIAO. Les trois autres se collent dans
la contre-plaque, **dans le sens qui attire le couvercle** : vérifiez avant de coller.
La contre-plaque s'imprime logements vers le haut et **se porte retournée**, aimants face
au couvercle ; elle est dessinée en miroir pour que tout tombe en face une fois retournée.

L'épaisseur du couvercle limite ses aimants à 2 mm. Ceux de la contre-plaque, eux, sont
deux fois plus épais (4 mm, ou deux aimants de 2 mm empilés) : c'est ce qui donne la
force. Je n'ai pas mesuré la tenue réelle ; elle dépend beaucoup du tissu. Pour aller
plus loin, `magnet_d` et `plate_magnet_t` se règlent dans le fichier `.scad`.

### Épingle

Une épingle de broche du commerce (barrette de 32 mm) se colle à l'époxy dans l'empreinte
rectangulaire du dos. L'empreinte est placée au-dessus du centre de gravité : l'insigne
pend droit. Si votre épingle a d'autres dimensions, ajustez `pin_l` et `pin_w`.

### Cordon

Un trou de 2,6 mm traverse la pointe de la coque, d'un flanc à l'autre. On y passe un
cordon fin, que l'on noue en boucle.

![La pointe de la coque, vue de l'intérieur : le trou du cordon sur le flanc, la colonne de vis à côté](enclosure/images/pointe.png)

- Il est **invisible de face** et ne demande aucune pièce.
- Il ne touche **ni au couvercle ni aux vis** : le boîtier ferme exactement de la même
  façon avec ou sans cordon, et la contre-plaque aimantée plaque à plat.
- La pointe est **pleine** à cet endroit : le trou ne débouche pas à l'intérieur du boîtier.

La pointe n'est pas à l'aplomb du centre de gravité : l'insigne pend incliné d'une
dizaine de degrés (estimation). Si cela vous gêne, c'est un argument pour les aimants.

Dans tous les cas : prise USB vers le bas, pointe vers le haut. L'insigne pèse une
cinquantaine de grammes (estimation).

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
- **Aimants** : ils sont puissants. Tenez l'insigne à distance d'un stimulateur cardiaque
  ou d'un défibrillateur implanté (préférez alors l'épingle ou le cordon), et ne laissez pas
  les aimants libres à la portée d'un enfant.
- **Consentement** : le cœur rouge doit rester visible. Ne le masquez pas, ne le peignez pas.
  Voir la section « Éthique et conformité » du README de la plateforme.

## Limites connues

- Pas de circuit imprimé dédié ni de fichiers KiCad : le câblage est fil à fil.
- Le boîtier n'est pas étanche (ouïes du micro, fenêtre du cœur, fente de l'interrupteur).
- La sensibilité de l'électrode en anneau n'a pas été mesurée (voir « Comment fonctionne le cœur »).
- Il n'y a pas d'ouïes en face du micro d'origine de la carte Sense : ce boîtier est
  prévu pour un micro externe.
- Les cotes exactes des modules micro varient d'un fabricant à l'autre : mesurez les vôtres.
- Le levier de l'interrupteur dépasse de 2 mm environ.
