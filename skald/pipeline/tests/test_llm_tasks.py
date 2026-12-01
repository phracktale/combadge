"""Découpage en morceaux, résumé, titre et traduction."""

from conftest import FakeLLM

from skald_pipeline.llm import LLMProvider
from skald_pipeline.llm_tasks import chunk_texts, make_title, summarize, translate


class FixedLLM(LLMProvider):
    """Répond toujours la même chose et compte les appels."""

    def __init__(self, answer: str):
        self.answer = answer
        self.calls = 0

    def complete(self, system: str, user: str) -> str:
        self.calls += 1
        return self.answer


def test_chunk_texts_groups_consecutive_texts_up_to_the_limit():
    assert chunk_texts(["aaaa", "bbbb", "cccc"], max_chars=9) == ["aaaa bbbb", "cccc"]
    assert chunk_texts(["aaaa", "bbbb", "cccc"], max_chars=8) == ["aaaa", "bbbb", "cccc"]
    assert chunk_texts(["aaaa", "bbbb", "cccc"], max_chars=100) == ["aaaa bbbb cccc"]


def test_chunk_texts_never_cuts_a_text():
    assert chunk_texts(["a", "b" * 50, "c"], max_chars=10) == ["a", "b" * 50, "c"]


def test_chunk_texts_of_nothing_is_empty():
    assert chunk_texts([], max_chars=10) == []


def test_short_text_is_summarized_in_one_call():
    llm = FakeLLM()
    summary = summarize(llm, ["Bonjour.", "Au revoir."], "fr", max_chars=100)

    assert summary == "SUMMARY[fr](Bonjour. Au revoir.)"
    assert llm.calls == [("SUMMARY", "fr", "Bonjour. Au revoir.")]


def test_long_text_is_summarized_chunk_by_chunk_then_merged():
    llm = FixedLLM("résumé")
    texts = ["x" * 40, "y" * 40, "z" * 40]

    assert summarize(llm, texts, "fr", max_chars=50) == "résumé"
    assert llm.calls == 4  # trois résumés partiels, puis la synthèse


def test_long_text_sends_each_chunk_then_the_partial_summaries():
    llm = FakeLLM()
    summary = summarize(llm, ["a" * 40, "b" * 40], "en", max_chars=50)

    # Les résumés partiels de FakeLLM sont plus longs que les morceaux : ils sont
    # fusionnés tels quels pour la synthèse.
    partial_a = f"PARTIAL_SUMMARY[en]({'a' * 40})"
    partial_b = f"PARTIAL_SUMMARY[en]({'b' * 40})"
    assert llm.calls == [
        ("PARTIAL_SUMMARY", "en", "a" * 40),
        ("PARTIAL_SUMMARY", "en", "b" * 40),
        ("SUMMARY", "en", f"{partial_a} {partial_b}"),
    ]
    assert summary == f"SUMMARY[en]({partial_a} {partial_b})"


def test_partial_summaries_are_summarized_again_until_they_fit():
    llm = FixedLLM("r" * 30)
    texts = ["x" * 90] * 9  # neuf morceaux ; trois résumés partiels tiennent dans un morceau

    summarize(llm, texts, "fr", max_chars=100)

    # 9 résumés partiels, regroupés en 3 morceaux ; 3 résumés partiels, regroupés en 1 ; la synthèse.
    assert llm.calls == 9 + 3 + 1


def test_translation_is_done_chunk_by_chunk_and_joined():
    llm = FakeLLM()
    translation = translate(llm, ["Hello.", "How are you?", "Bye."], "fr", max_chars=20)

    assert llm.calls == [
        ("TRANSLATION", "fr", "Hello. How are you?"),
        ("TRANSLATION", "fr", "Bye."),
    ]
    assert translation == "TRANSLATION[fr](Hello. How are you?) TRANSLATION[fr](Bye.)"


def test_title_keeps_the_first_line_without_quotes():
    assert make_title(FixedLLM("« Réunion de lancement »\n(titre proposé)"), "…", "fr") == "Réunion de lancement"
    assert make_title(FixedLLM('"Kick-off meeting"'), "…", "en") == "Kick-off meeting"
