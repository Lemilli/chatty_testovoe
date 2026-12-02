"""Static reference data: conversation topics, learner levels, language names."""

from __future__ import annotations

from typing import Literal

Level = Literal["beginner", "intermediate", "upper_intermediate", "advanced"]

# (id, title, subtitle) — order is the order shown on Home.
TOPICS: list[tuple[str, str, str]] = [
    ("travel", "Travel", "Your best trip"),
    ("food", "Food", "A dish you could eat every day"),
    ("movies", "Movies & TV", "What you're watching now"),
    ("music", "Music", "The song on repeat"),
    ("sports", "Sports", "How you stay active"),
    ("technology", "Technology", "An app you can't live without"),
    ("work", "Work & Career", "Your dream job"),
    ("games", "Games", "A game you love"),
    ("books", "Books", "A book that changed you"),
    ("science", "Science", "Something that amazes you"),
    ("relationships", "Relationships", "Friends and family"),
    ("daily_life", "Daily life", "Your perfect weekend"),
]
TOPIC_BY_ID: dict[str, tuple[str, str]] = {tid: (title, sub) for tid, title, sub in TOPICS}

FREE_TALK_TITLE = "Free talk"
FREE_TALK_SUBTITLE = "Anything you like"


def topic_titles(topic_id: str | None) -> tuple[str, str]:
    if topic_id is None:
        return FREE_TALK_TITLE, FREE_TALK_SUBTITLE
    return TOPIC_BY_ID[topic_id]


LEVEL_GUIDE: dict[str, str] = {
    "beginner": (
        "Beginner (A1-A2). Use very simple, common words and short sentences (up to ~10 words). "
        "Present and past simple, no idioms, no phrasal verbs except the most common ones."
    ),
    "intermediate": (
        "Intermediate (B1). Use everyday vocabulary and clear sentences. "
        "Simple linking words are fine; avoid rare idioms."
    ),
    "upper_intermediate": (
        "Upper-intermediate (B2). Use natural conversational English with some common "
        "phrasal verbs and idioms."
    ),
    "advanced": (
        "Advanced (C1+). Talk like a native-speaking friend: rich, natural, idiomatic English."
    ),
}

LANGUAGE_NAMES: dict[str, str] = {
    "ru": "Russian",
    "kk": "Kazakh",
    "uk": "Ukrainian",
    "en": "English",
    "uz": "Uzbek",
    "ky": "Kyrgyz",
    "be": "Belarusian",
    "az": "Azerbaijani",
    "hy": "Armenian",
    "ka": "Georgian",
    "tg": "Tajik",
    "tk": "Turkmen",
    "tr": "Turkish",
    "de": "German",
    "fr": "French",
    "es": "Spanish",
    "it": "Italian",
    "pt": "Portuguese",
    "pl": "Polish",
    "cs": "Czech",
    "nl": "Dutch",
    "zh": "Chinese (Simplified)",
    "ja": "Japanese",
    "ko": "Korean",
    "ar": "Arabic",
    "fa": "Persian",
    "he": "Hebrew",
    "hi": "Hindi",
    "vi": "Vietnamese",
    "id": "Indonesian",
    "th": "Thai",
}


def language_name(code: str) -> str:
    return LANGUAGE_NAMES.get(code, f"the language with ISO 639 code '{code}'")
