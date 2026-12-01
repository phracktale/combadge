"""Fournisseurs de LLM, face à un transport HTTP simulé (aucun appel réseau)."""

import json

import httpx
import pytest

from skald_pipeline.config import Settings
from skald_pipeline.errors import EngineError
from skald_pipeline.llm import AnthropicProvider, OpenAICompatibleProvider, build_provider


def openai_provider(handler, api_key: str = "cle-secrete") -> OpenAICompatibleProvider:
    return OpenAICompatibleProvider(
        base_url="https://api.mistral.ai/v1",
        api_key=api_key,
        model="mistral-small-latest",
        timeout=5,
        transport=httpx.MockTransport(handler),
    )


def anthropic_provider(handler) -> AnthropicProvider:
    return AnthropicProvider(
        base_url="https://api.anthropic.com/v1",
        api_key="cle-secrete",
        model="claude-opus-5-5",
        timeout=5,
        transport=httpx.MockTransport(handler),
    )


def openai_answer(content, finish_reason: str = "stop") -> httpx.Response:
    choice = {"index": 0, "message": {"role": "assistant", "content": content}, "finish_reason": finish_reason}
    return httpx.Response(200, json={"choices": [choice]})


def anthropic_answer(content: list, stop_reason: str = "end_turn") -> httpx.Response:
    return httpx.Response(200, json={"type": "message", "content": content, "stop_reason": stop_reason})


# --- API « chat completions » compatible OpenAI ---------------------------------


def test_openai_compatible_request_and_answer():
    requests = []

    def handler(request: httpx.Request) -> httpx.Response:
        requests.append(request)
        return openai_answer("  Bonjour.\n")

    answer = openai_provider(handler).complete("Consigne", "Texte")

    assert answer == "Bonjour."
    (request,) = requests
    assert request.method == "POST"
    assert request.url == "https://api.mistral.ai/v1/chat/completions"
    assert request.headers["Authorization"] == "Bearer cle-secrete"
    assert request.headers["Content-Type"] == "application/json"
    assert json.loads(request.content) == {
        "model": "mistral-small-latest",
        "messages": [
            {"role": "system", "content": "Consigne"},
            {"role": "user", "content": "Texte"},
        ],
    }


def test_openai_compatible_sends_no_authorization_without_key():
    def handler(request: httpx.Request) -> httpx.Response:
        assert "Authorization" not in request.headers
        return openai_answer("ok")

    assert openai_provider(handler, api_key="").complete("s", "u") == "ok"


@pytest.mark.parametrize(
    "response",
    [
        httpx.Response(500, text="Internal Server Error"),
        httpx.Response(401, json={"error": {"message": "Invalid API key"}}),
        httpx.Response(200, text="<html>ceci n'est pas du JSON</html>"),
        httpx.Response(200, json={"choices": []}),
        httpx.Response(200, json={"unexpected": True}),
        httpx.Response(200, json=["unexpected"]),
        openai_answer(None),
        openai_answer("   "),
        openai_answer("Début de réponse", finish_reason="length"),
    ],
)
def test_openai_compatible_failures_become_engine_errors(response):
    with pytest.raises(EngineError):
        openai_provider(lambda request: response).complete("s", "u")


@pytest.mark.parametrize("error", [httpx.ConnectError("connexion refusée"), httpx.ReadTimeout("délai dépassé")])
def test_network_failures_become_engine_errors(error):
    def handler(request: httpx.Request) -> httpx.Response:
        raise error

    with pytest.raises(EngineError):
        openai_provider(handler).complete("s", "u")
    with pytest.raises(EngineError):
        anthropic_provider(handler).complete("s", "u")


def test_error_message_carries_status_and_body():
    response = httpx.Response(429, text="Rate limit exceeded")
    with pytest.raises(EngineError, match="429.*Rate limit exceeded"):
        openai_provider(lambda request: response).complete("s", "u")


# --- API Messages d'Anthropic -----------------------------------------------------


def test_anthropic_request_and_answer():
    requests = []

    def handler(request: httpx.Request) -> httpx.Response:
        requests.append(request)
        # Les modèles récents renvoient un bloc de réflexion avant le texte.
        return anthropic_answer(
            [
                {"type": "thinking", "thinking": "", "signature": "…"},
                {"type": "text", "text": "Bonjour."},
            ]
        )

    answer = anthropic_provider(handler).complete("Consigne", "Texte")

    assert answer == "Bonjour."
    (request,) = requests
    assert request.method == "POST"
    assert request.url == "https://api.anthropic.com/v1/messages"
    assert request.headers["x-api-key"] == "cle-secrete"
    assert request.headers["anthropic-version"] == "2026-10-21"
    assert request.headers["Content-Type"] == "application/json"
    assert "Authorization" not in request.headers
    assert json.loads(request.content) == {
        "model": "claude-opus-5-5",
        "max_tokens": 16000,
        "system": "Consigne",
        "messages": [{"role": "user", "content": "Texte"}],
    }


@pytest.mark.parametrize(
    "response",
    [
        httpx.Response(529, json={"type": "error", "error": {"type": "overloaded_error", "message": "Overloaded"}}),
        httpx.Response(401, json={"type": "error", "error": {"type": "authentication_error", "message": "…"}}),
        httpx.Response(200, json={"type": "message"}),
        anthropic_answer([]),
        anthropic_answer([{"type": "thinking", "thinking": "", "signature": "…"}]),
        anthropic_answer([], stop_reason="refusal"),
        anthropic_answer([{"type": "text", "text": "Début de réponse"}], stop_reason="max_tokens"),
    ],
)
def test_anthropic_failures_become_engine_errors(response):
    with pytest.raises(EngineError):
        anthropic_provider(lambda request: response).complete("s", "u")


# --- Choix du fournisseur -----------------------------------------------------------


def test_no_provider_configured():
    assert build_provider(Settings(api_key="k")) is None


@pytest.mark.parametrize(
    ("provider", "url"),
    [
        ("ollama", "http://localhost:11434/v1/chat/completions"),
        ("mistral", "https://api.mistral.ai/v1/chat/completions"),
        ("openai", "https://api.openai.com/v1/chat/completions"),
        ("gemini", "https://generativelanguage.googleapis.com/v1beta/openai/chat/completions"),
    ],
)
def test_openai_compatible_presets(provider, url):
    llm = build_provider(Settings(api_key="k", llm_provider=provider, llm_model="m", llm_api_key="c"))
    assert isinstance(llm, OpenAICompatibleProvider)
    assert llm.url == url
    assert llm.model == "m"


def test_claude_preset():
    llm = build_provider(Settings(api_key="k", llm_provider="claude", llm_model="m", llm_api_key="c"))
    assert isinstance(llm, AnthropicProvider)
    assert llm.url == "https://api.anthropic.com/v1/messages"
    assert llm.model == "m"


def test_base_url_can_be_overridden():
    settings = Settings(api_key="k", llm_provider="ollama", llm_model="m", llm_base_url="http://ollama:11434/v1/")
    assert build_provider(settings).url == "http://ollama:11434/v1/chat/completions"
