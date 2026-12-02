# Chatty API

The contract between the iOS app (`app/`) and the backend (`backend/`). Interactive docs: `http://localhost:8000/docs`.

## Conventions

- **Base URL:** `http://localhost:8000` (the iOS Simulator reaches the host machine on `localhost`).
- **No sign-up.** Every `/v1` request sends:
  - `X-Device-Id: <uuid>` — required. The device is the user. Missing or not a UUID → `400 invalid_device_id`.
  - `X-Timezone: <IANA name>`, e.g. `Europe/Almaty` — used for the streak and "today". Missing or unknown → UTC.
- JSON is `snake_case`. Datetimes are ISO 8601 in UTC with a `Z` suffix, e.g. `2026-12-02T17:04:05.123000Z` (millisecond precision, written with 6 fractional digits; `DateTime.parse` reads it as is).
- IDs are opaque strings.
- **Errors** always have this shape:

  ```json
  {"error": {"code": "ai_unavailable", "message": "Chatty can't reply right now. Please try again."}}
  ```

  | Status | `code` | When |
  |---|---|---|
  | 400 | `invalid_device_id` | `X-Device-Id` is missing or not a UUID |
  | 404 | `not_onboarded` | No profile yet: `GET /v1/me`, and any endpoint that needs the profile (starting a conversation, sending a message, word lookup) |
  | 404 | `conversation_not_found`, `word_not_found`, `not_found` | Unknown ID, or it belongs to another device |
  | 409 | `conflict` | Rare race; retry the same request |
  | 422 | `validation_error` | Invalid body; `message` names the field |
  | 502 | `ai_unavailable` | The AI failed or timed out. **Nothing was stored**, so retry safely |
  | 500 | `internal_error` | Bug |

## Endpoints

| Method | Path | Body | Response |
|---|---|---|---|
| GET | `/health` | — | `{"status": "ok"}` |
| GET | `/v1/me` | — | `User` · `404 not_onboarded` |
| PUT | `/v1/me` | `UserUpdate` | `User` (creates or updates) |
| DELETE | `/v1/me/progress` | — | `204` |
| GET | `/v1/topics` | — | `[Topic]` |
| GET | `/v1/stats` | — | `Stats` |
| GET | `/v1/conversations` | — | `[ConversationSummary]`, newest activity first |
| POST | `/v1/conversations` | `{"topic_id": str \| null}` | **`201`** `{"conversation": ConversationSummary, "messages": [Message]}` |
| GET | `/v1/conversations/{id}` | — | `{"conversation": ConversationSummary, "messages": [Message]}`, oldest first |
| DELETE | `/v1/conversations/{id}` | — | `204` |
| POST | `/v1/conversations/{id}/messages` | `SendMessage` | `{"user_message": Message, "tutor_message": Message}` |
| POST | `/v1/words/lookup` | `{"word": str, "context": str}` | `WordCard` |
| GET | `/v1/words` | — | `[SavedWord]`, newest first |
| POST | `/v1/words` | `WordCard` + `{"context": str}` | **`201`** `SavedWord` · **`200`** with the existing entry if the word is already saved |
| DELETE | `/v1/words/{id}` | — | `204` |

### Profile

```
User {
  name: str,                      // 1..40 chars
  native_language: str,           // ISO 639-1 code: "ru", "kk", "uk", "en", "uz", ... Used for rules and translations.
  level: "beginner" | "intermediate" | "upper_intermediate" | "advanced",
  interests: [topic_id],
  settings: {autoplay: bool, speech_rate: "slow" | "normal" | "fast"},   // defaults: true, "normal"
  created_at: datetime
}
```

`PUT /v1/me` takes `UserUpdate`: the same fields, all optional. It is a partial update, and `settings` is merged field by field.
- The **first** PUT (onboarding) must include `name`, `native_language` and `level`, otherwise `422`. `interests` defaults to `[]`.
- Unknown fields, unknown topic IDs and invalid language codes are rejected with `422`.

`DELETE /v1/me/progress` deletes the device's conversations, messages and saved words. Stats are computed from messages, so they reset as well. The profile and settings stay.

### Topics

12 static topics, in Home order: `travel`, `food`, `movies`, `music`, `sports`, `technology`, `work`, `games`, `books`, `science`, `relationships`, `daily_life`.

```
Topic { id, title, subtitle }      // e.g. {"id": "travel", "title": "Travel", "subtitle": "Your best trip"}
```

`topic_id: null` is **Free talk**: title `"Free talk"`, subtitle `"Anything you like"`.

### Stats

```
Stats {
  streak_days: int,      // consecutive local days with ≥1 message, ending today (or yesterday: the streak isn't lost until the day ends)
  words_today: int,      // words in today's English messages (messages answered with type "translated" don't count)
  accuracy: float,       // 0..1: share of mistake-free messages among checked English messages (0 when there are none; check messages_total)
  messages_total: int    // all messages the learner sent
}
```

### Conversations

```
ConversationSummary {
  id, topic_id: str | null, title, subtitle,
  last_message_preview: str,      // last message (always Chatty's), whitespace collapsed, ≤160 chars + "…"
  message_count: int,             // user + tutor messages
  created_at, updated_at          // updated_at = time of the last message
}
```

`POST /v1/conversations`: Chatty writes first, in one AI call. In the device's first-ever conversation the greeting starts with "Hi {name}! I'm Chatty, your English practice buddy…". After that Chatty greets briefly and does not repeat the openers of recent conversations on the same topic. The response holds that single tutor message, with `quick_replies`. If the AI fails, the response is `502` and **no conversation is created**.

### Messages

```
SendMessage {
  text: str,                 // trimmed; 1..1000 chars
  client_id: uuid,           // generated by the client per message; the idempotency key
  input: "text" | "voice"    // default "text"
}
```

The response holds both messages. One AI call checks the learner's message and writes Chatty's reply, with its translation and hint, so Explain, Translate and "What to say?" open with no extra request. It takes about 2–6 s.

**Idempotency and retries.** Sending the same `client_id` again in the same conversation returns the already stored pair. No new AI call is made and nothing is duplicated. On `502` nothing is stored, so "Not sent · Retry" can resend the same body. The model sees the last 20 messages of the conversation.

Every key is always present. Keys that don't apply to a role are `null`, and `quick_replies` is `[]`.

```
Message {
  id, conversation_id,
  role: "user" | "tutor",
  text: str,
  created_at: datetime,

  // user messages (null for tutor)
  input: "text" | "voice" | null,
  client_id: str | null,
  correction: Correction | null,

  // tutor messages (null / [] for user)
  translation: str | null,        // the tutor text in the learner's native language
  hint: Hint | null,              // "What to say?" for answering this message
  quick_replies: [str]            // 3 short English answers, only on a conversation's first message; otherwise []
}

Correction {
  type: "none" | "fixed" | "translated",
  corrected_text: str,
  segments: [{type: "equal" | "del" | "ins", text: str}],
  edits: [{from: str, to: str, category: str, rule: str}]
}

Hint {
  question: str,        // Chatty's question, restated simply (English)
  ideas: [str],         // 2 short ideas of what to say (English)
  phrases: [str],       // 3–4 useful phrases / sentence starters (English); tapping one inserts it
  example: str          // an example answer (English), at the learner's level
}
```

**Correction types.** The server decides the type in code, not the model.

- `none`: no mistakes, so show the "Perfect ✓" badge. `segments` is one `equal` segment with the original text, `corrected_text` equals `text`, and `edits` is `[]`. Capitalisation and punctuation changes alone don't count as mistakes: "i went home" is perfect.
- `fixed`: there are mistakes. `segments` is a word-level diff of `text` → `corrected_text`. `edits` holds one card per change for Explain: `{"from": "want go", "to": "want to go", "category": "Infinitive", "rule": "После want нужен инфинитив с to."}`. `category` is a short English label (Tense, Articles, Nouns, Infinitive, -ed / -ing, Pronouns, Word order, Prepositions, Spelling, Word choice…). `rule` is one sentence in the learner's native language. `edits` can rarely be empty even though `segments` show changes.
- `translated`: the learner didn't write in English. `corrected_text` is how to say it in English, `segments` is `[{"type": "del", "text": <original>}, {"type": "ins", "text": <English>}]`, and `edits` is `[]`. Chatty replies in English and invites them to try in English.

**Segments.** Tokens are whitespace-separated words, and adjacent tokens of the same type are merged. **The client joins segments with a single space.** `equal` segments keep the learner's own spelling, case and punctuation, and `del` + `ins` mark a replacement. Joining every non-`ins` segment rebuilds the original text, and joining every non-`del` segment gives the corrected sentence (up to punctuation the learner left out). Example:

```json
"segments": [
  {"type": "equal", "text": "I"},
  {"type": "del", "text": "visit"},
  {"type": "ins", "text": "visited"},
  {"type": "equal", "text": "Turkey last summer, it was very beautiful and the"},
  {"type": "del", "text": "foods"},
  {"type": "ins", "text": "food"},
  {"type": "equal", "text": "was delicious. I want"},
  {"type": "ins", "text": "to"},
  {"type": "equal", "text": "go to Japan"}
]
```

### Words

```
WordCard {
  word: str,              // dictionary form
  ipa: str,               // "/ˈtrævəl/"
  part_of_speech: str,    // "noun", "verb", …
  translation: str,       // native language, for this context
  definition: str,        // simple English, ≤15 words
  example: str,           // a new English example sentence
  note: str | null        // native-language note when the meaning in context is tricky
}
SavedWord = WordCard + {id, context: str, created_at}
```

`POST /v1/words/lookup` sends `word` (surrounding punctuation is ignored) and `context` (the sentence it was tapped in) and makes one AI call. `POST /v1/words` saves the card: send it back as received plus `context`. Saving the same word again (case-insensitive) returns the existing entry with `200`.
