"""Turning model output into stored messages: corrections, hints, previews."""

from __future__ import annotations

from datetime import datetime

from bson import ObjectId

from .ai import ChatTurn, ConversationContext, Learner, LLMCorrection, LLMHint
from .diff import count_words, has_changes, same_words, word_segments

PREVIEW_CHARS = 160


def build_correction(original: str, llm: LLMCorrection) -> dict:
    """Decide the correction type in code; the model only proposes a corrected text and edits."""
    corrected = " ".join(llm.corrected_text.split()) or original

    if not llm.is_english and not same_words(original, corrected):
        # Written in another language: show how to say it in English.
        return {
            "type": "translated",
            "corrected_text": corrected,
            "segments": [{"type": "del", "text": original}, {"type": "ins", "text": corrected}],
            "edits": [],
            "follow_up_suggestions": [],
        }

    segments = word_segments(original, corrected)
    if not has_changes(segments):
        return {
            "type": "none",
            "corrected_text": original,
            "segments": [{"type": "equal", "text": original}],
            "edits": [],
            "follow_up_suggestions": [],
        }

    edits = [
        {
            "from": edit.original.strip(),
            "to": edit.corrected.strip(),
            "category": edit.category.strip() or "Other",
            "rule": edit.rule.strip(),
        }
        for edit in llm.edits
        # Drop capitalisation / punctuation-only edits — they are not shown as mistakes.
        if not same_words(edit.original, edit.corrected)
    ]
    return {
        "type": "fixed",
        "corrected_text": corrected,
        "segments": segments,
        "edits": edits,
        "follow_up_suggestions": _clean(llm.follow_up_suggestions, 2),
    }


def _clean(items: list[str], limit: int) -> list[str]:
    return [s for s in (" ".join(i.split()) for i in items) if s][:limit]


def build_hint(llm: LLMHint) -> dict:
    return {
        "question": llm.question.strip(),
        "ideas": _clean(llm.ideas, 2),
        "phrases": _clean(llm.phrases, 4),
        "example": llm.example.strip(),
    }


def tutor_translation(user: dict, translation: str) -> str | None:
    """Tutor lines are not translated for learners whose native language is English."""
    if user.get("native_language") == "en":
        return None
    return translation.strip() or None


def preview(text: str) -> str:
    text = " ".join(text.split())
    if len(text) <= PREVIEW_CHARS:
        return text
    cut = text[:PREVIEW_CHARS].rsplit(" ", 1)[0]
    return cut.rstrip(",.;:!?—- ") + "…"


def learner_from(user: dict, local_time: datetime | None) -> Learner:
    return Learner(
        name=user["name"],
        native_language=user["native_language"],
        level=user["level"],
        interests=user.get("interests", []),
        local_time=local_time,
    )


def context_for(
    user: dict, topic_id: str | None, history: list[dict], local_time: datetime | None
) -> ConversationContext:
    return ConversationContext(
        learner=learner_from(user, local_time),
        topic_id=topic_id,
        history=[ChatTurn(role=m["role"], text=m["text"]) for m in history],
    )


def user_message_doc(
    *,
    conversation_id: ObjectId,
    device_id: str,
    text: str,
    client_id: str,
    input_kind: str,
    correction: dict,
    created_at: datetime,
) -> dict:
    return {
        "_id": ObjectId(),
        "conversation_id": conversation_id,
        "device_id": device_id,
        "role": "user",
        "text": text,
        "input": input_kind,
        "client_id": client_id,
        "correction": correction,
        "word_count": count_words(text),
        "created_at": created_at,
    }


def tutor_message_doc(
    *,
    conversation_id: ObjectId,
    device_id: str,
    text: str,
    translation: str | None,
    hint: dict,
    created_at: datetime,
    quick_replies: list[str] | None = None,
    reply_to: ObjectId | None = None,
) -> dict:
    return {
        "_id": ObjectId(),
        "conversation_id": conversation_id,
        "device_id": device_id,
        "role": "tutor",
        "text": text.strip(),
        "translation": translation,
        "hint": hint,
        "quick_replies": _clean(quick_replies or [], 3),
        "reply_to": reply_to,
        "created_at": created_at,
    }
