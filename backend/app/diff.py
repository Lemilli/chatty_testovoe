"""Word-level diff between what the learner wrote and the corrected sentence.

Tokens are whitespace-separated words. Two tokens count as equal when they match after
lower-casing and stripping surrounding punctuation, so chat-style capitalisation and
punctuation never show up as mistakes ("i went home" vs "I went home." is a perfect
message). Equal tokens keep the learner's original spelling. Adjacent tokens of the same
type are merged into one segment; the client joins segments with single spaces.
"""

from __future__ import annotations

import re
from difflib import SequenceMatcher

_EDGE_PUNCT = "\"'`.,!?;:()[]{}<>«»“”‘’„…—–-_*/\\|"
_WORD_RE = re.compile(r"[^\W_]+(?:['’-][^\W_]+)*")


def _key(token: str) -> str:
    token = token.replace("’", "'").replace("‘", "'")
    core = token.strip(_EDGE_PUNCT)
    # A possessive plural keeps its apostrophe ("students'" is not "students"), unless the
    # apostrophe closes a quote that the token also opens ('books').
    lead = token[: len(token) - len(token.lstrip(_EDGE_PUNCT))]
    tail = token[len(token.rstrip(_EDGE_PUNCT)) :]
    if tail.startswith("'") and "'" not in lead and core[-1:].casefold() == "s":
        core += "'"
    return core.casefold()


def _merge(segments: list[tuple[str, str]]) -> list[dict[str, str]]:
    merged: list[dict[str, str]] = []
    for seg_type, text in segments:
        if merged and merged[-1]["type"] == seg_type:
            merged[-1]["text"] += " " + text
        else:
            merged.append({"type": seg_type, "text": text})
    return merged


def word_segments(original: str, corrected: str) -> list[dict[str, str]]:
    a, b = original.split(), corrected.split()
    a_keys, b_keys = [_key(t) for t in a], [_key(t) for t in b]
    out: list[tuple[str, str]] = []
    matcher = SequenceMatcher(None, a_keys, b_keys, autojunk=False)
    for op, i1, i2, j1, j2 in matcher.get_opcodes():
        if op == "equal":
            out.extend(("equal", t) for t in a[i1:i2])
            continue
        # Punctuation-only tokens (e.g. a dash) are never shown as mistakes.
        removed = a[i1:i2]
        added = [t for t in b[j1:j2] if _key(t)]
        if all(not _key(t) for t in removed) and not added:
            out.extend(("equal", t) for t in removed)
            continue
        out.extend(("del", t) for t in removed)
        out.extend(("ins", t) for t in added)
    return _merge(out)


def has_changes(segments: list[dict[str, str]]) -> bool:
    return any(s["type"] != "equal" for s in segments)


def same_words(a: str, b: str) -> bool:
    return [_key(t) for t in a.split() if _key(t)] == [_key(t) for t in b.split() if _key(t)]


def count_words(text: str) -> int:
    return len(_WORD_RE.findall(text))
