"""L'application HTTP : le contrat de docs/protocole.md, section 2."""

import logging
import re
import secrets
import threading
import time
from typing import Annotated

from fastapi import Depends, FastAPI, Form, Header, HTTPException, UploadFile

from .config import Settings
from .errors import EngineError, UnreadableAudioError
from .llm import LLMProvider
from .pipeline import process
from .schemas import ProcessResult
from .transcription import load_audio

logger = logging.getLogger("skald.pipeline")

# Code de langue : deux lettres (ISO 639-1), ou trois pour les rares langues que
# Whisper désigne ainsi (« yue », « haw »).
LANGUAGE_CODE = re.compile(r"[a-z]{2,3}")


def build_app(settings: Settings, transcriber, diarizer, llm: LLMProvider | None) -> FastAPI:
    """Assemble l'application autour de moteurs déjà chargés.

    `diarizer` et `llm` valent `None` quand ils ne sont pas configurés.
    """
    # Seules les deux routes du protocole sont exposées : pas de documentation interactive.
    app = FastAPI(title="Skald — pipeline IA", docs_url=None, redoc_url=None, openapi_url=None)

    # Un seul enregistrement est traité à la fois, pour ne pas saturer la mémoire.
    # Les requêtes suivantes attendent leur tour.
    lock = threading.Lock()

    def check_api_key(x_api_key: Annotated[str | None, Header()] = None) -> None:
        expected = settings.api_key.encode()
        if x_api_key is None or not secrets.compare_digest(x_api_key.encode(), expected):
            raise HTTPException(status_code=401, detail="Clé d'API absente ou invalide.")

    @app.get("/health")
    def health() -> dict:
        return {"status": "ok"}

    # La fonction n'est pas « async » : FastAPI l'exécute dans un fil à part, et
    # /health continue de répondre pendant un long traitement.
    @app.post("/v1/process", dependencies=[Depends(check_api_key)])
    def process_recording(
        audio: UploadFile,
        translate_to: Annotated[str | None, Form()] = None,
    ) -> ProcessResult:
        translate_to = (translate_to or "").strip().lower() or None
        if translate_to and not LANGUAGE_CODE.fullmatch(translate_to):
            raise HTTPException(
                status_code=422,
                detail="translate_to doit être un code de langue ISO 639-1 (ex. « fr »).",
            )

        with lock:
            started = time.monotonic()
            try:
                samples = load_audio(audio.file)
                result = process(
                    samples, translate_to, transcriber, diarizer, llm, settings.llm_max_input_chars
                )
            except UnreadableAudioError as error:
                raise HTTPException(status_code=422, detail=str(error)) from error
            except EngineError as error:
                logger.error("Échec du traitement : %s", error)
                raise HTTPException(status_code=502, detail=str(error)) from error

        # Le journal ne contient jamais le contenu des enregistrements.
        logger.info(
            "Enregistrement de %.0f s traité en %.1f s (langue : %s, segments : %d).",
            result.duration,
            time.monotonic() - started,
            result.language,
            len(result.segments),
        )
        return result

    return app
