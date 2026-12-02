from __future__ import annotations

import unicodedata

from bson import ObjectId
from fastapi import APIRouter, Response, status
from pymongo import DESCENDING
from pymongo.errors import DuplicateKeyError

from ..ai import AIUnavailableError
from ..db import parse_object_id, utcnow
from ..deps import AIDep, CallerDep, DbDep, load_user
from ..errors import APIError, ai_unavailable, not_found
from ..schemas import SavedWord, SaveWord, WordCard, WordLookup
from ..tutoring import learner_from
from ..views import word_view

router = APIRouter(prefix="/v1/words", tags=["words"])

_EDGE = "\"'`.,!?;:()[]{}<>«»“”‘’…—–-*_"


def _has_letters(text: str) -> bool:
    return any(ch.isalpha() for ch in text)


def _clip(text: str | None, limit: int) -> str:
    return " ".join((text or "").split())[:limit]


def _word_key(word: str) -> str:
    # NFC so that "café" typed two different ways is one saved word.
    word = unicodedata.normalize("NFC", word).replace("’", "'")
    return " ".join(word.strip(_EDGE).casefold().split())


@router.post("/lookup", response_model=WordCard)
async def lookup_word(body: WordLookup, caller: CallerDep, db: DbDep, ai: AIDep) -> WordCard:
    """Dictionary card for a word tapped in a tutor message, explained in its context."""
    word = body.word.strip(_EDGE)
    if not _has_letters(word):
        raise APIError(422, "validation_error", "word: must contain letters.")
    user = await load_user(db, caller)
    try:
        card = await ai.word_card(learner_from(user, None), word, body.context)
    except AIUnavailableError:
        raise ai_unavailable() from None
    # The card's limits must not turn an odd model answer into a 500.
    lemma = card.word.strip()
    return WordCard(
        word=lemma if 0 < len(lemma) <= 60 else word,
        ipa=_clip(card.ipa, 100),
        part_of_speech=_clip(card.part_of_speech, 60),
        translation=_clip(card.translation, 300),
        definition=_clip(card.definition, 600),
        example=_clip(card.example, 600),
        note=_clip(card.note, 600) or None,
    )


@router.get("", response_model=list[SavedWord])
async def list_words(caller: CallerDep, db: DbDep) -> list[SavedWord]:
    cursor = db.words.find({"device_id": caller.device_id}).sort(
        [("created_at", DESCENDING), ("_id", DESCENDING)]
    )
    return [word_view(doc) async for doc in cursor]


@router.post(
    "",
    response_model=SavedWord,
    status_code=status.HTTP_201_CREATED,
    responses={200: {"description": "The word was already saved; the existing entry is returned."}},
)
async def save_word(body: SaveWord, caller: CallerDep, db: DbDep, response: Response) -> SavedWord:
    key = _word_key(body.word)
    if not _has_letters(key):  # same rule as lookup: "_", "@@@" or "123" are not words
        raise APIError(422, "validation_error", "word: must contain letters.")
    doc = {
        "_id": ObjectId(),
        "device_id": caller.device_id,
        "word_key": key,
        **body.model_dump(),
        "created_at": utcnow(),
    }
    try:
        await db.words.insert_one(doc)
    except DuplicateKeyError:
        existing = await db.words.find_one({"device_id": caller.device_id, "word_key": key})
        if existing is None:  # deleted in between
            raise APIError(409, "conflict", "Please retry.") from None
        response.status_code = status.HTTP_200_OK
        return word_view(existing)
    return word_view(doc)


@router.delete("/{word_id}", status_code=204)
async def delete_word(word_id: str, caller: CallerDep, db: DbDep) -> Response:
    oid = parse_object_id(word_id)
    result = await db.words.delete_one({"_id": oid, "device_id": caller.device_id}) if oid else None
    if result is None or result.deleted_count == 0:
        raise not_found("word")
    return Response(status_code=204)
