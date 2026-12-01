"""Attribution des locuteurs aux segments de la transcription."""

from skald_pipeline.diarization import SpeakerTurn, assign_speakers
from skald_pipeline.schemas import Segment


def segment(start: float, end: float) -> Segment:
    return Segment(start=start, end=end, text="…")


def speakers(segments: list[Segment]) -> list[str | None]:
    return [s.speaker for s in segments]


def test_segment_gets_the_speaker_who_overlaps_it_most():
    segments = [segment(0, 10)]
    assign_speakers(segments, [SpeakerTurn(0, 3, "A"), SpeakerTurn(3, 10, "B")])
    # Un seul locuteur retenu : il porte le premier nom.
    assert speakers(segments) == ["S1"]

    segments = [segment(0, 2), segment(2, 10)]
    assign_speakers(segments, [SpeakerTurn(0, 3, "A"), SpeakerTurn(3, 10, "B")])
    assert speakers(segments) == ["S1", "S2"]


def test_overlaps_of_the_same_speaker_are_added_up():
    segments = [segment(0, 1), segment(1, 11)]
    turns = [
        SpeakerTurn(0, 1, "B"),
        SpeakerTurn(1, 4, "A"),  # 3 s
        SpeakerTurn(4, 8, "B"),  # 4 s : le plus long tour, mais…
        SpeakerTurn(8, 11, "A"),  # … A totalise 6 s
    ]
    assign_speakers(segments, turns)
    assert speakers(segments) == ["S1", "S2"]


def test_speakers_are_numbered_in_order_of_appearance_in_the_transcript():
    segments = [segment(0, 2), segment(2, 4), segment(4, 6), segment(6, 8)]
    turns = [
        SpeakerTurn(0, 2, "SPEAKER_02"),
        SpeakerTurn(2, 4, "SPEAKER_00"),
        SpeakerTurn(4, 6, "SPEAKER_02"),
        SpeakerTurn(6, 8, "SPEAKER_01"),
    ]
    assign_speakers(segments, turns)
    assert speakers(segments) == ["S1", "S2", "S1", "S3"]


def test_segment_without_any_overlap_keeps_no_speaker():
    segments = [segment(0, 2), segment(5, 6)]
    assign_speakers(segments, [SpeakerTurn(0, 2, "A"), SpeakerTurn(6, 9, "B")])
    assert speakers(segments) == ["S1", None]


def test_without_turns_nobody_is_assigned():
    segments = [segment(0, 2)]
    assign_speakers(segments, [])
    assert speakers(segments) == [None]
