"""Lecture et vérification des variables d'environnement."""

import pytest

from skald_pipeline.config import ConfigError, Settings, load_settings

VARIABLES = (
    "PIPELINE_API_KEY", "WHISPER_MODEL", "WHISPER_DEVICE", "WHISPER_COMPUTE_TYPE",
    "HF_TOKEN", "DIARIZATION_MODEL", "LLM_PROVIDER", "LLM_MODEL", "LLM_API_KEY",
    "LLM_BASE_URL", "LLM_MAX_INPUT_CHARS", "LLM_TIMEOUT",
)  # fmt: skip


@pytest.fixture
def env(monkeypatch):
    """Part d'un environnement vide où seule la clé du service est définie."""
    for name in VARIABLES:
        monkeypatch.delenv(name, raising=False)
    monkeypatch.setenv("PIPELINE_API_KEY", "cle")
    return monkeypatch


def test_defaults(env):
    assert load_settings() == Settings(api_key="cle")
    assert load_settings().llm_provider == ""
    assert load_settings().hf_token == ""


def test_empty_variables_count_as_unset(env):
    env.setenv("WHISPER_MODEL", "  ")
    env.setenv("LLM_PROVIDER", "")
    env.setenv("LLM_MAX_INPUT_CHARS", "")
    assert load_settings() == Settings(api_key="cle")


def test_all_variables_are_read(env):
    env.setenv("WHISPER_MODEL", "tiny")
    env.setenv("WHISPER_DEVICE", "cpu")
    env.setenv("WHISPER_COMPUTE_TYPE", "float32")
    env.setenv("HF_TOKEN", "hf_xxx")
    env.setenv("DIARIZATION_MODEL", "pyannote/autre")
    env.setenv("LLM_PROVIDER", "Mistral")
    env.setenv("LLM_MODEL", "mistral-small-latest")
    env.setenv("LLM_API_KEY", "cle-llm")
    env.setenv("LLM_BASE_URL", "https://exemple.org/v1")
    env.setenv("LLM_MAX_INPUT_CHARS", "20000")
    env.setenv("LLM_TIMEOUT", "60")

    assert load_settings() == Settings(
        api_key="cle",
        whisper_model="tiny",
        whisper_device="cpu",
        whisper_compute_type="float32",
        hf_token="hf_xxx",
        diarization_model="pyannote/autre",
        llm_provider="mistral",
        llm_model="mistral-small-latest",
        llm_api_key="cle-llm",
        llm_base_url="https://exemple.org/v1",
        llm_max_input_chars=20000,
        llm_timeout=60.0,
    )


def test_service_key_is_required(env):
    env.delenv("PIPELINE_API_KEY")
    with pytest.raises(ConfigError, match="PIPELINE_API_KEY"):
        load_settings()


def test_unknown_provider_is_refused(env):
    env.setenv("LLM_PROVIDER", "skynet")
    env.setenv("LLM_MODEL", "t-800")
    with pytest.raises(ConfigError, match="LLM_PROVIDER"):
        load_settings()


def test_model_is_required_with_a_provider(env):
    env.setenv("LLM_PROVIDER", "ollama")
    with pytest.raises(ConfigError, match="LLM_MODEL"):
        load_settings()


def test_ollama_needs_no_key(env):
    env.setenv("LLM_PROVIDER", "ollama")
    env.setenv("LLM_MODEL", "mistral")
    assert load_settings().llm_provider == "ollama"


@pytest.mark.parametrize("provider", ["mistral", "openai", "gemini", "claude"])
def test_hosted_providers_need_a_key(env, provider):
    env.setenv("LLM_PROVIDER", provider)
    env.setenv("LLM_MODEL", "un-modele")
    with pytest.raises(ConfigError, match="LLM_API_KEY"):
        load_settings()


@pytest.mark.parametrize(("name", "value"), [("LLM_MAX_INPUT_CHARS", "beaucoup"), ("LLM_MAX_INPUT_CHARS", "10"), ("LLM_TIMEOUT", "0")])
def test_invalid_numbers_are_refused(env, name, value):
    env.setenv(name, value)
    with pytest.raises(ConfigError, match=name):
        load_settings()
