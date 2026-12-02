from app.ai import LLMCorrection, LLMEdit
from app.diff import count_words, word_segments
from app.tutoring import build_correction
from tests.conftest import SAMPLE, SAMPLE_CORRECTION, SAMPLE_FIXED


def test_segments_for_design_brief_example() -> None:
    assert word_segments(SAMPLE, SAMPLE_FIXED) == [
        {"type": "equal", "text": "I"},
        {"type": "del", "text": "visit"},
        {"type": "ins", "text": "visited"},
        {"type": "equal", "text": "Turkey last summer, it was very beautiful and the"},
        {"type": "del", "text": "foods"},
        {"type": "ins", "text": "food"},
        {"type": "equal", "text": "was delicious. I want"},
        {"type": "ins", "text": "to"},
        {"type": "equal", "text": "go to Japan in"},
        {"type": "ins", "text": "the"},
        {"type": "equal", "text": "future because I am"},
        {"type": "del", "text": "interesting"},
        {"type": "ins", "text": "interested"},
        {"type": "equal", "text": "in"},
        {"type": "del", "text": "their"},
        {"type": "ins", "text": "its"},
        {"type": "equal", "text": "culture."},
    ]


def test_segments_join_back_to_both_texts() -> None:
    segments = word_segments(SAMPLE, SAMPLE_FIXED)
    original = " ".join(s["text"] for s in segments if s["type"] != "ins")
    corrected = " ".join(s["text"] for s in segments if s["type"] != "del")
    assert original == SAMPLE
    assert corrected == SAMPLE_FIXED


def test_case_and_punctuation_are_not_mistakes() -> None:
    assert word_segments("i went home , it was fun", "I went home, it was fun.") == [
        {"type": "equal", "text": "i went home , it was fun"}
    ]


def test_apostrophes_matter_but_curly_quotes_do_not() -> None:
    assert word_segments("its fine", "it's fine")[0] == {"type": "del", "text": "its"}
    assert word_segments("I don’t know", "I don't know") == [{"type": "equal", "text": "I don’t know"}]


def test_adjacent_changes_are_merged() -> None:
    assert word_segments("me and him goes", "he and I go") == [
        {"type": "del", "text": "me"},
        {"type": "ins", "text": "he"},
        {"type": "equal", "text": "and"},
        {"type": "del", "text": "him goes"},
        {"type": "ins", "text": "I go"},
    ]


def test_build_correction_fixed_drops_cosmetic_edits() -> None:
    correction = build_correction(SAMPLE, SAMPLE_CORRECTION)
    assert correction["type"] == "fixed"
    assert correction["corrected_text"] == SAMPLE_FIXED
    assert [e["from"] for e in correction["edits"]] == [
        "visit", "foods", "want go", "in future", "interesting", "their"
    ]
    assert correction["edits"][0] == {
        "from": "visit", "to": "visited", "category": "Tense", "rule": "Прошлое лето — нужен Past Simple."
    }


def test_build_correction_perfect_when_only_cosmetic_changes() -> None:
    llm = LLMCorrection(
        is_english=True,
        corrected_text="I love pizza.",
        edits=[LLMEdit(original="i", corrected="I", category="Capitalisation", rule="…")],
    )
    assert build_correction("i love pizza", llm) == {
        "type": "none",
        "corrected_text": "i love pizza",
        "segments": [{"type": "equal", "text": "i love pizza"}],
        "edits": [],
    }


def test_build_correction_translated() -> None:
    llm = LLMCorrection(is_english=False, corrected_text="I love pizza", edits=[])
    assert build_correction("Я люблю пиццу", llm) == {
        "type": "translated",
        "corrected_text": "I love pizza",
        "segments": [{"type": "del", "text": "Я люблю пиццу"}, {"type": "ins", "text": "I love pizza"}],
        "edits": [],
    }


def test_non_english_flag_with_identical_text_is_perfect() -> None:
    # e.g. "Netflix" — the model may call it non-English, but there is nothing to translate.
    llm = LLMCorrection(is_english=False, corrected_text="Netflix!", edits=[])
    assert build_correction("netflix", llm)["type"] == "none"


def test_count_words() -> None:
    assert count_words("I don't know, it's a well-known place!") == 7
    assert count_words("  ...  ") == 0
