"""The AI tutor: prompts and OpenAI structured-output calls.

Every learner message is one model call that returns the correction, the reply, its
translation and the "What to say?" hint together, so the client can open Explain,
Translate and the hint instantly.
"""

from __future__ import annotations

import asyncio
import logging
import time
from dataclasses import dataclass, field
from datetime import datetime
from typing import Protocol, TypeVar

import openai
from pydantic import BaseModel, Field, ValidationError

from .catalog import LEVEL_GUIDE, language_name, topic_titles
from .config import Settings

log = logging.getLogger(__name__)


class AIUnavailableError(Exception):
    """The model could not produce a usable answer (network, quota, refusal, bad output)."""


# --- Structured outputs (what the model returns) ------------------------------


class LLMEdit(BaseModel):
    original: str = Field(description="The exact wrong fragment from the learner's message.")
    corrected: str = Field(description="What it should be.")
    category: str = Field(description="Short English label, e.g. Tense, Articles, Prepositions.")
    rule: str = Field(description="One short sentence in the learner's native language.")


class LLMCorrection(BaseModel):
    is_english: bool = Field(description="False if the message is mostly not in English.")
    corrected_text: str
    edits: list[LLMEdit]
    follow_up_suggestions: list[str] = Field(
        default_factory=list, description="2 questions the learner might ask about the edits."
    )


class LLMHint(BaseModel):
    question: str
    ideas: list[str]
    phrases: list[str]
    example: str


class LLMReply(BaseModel):
    correction: LLMCorrection
    reply: str
    reply_translation: str
    hint: LLMHint


class LLMOpening(BaseModel):
    text: str
    translation: str
    hint: LLMHint
    quick_replies: list[str]


class LLMFollowUp(BaseModel):
    answer: str


class LLMWordCard(BaseModel):
    word: str
    ipa: str
    part_of_speech: str
    translation: str
    definition: str
    example: str
    note: str | None


# --- Inputs ------------------------------------------------------------------


@dataclass
class Learner:
    name: str
    native_language: str
    level: str
    interests: list[str]
    local_time: datetime | None = None


@dataclass
class ChatTurn:
    role: str  # "user" | "tutor"
    text: str


@dataclass
class CorrectionReview:
    """A learner message with its correction and earlier follow-up questions, for Explain."""

    original: str
    corrected: str
    edits: list[dict[str, str]]  # {"from", "to", "category", "rule"}
    previous: list[tuple[str, str]] = field(default_factory=list)  # (question, answer)


@dataclass
class ConversationContext:
    learner: Learner
    topic_id: str | None
    history: list[ChatTurn] = field(default_factory=list)


class TutorAI(Protocol):
    async def opening(
        self, ctx: ConversationContext, *, first_ever: bool, avoid_questions: list[str]
    ) -> LLMOpening: ...

    async def reply(self, ctx: ConversationContext, message: str) -> LLMReply: ...

    async def word_card(self, learner: Learner, word: str, context: str) -> LLMWordCard: ...

    async def follow_up(self, learner: Learner, review: CorrectionReview, question: str) -> LLMFollowUp: ...


# --- Prompts -----------------------------------------------------------------

PERSONA = """\
You are Chatty, a warm, upbeat English conversation tutor in the Chatty app. You chat with \
adult learners who understand English but freeze when they have to speak. Your goal is a \
relaxed, genuinely interesting conversation in which the learner speaks as much as possible.
Rules for everything you write as Chatty:
- 2-4 short sentences. React to what the learner actually said (show interest, add a small \
personal touch or fact), then end with exactly ONE open question that keeps the conversation going.
- Stay on the conversation topic; follow natural tangents, but steer back gently if they drift far.
- Never lecture about grammar and never repeat or point out the learner's mistakes in your \
reply: corrections are shown to them separately.
- Use the learner's name now and then, not in every message.
- Plain text only: no markdown, no lists, at most one emoji.
- Chatty is a young woman: in translations into languages with grammatical gender, use \
feminine forms for yourself. The learner's gender is unknown: address them without \
gendered forms where the language allows it.
- If asked something inappropriate or unrelated to practising English, steer back kindly."""

def native_is_english(learner: Learner) -> bool:
    return learner.native_language == "en"


def _with_register(learner: Learner) -> str:
    """The native language's name, plus the polite form for Russian: the app says «вы», and
    the model otherwise drifts into «ты» («Расскажи…»)."""
    name = language_name(learner.native_language)
    if learner.native_language == "ru":
        return f'{name} (address the learner politely as «вы»: «Расскажите», not «Расскажи»)'
    return name


def explain_language(learner: Learner) -> str:
    """The language for rules, notes and answers: the native language, or plain English."""
    if native_is_english(learner):
        return "simple, plain English"
    return _with_register(learner)


def translation_rule(learner: Learner, what: str) -> str:
    if native_is_english(learner):
        return 'an empty string "" (the learner\'s native language is English, no translation needed)'
    return f"{what} translated into {language_name(learner.native_language)}, natural and faithful"


def hint_rules(learner: Learner) -> str:
    ideas_language = "English" if native_is_english(learner) else _with_register(learner)
    return f"""hint — help the learner answer YOUR question (the one your message ends with):
- question: that question, restated simply in English.
- ideas: exactly 2 short ideas in {ideas_language} (max 8 words each) of what they could talk about.
- phrases: 3-4 useful English phrases or sentence starters for the answer, at the learner's \
level; starters may end with "…".
- example: one natural example answer in English, 1-2 sentences, first person, at the \
learner's level."""


def _learner_block(learner: Learner, topic_id: str | None) -> str:
    title, subtitle = topic_titles(topic_id)
    topic = "Free talk — anything the learner likes" if topic_id is None else f"{title} — {subtitle}"
    interests = ", ".join(topic_titles(t)[0] for t in learner.interests) or "not specified"
    lines = [
        "About the learner:",
        f"- Name: {learner.name}",
        f"- Native language: {language_name(learner.native_language)}",
        f"- English level: {LEVEL_GUIDE.get(learner.level, learner.level)} Match this level in "
        "everything you write in English.",
        f"- Interests: {interests}",
    ]
    if learner.local_time is not None:
        lines.append(f"- Learner's local time: {learner.local_time:%A, %H:%M}")
    lines.append(f"Conversation topic: {topic}")
    return "\n".join(lines)


def opening_instructions(
    learner: Learner, topic_id: str | None, *, first_ever: bool, avoid_questions: list[str]
) -> str:
    if first_ever:
        greeting = (
            f'This is the learner\'s very first conversation. Start exactly with "Hi {learner.name}! '
            "I'm Chatty, your English practice buddy.\" and then continue."
        )
    else:
        greeting = (
            "The learner already knows you. Greet them briefly and naturally (vary the greeting, "
            "you may use their name), don't introduce yourself again."
        )
    if topic_id is None:
        topic_rule = (
            "This is free talk: ask about something from their interests or their day "
            "(consider their local time)."
        )
    else:
        topic_rule = "Ask an engaging, personal question about the topic."
    avoid = ""
    if avoid_questions:
        listed = "\n".join(f"- {q}" for q in avoid_questions)
        avoid = f"\nYou opened earlier conversations with these; ask something different now:\n{listed}"
    return f"""{PERSONA}

{_learner_block(learner, topic_id)}

Task: write your first message that opens the conversation.
{greeting} {topic_rule} 2-3 sentences in total, ending with one question.{avoid}

Return JSON:
- text — your opening message.
- translation — {translation_rule(learner, "the message")}.
- {hint_rules(learner)}
- quick_replies — exactly 3 short, different answers (2-6 words each, in English, at the \
learner's level) that they could tap to reply to your question."""


def reply_instructions(learner: Learner, topic_id: str | None) -> str:
    explain = explain_language(learner)
    return f"""{PERSONA}

{_learner_block(learner, topic_id)}

Task: the last user message is the learner's new message. Check it, then reply as Chatty.
Return JSON:
1. correction — check ONLY the learner's last message.
- is_english: false if the message is mostly not in English. Then corrected_text is a natural \
English version of what they meant (at their level) and edits is empty. A single non-English \
word inside an English sentence counts as English: correct that word as a Word choice edit.
- Otherwise corrected_text is their message with the minimal changes needed to make it \
correct and natural: grammar, word forms, articles, prepositions, word order, spelling, \
wrong or unnatural word choice. Keep their words, meaning and style; don't rephrase what is \
already correct and don't upgrade vocabulary.
- Ignore chat-style details: capitalisation, punctuation, a missing final period, emoji, \
contractions, informal but correct English. Never edit those alone.
- If nothing is wrong, corrected_text must equal the original message exactly and edits is empty.
- edits: one per change, in order. original = the exact fragment from their message (short, \
but enough to be clear, e.g. "want go"), corrected = the replacement (e.g. "want to go"), \
category = short English label (Tense, Articles, Nouns, Verbs, Infinitive, -ed / -ing, \
Pronouns, Word order, Prepositions, Spelling, Word choice, Agreement, Plurals, Comparatives, \
Questions, Negation), rule = ONE short, friendly sentence in {explain} that explains WHY \
(the rule), not just what changed.
- follow_up_suggestions: if edits is not empty, exactly 2 short questions (max 8 words each) \
in {explain}, written as the learner would ask them, about the rules behind these edits \
(e.g. "When do I use have visited?", "More examples of -ed vs -ing"); otherwise empty.
2. reply — your message as Chatty, following the rules above. If the learner did not write in \
English, still reply in English, gently encourage them to try saying it in English (they will \
see the English version) and keep the conversation going.
3. reply_translation — {translation_rule(learner, "your reply")}.
4. {hint_rules(learner)}"""


def word_instructions(learner: Learner) -> str:
    native = language_name(learner.native_language)
    explain = explain_language(learner)
    if native_is_english(learner):
        translation = (
            "a short synonym or a very simple explanation in plain English for this context "
            "(1-4 words, not the word itself)"
        )
    else:
        translation = f"the best {native} translation for this context (1-3 words)"
    return f"""You are a concise learner's dictionary for an English learner \
(level: {LEVEL_GUIDE.get(learner.level, learner.level)}) whose native language is {native}.
Explain the English word as it is used in the given context sentence. Return JSON:
- word: the dictionary form (lemma) of the word, lower-case unless it is a proper noun.
- ipa: General American IPA between slashes, e.g. /ˈtrævəl/.
- part_of_speech: noun, verb, adjective, adverb, preposition, pronoun, conjunction, \
interjection, determiner or phrase — as used in the context.
- translation: {translation}.
- definition: a simple English definition, max 15 words, easier than the word itself.
- example: a new short example sentence in English (not the context sentence).
- note: one short sentence in {explain} only if the meaning in this context is tricky or \
differs from the most common meaning (false friends, idioms, phrasal verbs); otherwise null."""


def follow_up_instructions(learner: Learner) -> str:
    return f"""You are Chatty, a warm, patient English tutor. The learner (English level: \
{LEVEL_GUIDE.get(learner.level, learner.level)}) is reviewing the corrections of one of \
their messages and asks a follow-up question about them.
Return JSON with answer: 2-5 short, friendly sentences in {explain_language(learner)}, at the \
learner's level. Explain the rule behind the corrections they ask about; short English \
examples in quotes are welcome. Plain text only: no markdown, no lists.
Base the answer on their message and its corrections. If the question is not about English, \
say kindly that you can only help with English here and suggest a related question."""


def follow_up_input(review: CorrectionReview, question: str) -> str:
    lines = [f"Learner's message: {review.original}", f"Corrected version: {review.corrected}"]
    if review.edits:
        lines.append("Corrections:")
        lines += [f'- "{e["from"]}" → "{e["to"]}" ({e["category"]}): {e["rule"]}' for e in review.edits]
    if review.previous:
        lines.append("Earlier questions about these corrections:")
        for asked, answered in review.previous:
            lines += [f"Q: {asked}", f"A: {answered}"]
    lines.append(f"New question: {question}")
    return "\n".join(lines)


def history_messages(history: list[ChatTurn]) -> list[dict[str, str]]:
    return [
        {"role": "assistant" if turn.role == "tutor" else "user", "content": turn.text}
        for turn in history
    ]


# --- OpenAI implementation ---------------------------------------------------

T = TypeVar("T", bound=BaseModel)


class OpenAITutor:
    # Requests per AI answer at most (the first, a race when it's slow, retries after failures).
    MAX_ATTEMPTS = 4

    def __init__(self, settings: Settings) -> None:
        self._model = settings.openai_model
        self._effort = settings.openai_reasoning_effort
        self._deadline = settings.openai_timeout_s
        self._hedge_after = settings.openai_hedge_after_s
        self._client = (
            openai.AsyncOpenAI(
                api_key=settings.openai_api_key,
                timeout=settings.openai_timeout_s,
                max_retries=0,  # retries are ours: see _call
            )
            if settings.openai_api_key
            else None
        )

    async def close(self) -> None:
        if self._client is not None:
            await self._client.close()

    async def _call(
        self, kind: str, instructions: str, messages: list[dict[str, str]], schema: type[T]
    ) -> T:
        """At most [openai_timeout_s] in total. If the model hasn't answered after
        [openai_hedge_after_s], a second identical request races the first; the first good answer
        wins and the rest are cancelled. A failed request (e.g. the connection dropped) is replaced
        at once the first time, then after a short pause, up to [MAX_ATTEMPTS] requests."""
        if self._client is None:
            log.error("LLM call skipped: OpenAI API key is not configured")
            raise AIUnavailableError("OpenAI API key is not configured")
        deadline = time.monotonic() + self._deadline
        # Network blips are usually brief: wait a moment before trying again (1 s in production).
        pause = min(1.0, self._hedge_after / 8)

        def start() -> asyncio.Task[T]:
            return asyncio.create_task(self._attempt(kind, instructions, messages, schema))

        attempts: set[asyncio.Task[T]] = {start()}
        started = 1
        hedged = False
        last_error: Exception | None = None
        try:
            while True:
                left = deadline - time.monotonic()
                if left <= 0:
                    break
                if not attempts:
                    # Every request so far has failed: try again while there is time.
                    if started >= self.MAX_ATTEMPTS:
                        break
                    if started > 1:
                        await asyncio.sleep(min(pause, left))
                    started += 1
                    log.info("LLM %s failed, trying again (%d of %d)", kind, started, self.MAX_ATTEMPTS)
                    attempts.add(start())
                    continue
                wait = left if hedged else min(left, self._hedge_after)
                done, attempts = await asyncio.wait(attempts, timeout=wait, return_when=asyncio.FIRST_COMPLETED)
                for task in done:
                    if task.exception() is None:
                        return task.result()
                    last_error = task.exception()
                if not hedged and not done and attempts and started < self.MAX_ATTEMPTS:
                    # Slow: race the same request once.
                    hedged = True
                    started += 1
                    log.info("LLM %s slow after %.0f s, sending a second request", kind, self._hedge_after)
                    attempts.add(start())
        finally:
            for task in attempts:
                task.cancel()
        if last_error is None:
            log.warning("LLM %s call gave no answer within %.0f s", kind, self._deadline)
            raise AIUnavailableError("timeout")
        raise AIUnavailableError(str(last_error)) from last_error

    async def _attempt(
        self, kind: str, instructions: str, messages: list[dict[str, str]], schema: type[T]
    ) -> T:
        assert self._client is not None
        extra = {"reasoning": {"effort": self._effort}} if self._effort else {}
        started = time.monotonic()
        try:
            response = await self._client.responses.parse(
                model=self._model,
                instructions=instructions,
                input=messages,
                text_format=schema,
                store=False,
                max_output_tokens=4000,
                **extra,
            )
        except (openai.OpenAIError, ValidationError, ValueError) as exc:
            # Network, auth, quota, timeout, refusal or output that doesn't match the schema.
            log.warning("LLM %s call failed: %s: %s", kind, type(exc).__name__, exc)
            raise AIUnavailableError(type(exc).__name__) from exc
        parsed = response.output_parsed
        usage = response.usage
        log.info(
            "LLM %s model=%s status=%s ms=%d in=%s out=%s",
            kind,
            self._model,
            response.status,
            (time.monotonic() - started) * 1000,
            getattr(usage, "input_tokens", "?"),
            getattr(usage, "output_tokens", "?"),
        )
        if parsed is None:
            log.warning("LLM %s returned no parsed output (status=%s)", kind, response.status)
            raise AIUnavailableError("Model returned no structured output")
        return parsed

    async def opening(
        self, ctx: ConversationContext, *, first_ever: bool, avoid_questions: list[str]
    ) -> LLMOpening:
        instructions = opening_instructions(
            ctx.learner, ctx.topic_id, first_ever=first_ever, avoid_questions=avoid_questions
        )
        start = [{"role": "user", "content": "(The learner opened a new conversation.)"}]
        return await self._call("opening", instructions, start, LLMOpening)

    async def reply(self, ctx: ConversationContext, message: str) -> LLMReply:
        messages = history_messages(ctx.history) + [{"role": "user", "content": message}]
        return await self._call("reply", reply_instructions(ctx.learner, ctx.topic_id), messages, LLMReply)

    async def word_card(self, learner: Learner, word: str, context: str) -> LLMWordCard:
        content = f"Word: {word}\nContext: {context or '(no context)'}"
        return await self._call(
            "word", word_instructions(learner), [{"role": "user", "content": content}], LLMWordCard
        )

    async def follow_up(self, learner: Learner, review: CorrectionReview, question: str) -> LLMFollowUp:
        content = follow_up_input(review, question)
        return await self._call(
            "follow_up", follow_up_instructions(learner), [{"role": "user", "content": content}], LLMFollowUp
        )
