"""Décodage de l'audio et transcription avec faster-whisper."""

from dataclasses import dataclass
from typing import BinaryIO

import av
import numpy as np
from faster_whisper import WhisperModel, decode_audio

from .errors import EngineError, UnreadableAudioError
from .schemas import Segment

# Fréquence attendue par Whisper et par pyannote : l'audio est rééchantillonné au décodage.
SAMPLE_RATE = 16000


@dataclass
class Transcript:
    language: str
    segments: list[Segment]


def load_audio(file: BinaryIO) -> np.ndarray:
    """Décode un fichier audio en échantillons mono à 16 kHz (nombres flottants)."""
    try:
        audio = decode_audio(file, sampling_rate=SAMPLE_RATE)
    except av.error.FFmpegError as error:
        # Format inconnu, fichier tronqué, données invalides…
        raise UnreadableAudioError(f"Fichier audio illisible : {error}") from error
    except IndexError as error:
        # Le fichier est lisible (image, vidéo muette…) mais n'a pas de piste audio.
        raise UnreadableAudioError("Le fichier ne contient pas de piste audio.") from error
    if audio.size == 0:
        raise UnreadableAudioError("Le fichier audio est vide.")
    return audio


class WhisperTranscriber:
    """Charge le modèle Whisper une fois au démarrage, puis transcrit à la demande."""

    def __init__(self, model: str, device: str, compute_type: str):
        self._model = WhisperModel(model, device=device, compute_type=compute_type)

    def transcribe(self, audio: np.ndarray) -> Transcript:
        try:
            # Le filtre de détection de voix écarte les silences, sur lesquels Whisper
            # a tendance à inventer du texte.
            whisper_segments, info = self._model.transcribe(audio, vad_filter=True)
            segments = [
                Segment(start=round(s.start, 2), end=round(s.end, 2), text=s.text.strip())
                for s in whisper_segments  # la transcription se fait pendant ce parcours
            ]
        except Exception as error:
            raise EngineError(f"La transcription a échoué : {error}") from error
        return Transcript(
            language=info.language,
            segments=[segment for segment in segments if segment.text],
        )
