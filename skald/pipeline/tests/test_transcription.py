"""Décodage de l'audio et adaptation de la sortie de faster-whisper (modèle simulé)."""

import io
from types import SimpleNamespace

import numpy as np
import pytest
from conftest import make_wav

from skald_pipeline import transcription
from skald_pipeline.errors import EngineError, UnreadableAudioError
from skald_pipeline.schemas import Segment
from skald_pipeline.transcription import WhisperTranscriber, load_audio


class FakeWhisperModel:
    """Remplace `faster_whisper.WhisperModel` : aucun modèle n'est téléchargé."""

    def __init__(self, model, device, compute_type):
        self.options = (model, device, compute_type)

    def transcribe(self, audio, vad_filter):
        assert vad_filter is True
        segments = [
            SimpleNamespace(start=0.0, end=3.1999999, text=" Bonjour à tous."),
            SimpleNamespace(start=3.2, end=3.5, text="  "),
            SimpleNamespace(start=3.5, end=6.004, text=" Commençons. "),
        ]
        return iter(segments), SimpleNamespace(language="fr")


def test_load_audio_decodes_to_mono_16_khz_samples():
    audio = load_audio(io.BytesIO(make_wav(seconds=1.5)))
    assert audio.dtype == np.float32
    assert audio.shape == (24000,)


# Une image PNG valide d'un pixel : un fichier lisible, mais sans piste audio.
PNG = bytes.fromhex(
    "89504e470d0a1a0a0000000d49484452000000010000000108060000001f15c489"
    "0000000d49444154789c6360000002000001e221bc330000000049454e44ae426082"
)


@pytest.mark.parametrize(
    "content", [b"", b"pas de l'audio", make_wav(seconds=1)[:30], make_wav(seconds=0), PNG]
)
def test_load_audio_refuses_unreadable_or_empty_files(content):
    with pytest.raises(UnreadableAudioError):
        load_audio(io.BytesIO(content))


def test_transcriber_cleans_whisper_segments(monkeypatch):
    monkeypatch.setattr(transcription, "WhisperModel", FakeWhisperModel)
    transcriber = WhisperTranscriber("tiny", "cpu", "int8")

    transcript = transcriber.transcribe(np.zeros(16000, dtype=np.float32))

    assert transcript.language == "fr"
    assert transcript.segments == [
        Segment(start=0.0, end=3.2, text="Bonjour à tous."),
        Segment(start=3.5, end=6.0, text="Commençons."),
    ]


def test_transcriber_failure_becomes_an_engine_error(monkeypatch):
    class BrokenModel(FakeWhisperModel):
        def transcribe(self, audio, vad_filter):
            raise RuntimeError("mémoire insuffisante")

    monkeypatch.setattr(transcription, "WhisperModel", BrokenModel)
    with pytest.raises(EngineError, match="mémoire insuffisante"):
        WhisperTranscriber("tiny", "cpu", "int8").transcribe(np.zeros(16000, dtype=np.float32))
