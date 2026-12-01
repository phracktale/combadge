"""Contrat HTTP de docs/protocole.md, section 2."""

from conftest import FakeDiarizer, FakeLLM, FakeTranscriber, make_wav
from fastapi.testclient import TestClient

from skald_pipeline.app import build_app
from skald_pipeline.config import Settings
from skald_pipeline.diarization import SpeakerTurn
from skald_pipeline.schemas import Segment

API_KEY = "cle-de-test"
HEADERS = {"X-Api-Key": API_KEY}

SEGMENTS = [
    Segment(start=0.0, end=3.2, text="Hello everyone."),
    Segment(start=3.2, end=5.0, text="Let's start."),
]
TURNS = [SpeakerTurn(0.0, 3.0, "SPEAKER_01"), SpeakerTurn(3.0, 5.0, "SPEAKER_00")]


def make_client(transcriber=None, diarizer=None, llm=None) -> TestClient:
    transcriber = transcriber or FakeTranscriber("en", SEGMENTS)
    return TestClient(build_app(Settings(api_key=API_KEY), transcriber, diarizer, llm))


def post(client: TestClient, audio: bytes | None = None, headers=HEADERS, **form):
    files = {"audio": ("enregistrement.wav", make_wav() if audio is None else audio, "audio/wav")}
    return client.post("/v1/process", files=files, data=form, headers=headers)


def test_health_needs_no_key():
    response = make_client().get("/health")
    assert response.status_code == 200
    assert response.json() == {"status": "ok"}


def test_only_the_routes_of_the_protocol_are_exposed():
    client = make_client()
    for path in ("/docs", "/redoc", "/openapi.json"):
        assert client.get(path).status_code == 404


def test_full_response_has_the_exact_shape_of_the_protocol():
    llm = FakeLLM()
    client = make_client(diarizer=FakeDiarizer(TURNS), llm=llm)

    response = post(client, translate_to="fr")

    assert response.status_code == 200
    body = response.json()
    assert body == {
        "language": "en",
        "duration": 2.0,
        "segments": [
            {"start": 0.0, "end": 3.2, "speaker": "S1", "text": "Hello everyone."},
            {"start": 3.2, "end": 5.0, "speaker": "S2", "text": "Let's start."},
        ],
        "text": "Hello everyone. Let's start.",
        "title": "TITLE[fr](SUMMARY[fr](Hello everyone. Let's start.))",
        "summary": "SUMMARY[fr](Hello everyone. Let's start.)",
        "translation": "TRANSLATION[fr](Hello everyone. Let's start.)",
        "translation_language": "fr",
    }
    assert list(body) == [
        "language", "duration", "segments", "text",
        "title", "summary", "translation", "translation_language",
    ]  # fmt: skip


def test_without_translate_to_summary_is_in_detected_language_and_nothing_is_translated():
    llm = FakeLLM()
    body = post(make_client(llm=llm)).json()

    assert body["summary"] == "SUMMARY[en](Hello everyone. Let's start.)"
    assert body["title"] == "TITLE[en](SUMMARY[en](Hello everyone. Let's start.))"
    assert body["translation"] is None
    assert body["translation_language"] is None
    assert [name for name, _, _ in llm.calls] == ["SUMMARY", "TITLE"]


def test_no_translation_when_translate_to_is_the_detected_language():
    llm = FakeLLM()
    body = post(make_client(llm=llm), translate_to="en").json()

    assert body["translation"] is None
    assert body["translation_language"] is None
    assert "TRANSLATION" not in [name for name, _, _ in llm.calls]


def test_translate_to_is_normalized():
    body = post(make_client(llm=FakeLLM()), translate_to=" FR ").json()
    assert body["translation_language"] == "fr"


def test_without_diarization_speaker_is_null():
    body = post(make_client()).json()
    assert [segment["speaker"] for segment in body["segments"]] == [None, None]


def test_without_llm_only_the_transcript_is_returned():
    response = post(make_client(llm=None), translate_to="fr")

    assert response.status_code == 200
    body = response.json()
    assert body["text"] == "Hello everyone. Let's start."
    assert body["title"] is None
    assert body["summary"] is None
    assert body["translation"] is None
    assert body["translation_language"] is None


def test_without_speech_llm_and_diarizer_are_not_called():
    llm = FakeLLM()
    diarizer = FakeDiarizer(error="la diarisation ne doit pas être appelée")
    client = make_client(FakeTranscriber("en", segments=[]), diarizer, llm)

    response = post(client, translate_to="fr")

    assert response.status_code == 200
    assert response.json() == {
        "language": "en",
        "duration": 2.0,
        "segments": [],
        "text": "",
        "title": None,
        "summary": None,
        "translation": None,
        "translation_language": None,
    }
    assert llm.calls == []


def test_missing_or_wrong_key_gives_401():
    client = make_client()
    assert post(client, headers={}).status_code == 401
    assert post(client, headers={"X-Api-Key": "mauvaise-cle"}).status_code == 401
    # La clé est vérifiée avant le reste de la requête.
    assert client.post("/v1/process", headers={"X-Api-Key": "mauvaise-cle"}).status_code == 401


def test_unreadable_file_gives_422():
    client = make_client()
    assert post(client, audio=b"ceci n'est pas un fichier audio").status_code == 422
    assert post(client, audio=b"").status_code == 422
    assert post(client, audio=make_wav(seconds=0)).status_code == 422


def test_missing_audio_field_gives_422():
    response = make_client().post("/v1/process", data={"translate_to": "fr"}, headers=HEADERS)
    assert response.status_code == 422


def test_invalid_translate_to_gives_422():
    assert post(make_client(), translate_to="français").status_code == 422


def test_llm_failure_gives_502():
    response = post(make_client(llm=FakeLLM(error="le fournisseur a répondu 500")))
    assert response.status_code == 502
    assert response.json() == {"detail": "le fournisseur a répondu 500"}


def test_transcription_failure_gives_502():
    response = post(make_client(FakeTranscriber(error="mémoire insuffisante")))
    assert response.status_code == 502


def test_diarization_failure_gives_502():
    response = post(make_client(diarizer=FakeDiarizer(error="modèle indisponible")))
    assert response.status_code == 502


def test_service_still_answers_after_a_failure():
    transcriber = FakeTranscriber("en", SEGMENTS, error="panne passagère")
    client = make_client(transcriber)
    assert post(client).status_code == 502

    transcriber.error = ""
    assert post(client).status_code == 200
