"""MongoDB access (PyMongo async API) and index setup."""

from __future__ import annotations

from datetime import UTC, datetime

from bson import ObjectId
from bson.errors import InvalidId
from pymongo import ASCENDING, DESCENDING, AsyncMongoClient, IndexModel
from pymongo.asynchronous.database import AsyncDatabase


def utcnow() -> datetime:
    """Current UTC time at millisecond precision — what MongoDB stores — so a value returned
    right after a write is identical to the one read back later."""
    now = datetime.now(UTC)
    return now.replace(microsecond=now.microsecond // 1000 * 1000)


def parse_object_id(value: str) -> ObjectId | None:
    try:
        return ObjectId(value)
    except (InvalidId, TypeError):
        return None


def connect(url: str) -> AsyncMongoClient:
    return AsyncMongoClient(url, tz_aware=True, tzinfo=UTC, serverSelectionTimeoutMS=5000)


async def ensure_indexes(db: AsyncDatabase) -> None:
    await db.conversations.create_indexes(
        [
            IndexModel([("device_id", ASCENDING), ("updated_at", DESCENDING)]),
            IndexModel([("device_id", ASCENDING), ("topic_id", ASCENDING), ("created_at", DESCENDING)]),
        ]
    )
    await db.messages.create_indexes(
        [
            IndexModel([("conversation_id", ASCENDING), ("created_at", ASCENDING), ("_id", ASCENDING)]),
            # Idempotency: one user message per client_id within a conversation.
            IndexModel(
                [("conversation_id", ASCENDING), ("client_id", ASCENDING)],
                unique=True,
                partialFilterExpression={"role": "user"},
                name="uniq_client_id",
            ),
            IndexModel([("conversation_id", ASCENDING), ("reply_to", ASCENDING)]),
            IndexModel([("device_id", ASCENDING), ("role", ASCENDING), ("created_at", ASCENDING)]),
        ]
    )
    await db.words.create_indexes(
        [
            IndexModel([("device_id", ASCENDING), ("created_at", DESCENDING)]),
            IndexModel([("device_id", ASCENDING), ("word_key", ASCENDING)], unique=True),
        ]
    )
