"""Forme de la réponse de `POST /v1/process` (voir docs/protocole.md, section 2.2)."""

from pydantic import BaseModel


class Segment(BaseModel):
    start: float
    end: float
    speaker: str | None = None
    text: str


class ProcessResult(BaseModel):
    language: str
    duration: float
    segments: list[Segment]
    text: str
    title: str | None = None
    summary: str | None = None
    translation: str | None = None
    translation_language: str | None = None
