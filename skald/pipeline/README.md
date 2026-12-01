# Skald — pipeline IA

Service qui transforme un enregistrement audio en **transcription**, **locuteurs**,
**titre**, **résumé** et **traduction**. Le backend Symfony de Skald l'appelle pour chaque
enregistrement reçu de l'insigne.

```
 Backend Symfony ──POST /v1/process (WAV)──► Pipeline IA ──► faster-whisper   (transcription)
                 ◄────────── JSON ──────────             ──► pyannote.audio   (locuteurs, facultatif)
                                                         ──► LLM de votre choix (titre, résumé, traduction)
```

Le contrat HTTP est décrit dans [`../docs/protocole.md`](../docs/protocole.md), section 2.
Ce service l'implémente à la lettre.

## Principes

- **Aucun fournisseur d'IA imposé.** Ollama, Mistral, OpenAI, Gemini ou Claude : une
  variable d'environnement suffit pour en changer. Sans LLM, la transcription seule est renvoyée.
- **Tout peut rester chez vous.** La transcription et la diarisation tournent sur votre
  machine. Avec Ollama, le résumé et la traduction aussi : rien ne sort.
  Avec un fournisseur hébergé, le texte de la transcription lui est envoyé (jamais l'audio).
- **Sans état.** Pas de base de données, pas de file d'attente : le backend (Symfony
  Messenger) gère l'attente et les reprises. Aucun enregistrement n'est conservé après la
  réponse, et le journal ne contient jamais leur contenu.
- **Un enregistrement à la fois.** Les requêtes simultanées attendent leur tour, pour ne
  pas saturer la mémoire.
- **Aucune télémétrie.** Celle de pyannote.audio, active par défaut, est coupée par le service.

## Installation

Il faut [uv](https://docs.astral.sh/uv/) ; il installe lui-même Python (3.12 ou plus récent)
et les dépendances.

```bash
cd skald/pipeline
uv sync                        # transcription + LLM
uv sync --extra diarization    # … avec la diarisation (installe PyTorch, plusieurs Go)
```

FFmpeg n'a pas besoin d'être installé : le décodage audio est fourni par la bibliothèque PyAV.

## Configuration

Tout se règle par variables d'environnement. Le fichier [`.env.example`](.env.example)
les présente toutes, avec un exemple par fournisseur :

```bash
cp .env.example .env
```

| Variable | Rôle | Défaut |
|---|---|---|
| `PIPELINE_API_KEY` | Clé partagée avec le backend (en-tête `X-Api-Key`). **Obligatoire.** | — |
| `WHISPER_MODEL` | Modèle Whisper : `tiny`, `base`, `small`, `medium`, `large-v3`… | `small` |
| `WHISPER_DEVICE` | `auto`, `cpu` ou `cuda` | `auto` |
| `WHISPER_COMPUTE_TYPE` | `int8` (CPU), `float16` (GPU), `float32` | `int8` |
| `HF_TOKEN` | Jeton Hugging Face. S'il est défini, la diarisation est activée. | vide |
| `DIARIZATION_MODEL` | Modèle pyannote | `pyannote/speaker-diarization-community-1` |
| `LLM_PROVIDER` | `ollama`, `mistral`, `openai`, `gemini`, `claude`, ou vide (pas de LLM) | vide |
| `LLM_MODEL` | Nom du modèle. **Obligatoire** dès qu'un fournisseur est choisi. | — |
| `LLM_API_KEY` | Clé d'API du fournisseur (inutile pour Ollama) | vide |
| `LLM_BASE_URL` | Remplace l'adresse de base du fournisseur | selon le fournisseur |
| `LLM_MAX_INPUT_CHARS` | Taille maximale d'un morceau de texte envoyé au LLM | `4000` |
| `LLM_TIMEOUT` | Délai maximal d'une réponse du LLM, en secondes | `300` |

Une configuration incomplète (clé absente, fournisseur sans modèle…) empêche le service
de démarrer, avec un message qui dit quoi corriger.

### Fournisseurs de LLM

Il n'y a aucun modèle par défaut : vous choisissez. Les noms ci-dessous sont des exemples
relevés dans la documentation de chaque fournisseur le 1er décembre 2026 ; ils changent souvent.

**Ollama** (local, sans clé) — adresse par défaut `http://localhost:11434/v1`

```bash
LLM_PROVIDER=ollama
LLM_MODEL=mistral-small        # téléchargé au préalable : ollama pull mistral-small
```

**Mistral** — `https://api.mistral.ai/v1`

```bash
LLM_PROVIDER=mistral
LLM_MODEL=mistral-small-latest
LLM_API_KEY=...
```

**OpenAI** — `https://api.openai.com/v1`

```bash
LLM_PROVIDER=openai
LLM_MODEL=gpt-6-luna
LLM_API_KEY=sk-...
```

**Gemini** — `https://generativelanguage.googleapis.com/v1beta/openai`

```bash
LLM_PROVIDER=gemini
LLM_MODEL=gemini-3.8-flash
LLM_API_KEY=...
```

**Claude** — `https://api.anthropic.com/v1`

```bash
LLM_PROVIDER=claude
LLM_MODEL=claude-opus-5-5      # ou claude-sonnet-5-5, claude-haiku-5-5 (moins chers)
LLM_API_KEY=sk-ant-...
```

**Autre service compatible OpenAI** (LM Studio, vLLM, llama.cpp…) : choisissez `openai`
et donnez son adresse avec `LLM_BASE_URL`.

### Textes longs et petits modèles

Un texte plus long que `LLM_MAX_INPUT_CHARS` est traité par morceaux : chaque morceau
est résumé, puis les résumés partiels sont fusionnés. La traduction se fait elle aussi
morceau par morceau.

La valeur par défaut (4000 caractères) convient à un petit modèle local. Ollama limite par
défaut le contexte à 4000 tokens sur les machines de moins de 24 Gio de mémoire vidéo, et
tronque sans prévenir ce qui dépasse ; cette limite se règle avec `OLLAMA_CONTEXT_LENGTH`.
Avec un modèle à grande fenêtre de contexte, montez `LLM_MAX_INPUT_CHARS` à 50000 ou plus :
il y aura moins d'appels, et le résumé sera meilleur.

## Lancement

```bash
uv run --env-file .env uvicorn skald_pipeline.main:app --host 127.0.0.1 --port 8000
```

Lancez un seul processus (pas d'option `--workers`) : chaque processus chargerait sa propre
copie des modèles, et le verrou « un enregistrement à la fois » ne vaut que dans un processus.

Au premier démarrage, le modèle Whisper est téléchargé depuis huggingface.co (dans
`~/.cache/huggingface`, ou dans le dossier désigné par `HF_HOME`). Une fois les modèles
en cache, `HF_HUB_OFFLINE=1` garantit qu'aucune connexion n'est tentée.

Vérification :

```bash
curl http://127.0.0.1:8000/health
# {"status":"ok"}

curl -H "X-Api-Key: $PIPELINE_API_KEY" \
     -F "audio=@enregistrement.wav" -F "translate_to=fr" \
     http://127.0.0.1:8000/v1/process
```

L'appel est synchrone et peut durer plusieurs minutes. Les réponses et les codes d'erreur
sont ceux du protocole :

| Code | Signification |
|---|---|
| `200` | Résultat complet (voir le protocole) |
| `401` | Clé `X-Api-Key` absente ou invalide |
| `422` | Fichier absent, vide ou illisible ; `translate_to` invalide |
| `502` | La transcription, la diarisation ou le fournisseur de LLM a échoué : à réessayer plus tard |

Sans fournisseur de LLM, ou si l'audio ne contient pas de parole, `title`, `summary` et
`translation` valent `null`. Le résumé et le titre sont rédigés dans la langue `translate_to`
si elle est fournie, sinon dans la langue détectée.

## Diarisation

La diarisation attribue un locuteur (`S1`, `S2`…) à chaque segment : celui qui parle le
plus longtemps pendant le segment. Elle est facultative. Pour l'activer :

1. installez l'extra : `uv sync --extra diarization` ;
2. acceptez les conditions d'utilisation du modèle
   [`pyannote/speaker-diarization-community-1`](https://huggingface.co/pyannote/speaker-diarization-community-1)
   sur huggingface.co ;
3. créez un jeton d'accès Hugging Face et placez-le dans `HF_TOKEN`.

Sans `HF_TOKEN`, la diarisation est désactivée et `speaker` vaut `null`.

## Docker

Le [`Dockerfile`](Dockerfile) construit une image CPU :

```bash
docker build -t skald-pipeline .
docker run --rm -p 8000:8000 --env-file .env -v skald-models:/models skald-pipeline
```

Les modèles sont conservés dans le volume `/models`. Depuis un conteneur, Ollama n'est pas
sur `localhost` : indiquez son adresse avec `LLM_BASE_URL`
(par exemple `http://host.docker.internal:11434/v1`).

## Tests

```bash
uv run pytest
```

Les tests utilisent des doublures (faux moteur de transcription, faux LLM, transport HTTP
simulé) : ils ne téléchargent aucun modèle et n'appellent aucun service.

## Besoins matériels (indicatifs)

La transcription est l'étape la plus lourde. Le service garde le modèle en mémoire et
décode l'enregistrement entier en mémoire (quelques centaines de Mo par heure d'audio).

Mesures faites sur ce service (4 cœurs virtuels, sans GPU, `int8`, 4 min 48 s de parole en anglais) :

| `WHISPER_MODEL` | Durée de transcription | Vitesse | Mémoire maximale |
|---|---|---|---|
| `tiny` | 18 s | 16 × le temps réel | 0,5 Go |
| `base` | 22 s | 13 × le temps réel | 0,6 Go |
| `small` | 64 s | 4,5 × le temps réel | 1,3 Go |

Repères :

- **CPU seul** : `small` en `int8` est un bon compromis ; comptez 4 cœurs et 2 Go de mémoire
  libre. À la vitesse mesurée ci-dessus, une heure d'enregistrement demande environ un quart
  d'heure. `tiny` et `base` conviennent à une machine modeste, avec plus d'erreurs. Les modèles `medium` et `large-v3` n'ont pas
  été mesurés ici : ils sont nettement plus lents sur CPU.
- **GPU** : avec une carte NVIDIA, `WHISPER_MODEL=large-v3`, `WHISPER_DEVICE=cuda` et
  `WHISPER_COMPUTE_TYPE=float16`. Le README de faster-whisper indique environ 4,5 Go de
  mémoire vidéo et 1 minute pour 13 minutes d'audio (modèle large-v2, RTX 3070 Ti), et
  précise les bibliothèques NVIDIA à installer. Non essayé ici, faute de GPU.
- **Diarisation** : non mesurée ici (elle demande un jeton Hugging Face). Elle fonctionne
  sur CPU mais profite beaucoup d'un GPU, et ajoute PyTorch à l'installation
  (environ 3 Go à télécharger, 6 Go sur le disque).
- **LLM** : rien à prévoir ici pour un fournisseur hébergé. Pour Ollama, les besoins sont
  ceux du modèle choisi.

## Organisation du code

| Fichier | Rôle |
|---|---|
| `skald_pipeline/main.py` | Point d'entrée : lit la configuration, charge les modèles |
| `skald_pipeline/app.py` | Les deux routes HTTP, la clé d'API, les codes d'erreur, le verrou |
| `skald_pipeline/pipeline.py` | L'enchaînement des étapes |
| `skald_pipeline/transcription.py` | Décodage audio et faster-whisper |
| `skald_pipeline/diarization.py` | pyannote.audio et attribution des locuteurs |
| `skald_pipeline/llm.py` | Interface `LLMProvider` et ses deux implémentations |
| `skald_pipeline/llm_tasks.py` | Découpage en morceaux, résumé, titre, traduction |
| `skald_pipeline/prompts.py` | Les consignes données au LLM, en clair |
| `skald_pipeline/config.py` | Variables d'environnement |
| `skald_pipeline/schemas.py` | Forme de la réponse |
| `skald_pipeline/errors.py` | Les deux familles d'erreurs (422 et 502) |

Pour ajuster le ton ou la longueur des résumés, modifiez `prompts.py` : rien d'autre n'est à toucher.

## Limites connues

- Les consignes de `prompts.py` sont rédigées en anglais (mieux suivi par les petits
  modèles) ; la langue de la réponse est imposée dans la consigne.
- Sur un enregistrement sans parole, la langue renvoyée n'a pas de sens (Whisper en
  devine une malgré tout).
- Une réponse du LLM tronquée ou vide est traitée comme un échec (`502`) plutôt que
  livrée incomplète.
- Avec la diarisation, un segment qu'aucun tour de parole ne recouvre garde `speaker: null`.
