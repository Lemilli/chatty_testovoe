"""Runtime configuration, read once from the environment."""

from __future__ import annotations

import os
from dataclasses import dataclass

DEFAULT_MODEL = "gpt-6-luna"


@dataclass(frozen=True)
class Settings:
    mongodb_url: str = "mongodb://localhost:27017"
    mongodb_db: str = "chatty"
    openai_api_key: str | None = None  # never logged
    openai_model: str = DEFAULT_MODEL
    # Optional: only sent when set, because not every model accepts it.
    openai_reasoning_effort: str | None = None
    # The learner waits at most this long for any AI answer (all attempts included). A minute leaves
    # room to retry through a dropped connection; normal answers still take ~4–7 s.
    openai_timeout_s: float = 60.0
    # If the model hasn't answered after this long, a second identical request is sent and the
    # first answer wins. Replies usually take ~4 s; this trades tokens for a short worst case.
    openai_hedge_after_s: float = 8.0
    # How many previous messages of a conversation the tutor sees.
    history_limit: int = 20

    @classmethod
    def from_env(cls) -> Settings:
        return cls(
            mongodb_url=os.getenv("MONGODB_URL", cls.mongodb_url),
            mongodb_db=os.getenv("MONGODB_DB", cls.mongodb_db),
            openai_api_key=os.getenv("OPENAI_API_KEY", "").strip() or None,
            openai_model=os.getenv("OPENAI_MODEL") or DEFAULT_MODEL,
            openai_reasoning_effort=os.getenv("OPENAI_REASONING_EFFORT") or None,
            openai_timeout_s=float(os.getenv("OPENAI_TIMEOUT_S", cls.openai_timeout_s)),
            openai_hedge_after_s=float(os.getenv("OPENAI_HEDGE_AFTER_S", cls.openai_hedge_after_s)),
            history_limit=int(os.getenv("HISTORY_LIMIT", cls.history_limit)),
        )

