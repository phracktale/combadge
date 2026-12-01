# Skald — Protocoles d'échange

Ce document est le **contrat** entre les quatre briques de Skald. Toute modification
d'un échange doit commencer ici.

```
 ┌──────────┐  BLE (réglages)   ┌────────────┐
 │ Insigne  │◄─────────────────►│ App mobile │
 │ (ESP32)  │                   └────────────┘
 │          │  HTTP(S) Wi-Fi    ┌────────────┐  HTTP   ┌──────────────┐
 │          │──────────────────►│  Backend   │────────►│ Pipeline IA  │
 └──────────┘  (envoi audio)    │  Symfony   │◄────────│ FastAPI      │
                                └────────────┘ (JSON)  └──────────────┘
```

- Le **BLE** ne transporte que des réglages et un état : jamais d'audio (trop lent).
- L'**audio** part de l'insigne vers le backend en Wi-Fi, par morceaux, avec reprise.
- Le **backend** est la seule file d'attente (Symfony Messenger) ; le pipeline est un
  service sans état, appelé de façon synchrone.

---

## 1. Insigne → Backend : API « appareil »

### Authentification

Chaque appareil possède un **jeton** (créé dans l'interface web, affiché une seule fois).
Il est envoyé dans chaque requête :

```
Authorization: Bearer <jeton>
```

Réponse `401` si le jeton est absent, inconnu ou révoqué.

### 1.1 `GET /api/device/ping`

Vérifie le jeton, met à jour « vu pour la dernière fois » et donne l'heure à l'insigne
(qui n'a pas d'horloge sauvegardée : pas besoin de NTP).

Paramètres de requête facultatifs : `battery` (0–100), `fw` (version du firmware).

```http
GET /api/device/ping?battery=87&fw=1.0.0
→ 200 {"time": 1764600000, "device": "Insigne de Thierry"}
```

`time` est un horodatage Unix (secondes, UTC).

### 1.2 `PUT /api/device/recordings/{id}/chunk?offset=N`

Envoie un morceau d'audio. Le corps est du **PCM brut** : 16 bits signés, little-endian,
mono, 16 kHz (`Content-Type: application/octet-stream`).

- `{id}` : identifiant choisi par l'insigne, unique pour cet appareil.
  Format : `[A-Za-z0-9_-]{1,64}` (en pratique `<installation>-<numéro>`, ex. `a1b2c3d4-000042`).
- `offset` : position, en octets de PCM, du premier octet du morceau.

Le serveur n'ajoute le morceau que si `offset` est égal à la taille déjà reçue :

| Cas | Réponse |
|---|---|
| `offset` == taille reçue | `200 {"size": <nouvelle taille>}` |
| `offset` != taille reçue | `409 {"size": <taille reçue>}` — l'insigne reprend à cette position |
| enregistrement déjà finalisé | `409 {"size": <taille>, "complete": true}` — l'insigne passe à la finalisation |
| corps vide ou > 8 Mo | `400` / `413` |

Cette règle rend l'envoi **reprenable** et **idempotent** : après une coupure,
l'insigne renvoie simplement le morceau en cours ; au pire il reçoit un `409` qui lui
indique où reprendre.

### 1.3 `POST /api/device/recordings/{id}/complete`

Finalise l'enregistrement et le met en file de traitement.

```http
POST /api/device/recordings/a1b2c3d4-000042/complete
Content-Type: application/json

{"size": 1920000, "sample_rate": 16000, "started_at": 1764600000}
```

- `size` : taille totale attendue en octets de PCM. Si elle diffère de la taille
  reçue : `409 {"size": <taille reçue>}`.
- `started_at` : horodatage Unix du début, ou `null` si l'insigne ne connaissait pas l'heure.
- La durée est calculée par le serveur : `size / (sample_rate × 2)`.

Réponses : `201 {"status": "queued"}` la première fois, `200 {"status": "<statut>"}`
si l'enregistrement était déjà finalisé (appel idempotent). L'insigne **ne supprime
son fichier local qu'après un `200` ou `201`**.

### Stockage côté serveur

Le backend écrit directement un fichier **WAV** (en-tête de 44 octets réservé au premier
morceau, complété à la finalisation) : le fichier est lisible tel quel par le navigateur
et par le pipeline.

---

## 2. Backend → Pipeline IA

### Authentification

En-tête `X-Api-Key: <clé partagée>` (variable `PIPELINE_API_KEY` des deux côtés).

### 2.1 `GET /health`

`200 {"status": "ok"}` — sans authentification.

### 2.2 `POST /v1/process`

Requête `multipart/form-data` :

| Champ | Type | Rôle |
|---|---|---|
| `audio` | fichier | l'enregistrement (WAV) |
| `translate_to` | texte, facultatif | code langue ISO 639-1 (ex. `fr`). Si absent ou identique à la langue détectée : pas de traduction |

Réponse `200` (l'appel est **synchrone** et peut durer plusieurs minutes) :

```json
{
  "language": "en",
  "duration": 123.4,
  "segments": [
    {"start": 0.0, "end": 3.2, "speaker": "S1", "text": "Hello everyone."}
  ],
  "text": "Hello everyone. …",
  "title": "Réunion de lancement",
  "summary": "…",
  "translation": "Bonjour à tous. …",
  "translation_language": "fr"
}
```

- `speaker` vaut `null` si la diarisation est désactivée.
- `title`, `summary`, `translation` valent `null` si aucun fournisseur de LLM n'est
  configuré ou si l'audio ne contient pas de parole. La transcription seule reste utile.
- `translation_language` vaut `null` quand `translation` vaut `null`.

Erreurs : `401` (clé), `422` (fichier illisible), `502` (le fournisseur de LLM ou le
moteur de transcription a échoué — le backend réessaiera plus tard).

---

## 3. App mobile ↔ Insigne : BLE

Le BLE n'est actif qu'en **mode réglage** : automatiquement tant que l'insigne n'est pas
configuré, sinon après un appui long de 4 s sur l'insigne au repos. Il se coupe après
3 minutes sans connexion.

- Nom annoncé : `Skald-XXXX` (4 derniers caractères hexadécimaux de l'adresse MAC).
- Le lien est chiffré (appairage « Just Works »). L'écriture des réglages exige un lien chiffré.

### Service Skald

UUID du service : `5ca1d000-7b5e-4c6f-9a3d-2f1e8b6c0a11`

| Caractéristique | UUID | Accès | Contenu |
|---|---|---|---|
| État | `5ca1d001-7b5e-4c6f-9a3d-2f1e8b6c0a11` | lecture | JSON UTF-8 (voir ci-dessous) |
| Réglages | `5ca1d002-7b5e-4c6f-9a3d-2f1e8b6c0a11` | écriture (chiffrée) | JSON UTF-8 (voir ci-dessous) |
| Commande | `5ca1d003-7b5e-4c6f-9a3d-2f1e8b6c0a11` | écriture | texte ASCII |

### État (lecture)

L'app relit cette caractéristique toutes les 2 secondes (pas de notification :
plus simple, et suffisant pour un écran de réglage).

```json
{"state":"config","battery":87,"pending":2,"provisioned":true,"link":"ok","fw":"1.0.0"}
```

| Champ | Valeurs |
|---|---|
| `state` | `idle`, `recording`, `paused`, `syncing`, `config` |
| `battery` | 0–100 |
| `pending` | nombre d'enregistrements en attente d'envoi |
| `provisioned` | `true` si Wi-Fi + serveur + jeton sont enregistrés |
| `link` | résultat du dernier test de connexion : `unknown`, `testing`, `ok`, `wifi_fail` (Wi-Fi injoignable ou mot de passe faux), `server_fail` (serveur injoignable), `auth_fail` (jeton refusé) |
| `fw` | version du firmware |

### Réglages (écriture)

```json
{"ssid":"MaBox","pass":"motdepasse","url":"https://skald.example.org","token":"…"}
```

- Taille maximale : 500 octets (écriture longue BLE).
- `url` : adresse de base du backend, sans barre finale, en `http://` ou `https://`.
- À la réception, l'insigne enregistre les réglages puis **teste la connexion**
  (Wi-Fi + `GET /api/device/ping`). Le résultat apparaît dans le champ `link` de l'état.

### Commandes (écriture)

| Commande | Effet |
|---|---|
| `time=<epoch>` | règle l'horloge de l'insigne (envoyée par l'app à chaque connexion) |
| `sync` | quitte le mode réglage (le BLE se coupe) et lance l'envoi des enregistrements |
| `reset` | efface les réglages (Wi-Fi, serveur, jeton). Les enregistrements sont conservés |

---

## 4. Fichiers sur la carte microSD

### `/rec/NNNNNN.skr` — un fichier par enregistrement

En-tête de 32 octets, puis le PCM (16 bits signés little-endian, mono).

| Octets | Contenu |
|---|---|
| 0–3 | `SKR1` |
| 4 | drapeaux : bit 0 = PCM chiffré |
| 5–7 | réservés (0) |
| 8–11 | fréquence d'échantillonnage (uint32 LE) |
| 12–15 | début de l'enregistrement (epoch uint32 LE, 0 = inconnu) |
| 16–31 | nonce AES-CTR (16 octets ; les 4 derniers, le compteur, valent 0) |

Le PCM est chiffré en **AES-256-CTR** avec une clé propre à l'insigne, générée au premier
démarrage et conservée dans sa mémoire interne (NVS). Une carte microSD retirée de
l'insigne est donc illisible. L'insigne déchiffre à la volée pendant l'envoi ; le
transport est protégé par HTTPS.

### `/skald.json` — configuration sans app (facultatif)

Même contenu que la caractéristique BLE « Réglages ». S'il est présent au démarrage,
l'insigne l'enregistre dans sa mémoire interne puis **supprime le fichier**
(il contient le mot de passe Wi-Fi).
