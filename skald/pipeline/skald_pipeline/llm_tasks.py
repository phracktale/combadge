"""Ce que le pipeline demande au LLM : résumer, titrer, traduire.

Les textes longs sont traités par morceaux pour tenir dans la fenêtre de contexte
des petits modèles locaux.
"""

from . import prompts
from .llm import LLMProvider


def chunk_texts(texts: list[str], max_chars: int) -> list[str]:
    """Regroupe des textes consécutifs en morceaux d'au plus `max_chars` caractères.

    Les textes ne sont jamais coupés : un texte plus long que la limite forme un
    morceau à lui seul.
    """
    chunks: list[str] = []
    current = ""
    for text in texts:
        if not current:
            current = text
        elif len(current) + 1 + len(text) <= max_chars:
            current = f"{current} {text}"
        else:
            chunks.append(current)
            current = text
    if current:
        chunks.append(current)
    return chunks


def summarize(llm: LLMProvider, texts: list[str], language: str, max_chars: int) -> str:
    """Résume la transcription (une liste de segments) dans la langue demandée."""
    chunks = chunk_texts(texts, max_chars)

    # Texte trop long pour une seule demande : on résume chaque morceau, puis on
    # recommence avec les résumés partiels tant qu'ils ne tiennent pas en un morceau.
    while len(chunks) > 1:
        system = prompts.PARTIAL_SUMMARY.format(language=language)
        partial_summaries = [llm.complete(system, chunk) for chunk in chunks]
        regrouped = chunk_texts(partial_summaries, max_chars)
        if len(regrouped) >= len(chunks):
            # Les résumés partiels ne sont pas plus courts que leurs morceaux :
            # inutile d'insister, on les fusionne tels quels.
            regrouped = [" ".join(partial_summaries)]
        chunks = regrouped

    return llm.complete(prompts.SUMMARY.format(language=language), chunks[0])


def make_title(llm: LLMProvider, summary: str, language: str) -> str:
    """Tire un titre court du résumé."""
    answer = llm.complete(prompts.TITLE.format(language=language), summary)
    # Certains modèles ajoutent des guillemets ou des lignes de commentaire malgré la consigne.
    first_line = answer.strip().splitlines()[0]
    return first_line.strip(" \"'«»“”")


def translate(llm: LLMProvider, texts: list[str], language: str, max_chars: int) -> str:
    """Traduit la transcription (une liste de segments), morceau par morceau."""
    system = prompts.TRANSLATION.format(language=language)
    return " ".join(llm.complete(system, chunk) for chunk in chunk_texts(texts, max_chars))
