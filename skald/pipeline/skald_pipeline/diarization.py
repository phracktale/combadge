"""Diarisation (qui parle quand) avec pyannote.audio, et attribution des locuteurs.

pyannote.audio est une dépendance optionnelle (extra `diarization`) : elle n'est importée
que si la diarisation est activée, c'est-à-dire si `HF_TOKEN` est défini.
"""

import os
from dataclasses import dataclass

import numpy as np

from .config import ConfigError
from .errors import EngineError
from .schemas import Segment
from .transcription import SAMPLE_RATE


@dataclass
class SpeakerTurn:
    """Un tour de parole : `speaker` a parlé de `start` à `end` (en secondes)."""

    start: float
    end: float
    speaker: str


def assign_speakers(segments: list[Segment], turns: list[SpeakerTurn]) -> None:
    """Donne à chaque segment le locuteur qui le recouvre le plus longtemps.

    Les locuteurs sont nommés `S1`, `S2`… dans l'ordre où ils apparaissent dans la
    transcription. Un segment qu'aucun tour de parole ne recouvre garde `speaker = None`.
    """
    names: dict[str, str] = {}
    for segment in segments:
        overlaps: dict[str, float] = {}
        for turn in turns:
            overlap = min(segment.end, turn.end) - max(segment.start, turn.start)
            if overlap > 0:
                overlaps[turn.speaker] = overlaps.get(turn.speaker, 0.0) + overlap
        if overlaps:
            speaker = max(overlaps, key=overlaps.get)
            names.setdefault(speaker, f"S{len(names) + 1}")
            segment.speaker = names[speaker]


class PyannoteDiarizer:
    """Charge le pipeline pyannote une fois au démarrage, puis l'applique à la demande."""

    def __init__(self, hf_token: str, model: str, device: str):
        # pyannote.audio envoie par défaut des statistiques d'usage à ses auteurs.
        # Skald n'envoie aucune télémétrie : on la coupe avant l'import.
        os.environ["PYANNOTE_METRICS_ENABLED"] = "0"
        try:
            import torch
            from pyannote.audio import Pipeline
        except ImportError as error:
            raise ConfigError(
                "HF_TOKEN est défini mais pyannote.audio n'est pas installé. "
                "Installez l'extra : uv sync --extra diarization"
            ) from error

        self._torch = torch
        self._pipeline = Pipeline.from_pretrained(model, token=hf_token)
        if self._pipeline is None:
            raise ConfigError(
                f"Impossible de charger le modèle de diarisation « {model} ». Vérifiez HF_TOKEN "
                "et acceptez les conditions d'utilisation du modèle sur huggingface.co."
            )
        if device != "cpu" and torch.cuda.is_available():
            self._pipeline.to(torch.device("cuda"))

    def diarize(self, audio: np.ndarray) -> list[SpeakerTurn]:
        # L'audio déjà décodé est passé en mémoire, sous la forme (canal, temps).
        waveform = self._torch.from_numpy(audio).unsqueeze(0)
        try:
            output = self._pipeline({"waveform": waveform, "sample_rate": SAMPLE_RATE})
            # La variante « exclusive » ne contient pas de paroles superposées :
            # pyannote la fournit justement pour étiqueter une transcription.
            tracks = output.exclusive_speaker_diarization.itertracks(yield_label=True)
            return [SpeakerTurn(turn.start, turn.end, speaker) for turn, _, speaker in tracks]
        except Exception as error:
            raise EngineError(f"La diarisation a échoué : {error}") from error
