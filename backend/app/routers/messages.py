from __future__ import annotations

from fastapi import APIRouter, status

from ..ai import AIUnavailableError, CorrectionReview
from ..db import parse_object_id, utcnow
from ..deps import AIDep, CallerDep, DbDep, load_user
from ..errors import APIError, ai_unavailable, not_found
from ..schemas import AskFollowUp, FollowUp
from ..tutoring import learner_from

router = APIRouter(prefix="/v1/messages", tags=["conversations"])

MAX_FOLLOW_UPS = 10
REVIEWABLE = ("fixed", "translated")


def _limit_reached() -> APIError:
    return APIError(
        400, "follow_up_limit_reached", f"You can ask up to {MAX_FOLLOW_UPS} questions about one message."
    )


@router.post("/{message_id}/follow-ups", response_model=FollowUp, status_code=status.HTTP_201_CREATED)
async def ask_follow_up(
    message_id: str, body: AskFollowUp, caller: CallerDep, db: DbDep, ai: AIDep
) -> FollowUp:
    """Ask Chatty a question about the corrections of one of your messages (Explain sheet).

    The answer is stored on the message, so the Q&A history is there when Explain is reopened.
    If the AI fails, nothing is stored.
    """
    oid = parse_object_id(message_id)
    query = {"_id": oid, "device_id": caller.device_id, "role": "user"}
    message = await db.messages.find_one(query) if oid else None
    if message is None:
        raise not_found("message")
    correction = message.get("correction") or {}
    if correction.get("type") not in REVIEWABLE:
        raise APIError(400, "no_corrections", "This message has no corrections to ask about.")
    previous = message.get("follow_ups") or []
    if len(previous) >= MAX_FOLLOW_UPS:
        raise _limit_reached()

    user = await load_user(db, caller)
    review = CorrectionReview(
        original=message["text"],
        corrected=correction.get("corrected_text", ""),
        edits=correction.get("edits", []),
        previous=[(f["question"], f["answer"]) for f in previous],
    )
    try:
        result = await ai.follow_up(learner_from(user, None), review, body.question)
    except AIUnavailableError:
        raise ai_unavailable() from None

    item = {"question": body.question, "answer": result.answer.strip(), "created_at": utcnow()}
    # Atomic limit check: only push while the message has fewer than MAX_FOLLOW_UPS answers.
    updated = await db.messages.update_one(
        {**query, f"follow_ups.{MAX_FOLLOW_UPS - 1}": {"$exists": False}},
        {"$push": {"follow_ups": item}},
    )
    if updated.matched_count == 0:
        if await db.messages.count_documents(query, limit=1) == 0:
            raise not_found("message")  # deleted while Chatty was answering
        raise _limit_reached()
    return FollowUp(**item)
