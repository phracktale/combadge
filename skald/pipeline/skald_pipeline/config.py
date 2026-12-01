"""Configuration du service, lue une seule fois dans les variables d'environnement.

La liste commentée des variables se trouve dans `.env.example`.
"""

import os
from dataclasses import dataclass

LLM_PROVIDERS = ("ollama", "mistral", "openai", "gemini", "claude")


class ConfigError(Exception):
    """La configuration est incomplète ou incohérente : le service refuse de démarrer."""


@dataclass(frozen=True)
class Settings:
    api_key: str = ""

    whisper_model: str = "small"
    whisper_device: str = "auto"
    whisper_compute_type: str = "int8"

    hf_token: str = ""
    diarization_model: str = "pyannote/speaker-diarization-community-1"

    llm_provider: str = ""
    llm_model: str = ""
    llm_api_key: str = ""
    llm_base_url: str = ""
    llm_max_input_chars: int = 4000
    llm_timeout: float = 300.0


def load_settings() -> Settings:
    """Lit les variables d'environnement et vérifie leur cohérence."""
    defaults = Settings()

    def read(name: str, default: str = "") -> str:
        return os.environ.get(name, "").strip() or default

    settings = Settings(
        api_key=read("PIPELINE_API_KEY"),
        whisper_model=read("WHISPER_MODEL", defaults.whisper_model),
        whisper_device=read("WHISPER_DEVICE", defaults.whisper_device),
        whisper_compute_type=read("WHISPER_COMPUTE_TYPE", defaults.whisper_compute_type),
        hf_token=read("HF_TOKEN"),
        diarization_model=read("DIARIZATION_MODEL", defaults.diarization_model),
        llm_provider=read("LLM_PROVIDER").lower(),
        llm_model=read("LLM_MODEL"),
        llm_api_key=read("LLM_API_KEY"),
        llm_base_url=read("LLM_BASE_URL"),
        llm_max_input_chars=_read_number("LLM_MAX_INPUT_CHARS", defaults.llm_max_input_chars, int),
        llm_timeout=_read_number("LLM_TIMEOUT", defaults.llm_timeout, float),
    )
    check_settings(settings)
    return settings


def check_settings(settings: Settings) -> None:
    """Lève `ConfigError` avec un message clair si un réglage manque ou est incohérent."""
    if not settings.api_key:
        raise ConfigError("PIPELINE_API_KEY est obligatoire (clé partagée avec le backend).")
    if settings.llm_max_input_chars < 500:
        raise ConfigError("LLM_MAX_INPUT_CHARS doit valoir au moins 500.")
    if settings.llm_timeout <= 0:
        raise ConfigError("LLM_TIMEOUT doit être supérieur à zéro.")

    if not settings.llm_provider:
        return
    if settings.llm_provider not in LLM_PROVIDERS:
        raise ConfigError(
            f"LLM_PROVIDER inconnu : « {settings.llm_provider} ». "
            f"Valeurs possibles : {', '.join(LLM_PROVIDERS)}, ou vide pour se passer de LLM."
        )
    if not settings.llm_model:
        raise ConfigError("LLM_MODEL est obligatoire dès que LLM_PROVIDER est défini.")
    if settings.llm_provider != "ollama" and not settings.llm_api_key:
        raise ConfigError(f"LLM_API_KEY est obligatoire pour le fournisseur « {settings.llm_provider} ».")


def _read_number(name: str, default, convert):
    raw = os.environ.get(name, "").strip()
    if not raw:
        return default
    try:
        return convert(raw)
    except ValueError:
        raise ConfigError(f"{name} doit être un nombre (reçu : « {raw} »).") from None
