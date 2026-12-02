from __future__ import annotations

from fastapi import APIRouter, Response
from pymongo import ReturnDocument

from ..db import utcnow
from ..deps import CallerDep, DbDep, load_user
from ..errors import APIError
from ..schemas import User, UserSettings, UserUpdate
from ..views import user_view

router = APIRouter(prefix="/v1/me", tags=["profile"])

REQUIRED_ON_CREATE = ("name", "native_language", "level")


@router.get("", response_model=User)
async def get_me(caller: CallerDep, db: DbDep) -> User:
    return user_view(await load_user(db, caller))


@router.put("", response_model=User)
async def put_me(body: UserUpdate, caller: CallerDep, db: DbDep) -> User:
    """Create the profile (onboarding) or update some of its fields."""
    now = utcnow()
    fields = body.model_dump(exclude_none=True, exclude={"settings"})
    updates: dict = {**fields, "updated_at": now}
    if body.settings is not None:
        for key, value in body.settings.model_dump(exclude_none=True).items():
            updates[f"settings.{key}"] = value

    existing = await db.users.find_one({"_id": caller.device_id}, {"_id": 1})
    if existing is None:
        missing = [f for f in REQUIRED_ON_CREATE if f not in fields]
        if missing:
            raise APIError(
                422,
                "validation_error",
                f"{', '.join(missing)} required to create a profile.",
            )
        defaults = UserSettings().model_dump()
        on_insert: dict = {"created_at": now}
        if "interests" not in fields:
            on_insert["interests"] = []
        for key, value in defaults.items():
            if f"settings.{key}" not in updates:
                on_insert[f"settings.{key}"] = value
        update = {"$set": updates, "$setOnInsert": on_insert}
    else:
        update = {"$set": updates}

    doc = await db.users.find_one_and_update(
        {"_id": caller.device_id}, update, upsert=True, return_document=ReturnDocument.AFTER
    )
    return user_view(doc)


@router.delete("/progress", status_code=204)
async def reset_progress(caller: CallerDep, db: DbDep) -> Response:
    """Delete conversations, messages and saved words. The profile stays."""
    query = {"device_id": caller.device_id}
    await db.messages.delete_many(query)
    await db.conversations.delete_many(query)
    await db.words.delete_many(query)
    return Response(status_code=204)
