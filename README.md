# Chatty — English practice with an AI tutor

Test task: a Flutter iOS app for practising English in a chat with Chatty, an AI tutor. Chatty corrects you gently inside your own message bubble, explains each mistake in your native language and always has an idea of what to say next.

```
app/       Flutter iOS app
backend/   Python API: FastAPI + MongoDB + OpenAI
docs/      API contract (api.md), product research, design brief, design sources
```

## Backend

Requires Docker.

1. Put your OpenAI API key into `.env` in the repository root. The file is git-ignored, and compose reads it automatically:

   ```bash
   cp .env.example .env
   ```

   Then set `OPENAI_API_KEY=sk-…` in `.env`.
2. Start MongoDB and the API:

```bash
docker compose up --build
```

- API: `http://localhost:8000`, health check `GET /health`
- Interactive docs: http://localhost:8000/docs
- Contract: [docs/api.md](docs/api.md)

Run the tests (MongoDB from compose, AI mocked):

```bash
docker compose run --rm --build tests
```

### How it works

- **No sign-up.** The device is the user: every request carries `X-Device-Id` (a UUID) and `X-Timezone` (for streaks).
- **One model call per message.** OpenAI structured output returns the correction, the edits with rules in the learner's language, Chatty's reply, its translation and the "What to say?" hint together. Explain, Translate and the hint then open instantly with no extra request.
- **The server does the diff.** The model only proposes the corrected sentence. The backend computes the word-level `equal`/`del`/`ins` segments and decides `none`/`fixed`/`translated` itself. Capitalisation and punctuation alone never count as mistakes.
- **Safe retries.** Messages are idempotent per `client_id`. If the AI fails, nothing is stored and the API returns `502 ai_unavailable`.
- **Stats** are computed from the messages in the learner's timezone: streak, words today, accuracy.

### Configuration

| Variable | Default | |
|---|---|---|
| `OPENAI_MODEL` | `gpt-6-luna` | The cheapest current OpenAI model with structured outputs. Override: `OPENAI_MODEL=gpt-5-nano docker compose up` |
| `OPENAI_REASONING_EFFORT` | unset | Sent only if set (`minimal`, `low`, …) for models that support it |
| `OPENAI_API_KEY` | from `.env` | Required for AI replies. Without it the API still starts, and AI endpoints return `502 ai_unavailable` |
| `MONGODB_URL`, `MONGODB_DB` | `mongodb://mongo:27017`, `chatty` | |

### Running the API outside Docker

This needs Python 3.12+ and any MongoDB reachable from the host (the compose MongoDB isn't published to the host):

```bash
cd backend && python3.12 -m venv .venv && .venv/bin/pip install -r requirements-dev.txt
```

```bash
set -a && . ../.env && set +a && MONGODB_URL=mongodb://localhost:27017 .venv/bin/uvicorn app.main:app --reload
```

```bash
MONGODB_URL=mongodb://localhost:27017 .venv/bin/pytest
```

## iOS app

_TODO: the Flutter app section._
