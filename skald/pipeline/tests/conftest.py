"""Doublures partagées par les tests : aucun modèle n'est chargé, aucun appel réseau n'est fait."""

import io
import re
import wave

from skald_pipeline import prompts
from skald_pipeline.errors import EngineError
from skald_pipeline.llm import LLMProvider
from skald_pipeline.schemas import Segment
from skald_pipeline.transcription import Transcript


def make_wav(seconds: float = 2.0) -> bytes:
    """Fabrique un vrai fichier WAV (16 kHz, mono, 16 bits) rempli de silence."""
    buffer = io.BytesIO()
    with wave.open(buffer, "wb") as wav:
        wav.setnchannels(1)
        wav.setsampwidth(2)
        wav.setframerate(16000)
        wav.writeframes(b"\x00\x00" * int(16000 * seconds))
    return buffer.getvalue()


class FakeTranscriber:
    """Renvoie une transcription fixée d'avance, ou échoue si `error` est donné."""

    def __init__(self, language: str = "en", segments: list[Segment] | None = None, error: str = ""):
        self.language = language
        self.segments = segments or []
        self.error = error

    def transcribe(self, audio) -> Transcript:
        if self.error:
            raise EngineError(self.error)
        return Transcript(self.language, [segment.model_copy() for segment in self.segments])


class FakeDiarizer:
    """Renvoie des tours de parole fixés d'avance, ou échoue si `error` est donné."""

    def __init__(self, turns: list | None = None, error: str = ""):
        self.turns = turns or []
        self.error = error

    def diarize(self, audio) -> list:
        if self.error:
            raise EngineError(self.error)
        return self.turns


class FakeLLM(LLMProvider):
    """Répond de façon prévisible et note chaque appel sous la forme (consigne, langue, texte).

    La réponse vaut « CONSIGNE[langue](texte) », par exemple « TITLE[fr](…) ».
    """

    def __init__(self, error: str = ""):
        self.calls: list[tuple[str, str, str]] = []
        self.error = error

    def complete(self, system: str, user: str) -> str:
        if self.error:
            raise EngineError(self.error)
        language = re.search(r'code is "(\w+)"', system).group(1)
        names = ("SUMMARY", "PARTIAL_SUMMARY", "TITLE", "TRANSLATION")
        # La consigne reçue doit être exactement l'une de celles de prompts.py.
        name = next(n for n in names if system == getattr(prompts, n).format(language=language))
        self.calls.append((name, language, user))
        return f"{name}[{language}]({user})"
