from __future__ import annotations

from fastapi import APIRouter

from ..catalog import TOPICS
from ..db import utcnow
from ..deps import CallerDep, DbDep
from ..schemas import Stats, Topic
from ..stats import load_stats

router = APIRouter(prefix="/v1", tags=["topics & stats"])


@router.get("/topics", response_model=list[Topic])
async def list_topics(_: CallerDep) -> list[Topic]:
    return [Topic(id=tid, title=title, subtitle=subtitle) for tid, title, subtitle in TOPICS]


@router.get("/stats", response_model=Stats)
async def get_stats(caller: CallerDep, db: DbDep) -> Stats:
    return await load_stats(db, caller.device_id, caller.tz, utcnow())
