"""Custom-vocabulary & fuzzy name snapping for Parakeet voice takes.

Parakeet TDT does not accept a Whisper-style initial prompt, so custom names,
product terms, and jargon from data/words.json and data/names.json can land
with 1-letter misspellings. This module snaps them locally in <1 ms:
  1. Exact case-insensitive `heard -> meant` replacements (word-boundary safe).
  2. A term said in another letter case gets the term's own case.
  3. Off unless DRAFTER_VOICE_SNAP_FUZZY=1: Damerau-Levenshtein snapping for terms >= 5 chars sharing
     the same first letter, skipping common English words and ambiguous ties. It is off because its only guard
     against real words is the English word list: it turned "drafted" into a term one letter away and every
     Ukrainian case form of a name back into the nominative (review, 6 December 2026). Latin words only when on.
"""
import json
import os
import re
from pathlib import Path

from data_dir import data_dir

_CACHE = {"mtime": None, "terms": [], "heard": {}}
_COMMON = None
_TOKEN_RE = re.compile(r"([\"'“”‘’(\[]*)([\w'-]+)([\"'“”‘’)\],.;:!?]*)")


def _load_common():
    global _COMMON
    if _COMMON is None:
        try:
            _COMMON = {w.lower() for w in Path("/usr/share/dict/words").read_text().split() if w.islower()}
        except Exception:
            _COMMON = set()
    return _COMMON


def _damerau(a, b, limit=2):
    """Bounded Damerau-Levenshtein distance; returns limit+1 when exceeded."""
    la, lb = len(a), len(b)
    if abs(la - lb) > limit:
        return limit + 1
    if a == b:
        return 0
    prev2 = None
    prev = list(range(lb + 1))
    for i in range(1, la + 1):
        curr = [i] + [0] * lb
        row_min = i
        ca = a[i - 1]
        for j in range(1, lb + 1):
            cost = 0 if ca == b[j - 1] else 1
            val = min(prev[j] + 1, curr[j - 1] + 1, prev[j - 1] + cost)
            if i > 1 and j > 1 and ca == b[j - 2] and a[i - 2] == b[j - 1]:
                val = min(val, prev2[j - 2] + 1)
            curr[j] = val
            if val < row_min:
                row_min = val
        if row_min > limit:
            return limit + 1
        prev2, prev = prev, curr
    return prev[lb]


def load_vocab(data=None):
    """Loads terms and heard->meant pairs from data/words.json and data/names.json with mtime caching."""
    root = Path(data) if data is not None else data_dir()
    words_p = Path(os.environ.get("DRAFTER_WORDS") or (root / "words.json"))
    names_p = root / "names.json"
    stamp = (
        words_p.stat().st_mtime if words_p.exists() else None,
        names_p.stat().st_mtime if names_p.exists() else None,
        str(root),
    )
    if stamp == _CACHE["mtime"]:
        return _CACHE["terms"], _CACHE["heard"]

    terms, seen = [], set()
    heard = {}
    if words_p.exists():
        try:
            d = json.loads(words_p.read_text())
            for k, v in (d.get("heard") or {}).items():
                if isinstance(k, str) and isinstance(v, str) and k.strip() and v.strip():
                    heard[k.strip().lower()] = v.strip()
            for t in d.get("terms") or []:
                if isinstance(t, str) and t.strip() and t.strip().lower() not in seen:
                    seen.add(t.strip().lower())
                    terms.append(t.strip())
        except Exception:
            pass
    if names_p.exists() and os.environ.get("DRAFTER_NAMES") != "0":
        try:
            d = json.loads(names_p.read_text())
            # `snap` only: the guarded vocabulary (names.voice_snap). `voice` is Whisper's glossary and is never
            # snapped to, so a hint that is also an ordinary word cannot put a capital on the word.
            for t in d.get("snap") or []:
                if isinstance(t, str) and t.strip() and t.strip().lower() not in seen:
                    seen.add(t.strip().lower())
                    terms.append(t.strip())
        except Exception:
            pass

    _CACHE.update(mtime=stamp, terms=terms, heard=heard)
    return terms, heard


def fuzzy_on():
    return os.environ.get("DRAFTER_VOICE_SNAP_FUZZY") == "1"


def snap_text(text, terms, heard=None, common=None, fuzzy=None):
    """Applies heard->meant overrides and conservative fuzzy snapping against single-word custom terms."""
    if not text or not text.strip():
        return text
    out = text
    if heard:
        # Longest keys first so multi-word mishearings beat single-word ones.
        for wrong in sorted(heard.keys(), key=len, reverse=True):
            right = heard[wrong]
            out = re.sub(r"(?i)(?<!\w)" + re.escape(wrong) + r"(?!\w)", lambda _m, r=right: r, out)

    if not terms:
        return out
    if fuzzy is None: fuzzy = fuzzy_on()
    common_words = (_load_common() if fuzzy else set()) if common is None else common
    by_first = {}
    exact_lower = {}
    for t in terms:
        if " " in t or len(t) < 5:
            continue
        tl = t.lower()
        exact_lower[tl] = t
        by_first.setdefault(tl[0], []).append((tl, t))

    if not by_first:
        return out

    def fix_tok(m):
        pre, word, post = m.group(1), m.group(2), m.group(3)
        wl = word.lower()
        if wl in exact_lower:
            return pre + exact_lower[wl] + post
        if not fuzzy or len(wl) < 5 or wl in common_words or not wl.isascii():
            return m.group(0)
        cands = by_first.get(wl[0])
        if not cands:
            return m.group(0)
        best_d, best_t, ties = 99, None, 0
        for tl, orig in cands:
            max_d = 1 if len(tl) < 8 else 2
            if abs(len(wl) - len(tl)) > 1:
                continue
            d = _damerau(wl, tl, limit=max_d)
            if d <= max_d:
                if d < best_d:
                    best_d, best_t, ties = d, orig, 1
                elif d == best_d:
                    ties += 1
        if best_t is not None and ties == 1:
            return pre + best_t + post
        return m.group(0)

    return _TOKEN_RE.sub(fix_tok, out)


def snap(text, data=None):
    """Convenience entry point for engine/voice.py."""
    if not text or not text.strip():
        return text
    terms, heard = load_vocab(data)
    return snap_text(text, terms, heard)
