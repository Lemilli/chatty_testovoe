"""The limit on AI answers (60 s in production): a race when the first request is slow, retries when requests fail."""

import asyncio
import time

import pytest

from app.ai import AIUnavailableError, OpenAITutor
from app.config import Settings


class ScriptedTutor(OpenAITutor):
    """Each attempt takes the next (delay, result) from the script; result "fail" raises."""

    def __init__(self, script: list[tuple[float, str]], deadline: float = 0.6, hedge: float = 0.2) -> None:
        super().__init__(Settings(openai_api_key="test", openai_timeout_s=deadline, openai_hedge_after_s=hedge))
        self.script = list(script)
        self.started: list[float] = []
        self.cancelled = 0

    async def _attempt(self, kind, instructions, messages, schema):  # type: ignore[override]
        self.started.append(time.monotonic())
        delay, result = self.script.pop(0)
        try:
            await asyncio.sleep(delay)
        except asyncio.CancelledError:
            self.cancelled += 1
            raise
        if result == "fail":
            raise AIUnavailableError("boom")
        return result


def call(tutor: ScriptedTutor):
    return asyncio.run(tutor._call("reply", "", [], object))  # type: ignore[arg-type]


def test_a_quick_answer_needs_one_request() -> None:
    tutor = ScriptedTutor([(0.05, "first")])
    assert call(tutor) == "first"
    assert len(tutor.started) == 1


def test_a_slow_first_request_is_raced_by_a_second() -> None:
    tutor = ScriptedTutor([(0.5, "slow"), (0.05, "fast")])
    began = time.monotonic()
    assert call(tutor) == "fast"
    assert len(tutor.started) == 2
    assert 0.15 < tutor.started[1] - began < 0.35  # sent at the hedge time
    assert tutor.cancelled == 1  # the slow one is dropped


def test_a_failed_request_is_retried_at_once() -> None:
    tutor = ScriptedTutor([(0.01, "fail"), (0.05, "second")])
    assert call(tutor) == "second"
    assert tutor.started[1] - tutor.started[0] < 0.1


def test_no_answer_within_the_deadline_gives_up() -> None:
    tutor = ScriptedTutor([(5, "never"), (5, "never")])
    began = time.monotonic()
    with pytest.raises(AIUnavailableError):
        call(tutor)
    assert time.monotonic() - began < 0.8
    assert tutor.cancelled == 2


def test_a_dropped_connection_is_survived() -> None:
    # Two quick failures in a row (the network blinked), then the third request gets through.
    tutor = ScriptedTutor([(0.01, "fail"), (0.01, "fail"), (0.05, "third")])
    assert call(tutor) == "third"
    assert len(tutor.started) == 3
    assert tutor.started[2] - tutor.started[1] >= 0.02  # a short pause before the later retries


def test_four_failures_give_up() -> None:
    tutor = ScriptedTutor([(0.01, "fail")] * 4 + [(0.01, "never used")])
    with pytest.raises(AIUnavailableError):
        call(tutor)
    assert len(tutor.started) == 4
