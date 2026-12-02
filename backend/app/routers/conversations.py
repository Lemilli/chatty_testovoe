from __future__ import annotations

import asyncio
import logging
from contextlib import asynccontextmanager

from bson import ObjectId
from fastapi import APIRouter, Request, Response, status
from pymongo import DESCENDING
from pymongo.asynchronous.database import AsyncDatabase
from pymongo.errors import BulkWriteError

from ..ai import AIUnavailableError
from ..catalog import topic_titles
from ..db import parse_object_id, utcnow
from ..deps import AIDep, Caller, CallerDep, DbDep, load_user
from ..errors import APIError, ai_unavailable, not_found
from ..schemas import ConversationDetail, ConversationSummary, CreateConversation, MessagePair, SendMessage
from ..tutoring import (
    build_correction,
    build_hint,
    context_for,
    preview,
    tutor_message_doc,
    tutor_translation,
    user_message_doc,
)
from ..views import conversation_view, message_view

log = logging.getLogger(__name__)

router = APIRouter(prefix="/v1/conversations", tags=["conversations"])

MESSAGE_ORDER = [("created_at", 1), ("_id", 1)]
AVOID_OPENERS = 5


async def _load_conversation(db: AsyncDatabase, caller: Caller, conversation_id: str) -> dict:
    oid = parse_object_id(conversation_id)
    conv = await db.conversations.find_one({"_id": oid, "device_id": caller.device_id}) if oid else None
    if conv is None:
        raise not_found("conversation")
    return conv



# In-flight sends by "conversation:client_id". The API runs as one process (see Dockerfile),
# so an in-memory lock is enough to serialise duplicates of the same message.
_inflight: dict[str, list] = {}


@asynccontextmanager
async def _one_at_a_time(key: str):
    entry = _inflight.setdefault(key, [asyncio.Lock(), 0])
    entry[1] += 1
    try:
        async with entry[0]:
            yield
    finally:
        entry[1] -= 1
        if entry[1] == 0:
            _inflight.pop(key, None)

@router.get("", response_model=list[ConversationSummary])
async def list_conversations(caller: CallerDep, db: DbDep) -> list[ConversationSummary]:
    cursor = db.conversations.find({"device_id": caller.device_id}).sort(
        [("updated_at", DESCENDING), ("_id", DESCENDING)]
    )
    return [conversation_view(doc) async for doc in cursor]


@router.post("", response_model=ConversationDetail, status_code=status.HTTP_201_CREATED)
async def create_conversation(
    body: CreateConversation, caller: CallerDep, db: DbDep, ai: AIDep
) -> ConversationDetail:
    """Start a conversation; Chatty writes the first message. Nothing is stored if the AI fails."""
    user = await load_user(db, caller)
    # Chatty introduces herself once per learner, not again after they delete their conversations.
    first_ever = not user.get("introduced") and (
        await db.conversations.count_documents({"device_id": caller.device_id}, limit=1) == 0
    )
    previous = db.conversations.find(
        {"device_id": caller.device_id, "topic_id": body.topic_id, "opening_question": {"$type": "string"}},
        {"opening_question": 1},
    ).sort("created_at", DESCENDING).limit(AVOID_OPENERS)
    avoid = [doc["opening_question"] async for doc in previous]

    now = utcnow()
    ctx = context_for(user, body.topic_id, [], now.astimezone(caller.tz))
    try:
        opening = await ai.opening(ctx, first_ever=first_ever, avoid_questions=avoid)
    except AIUnavailableError:
        raise ai_unavailable() from None

    title, subtitle = topic_titles(body.topic_id)
    hint = build_hint(opening.hint)
    conversation = {
        "_id": ObjectId(),
        "device_id": caller.device_id,
        "topic_id": body.topic_id,
        "title": title,
        "subtitle": subtitle,
        "last_message_preview": preview(opening.text),
        "message_count": 1,
        "opening_question": hint["question"],
        "created_at": now,
        "updated_at": now,
    }
    message = tutor_message_doc(
        conversation_id=conversation["_id"],
        device_id=caller.device_id,
        text=opening.text,
        translation=tutor_translation(user, opening.translation),
        hint=hint,
        quick_replies=opening.quick_replies,
        created_at=now,
    )
    await db.conversations.insert_one(conversation)
    try:
        await db.messages.insert_one(message)
    except Exception:
        await db.conversations.delete_one({"_id": conversation["_id"]})
        raise
    if not user.get("introduced"):
        await db.users.update_one({"_id": caller.device_id}, {"$set": {"introduced": True}})
    return ConversationDetail(
        conversation=conversation_view(conversation), messages=[message_view(message)]
    )


@router.get("/{conversation_id}", response_model=ConversationDetail)
async def get_conversation(conversation_id: str, caller: CallerDep, db: DbDep) -> ConversationDetail:
    conv = await _load_conversation(db, caller, conversation_id)
    cursor = db.messages.find({"conversation_id": conv["_id"]}).sort(MESSAGE_ORDER)
    return ConversationDetail(
        conversation=conversation_view(conv), messages=[message_view(m) async for m in cursor]
    )


@router.delete("/{conversation_id}", status_code=204)
async def delete_conversation(conversation_id: str, caller: CallerDep, db: DbDep) -> Response:
    conv = await _load_conversation(db, caller, conversation_id)
    await db.conversations.delete_one({"_id": conv["_id"]})
    await db.messages.delete_many({"conversation_id": conv["_id"]})
    return Response(status_code=204)


async def _find_pair(db: AsyncDatabase, conversation_id: ObjectId, client_id: str) -> MessagePair | None:
    user_msg = await db.messages.find_one(
        {"conversation_id": conversation_id, "role": "user", "client_id": client_id}
    )
    if user_msg is None:
        return None
    tutor_msg = await db.messages.find_one(
        {"conversation_id": conversation_id, "role": "tutor", "reply_to": user_msg["_id"]}
    )
    if tutor_msg is None:
        return None
    return MessagePair(user_message=message_view(user_msg), tutor_message=message_view(tutor_msg))


async def _wait_for_pair(db: AsyncDatabase, conversation_id: ObjectId, client_id: str) -> MessagePair | None:
    # A concurrent request with the same client_id may be finishing its write right now.
    for _ in range(10):
        pair = await _find_pair(db, conversation_id, client_id)
        if pair is not None:
            return pair
        await asyncio.sleep(0.2)
    return None


def _is_duplicate(exc: BulkWriteError) -> bool:
    return any(err.get("code") == 11000 for err in exc.details.get("writeErrors", []))


@router.post("/{conversation_id}/messages", response_model=MessagePair)
async def send_message(
    conversation_id: str, body: SendMessage, request: Request, caller: CallerDep, db: DbDep, ai: AIDep
) -> MessagePair:
    """Check the learner's message and get Chatty's reply in one model call.

    Idempotent per client_id: a retry returns the stored pair without calling the AI again.
    If the AI fails, nothing is stored and the client can retry with the same client_id.
    """
    conv = await _load_conversation(db, caller, conversation_id)
    client_id = str(body.client_id)
    # A retry that arrives while the first request is still waiting for the model (the client
    # timed out first) waits for it and returns the stored pair instead of paying for a second call.
    async with _one_at_a_time(f"{conv['_id']}:{client_id}"):
        if (pair := await _find_pair(db, conv["_id"], client_id)) is not None:
            return pair

        user = await load_user(db, caller)
        limit = request.app.state.settings.history_limit
        recent = db.messages.find({"conversation_id": conv["_id"]}).sort(
            [("created_at", -1), ("_id", -1)]
        ).limit(limit)
        history = list(reversed([m async for m in recent]))

        received_at = utcnow()
        ctx = context_for(user, conv.get("topic_id"), history, received_at.astimezone(caller.tz))
        try:
            result = await ai.reply(ctx, body.text)
        except AIUnavailableError:
            raise ai_unavailable() from None

        replied_at = max(utcnow(), received_at)
        user_doc = user_message_doc(
            conversation_id=conv["_id"],
            device_id=caller.device_id,
            text=body.text,
            client_id=client_id,
            input_kind=body.input,
            correction=build_correction(body.text, result.correction),
            created_at=received_at,
        )
        tutor_doc = tutor_message_doc(
            conversation_id=conv["_id"],
            device_id=caller.device_id,
            text=result.reply,
            translation=tutor_translation(user, result.reply_translation),
            hint=build_hint(result.hint),
            reply_to=user_doc["_id"],
            created_at=replied_at,
        )

        for _ in range(2):
            try:
                await db.messages.insert_many([user_doc, tutor_doc], ordered=True)
                break
            except BulkWriteError as exc:
                if not _is_duplicate(exc):
                    raise
                # Same client_id already stored by a concurrent request: return that pair.
                if (pair := await _wait_for_pair(db, conv["_id"], client_id)) is not None:
                    return pair
                # A user message without a reply is left over from a crashed request: replace it.
                log.warning("Replacing orphan user message (conversation=%s)", conv["_id"])
                await db.messages.delete_one(
                    {"conversation_id": conv["_id"], "role": "user", "client_id": client_id}
                )
        else:
            raise APIError(409, "conflict", "This message is already being processed. Please retry.")

        updated = await db.conversations.update_one(
            {"_id": conv["_id"], "device_id": caller.device_id},
            {
                "$set": {"updated_at": replied_at, "last_message_preview": preview(tutor_doc["text"])},
                "$inc": {"message_count": 2},
            },
        )
        if updated.matched_count == 0:
            # The conversation was deleted while Chatty was thinking.
            await db.messages.delete_many({"_id": {"$in": [user_doc["_id"], tutor_doc["_id"]]}})
            raise not_found("conversation")

        return MessagePair(user_message=message_view(user_doc), tutor_message=message_view(tutor_doc))
