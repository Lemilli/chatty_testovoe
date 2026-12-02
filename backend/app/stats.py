"""Learning stats, computed from the learner's own messages in their timezone."""

from __future__ import annotations

from collections.abc import Iterable
from datetime import date, datetime, timedelta
from zoneinfo import ZoneInfo

from pymongo.asynchronous.database import AsyncDatabase

from .schemas import Stats


def streak(days: set[date], today: date) -> int:
    """Consecutive days with practice, ending today — or yesterday, since today's streak is
    not lost until the day is over."""
    day = today if today in days else today - timedelta(days=1)
    count = 0
    while day in days:
        count += 1
        day -= timedelta(days=1)
    return count


def compute_stats(messages: Iterable[dict], tz: ZoneInfo, now: datetime) -> Stats:
    today = now.astimezone(tz).date()
    days: set[date] = set()
    total = checked = perfect = words_today = 0
    for msg in messages:
        total += 1
        local_day = msg["created_at"].astimezone(tz).date()
        days.add(local_day)
        kind = (msg.get("correction") or {}).get("type")
        if kind in ("none", "fixed"):  # "translated" was not written in English
            checked += 1
            perfect += kind == "none"
            if local_day == today:
                words_today += msg.get("word_count", 0)
    return Stats(
        streak_days=streak(days, today),
        words_today=words_today,
        accuracy=round(perfect / checked, 4) if checked else 0.0,
        messages_total=total,
    )


async def load_stats(db: AsyncDatabase, device_id: str, tz: ZoneInfo, now: datetime) -> Stats:
    cursor = db.messages.find(
        {"device_id": device_id, "role": "user"},
        {"created_at": 1, "correction.type": 1, "word_count": 1, "_id": 0},
    )
    return compute_stats([m async for m in cursor], tz, now)
