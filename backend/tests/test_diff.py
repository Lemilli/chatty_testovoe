from app.ai import LLMCorrection, LLMEdit
from app.diff import count_words, has_changes, word_segments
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
    assert correction["follow_up_suggestions"] == ["Когда нужен Past Simple?", "Ещё примеры на -ed / -ing"]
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
        "follow_up_suggestions": [],
    }


def test_build_correction_translated() -> None:
    llm = LLMCorrection(is_english=False, corrected_text="I love pizza", edits=[])
    assert build_correction("Я люблю пиццу", llm) == {
        "type": "translated",
        "corrected_text": "I love pizza",
        "segments": [{"type": "del", "text": "Я люблю пиццу"}, {"type": "ins", "text": "I love pizza"}],
        "edits": [],
        "follow_up_suggestions": [],
    }


def test_non_english_flag_with_identical_text_is_perfect() -> None:
    # e.g. "Netflix" — the model may call it non-English, but there is nothing to translate.
    llm = LLMCorrection(is_english=False, corrected_text="Netflix!", edits=[])
    assert build_correction("netflix", llm)["type"] == "none"


def test_count_words() -> None:
    assert count_words("I don't know, it's a well-known place!") == 7
    assert count_words("  ...  ") == 0


def test_prompts_follow_native_language() -> None:
    from app.ai import Learner, opening_instructions, reply_instructions, word_instructions

    ru = Learner("Alibek", "ru", "beginner", ["travel"])
    en = Learner("Sam", "en", "beginner", ["travel"])

    ru_reply, en_reply = reply_instructions(ru, "travel"), reply_instructions(en, "travel")
    assert "sentence in Russian (address the learner politely as «вы»" in ru_reply
    assert "«вы»" not in en_reply
    assert "sentence in simple, plain English that explains WHY" in en_reply
    assert "ideas: exactly 2 short ideas in Russian" in ru_reply
    assert "ideas: exactly 2 short ideas in English" in en_reply
    assert "your reply translated into Russian" in ru_reply
    assert 'reply_translation — an empty string ""' in en_reply
    assert 'translation — an empty string ""' in opening_instructions(en, None, first_ever=True, avoid_questions=[])
    assert "short synonym or a very simple explanation in plain English" in word_instructions(en)
    assert "best Russian translation" in word_instructions(ru)


def test_possessive_apostrophe_is_a_mistake_but_quotes_are_not() -> None:
    assert has_changes(word_segments("The students books are here", "The students' books are here"))
    assert has_changes(word_segments("My parents house", "My parents’ house"))
    assert not has_changes(word_segments("I said 'books' twice", "I said books twice"))
    assert not has_changes(word_segments("It's James' car", "It's James' car"))
