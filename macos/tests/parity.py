"""Check the macOS Swift port against engine/composer.py and engine/session.py.

Run by macos/test.sh with the path of the built test driver.
"""

from __future__ import annotations

import json
import random
import subprocess
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO / "engine"))

from composer import (  # noqa: E402
    create_initial_state,
    display_text,
    flush_pending,
    process_backspace,
    process_keystroke,
)
from session import TypingSession, composes  # noqa: E402

# Words from the README and engine/tests, then random typing.
WORDS = [
    "selam", "amarNa", "kremt", "kiremiti", "adis abeba", "gebr'El", "r'E", "rE",
    "sha", "ss", "Na", "mua", "kua", "hua", "Hua", "tua", "lie", "lE", "shuE",
    "qua", "Tena yistlN", "selam. selam, selam;", "a..", "...", "''", "l'", "100 birr",
]
ALPHABET = list("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ") + list("aeiouEAIOU") * 3 + list(" '.,;:!?0-%@")
# Whole-app results both versions must get right (Linux got the first three wrong before 1.2.1).
SESSION_EXPECTED = {
    ("s", "e", "l", "a", "m", ".", "."): "ሰላም.",
    ("1", "0", "0", "%"): "100%",
    ("a", "-", "b"): "አ-ብ",
    ("s", "e", "l", "a", "m", "RET"): "ሰላም\n",
    ("s", "e", "l", "a", "m", "BS"): "ሰላ",
    ("l", "e", "BS", "BS"): "",
    ("s", "h", "LEFT", "a"): "ሽአ",
    ("s", "ESC", "a"): "አ",
    ("s", "e", "."): "ሰ።",
}


def python_run(keys: list[str]) -> dict:
    state = create_initial_state()
    display = []
    for key in keys:
        state = process_backspace(state) if key == "BS" else process_keystroke(state, key)
        display.append(display_text(state))
    return {"display": display, "final": flush_pending(state).committed}


def python_session(keys: list[str]) -> tuple[str, str]:
    """engine/session.py against a fake app, as macos/tests/cli/main.swift does it."""
    session = TypingSession()
    doc = marked = ""
    for key in keys + ["END"]:
        if key == "BS":
            out = session.backspace()
        elif key == "ESC":
            out = session.escape()
        elif key in ("RET", "LEFT", "END"):
            out = session.finish()
        else:
            out = session.character(key)
        doc += out.insert
        marked = out.marked
        if not out.handled and key == "BS":
            doc = doc[:-1]
        if not out.handled and key == "RET":
            doc += "\n"
    return doc, marked


def main() -> int:
    driver, rules = sys.argv[1], str(REPO / "engine" / "rules.json")
    rng = random.Random(6586)
    cases = [list(w) for w in WORDS]
    for _ in range(20000):
        keys = [rng.choice(ALPHABET) for _ in range(rng.randint(1, 14))]
        for i in range(len(keys)):
            if rng.random() < 0.05:
                keys[i] = "BS"
        cases.append(keys)
    session_cases = [list(k) for k in SESSION_EXPECTED]

    out = subprocess.run(
        [driver, rules], input=json.dumps(cases + session_cases), capture_output=True, text=True, check=True
    )
    results = json.loads(out.stdout)
    failures = []
    for keys, got in zip(cases, results):
        want = python_run(keys)
        if got["display"] != want["display"] or got["final"] != want["final"]:
            failures.append(f"composer {keys}: swift {got['final']!r} {got['display']} python {want['final']!r} {want['display']}")
        # Typing the same keys into an app must give the composer's text.
        if all(k == "BS" or composes(k) for k in keys) and got["doc"] != want["final"]:
            failures.append(f"session {keys}: app got {got['doc']!r}, composer says {want['final']!r}")
    for keys, got in zip(cases + session_cases, results):
        if (got["doc"], got["marked"]) != python_session(keys):
            failures.append(f"session {keys}: swift {got['doc']!r}, python {python_session(keys)[0]!r}")
    for keys, got in zip(session_cases, results[len(cases):]):
        want = SESSION_EXPECTED[tuple(keys)]
        if got["doc"] != want or got["marked"]:
            failures.append(f"session {keys}: app got {got['doc']!r} (marked {got['marked']!r}), want {want!r}")

    for line in failures[:20]:
        print(line)
    print(f"{len(cases)} composer cases, {len(session_cases)} app cases, {len(failures)} failures")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
