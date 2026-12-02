"""Test setup: a real MongoDB (fresh database per test) and a scripted fake tutor instead of OpenAI.

Point MONGODB_URL at any MongoDB; `docker compose run --rm tests` does it for you.
"""

from __future__ import annotations

import os
import uuid
from collections.abc import Iterator

import pytest
from fastapi.testclient import TestClient
from pymongo import MongoClient

from app.ai import (
    AIUnavailableError,
    ConversationContext,
    CorrectionReview,
    Learner,
    LLMCorrection,
    LLMEdit,
    LLMFollowUp,
    LLMHint,
    LLMOpening,
    LLMReply,
    LLMWordCard,
)
from app.config import Settings
from app.main import create_app

MONGODB_URL = os.getenv("MONGODB_URL", "mongodb://localhost:27017")

HINT = LLMHint(
    question="Which dish did you like the most?",
    ideas=["Name a dish", "Say why you liked it", "extra idea is trimmed"],
    phrases=["My favorite was…", "It tasted…", "Have you ever tried…?"],
    example="My favorite was baklava. It was sweet and crunchy.",
)


class FakeTutor:
    """Returns scripted answers and records every call."""

    def __init__(self) -> None:
        self.calls: list[tuple[str, object]] = []
        self.fail = False
        self.next_correction: LLMCorrection | None = None

    def _check(self) -> None:
        if self.fail:
            raise AIUnavailableError("scripted failure")

    async def opening(
        self, ctx: ConversationContext, *, first_ever: bool, avoid_questions: list[str]
    ) -> LLMOpening:
        self.calls.append(("opening", {"ctx": ctx, "first_ever": first_ever, "avoid": avoid_questions}))
        self._check()
        greeting = f"Hi {ctx.learner.name}! I'm Chatty, your English practice buddy." if first_ever else "Hey again!"
        return LLMOpening(
            text=f"{greeting} What's the most beautiful place you've ever visited?",
            translation="Привет! Какое самое красивое место ты посещал?",
            hint=HINT,
            quick_replies=["The mountains", "A city in Europe", "I'm not sure", "fourth is trimmed"],
        )

    async def reply(self, ctx: ConversationContext, message: str) -> LLMReply:
        self.calls.append(("reply", {"ctx": ctx, "message": message}))
        self._check()
        correction = self.next_correction or LLMCorrection(is_english=True, corrected_text=message, edits=[])
        self.next_correction = None
        return LLMReply(
            correction=correction,
            reply="Turkey sounds amazing! Which Turkish dish did you like the most?",
            reply_translation="Турция звучит потрясающе! Какое турецкое блюдо понравилось больше всего?",
            hint=HINT,
        )

    async def word_card(self, learner: Learner, word: str, context: str) -> LLMWordCard:
        self.calls.append(("word", {"word": word, "context": context}))
        self._check()
        return LLMWordCard(
            word=word.lower(),
            ipa="/dɪʃ/",
            part_of_speech="noun",
            translation="блюдо",
            definition="Food prepared in a particular way.",
            example="This dish is very spicy.",
            note="Здесь не «тарелка», а именно еда.",
        )

    async def follow_up(self, learner: Learner, review: CorrectionReview, question: str) -> LLMFollowUp:
        self.calls.append(("follow_up", {"learner": learner, "review": review, "question": question}))
        self._check()
        return LLMFollowUp(answer=f"Ответ на «{question}»: после want нужен to, например «I want to go».")

    def count(self, kind: str) -> int:
        return sum(1 for k, _ in self.calls if k == kind)


SAMPLE = (
    "I visit Turkey last summer, it was very beautiful and the foods was delicious. "
    "I want go to Japan in future because I am interesting in their culture."
)
SAMPLE_FIXED = (
    "I visited Turkey last summer, it was very beautiful and the food was delicious. "
    "I want to go to Japan in the future because I am interested in its culture."
)
SAMPLE_CORRECTION = LLMCorrection(
    is_english=True,
    corrected_text=SAMPLE_FIXED,
    edits=[
        LLMEdit(original="visit", corrected="visited", category="Tense", rule="Прошлое лето — нужен Past Simple."),
        LLMEdit(original="foods", corrected="food", category="Nouns", rule="Food обычно неисчисляемое."),
        LLMEdit(original="want go", corrected="want to go", category="Infinitive", rule="После want нужен to."),
        LLMEdit(original="in future", corrected="in the future", category="Articles", rule="Устойчивое выражение."),
        LLMEdit(original="interesting", corrected="interested", category="-ed / -ing", rule="-ed — ваши чувства."),
        LLMEdit(original="their", corrected="its", category="Pronouns", rule="Its — про страну."),
        LLMEdit(original="summer,", corrected="Summer", category="Punctuation", rule="dropped: case only"),
    ],
    follow_up_suggestions=["Когда нужен Past Simple?", "Ещё примеры на -ed / -ing", "third is trimmed"],
)

PROFILE = {"name": "Alibek", "native_language": "ru", "level": "intermediate", "interests": ["travel", "food"]}


@pytest.fixture
def fake_ai() -> FakeTutor:
    return FakeTutor()


@pytest.fixture
def db_name() -> Iterator[str]:
    name = f"chatty_test_{uuid.uuid4().hex[:12]}"
    yield name
    with MongoClient(MONGODB_URL, serverSelectionTimeoutMS=3000) as client:
        client.drop_database(name)


@pytest.fixture
def raw_db(db_name: str) -> Iterator:
    """Synchronous handle on the test database, for arranging and inspecting data."""
    with MongoClient(MONGODB_URL, tz_aware=True) as client:
        yield client[db_name]


@pytest.fixture
def client(fake_ai: FakeTutor, db_name: str) -> Iterator[TestClient]:
    settings = Settings(mongodb_url=MONGODB_URL, mongodb_db=db_name, openai_api_key=None)
    with TestClient(create_app(settings, ai=fake_ai)) as test_client:
        yield test_client


def device_headers(tz: str = "Asia/Almaty") -> dict[str, str]:
    return {"X-Device-Id": str(uuid.uuid4()), "X-Timezone": tz}


@pytest.fixture
def headers() -> dict[str, str]:
    return device_headers()


@pytest.fixture
def onboarded(client: TestClient, headers: dict[str, str]) -> dict[str, str]:
    response = client.put("/v1/me", json=PROFILE, headers=headers)
    assert response.status_code == 200, response.text
    return headers
