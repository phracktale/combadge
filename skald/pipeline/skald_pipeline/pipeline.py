"""Enchaînement des étapes : transcription, locuteurs, puis résumé, titre et traduction."""

import numpy as np

from .diarization import assign_speakers
from .llm import LLMProvider
from .llm_tasks import make_title, summarize, translate
from .schemas import ProcessResult
from .transcription import SAMPLE_RATE


def process(
    audio: np.ndarray,
    translate_to: str | None,
    transcriber,
    diarizer,
    llm: LLMProvider | None,
    max_input_chars: int,
) -> ProcessResult:
    """Traite un enregistrement déjà décodé.

    `diarizer` et `llm` valent `None` quand la diarisation ou le LLM ne sont pas configurés.
    """
    transcript = transcriber.transcribe(audio)
    segments = transcript.segments
    if diarizer and segments:
        assign_speakers(segments, diarizer.diarize(audio))

    result = ProcessResult(
        language=transcript.language,
        duration=round(len(audio) / SAMPLE_RATE, 2),
        segments=segments,
        text=" ".join(segment.text for segment in segments),
    )

    # Sans LLM ou sans parole, la transcription seule est renvoyée.
    if llm is None or not segments:
        return result

    texts = [segment.text for segment in segments]
    # Le résumé et le titre sont rédigés dans la langue de traduction si elle est demandée.
    target_language = translate_to or transcript.language
    result.summary = summarize(llm, texts, target_language, max_input_chars)
    result.title = make_title(llm, result.summary, target_language)

    if translate_to and translate_to != transcript.language:
        result.translation = translate(llm, texts, translate_to, max_input_chars)
        result.translation_language = translate_to

    return result
