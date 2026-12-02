"""Public API models (request and response bodies). JSON is snake_case; datetimes are UTC."""

from __future__ import annotations

from datetime import datetime
from typing import Annotated, Literal
from uuid import UUID

from pydantic import AfterValidator, BaseModel, ConfigDict, Field, StringConstraints, field_validator

from .catalog import TOPIC_BY_ID, Level

SpeechRate = Literal["slow", "normal", "fast"]
InputKind = Literal["text", "voice"]
CorrectionType = Literal["none", "fixed", "translated"]
SegmentType = Literal["equal", "del", "ins"]

Name = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=40)]
LanguageCode = Annotated[
    str, StringConstraints(strip_whitespace=True, to_lower=True, pattern=r"^[a-z]{2}$")  # ISO 639-1
]


def _check_topics(value: list[str]) -> list[str]:
    unknown = [t for t in value if t not in TOPIC_BY_ID]
    if unknown:
        raise ValueError(f"unknown topic ids: {', '.join(unknown)}")
    return list(dict.fromkeys(value))  # dedupe, keep order


TopicIds = Annotated[list[str], AfterValidator(_check_topics)]


class Strict(BaseModel):
    model_config = ConfigDict(extra="forbid")


# --- User -----------------------------------------------------------------


class UserSettings(BaseModel):
    autoplay: bool = True
    speech_rate: SpeechRate = "normal"


class UserSettingsUpdate(Strict):
    autoplay: bool | None = None
    speech_rate: SpeechRate | None = None


class User(BaseModel):
    name: str
    native_language: str
    level: Level
    interests: list[str]
    settings: UserSettings
    created_at: datetime


class UserUpdate(Strict):
    """Partial update. On the first PUT, name, native_language and level are required."""

    name: Name | None = None
    native_language: LanguageCode | None = None
    level: Level | None = None
    interests: TopicIds | None = None
    settings: UserSettingsUpdate | None = None


# --- Topics & stats ---------------------------------------------------------


class Topic(BaseModel):
    id: str
    title: str
    subtitle: str


class Stats(BaseModel):
    streak_days: int
    words_today: int
    accuracy: float = Field(description="Share of checked English messages with no mistakes, 0..1")
    messages_total: int


# --- Conversations & messages ---------------------------------------------


class Segment(BaseModel):
    type: SegmentType
    text: str


class Edit(BaseModel):
    from_: str = Field(alias="from")  # `from` is a Python keyword
    to: str
    category: str
    rule: str


class Correction(BaseModel):
    type: CorrectionType
    corrected_text: str
    segments: list[Segment]
    edits: list[Edit]
    # Questions the learner may tap in Explain ("Still unsure?"); only for "fixed".
    follow_up_suggestions: list[str] = []


class FollowUp(BaseModel):
    question: str
    answer: str
    created_at: datetime


class AskFollowUp(Strict):
    question: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=300)]


class Hint(BaseModel):
    question: str
    ideas: list[str]
    phrases: list[str]
    example: str


class Message(BaseModel):
    id: str
    conversation_id: str
    role: Literal["user", "tutor"]
    text: str
    created_at: datetime
    # user messages only (null for tutor)
    input: InputKind | None = None
    client_id: str | None = None
    correction: Correction | None = None
    follow_ups: list[FollowUp] = []  # questions asked in Explain, oldest first; [] for tutor
    # tutor messages only (null / empty for user)
    translation: str | None = None
    hint: Hint | None = None
    quick_replies: list[str] = []


class ConversationSummary(BaseModel):
    id: str
    topic_id: str | None
    title: str
    subtitle: str
    last_message_preview: str
    message_count: int
    created_at: datetime
    updated_at: datetime


class ConversationDetail(BaseModel):
    conversation: ConversationSummary
    messages: list[Message]


class CreateConversation(Strict):
    topic_id: str | None = None

    @field_validator("topic_id")
    @classmethod
    def _known_topic(cls, v: str | None) -> str | None:
        if v is not None and v not in TOPIC_BY_ID:
            raise ValueError(f"unknown topic id: {v}")
        return v


class SendMessage(Strict):
    text: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=1000)]
    client_id: UUID
    input: InputKind = "text"


class MessagePair(BaseModel):
    user_message: Message
    tutor_message: Message


# --- Words ----------------------------------------------------------------


class WordLookup(Strict):
    word: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=60)]
    context: Annotated[str, StringConstraints(strip_whitespace=True, max_length=1000)] = ""


def _text(max_length: int):
    return Annotated[str, StringConstraints(strip_whitespace=True, max_length=max_length)]


class WordCard(BaseModel):
    # Saved cards come back from the client, so every field is bounded (a huge one would bloat
    # every GET /words, or exceed Mongo's 16 MB document limit and fail with a 500).
    word: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=60)]
    ipa: _text(100)
    part_of_speech: _text(60)
    translation: _text(300)
    definition: _text(600)
    example: _text(600)
    note: _text(600) | None = None


class SaveWord(WordCard):
    model_config = ConfigDict(extra="forbid")

    context: Annotated[str, StringConstraints(strip_whitespace=True, max_length=1000)] = ""


class SavedWord(WordCard):
    id: str
    context: str
    created_at: datetime
