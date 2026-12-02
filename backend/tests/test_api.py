from __future__ import annotations

import uuid
from datetime import UTC, datetime, timedelta

from bson import ObjectId
from fastapi.testclient import TestClient

from app.ai import LLMCorrection
from tests.conftest import PROFILE, SAMPLE, SAMPLE_CORRECTION, SAMPLE_FIXED, FakeTutor, device_headers


def start(client: TestClient, headers: dict, topic_id: str | None = "travel") -> dict:
    response = client.post("/v1/conversations", json={"topic_id": topic_id}, headers=headers)
    assert response.status_code == 201, response.text
    return response.json()


def send(client: TestClient, headers: dict, conv_id: str, text: str, client_id: str | None = None):
    body = {"text": text, "client_id": client_id or str(uuid.uuid4()), "input": "text"}
    return client.post(f"/v1/conversations/{conv_id}/messages", json=body, headers=headers)


# --- basics & profile -------------------------------------------------------


def test_health(client: TestClient) -> None:
    assert client.get("/health").json() == {"status": "ok"}


def test_device_id_is_required(client: TestClient) -> None:
    response = client.get("/v1/me", headers={"X-Device-Id": "not-a-uuid"})
    assert response.status_code == 400
    assert response.json()["error"]["code"] == "invalid_device_id"


def test_profile_lifecycle(client: TestClient, headers: dict) -> None:
    response = client.get("/v1/me", headers=headers)
    assert response.status_code == 404
    assert response.json() == {
        "error": {"code": "not_onboarded", "message": response.json()["error"]["message"]}
    }

    response = client.put("/v1/me", json={"name": "Alibek"}, headers=headers)
    assert response.status_code == 422
    assert response.json()["error"]["code"] == "validation_error"

    response = client.put("/v1/me", json=PROFILE, headers=headers)
    assert response.status_code == 200
    user = response.json()
    assert user["settings"] == {"autoplay": True, "speech_rate": "normal"}
    assert user["interests"] == ["travel", "food"]
    assert user["created_at"].endswith("Z")

    response = client.put(
        "/v1/me", json={"level": "advanced", "settings": {"speech_rate": "slow"}}, headers=headers
    )
    assert response.status_code == 200
    updated = response.json()
    assert updated["level"] == "advanced"
    assert updated["name"] == "Alibek"
    assert updated["settings"] == {"autoplay": True, "speech_rate": "slow"}
    assert updated["created_at"] == user["created_at"]
    assert client.get("/v1/me", headers=headers).json() == updated


def test_profile_validation(client: TestClient, headers: dict) -> None:
    bad = [
        {**PROFILE, "level": "expert"},
        {**PROFILE, "interests": ["travel", "cooking"]},
        {**PROFILE, "native_language": "Russian"},
        {**PROFILE, "name": "   "},
        {**PROFILE, "unknown": 1},
    ]
    for body in bad:
        response = client.put("/v1/me", json=body, headers=headers)
        assert response.status_code == 422, body
        assert response.json()["error"]["code"] == "validation_error"


def test_topics(client: TestClient, headers: dict) -> None:
    topics = client.get("/v1/topics", headers=headers).json()
    assert len(topics) == 12
    assert topics[0] == {"id": "travel", "title": "Travel", "subtitle": "Your best trip"}


# --- conversations ---------------------------------------------------------


def test_conversation_needs_profile(client: TestClient, headers: dict, fake_ai: FakeTutor) -> None:
    response = client.post("/v1/conversations", json={"topic_id": None}, headers=headers)
    assert response.status_code == 404
    assert response.json()["error"]["code"] == "not_onboarded"
    assert fake_ai.calls == []


def test_unknown_topic_is_rejected(client: TestClient, onboarded: dict) -> None:
    response = client.post("/v1/conversations", json={"topic_id": "cooking"}, headers=onboarded)
    assert response.status_code == 422


def test_create_conversation(client: TestClient, onboarded: dict, fake_ai: FakeTutor) -> None:
    data = start(client, onboarded)
    conv, messages = data["conversation"], data["messages"]
    assert conv["title"] == "Travel" and conv["subtitle"] == "Your best trip"
    assert conv["message_count"] == 1
    assert len(messages) == 1
    first = messages[0]
    assert first["role"] == "tutor"
    assert first["text"].startswith("Hi Alibek! I'm Chatty")
    assert first["quick_replies"] == ["The mountains", "A city in Europe", "I'm not sure"]
    assert first["hint"]["ideas"] == ["Name a dish", "Say why you liked it"]
    assert first["translation"]
    assert first["correction"] is None and first["client_id"] is None
    assert conv["last_message_preview"] == first["text"]

    # The second conversation is not "first ever" and avoids repeating the last opener.
    free = start(client, onboarded, topic_id=None)
    assert free["conversation"]["title"] == "Free talk"
    assert free["conversation"]["topic_id"] is None
    start(client, onboarded, topic_id="travel")
    openings = [c for kind, c in fake_ai.calls if kind == "opening"]
    assert [o["first_ever"] for o in openings] == [True, False, False]
    assert openings[2]["avoid"] == ["Which dish did you like the most?"]
    assert openings[0]["ctx"].learner.local_time.tzinfo is not None

    listed = client.get("/v1/conversations", headers=onboarded).json()
    assert len(listed) == 3
    assert listed[-1]["id"] == conv["id"]  # newest first


def test_ai_failure_creates_nothing(client: TestClient, onboarded: dict, fake_ai: FakeTutor) -> None:
    fake_ai.fail = True
    response = client.post("/v1/conversations", json={"topic_id": "food"}, headers=onboarded)
    assert response.status_code == 502
    assert response.json()["error"]["code"] == "ai_unavailable"
    assert client.get("/v1/conversations", headers=onboarded).json() == []


def test_message_with_mistakes(client: TestClient, onboarded: dict, fake_ai: FakeTutor) -> None:
    conv_id = start(client, onboarded)["conversation"]["id"]
    fake_ai.next_correction = SAMPLE_CORRECTION
    response = send(client, onboarded, conv_id, f"  {SAMPLE} ")
    assert response.status_code == 200, response.text
    pair = response.json()

    user = pair["user_message"]
    assert user["text"] == SAMPLE  # trimmed
    assert user["role"] == "user" and user["input"] == "text"
    assert user["translation"] is None and user["hint"] is None and user["quick_replies"] == []
    correction = user["correction"]
    assert correction["type"] == "fixed"
    assert correction["corrected_text"] == SAMPLE_FIXED
    assert {"type": "ins", "text": "visited"} in correction["segments"]
    assert correction["edits"][2] == {
        "from": "want go", "to": "want to go", "category": "Infinitive", "rule": "После want нужен to."
    }
    assert correction["follow_up_suggestions"] == ["Когда нужен Past Simple?", "Ещё примеры на -ed / -ing"]
    assert user["follow_ups"] == []

    tutor = pair["tutor_message"]
    assert tutor["role"] == "tutor" and tutor["text"].endswith("?")
    assert tutor["translation"] and tutor["hint"]["phrases"]
    assert tutor["quick_replies"] == [] and tutor["follow_ups"] == []
    assert tutor["created_at"] >= user["created_at"]

    # The model saw the opening as history and the learner's message last.
    ctx = [c for kind, c in fake_ai.calls if kind == "reply"][0]
    assert [t.role for t in ctx["ctx"].history] == ["tutor"]
    assert ctx["message"] == SAMPLE

    detail = client.get(f"/v1/conversations/{conv_id}", headers=onboarded).json()
    assert [m["id"] for m in detail["messages"][1:]] == [user["id"], tutor["id"]]
    assert detail["messages"][1] == user and detail["messages"][2] == tutor
    assert detail["conversation"]["message_count"] == 3
    assert detail["conversation"]["last_message_preview"] == tutor["text"]
    assert detail["conversation"]["updated_at"] == tutor["created_at"]


def test_perfect_message(client: TestClient, onboarded: dict) -> None:
    conv_id = start(client, onboarded)["conversation"]["id"]
    pair = send(client, onboarded, conv_id, "i think the mountains are the best").json()
    assert pair["user_message"]["correction"] == {
        "type": "none",
        "corrected_text": "i think the mountains are the best",
        "segments": [{"type": "equal", "text": "i think the mountains are the best"}],
        "edits": [],
        "follow_up_suggestions": [],
    }


def test_retry_with_same_client_id_is_idempotent(client: TestClient, onboarded: dict, fake_ai: FakeTutor) -> None:
    conv_id = start(client, onboarded)["conversation"]["id"]
    client_id = str(uuid.uuid4())
    first = send(client, onboarded, conv_id, "Hello there", client_id)
    second = send(client, onboarded, conv_id, "Hello there", client_id)
    assert first.status_code == second.status_code == 200
    assert first.json() == second.json()
    assert fake_ai.count("reply") == 1
    detail = client.get(f"/v1/conversations/{conv_id}", headers=onboarded).json()
    assert len(detail["messages"]) == 3
    assert detail["conversation"]["message_count"] == 3


def test_ai_failure_stores_nothing_and_retry_works(client: TestClient, onboarded: dict, fake_ai: FakeTutor) -> None:
    conv_id = start(client, onboarded)["conversation"]["id"]
    client_id = str(uuid.uuid4())
    fake_ai.fail = True
    failed = send(client, onboarded, conv_id, "Hello", client_id)
    assert failed.status_code == 502
    assert failed.json()["error"]["code"] == "ai_unavailable"
    assert len(client.get(f"/v1/conversations/{conv_id}", headers=onboarded).json()["messages"]) == 1

    fake_ai.fail = False
    assert send(client, onboarded, conv_id, "Hello", client_id).status_code == 200


def test_message_validation(client: TestClient, onboarded: dict) -> None:
    conv_id = start(client, onboarded)["conversation"]["id"]
    for body in (
        {"text": "   ", "client_id": str(uuid.uuid4())},
        {"text": "x" * 1001, "client_id": str(uuid.uuid4())},
        {"text": "Hi", "client_id": "nope"},
        {"text": "Hi", "client_id": str(uuid.uuid4()), "input": "telepathy"},
    ):
        response = client.post(f"/v1/conversations/{conv_id}/messages", json=body, headers=onboarded)
        assert response.status_code == 422, body


def test_conversations_are_private_to_a_device(client: TestClient, onboarded: dict) -> None:
    conv_id = start(client, onboarded)["conversation"]["id"]
    other = device_headers()
    client.put("/v1/me", json=PROFILE, headers=other)
    assert client.get(f"/v1/conversations/{conv_id}", headers=other).status_code == 404
    assert send(client, other, conv_id, "Hi").status_code == 404
    assert client.delete(f"/v1/conversations/{conv_id}", headers=other).status_code == 404
    assert client.get("/v1/conversations/not-an-id", headers=onboarded).status_code == 404


def test_delete_conversation(client: TestClient, onboarded: dict, raw_db) -> None:
    conv_id = start(client, onboarded)["conversation"]["id"]
    send(client, onboarded, conv_id, "Hello")
    assert client.delete(f"/v1/conversations/{conv_id}", headers=onboarded).status_code == 204
    response = client.get(f"/v1/conversations/{conv_id}", headers=onboarded)
    assert response.status_code == 404
    assert response.json()["error"]["code"] == "conversation_not_found"
    assert raw_db.messages.count_documents({}) == 0


# --- stats & reset -----------------------------------------------------------


def test_stats(client: TestClient, onboarded: dict, fake_ai: FakeTutor, raw_db) -> None:
    assert client.get("/v1/stats", headers=onboarded).json() == {
        "streak_days": 0, "words_today": 0, "accuracy": 0.0, "messages_total": 0
    }
    conv_id = start(client, onboarded)["conversation"]["id"]
    fake_ai.next_correction = SAMPLE_CORRECTION
    send(client, onboarded, conv_id, SAMPLE)                       # 28 words, with mistakes
    send(client, onboarded, conv_id, "I loved the food there")     # 5 words, perfect
    fake_ai.next_correction = LLMCorrection(is_english=False, corrected_text="I like tea", edits=[])
    send(client, onboarded, conv_id, "Я люблю чай")                # not English: not counted

    stats = client.get("/v1/stats", headers=onboarded).json()
    assert stats == {"streak_days": 1, "words_today": 33, "accuracy": 0.5, "messages_total": 3}

    # Two earlier practice days (yesterday and the day before) extend the streak.
    device_id = onboarded["X-Device-Id"]
    now = datetime.now(UTC)
    for days_ago in (1, 2, 4):
        raw_db.messages.insert_one({
            "device_id": device_id, "conversation_id": ObjectId(), "client_id": str(uuid.uuid4()),
            "role": "user", "text": "old",
            "created_at": now - timedelta(days=days_ago), "word_count": 1,
            "correction": {"type": "none"},
        })
    stats = client.get("/v1/stats", headers=onboarded).json()
    assert stats["streak_days"] == 3
    assert stats["words_today"] == 33
    assert stats["messages_total"] == 6


def test_reset_progress_keeps_profile(client: TestClient, onboarded: dict, raw_db) -> None:
    conv_id = start(client, onboarded)["conversation"]["id"]
    send(client, onboarded, conv_id, "Hello")
    client.post("/v1/words", json={**_card(), "context": "a dish"}, headers=onboarded)
    other = device_headers()
    client.put("/v1/me", json=PROFILE, headers=other)
    start(client, other)

    assert client.delete("/v1/me/progress", headers=onboarded).status_code == 204
    assert client.get("/v1/conversations", headers=onboarded).json() == []
    assert client.get("/v1/words", headers=onboarded).json() == []
    assert client.get("/v1/stats", headers=onboarded).json()["messages_total"] == 0
    assert client.get("/v1/me", headers=onboarded).json()["name"] == "Alibek"
    assert len(client.get("/v1/conversations", headers=other).json()) == 1  # others untouched
    assert raw_db.messages.count_documents({"device_id": onboarded["X-Device-Id"]}) == 0


# --- words -------------------------------------------------------------------


def _card() -> dict:
    return {
        "word": "dish", "ipa": "/dɪʃ/", "part_of_speech": "noun", "translation": "блюдо",
        "definition": "Food prepared in a particular way.", "example": "This dish is spicy.", "note": None,
    }


def test_word_lookup_and_saving(client: TestClient, onboarded: dict, fake_ai: FakeTutor) -> None:
    response = client.post(
        "/v1/words/lookup", json={"word": "Dish,", "context": "Which dish did you like?"}, headers=onboarded
    )
    assert response.status_code == 200
    card = response.json()
    assert card["word"] == "dish" and card["note"].startswith("Здесь")
    assert fake_ai.calls[-1] == ("word", {"word": "Dish", "context": "Which dish did you like?"})

    saved = client.post("/v1/words", json={**card, "context": "Which dish did you like?"}, headers=onboarded)
    assert saved.status_code == 201
    again = client.post("/v1/words", json={**card, "word": "Dish", "context": "x"}, headers=onboarded)
    assert again.status_code == 200 and again.json()["id"] == saved.json()["id"]

    words = client.get("/v1/words", headers=onboarded).json()
    assert [w["word"] for w in words] == ["dish"]
    assert words[0]["context"] == "Which dish did you like?"

    word_id = words[0]["id"]
    assert client.delete(f"/v1/words/{word_id}", headers=onboarded).status_code == 204
    assert client.delete(f"/v1/words/{word_id}", headers=onboarded).status_code == 404


# --- follow-up questions (Explain) ---------------------------------------------


def _fixed_message(client: TestClient, headers: dict, fake_ai: FakeTutor) -> tuple[str, dict]:
    conv_id = start(client, headers)["conversation"]["id"]
    fake_ai.next_correction = SAMPLE_CORRECTION
    return conv_id, send(client, headers, conv_id, SAMPLE).json()["user_message"]


def ask(client: TestClient, headers: dict, message_id: str, question: str):
    return client.post(f"/v1/messages/{message_id}/follow-ups", json={"question": question}, headers=headers)


def test_follow_up_questions(client: TestClient, onboarded: dict, fake_ai: FakeTutor) -> None:
    conv_id, message = _fixed_message(client, onboarded, fake_ai)

    first = ask(client, onboarded, message["id"], "  Почему want to go?  ")
    assert first.status_code == 201, first.text
    body = first.json()
    assert body["question"] == "Почему want to go?"
    assert body["answer"].startswith("Ответ на «Почему want to go?»")
    assert body["created_at"].endswith("Z")

    second = ask(client, onboarded, message["id"], "А ещё примеры?").json()
    call = [c for kind, c in fake_ai.calls if kind == "follow_up"][-1]
    review = call["review"]
    assert review.original == SAMPLE and review.corrected == SAMPLE_FIXED
    assert review.edits[0]["from"] == "visit"
    assert review.previous == [(body["question"], body["answer"])]  # earlier Q&A is context
    assert call["learner"].native_language == "ru"

    # Stored on the message: visible when the conversation is reopened.
    detail = client.get(f"/v1/conversations/{conv_id}", headers=onboarded).json()
    stored = next(m for m in detail["messages"] if m["id"] == message["id"])
    assert stored["follow_ups"] == [body, second]


def test_follow_up_errors(client: TestClient, onboarded: dict, fake_ai: FakeTutor) -> None:
    conv_id, message = _fixed_message(client, onboarded, fake_ai)
    perfect = send(client, onboarded, conv_id, "I love it").json()

    response = ask(client, onboarded, perfect["user_message"]["id"], "Why?")
    assert response.status_code == 400 and response.json()["error"]["code"] == "no_corrections"
    assert ask(client, onboarded, perfect["tutor_message"]["id"], "Why?").status_code == 404
    assert ask(client, onboarded, "not-an-id", "Why?").status_code == 404
    other = device_headers()
    client.put("/v1/me", json=PROFILE, headers=other)
    response = ask(client, other, message["id"], "Why?")
    assert response.status_code == 404 and response.json()["error"]["code"] == "message_not_found"
    for question in ("   ", "x" * 301):
        assert ask(client, onboarded, message["id"], question).status_code == 422

    fake_ai.fail = True
    response = ask(client, onboarded, message["id"], "Why?")
    assert response.status_code == 502 and response.json()["error"]["code"] == "ai_unavailable"
    fake_ai.fail = False
    detail = client.get(f"/v1/conversations/{conv_id}", headers=onboarded).json()
    assert next(m for m in detail["messages"] if m["id"] == message["id"])["follow_ups"] == []


def test_follow_up_limit(client: TestClient, onboarded: dict, fake_ai: FakeTutor) -> None:
    _, message = _fixed_message(client, onboarded, fake_ai)
    for i in range(10):
        assert ask(client, onboarded, message["id"], f"Question {i}").status_code == 201
    response = ask(client, onboarded, message["id"], "One more")
    assert response.status_code == 400
    assert response.json()["error"]["code"] == "follow_up_limit_reached"
    assert fake_ai.count("follow_up") == 10


def test_translated_message_accepts_follow_ups(client: TestClient, onboarded: dict, fake_ai: FakeTutor) -> None:
    conv_id = start(client, onboarded)["conversation"]["id"]
    fake_ai.next_correction = LLMCorrection(
        is_english=False, corrected_text="I like tea", edits=[], follow_up_suggestions=["ignored"]
    )
    user = send(client, onboarded, conv_id, "Я люблю чай").json()["user_message"]
    assert user["correction"]["follow_up_suggestions"] == []
    assert ask(client, onboarded, user["id"], "Как сказать «очень»?").status_code == 201


# --- native language: English ------------------------------------------------


def test_english_native_speaker_gets_no_translations(client: TestClient, fake_ai: FakeTutor) -> None:
    headers = device_headers()
    client.put("/v1/me", json={**PROFILE, "native_language": "en"}, headers=headers)
    data = start(client, headers)
    assert data["messages"][0]["translation"] is None
    pair = send(client, headers, data["conversation"]["id"], "Hello").json()
    assert pair["tutor_message"]["translation"] is None
    detail = client.get(f"/v1/conversations/{data['conversation']['id']}", headers=headers).json()
    assert [m["translation"] for m in detail["messages"]] == [None, None, None]


def test_chatty_introduces_herself_once(client: TestClient, onboarded: dict, fake_ai: FakeTutor) -> None:
    conv_id = start(client, onboarded)["conversation"]["id"]
    assert client.delete(f"/v1/conversations/{conv_id}", headers=onboarded).status_code == 204
    start(client, onboarded)
    openings = [c for kind, c in fake_ai.calls if kind == "opening"]
    assert [o["first_ever"] for o in openings] == [True, False]


def test_saved_words_are_validated_like_lookups(client: TestClient, onboarded: dict) -> None:
    card = {"word": "dish", "ipa": "/dɪʃ/", "part_of_speech": "noun", "translation": "блюдо",
            "definition": "food", "example": "A tasty dish."}
    for junk in ["_", "@@@", "123"]:
        assert client.post("/v1/words", json={**card, "word": junk}, headers=onboarded).status_code == 422
    assert client.post("/v1/words", json={**card, "definition": "x" * 601}, headers=onboarded).status_code == 422
    first = client.post("/v1/words", json={**card, "word": "café"}, headers=onboarded)
    again = client.post("/v1/words", json={**card, "word": "café_"}, headers=onboarded)
    assert first.status_code == 201 and again.status_code == 200
    assert client.put("/v1/me", json={"native_language": "eng"}, headers=onboarded).status_code == 422
