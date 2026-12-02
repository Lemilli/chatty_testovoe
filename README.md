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

Requires Xcode with an iOS simulator, Flutter 3.x and CocoaPods (tested on Flutter 3.47, iPhone 16 simulator, iOS 18).

Start the backend first (see above), then:

```bash
cd app && flutter run
```

The simulator reaches the API at `http://localhost:8000`. On a real iPhone, point the app at your Mac:

```bash
cd app && flutter run --dart-define=API_URL=http://<your-mac-ip>:8000
```

Run the widget tests (in-memory API, no backend needed):

```bash
cd app && flutter test
```

### What's inside

- **Onboarding:** name, native language (asked explicitly, never guessed from the phone's locale), level with "sounds like" examples, interests. Then Chatty opens the first conversation on your first interest.
- **Chat:**
  - corrections inside your own bubble (removed words struck through in red, added words in green);
  - **Explain** sheet with "from → to" cards and the rule in your language;
  - **What to say?** with ideas, tappable phrases and an example answer;
  - inline **Translate**, **Play** (text-to-speech), tap any word for a word card and save it to **Words**.
- **Voice input:** Apple's speech recognizer. The recognized text lands in the message field so you can fix it before sending.
- **Reactions:** Chatty's real animated stickers (Lottie) — waving at the start of a chat, a thumbs-up for a message with no mistakes.
- **Home:** streak, words today, accuracy; continue the last chat, free talk, 12 topics where Chatty starts the conversation, recent chats (swipe to delete).
- **Settings:** profile, level, interests, auto-play and speech speed, reset progress. Light and dark themes.
- **Failure handling:**
  - a message that fails to send stays in the chat with **Retry** (same `client_id`, so the server never answers twice);
  - an offline banner;
  - errors shown with a "Try again" button.

### Structure

```
app/lib/
  core/       theme tokens (from the design file), API client, models, providers, speech, shared widgets
  features/   onboarding, home (tabs), chat (screen, controller, bubbles, sheets), words, settings
app/assets/   Chatty's stickers (.tgs = gzipped Lottie) and avatar
```

State is managed with Riverpod; the models are hand-written (no code generation).

