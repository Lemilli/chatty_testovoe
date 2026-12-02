"""Chatty API — FastAPI application factory."""

from __future__ import annotations

import logging
import os
from collections.abc import AsyncIterator
from contextlib import asynccontextmanager

from fastapi import FastAPI

from .ai import OpenAITutor, TutorAI
from .config import Settings
from .db import connect, ensure_indexes
from .errors import install_error_handlers
from .routers import catalog, conversations, me, messages, words

log = logging.getLogger("chatty")


def create_app(settings: Settings | None = None, ai: TutorAI | None = None) -> FastAPI:
    settings = settings or Settings.from_env()

    @asynccontextmanager
    async def lifespan(app: FastAPI) -> AsyncIterator[None]:
        client = connect(settings.mongodb_url)
        app.state.db = client[settings.mongodb_db]
        await ensure_indexes(app.state.db)
        owned_ai = None
        if ai is None:
            owned_ai = OpenAITutor(settings)
            if settings.openai_api_key is None:
                log.warning("OpenAI API key is not configured: AI endpoints will return 502")
        app.state.ai = ai or owned_ai
        log.info("Chatty API ready (model=%s, db=%s)", settings.openai_model, settings.mongodb_db)
        try:
            yield
        finally:
            if owned_ai is not None:
                await owned_ai.close()
            await client.close()

    app = FastAPI(
        title="Chatty API",
        version="1.0.0",
        description=(
            "Backend for Chatty, an English practice chat with an AI tutor. "
            "Every /v1 request needs an `X-Device-Id: <uuid>` header (the device is the user) "
            "and may send `X-Timezone: <IANA name>` for streaks and \"today\"."
        ),
        lifespan=lifespan,
    )
    app.state.settings = settings
    install_error_handlers(app)

    @app.get("/health", tags=["health"])
    async def health() -> dict[str, str]:
        return {"status": "ok"}

    for module in (me, catalog, conversations, messages, words):
        app.include_router(module.router)
    return app


logging.basicConfig(
    level=os.getenv("LOG_LEVEL", "INFO").upper(),
    format="%(asctime)s %(levelname)s %(name)s: %(message)s",
)
app = create_app()
