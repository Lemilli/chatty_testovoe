"""Request dependencies: who is calling (device) and in which timezone."""

from __future__ import annotations

from dataclasses import dataclass
from typing import Annotated
from uuid import UUID
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

from fastapi import Depends, Header, Request
from pymongo.asynchronous.database import AsyncDatabase

from .ai import TutorAI
from .errors import APIError, not_onboarded

UTC_ZONE = ZoneInfo("UTC")


@dataclass(frozen=True)
class Caller:
    device_id: str
    tz: ZoneInfo


def get_caller(
    x_device_id: Annotated[str | None, Header()] = None,
    x_timezone: Annotated[str | None, Header()] = None,
) -> Caller:
    try:
        device_id = str(UUID((x_device_id or "").strip()))
    except ValueError:
        raise APIError(400, "invalid_device_id", "X-Device-Id header must be a UUID.") from None
    return Caller(device_id=device_id, tz=_zone(x_timezone))


def _zone(name: str | None) -> ZoneInfo:
    # An unknown or missing timezone falls back to UTC instead of failing the request.
    if not name:
        return UTC_ZONE
    try:
        return ZoneInfo(name.strip())
    except (ZoneInfoNotFoundError, ValueError, OSError):
        return UTC_ZONE


def get_db(request: Request) -> AsyncDatabase:
    return request.app.state.db


def get_ai(request: Request) -> TutorAI:
    return request.app.state.ai


CallerDep = Annotated[Caller, Depends(get_caller)]
DbDep = Annotated[AsyncDatabase, Depends(get_db)]
AIDep = Annotated[TutorAI, Depends(get_ai)]


async def load_user(db: AsyncDatabase, caller: Caller) -> dict:
    user = await db.users.find_one({"_id": caller.device_id})
    if user is None:
        raise not_onboarded()
    return user
