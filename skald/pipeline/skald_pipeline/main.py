"""Point d'entrée du service : uvicorn skald_pipeline.main:app

Les modèles sont chargés ici, une fois, au démarrage : le service ne répond à
/health que lorsqu'il est prêt, et une configuration invalide l'empêche de démarrer.
"""

import logging

from .app import build_app
from .config import load_settings
from .diarization import PyannoteDiarizer
from .llm import build_provider
from .transcription import WhisperTranscriber

# Journal : les avertissements des bibliothèques, et les messages d'information du pipeline.
logging.basicConfig(format="%(asctime)s %(levelname)s %(name)s : %(message)s")
logger = logging.getLogger("skald.pipeline")
logger.setLevel(logging.INFO)

settings = load_settings()

logger.info("Chargement du modèle Whisper « %s »…", settings.whisper_model)
transcriber = WhisperTranscriber(
    settings.whisper_model, settings.whisper_device, settings.whisper_compute_type
)

# La diarisation n'est activée que si un jeton Hugging Face est fourni.
diarizer = None
if settings.hf_token:
    logger.info("Chargement du modèle de diarisation « %s »…", settings.diarization_model)
    diarizer = PyannoteDiarizer(
        settings.hf_token, settings.diarization_model, settings.whisper_device
    )

llm = build_provider(settings)

logger.info(
    "Prêt. Diarisation : %s. LLM : %s.",
    "activée" if diarizer else "désactivée",
    f"{settings.llm_provider} ({settings.llm_model})" if llm else "aucun",
)

app = build_app(settings, transcriber, diarizer, llm)
