# Skald — l'insigne qui se souvient

Projet N°01 de la plateforme [Combadge](../README.md). Skald est un enregistreur audio
portable au format insigne : on le tapote deux fois, il enregistre ; on le tapote une
fois, il s'arrête. De retour à portée de votre Wi-Fi, il envoie l'enregistrement à
**votre** serveur, qui le transcrit, sépare les locuteurs, le résume et le traduit avec
**l'IA de votre choix**.

Aucun abonnement, aucun cloud imposé, aucune télémétrie.

## Les gestes

| Geste | Effet |
|---|---|
| **Deux tapotements rapides** | démarre l'enregistrement (LED rouge, deux vibrations) |
| **Un tapotement** | arrête l'enregistrement, immédiatement (une vibration longue) |
| Appui long (1,5 s) pendant l'enregistrement | pause « off the record » de 5 minutes |
| Appui de 4 s au repos | ouvre le mode réglage (Bluetooth) |

La zone à tapoter est marquée par un anneau gravé que l'on trouve au toucher. Le détail
des gestes et des signaux est dans [`firmware/README.md`](firmware/README.md).

## Le parcours d'un enregistrement

```
 1. Double tapotement          2. Wi-Fi retrouvé             3. Traitement               4. Consultation
 ┌───────────────┐   audio    ┌──────────────────┐  fichier  ┌──────────────────┐        ┌──────────────┐
 │    Insigne    │──────────► │ Backend Symfony  │─────────► │   Pipeline IA    │        │  Navigateur  │
 │ micro → carte │  chiffré   │ file d'attente   │◄───────── │ Whisper, pyannote│        │ lecteur,     │
 │ microSD       │  HTTPS     │ PostgreSQL       │ transcr.  │ + votre LLM      │        │ texte, résumé│
 └───────────────┘            └──────────────────┘ résumé…   └──────────────────┘        └──────────────┘
        ▲ réglages (Bluetooth)          └──────────────────────────────────────────────────────▲
 ┌───────────────┐
 │  App mobile   │
 └───────────────┘
```

1. L'insigne enregistre sur sa carte microSD, **chiffrée**. Il fonctionne sans réseau.
2. À l'arrêt, il cherche votre Wi-Fi et envoie l'audio par morceaux. Une coupure ? Il
   reprend où il s'était arrêté, tout de suite ou un quart d'heure plus tard.
3. Le backend met l'enregistrement en file d'attente et le confie au pipeline.
4. Vous retrouvez l'enregistrement dans l'interface web : lecteur audio, transcription
   horodatée par locuteur, résumé, traduction, recherche.

Les échanges entre les briques sont spécifiés dans [`docs/protocole.md`](docs/protocole.md).

## Les cinq briques

| Dossier | Rôle | Technologie | État de la vérification |
|---|---|---|---|
| [`hardware/`](hardware/) | câblage et boîtier imprimable | XIAO ESP32-S3 Sense, micro I2S, OpenSCAD | pièces 3D étanches, sans collision ; **aucun exemplaire assemblé** |
| [`firmware/`](firmware/) | l'insigne | C++, PlatformIO | compile pour l'ESP32-S3 ; 49 tests de la logique ; **jamais exécuté sur le matériel** |
| [`mobile/`](mobile/) | réglage en Bluetooth | Flutter | 92 tests, analyse sans avertissement ; **non compilé pour Android/iOS** |
| [`backend/`](backend/) | réception, file d'attente, interface web | Symfony 7.4, PostgreSQL | 34 tests ; chaîne complète essayée avec le simulateur d'insigne et le vrai pipeline ; **image Docker non construite** |
| [`pipeline/`](pipeline/) | transcription, locuteurs, résumé, traduction | Python, FastAPI, faster-whisper | 82 tests ; essai réel de transcription réussi ; **aucun vrai LLM ni diarisation réelle essayés** |

En clair : **le logiciel est écrit et testé autant qu'il peut l'être sans matériel. Le
produit ne sera « fini » qu'après l'assemblage d'un premier insigne**, qui demandera des
réglages (seuils tactiles, cotes du boîtier). Chaque README liste précisément ce qui
reste à valider.

![Page d'un enregistrement : lecteur audio, transcription horodatée, actions de gestion](docs/images/interface-enregistrement.png)

*L'interface web après un essai réel : un extrait de discours envoyé par le simulateur
d'insigne, transcrit par Whisper. Sans LLM configuré, il n'y a ni titre ni résumé.*

## Par où commencer

1. **Le serveur** — voir [Déployer le serveur](#déployer-le-serveur) ci-dessous.
   Créez un compte, puis un appareil dans la page « Appareils » : notez son jeton.
2. **L'insigne** — commandez les composants, imprimez le boîtier, câblez :
   [`hardware/README.md`](hardware/README.md). Téléversez le firmware et réglez le
   capteur tactile : [`firmware/README.md`](firmware/README.md).
3. **La liaison** — donnez à l'insigne votre Wi-Fi, l'adresse du serveur et le jeton,
   avec l'app mobile ([`mobile/README.md`](mobile/README.md)) ou un simple fichier
   `skald.json` sur la carte microSD.
4. Deux tapotements.

### Essayer le serveur sans insigne

[`tools/fake_badge.py`](tools/fake_badge.py) envoie un fichier WAV au backend exactement
comme le ferait l'insigne (morceaux, reprise, finalisation). Aucune dépendance :

```bash
ffmpeg -i reunion.mp3 -ac 1 -ar 16000 -c:a pcm_s16le reunion.wav
python3 tools/fake_badge.py --url http://localhost:8080 --token JETON reunion.wav
```

## Déployer le serveur

Le fichier [`compose.yaml`](compose.yaml) lance PostgreSQL, le backend, son processus de
traitement et le pipeline.

```bash
cd skald
cp .env.example .env        # puis remplissez les secrets et choisissez votre LLM
docker compose up -d --build
docker compose exec backend php bin/console doctrine:migrations:migrate --no-interaction
docker compose exec backend php bin/console app:user:create vous@example.org --admin
```

> Ce fichier et les deux `Dockerfile` **n'ont pas pu être exécutés** dans
> l'environnement où le projet a été écrit (pas de Docker). Attendez-vous à des
> ajustements au premier lancement. Les README du backend et du pipeline décrivent aussi
> une installation sans Docker, qui, elle, a été essayée.

Placez un proxy HTTPS (Caddy, Traefik, nginx) devant le backend : l'insigne vérifie le
certificat du serveur, et le jeton comme l'audio ne doivent pas circuler en clair.

## Choix de conception, et ce qui a été écarté

Pour chaque décision structurante, la solution la plus simple qui répond au besoin a été
retenue. Les alternatives sont notées ici pour pouvoir y revenir.

### Détecter les tapotements

| Solution | Pour | Contre |
|---|---|---|
| **Capteur capacitif de l'ESP32-S3 + pastille de cuivre** *(retenu)* | aucun composant ; ne réagit qu'à un doigt, pas aux chocs | seuil à régler une fois selon le boîtier |
| Accéléromètre (LIS3DH) avec détection de « tap » intégrée | fonctionne à travers n'importe quel boîtier | un composant et quatre fils de plus ; un choc ou un pas de course peut arrêter l'enregistrement |
| Disque piézoélectrique | très bon marché | signal analogique capricieux, étage d'adaptation nécessaire |

Le geste lui-même (durées, double tapotement) est isolé dans `firmware/lib/skald_core` :
changer de capteur ne touche qu'à `touch_sensor.cpp`.

### Dormir sans manquer un tapotement

| Solution | Pour | Contre |
|---|---|---|
| **Veille légère, réveil 30 fois par seconde** *(retenu)* | réaction immédiate, mémoire conservée, code simple | ≈ 2 à 3 mA au repos |
| Veille profonde, réveil par le capteur | quelques dizaines de µA | l'insigne redémarre (≈ 0,3 s) : le second tapotement arrive pendant le démarrage et le geste devient ambigu |
| Pas de veille | rien à valider | batterie vide en une quinzaine d'heures |

### Transporter l'audio

| Solution | Pour | Contre |
|---|---|---|
| **Wi-Fi, par morceaux reprenables, directement vers le serveur** *(retenu)* | rapide ; aucun téléphone nécessaire | l'insigne doit connaître un Wi-Fi |
| Bluetooth vers le téléphone, qui relaie | marche partout | une heure d'audio demande des dizaines de minutes ; l'app devient indispensable et complexe |
| Retirer la carte microSD | zéro radio | il faut ouvrir le boîtier |

### Régler l'insigne

| Solution | Pour | Contre |
|---|---|---|
| **App Bluetooth + fichier `skald.json`** *(retenu)* | confortable avec l'app, possible sans elle | deux chemins à maintenir |
| Portail Wi-Fi captif servi par l'insigne | aucune app à installer | parcours déroutant (changer de réseau Wi-Fi), pas d'état en direct |
| Page Web Bluetooth dans le backend | aucune app à installer | ne fonctionne pas sur iPhone |

### Organiser le traitement

| Solution | Pour | Contre |
|---|---|---|
| **Symfony Messenger seul, pipeline sans état appelé de façon synchrone** *(retenu)* | une seule file d'attente, pas de Redis, reprises gérées à un seul endroit | une requête HTTP longue par enregistrement |
| FastAPI + Celery + Redis, résultat renvoyé par webhook | standard côté Python | deux files d'attente, un service de plus, un secret de plus |
| Tâches de fond de FastAPI | très peu de code | travail perdu si le pipeline redémarre |

C'est un écart assumé par rapport à la première version du README de la plateforme, qui
citait Celery.

### Parler à « l'IA de votre choix »

| Solution | Pour | Contre |
|---|---|---|
| **Deux classes : « compatible OpenAI » (Ollama, Mistral, OpenAI, Gemini) et Claude** *(retenu)* | ≈ 140 lignes, aucune dépendance, lisible | les fonctions propres à chaque fournisseur ne sont pas exploitées |
| Le SDK officiel de chaque fournisseur | toutes les fonctions | cinq dépendances, cinq façons de faire |
| Une bibliothèque d'abstraction (LiteLLM…) | des dizaines de fournisseurs | grosse dépendance pour un besoin minuscule |

### Stocker le son

| Solution | Pour | Contre |
|---|---|---|
| **PCM 16 kHz mono sur la carte, WAV sur le serveur** *(retenu)* | format natif de Whisper, zéro encodage, lisible par tout navigateur | 115 Mo par heure |
| Opus encodé sur l'insigne | dix fois plus compact | charge de calcul et complexité sur l'insigne |
| Conversion en Opus sur le serveur après transcription | économise le disque du serveur | une étape de plus ; à ajouter si le besoin se confirme |

## Ce que Skald ne fait pas (encore)

- **Reconnaître une voix d'un enregistrement à l'autre.** Les locuteurs sont séparés
  (« S1 », « S2 ») et vous les nommez à la main. Une empreinte vocale est une donnée
  biométrique (RGPD, art. 9) : cela mérite un parcours de consentement à part entière.
- **Géolocaliser** les enregistrements : l'insigne n'a pas de GPS.
- **Recherche sémantique** : la recherche est textuelle. pgvector viendra ensuite.
- **Mise à jour du firmware sans fil.**
- **Circuit imprimé dédié** : le câblage est fil à fil.

## Licences

Tout le code de Skald est sous licence MIT. Une dépendance fait exception : le greffon
Bluetooth de l'app mobile, `flutter_blue_plus` 2, est gratuit pour un usage personnel,
associatif ou éducatif, mais **payant pour un usage commercial**, et il envoie un signal
à son éditeur à chaque compilation Android. Les détails et l'alternative sont dans
[`mobile/README.md`](mobile/README.md#dépendance-bluetooth--une-licence-à-connaître).

## Éthique

Skald capte des voix. Avant d'enregistrer quelqu'un, demandez-lui. La LED rouge est
allumée pendant toute capture et ne peut pas être désactivée par un réglage ; ne la
masquez pas. Le cadre légal est rappelé dans le [README de la plateforme](../README.md#éthique-et-conformité).
