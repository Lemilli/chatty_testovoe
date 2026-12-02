"""Runtime configuration, read once from the environment."""

from __future__ import annotations

import logging
import os
from dataclasses import dataclass
from pathlib import Path

log = logging.getLogger(__name__)

DEFAULT_MODEL = "gpt-6-luna"


@dataclass(frozen=True)
class Settings:
    mongodb_url: str = "mongodb://localhost:27017"
    mongodb_db: str = "chatty"
    openai_api_key: str | None = None
    openai_model: str = DEFAULT_MODEL
    # Optional: only sent when set, because not every model accepts it.
    openai_reasoning_effort: str | None = None
    openai_timeout_s: float = 45.0
    # How many previous messages of a conversation the tutor sees.
    history_limit: int = 20

    @classmethod
    def from_env(cls) -> Settings:
        return cls(
            mongodb_url=os.getenv("MONGODB_URL", cls.mongodb_url),
            mongodb_db=os.getenv("MONGODB_DB", cls.mongodb_db),
            openai_api_key=_read_api_key(),
            openai_model=os.getenv("OPENAI_MODEL") or DEFAULT_MODEL,
            openai_reasoning_effort=os.getenv("OPENAI_REASONING_EFFORT") or None,
            openai_timeout_s=float(os.getenv("OPENAI_TIMEOUT_S", cls.openai_timeout_s)),
            history_limit=int(os.getenv("HISTORY_LIMIT", cls.history_limit)),
        )


def _read_api_key() -> str | None:
    """Key from the file named by OPENAI_API_KEY_FILE (Docker secret), else OPENAI_API_KEY.

    The key itself is never logged.
    """
    key_file = os.getenv("OPENAI_API_KEY_FILE")
    if key_file:
        path = Path(key_file)
        try:
            key = path.read_text(encoding="utf-8").strip()
        except FileNotFoundError:
            log.warning("OPENAI_API_KEY_FILE points to a missing file: %s", path)
        except PermissionError:
            log.warning("OPENAI_API_KEY_FILE is not readable by the server process: %s", path)
        else:
            if key:
                return key
            log.warning("OPENAI_API_KEY_FILE is empty: %s", path)
    key = os.getenv("OPENAI_API_KEY", "").strip()
    return key or None
