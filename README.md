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

Run the widget and unit tests (in-memory API, no backend needed):

```bash
cd app && flutter test
```

Run the voice end-to-end test: Apple's real speech recognizer on a booted simulator. The Mac speaks a few phrases out loud with `say`, and the simulator hears them through the Mac's microphone, so use the built-in speakers and mic, not headphones. The app stays installed afterwards so iOS remembers the Speech Recognition permission; on the very first run, tap Allow in the Simulator once:

```bash
tool/voice_e2e.sh
```

### What's inside

- **Interface in English or Russian:** a switch on the Welcome screen and in Settings; it starts from the phone's language.
- **Onboarding:** name, the language Chatty explains mistakes in (Russian or English), level with "sounds like" examples, interests. Then Chatty opens the first conversation on your first interest.
- **Chat:**
  - corrections inside your own bubble (removed words struck through in red, added words in green);
  - **Explain** sheet with "from → to" cards and the rule in your language, plus **Still unsure?**: tap a suggested question or ask your own, and Chatty answers right in the sheet (the answers stay with the message);
  - **What to say?** with ideas and tappable phrases; its example answer stays hidden until asked and can't be pasted, so the learner answers on their own;
  - inline **Translate**, **Play** (text-to-speech), tap any word for a word card and save it to **Words**, where a tap opens the full card again.
- **Voice input:** Apple's speech recognizer. The recognized text lands in the message field so you can fix it before sending. The app follows the recognizer's real state: it shows "Listening" only once the mic is actually open, retries a start that silently failed, and says why when it can't listen (didn't hear anything, mic busy). Permissions: iOS asks on the first tap of the mic; if the learner says no, the mic turns grey and the next tap explains how to turn it on, with a button straight to Chatty's page in iOS Settings (or why it can't be turned on, if Screen Time blocks it). Settings shows the microphone state too.
- **Reactions:** Chatty's real animated stickers (Lottie): waving at the start of a chat, a thumbs-up for a message with no mistakes, and a party hat on the milestone card ("First conversation — done!" after your 5th message, then every 10th, with messages, fixes learned and minutes).
- **Home:** streak, words today, share of messages with no mistakes (tap the card for what each number means); continue the last chat, free talk, 12 topics where Chatty starts the conversation, recent chats (swipe to delete).
- **Settings:** profile, level, interests, auto-play and speech speed, reset progress. Light and dark themes.
- **Failure handling:**
  - a message that fails to send stays in the chat with **Retry** (same `client_id`, so the server never answers twice);
  - an offline banner;
  - errors shown with a "Try again" button.

### Structure

```
app/lib/
  core/                theme tokens (from the design file), API client, models, providers,
                       UI strings in English and Russian (l10n.dart), voice input (voice.dart),
                       text-to-speech, shared widgets
  features/            onboarding, home (tabs), chat (screen, controller, bubbles, sheets), words, settings
app/assets/            Chatty's stickers (.tgs = gzipped Lottie) and avatar
app/test/              widget and unit tests with a fake API and a scripted speech recognizer
app/integration_test/  the real-voice test driven by tool/voice_e2e.sh
```

State is managed with Riverpod; the models and UI strings are hand-written (no code generation).



