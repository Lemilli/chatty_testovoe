"""MongoDB documents -> API models."""

from __future__ import annotations

from .schemas import ConversationSummary, Message, SavedWord, User


def user_view(doc: dict) -> User:
    return User(
        name=doc["name"],
        native_language=doc["native_language"],
        level=doc["level"],
        interests=doc.get("interests", []),
        settings=doc.get("settings", {}),
        created_at=doc["created_at"],
    )


def conversation_view(doc: dict) -> ConversationSummary:
    return ConversationSummary(
        id=str(doc["_id"]),
        topic_id=doc.get("topic_id"),
        title=doc["title"],
        subtitle=doc["subtitle"],
        last_message_preview=doc.get("last_message_preview", ""),
        message_count=doc.get("message_count", 0),
        created_at=doc["created_at"],
        updated_at=doc["updated_at"],
    )


def message_view(doc: dict) -> Message:
    return Message(
        id=str(doc["_id"]),
        conversation_id=str(doc["conversation_id"]),
        role=doc["role"],
        text=doc["text"],
        created_at=doc["created_at"],
        input=doc.get("input"),
        client_id=doc.get("client_id"),
        correction=doc.get("correction"),
        follow_ups=doc.get("follow_ups") or [],
        translation=doc.get("translation"),
        hint=doc.get("hint"),
        quick_replies=doc.get("quick_replies") or [],
    )


def word_view(doc: dict) -> SavedWord:
    return SavedWord(
        id=str(doc["_id"]),
        word=doc["word"],
        ipa=doc["ipa"],
        part_of_speech=doc["part_of_speech"],
        translation=doc["translation"],
        definition=doc["definition"],
        example=doc["example"],
        note=doc.get("note"),
        context=doc.get("context", ""),
        created_at=doc["created_at"],
    )
