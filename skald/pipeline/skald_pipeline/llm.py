"""Fournisseurs de LLM : une petite interface et deux implémentations en REST direct.

- `OpenAICompatibleProvider` parle l'API « chat completions » d'OpenAI, que proposent
  aussi Ollama, Mistral et Gemini ;
- `AnthropicProvider` parle l'API Messages de Claude.
"""

from abc import ABC, abstractmethod

import httpx

from .config import Settings
from .errors import EngineError

# Adresse de base de chaque fournisseur (surchargée par LLM_BASE_URL).
# Elle s'arrête au numéro de version : le chemin de l'appel y est ajouté.
BASE_URLS = {
    "ollama": "http://localhost:11434/v1",
    "mistral": "https://api.mistral.ai/v1",
    "openai": "https://api.openai.com/v1",
    "gemini": "https://generativelanguage.googleapis.com/v1beta/openai",
    "claude": "https://api.anthropic.com/v1",
}

# Version de l'API Anthropic. Elle n'accepte plus les réglages d'échantillonnage
# (temperature, top_p, top_k) : on n'en envoie donc à aucun fournisseur.
ANTHROPIC_VERSION = "2026-10-21"

# Plafond de longueur d'une réponse de Claude (paramètre obligatoire de l'API Messages).
# Large pour un résumé ou la traduction d'un morceau ; sans effet sur le coût tant
# qu'il n'est pas atteint.
ANTHROPIC_MAX_TOKENS = 16000


class LLMProvider(ABC):
    """Tout ce que le pipeline demande à un LLM : répondre à une consigne."""

    @abstractmethod
    def complete(self, system: str, user: str) -> str:
        """Renvoie la réponse du modèle au texte `user`, en suivant la consigne `system`.

        La réponse n'est jamais vide. Lève `EngineError` si le fournisseur échoue.
        """


class OpenAICompatibleProvider(LLMProvider):
    def __init__(self, base_url: str, api_key: str, model: str, timeout: float, transport=None):
        self.url = base_url.rstrip("/") + "/chat/completions"
        self.model = model
        # Ollama n'a pas besoin de clé : l'en-tête n'est envoyé que s'il y en a une.
        headers = {"Authorization": f"Bearer {api_key}"} if api_key else {}
        self._client = httpx.Client(headers=headers, timeout=timeout, transport=transport)

    def complete(self, system: str, user: str) -> str:
        data = _post_json(
            self._client,
            self.url,
            {
                "model": self.model,
                "messages": [
                    {"role": "system", "content": system},
                    {"role": "user", "content": user},
                ],
            },
        )
        try:
            choice = data["choices"][0]
            text = choice["message"]["content"]
            truncated = choice.get("finish_reason") == "length"
        except (KeyError, IndexError, TypeError, AttributeError):
            raise EngineError("Réponse inattendue du fournisseur de LLM.") from None
        return _checked_text(text, truncated)


class AnthropicProvider(LLMProvider):
    def __init__(self, base_url: str, api_key: str, model: str, timeout: float, transport=None):
        self.url = base_url.rstrip("/") + "/messages"
        self.model = model
        headers = {"x-api-key": api_key, "anthropic-version": ANTHROPIC_VERSION}
        self._client = httpx.Client(headers=headers, timeout=timeout, transport=transport)

    def complete(self, system: str, user: str) -> str:
        data = _post_json(
            self._client,
            self.url,
            {
                "model": self.model,
                "max_tokens": ANTHROPIC_MAX_TOKENS,
                "system": system,
                "messages": [{"role": "user", "content": user}],
            },
        )
        try:
            stop_reason = data["stop_reason"]
            # La réponse est une liste de blocs ; seuls les blocs de texte nous intéressent
            # (les modèles récents y ajoutent des blocs de réflexion).
            text = "".join(block["text"] for block in data["content"] if block["type"] == "text")
        except (KeyError, TypeError):
            raise EngineError("Réponse inattendue du fournisseur de LLM.") from None
        if stop_reason == "refusal":
            raise EngineError("Claude a refusé de traiter cette demande.")
        return _checked_text(text, truncated=stop_reason == "max_tokens")


def build_provider(settings: Settings) -> LLMProvider | None:
    """Construit le fournisseur choisi par LLM_PROVIDER, ou `None` s'il n'y en a pas."""
    if not settings.llm_provider:
        return None
    provider_class = AnthropicProvider if settings.llm_provider == "claude" else OpenAICompatibleProvider
    return provider_class(
        base_url=settings.llm_base_url or BASE_URLS[settings.llm_provider],
        api_key=settings.llm_api_key,
        model=settings.llm_model,
        timeout=settings.llm_timeout,
    )


def _post_json(client: httpx.Client, url: str, body: dict) -> dict:
    """Envoie `body` en JSON et renvoie la réponse décodée ; toute anomalie devient `EngineError`."""
    try:
        response = client.post(url, json=body)
    except httpx.HTTPError as error:
        raise EngineError(f"Le fournisseur de LLM est injoignable : {error!r}") from error
    if response.status_code != 200:
        raise EngineError(
            f"Le fournisseur de LLM a répondu {response.status_code} : {response.text[:500]}"
        )
    try:
        return response.json()
    except ValueError:
        raise EngineError("Le fournisseur de LLM a renvoyé une réponse qui n'est pas du JSON.") from None


def _checked_text(text: str | None, truncated: bool) -> str:
    """Refuse une réponse tronquée ou vide plutôt que de livrer un résultat incomplet."""
    if truncated:
        raise EngineError(
            "La réponse du LLM a été tronquée (limite de longueur atteinte). "
            "Essayez de réduire LLM_MAX_INPUT_CHARS."
        )
    if not isinstance(text, str) or not text.strip():
        raise EngineError("Le fournisseur de LLM a renvoyé une réponse vide.")
    return text.strip()
