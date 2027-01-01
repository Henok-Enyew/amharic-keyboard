"""Tests for the typing session: what ends up in the app (no IBus)."""

from __future__ import annotations

import sys
from pathlib import Path

import pytest

ENGINE_DIR = Path(__file__).resolve().parents[1]
if str(ENGINE_DIR) not in sys.path:
    sys.path.insert(0, str(ENGINE_DIR))

from composer import transliterate  # noqa: E402
from session import TypingSession  # noqa: E402


def type_into_app(keys, punctuation_mapping=True):
    """Types keys (characters, or BS, ESC, RET) into a fake app.
    Returns the app's text and what is still underlined."""
    session = TypingSession(punctuation_mapping=punctuation_mapping)
    doc, marked = "", ""
    for key in keys:
        if key == "BS":
            out = session.backspace()
        elif key == "ESC":
            out = session.escape()
        elif key == "RET":
            out = session.finish()
        else:
            out = session.character(key)
        doc += out.insert
        marked = out.marked
        if not out.handled:
            if key == "BS":
                doc = doc[:-1]
            elif key == "RET":
                doc += "\n"
    return doc, marked


@pytest.mark.parametrize(
    "typed, want",
    [
        # Typing a mark twice gives the Latin mark, once.
        ("selam..", "ሰላም."),
        ("selam,,", "ሰላም,"),
        ("selam;;", "ሰላም;"),
        ("selam. ", "ሰላም። "),
        ("selam.selam", "ሰላም።ሰላም"),
        # Symbols the rules don't cover are typed as themselves.
        ("100%", "100%"),
        ("a-b", "አ-ብ"),
        ("selam@abeba", "ሰላም@አበባ"),
        ("(selam)", "(ሰላም)"),
    ],
)
def test_app_text(typed, want):
    doc, marked = type_into_app(list(typed))
    assert doc + marked == want


def test_mapped_mark_waits_for_the_next_key():
    doc, marked = type_into_app(list("selam."))
    assert (doc, marked) == ("ሰላም", "።")
    doc, marked = type_into_app(list("selam.a"))
    assert (doc, marked) == ("ሰላም።", "አ")


def test_backspace_removes_a_waiting_mark():
    assert type_into_app(list("selam.") + ["BS"]) == ("ሰላም", "")


def test_backspace_with_nothing_composing_goes_to_the_app():
    assert type_into_app(list("selam ") + ["BS"]) == ("ሰላም", "")


def test_return_finishes_the_word():
    assert type_into_app(list("selam.") + ["RET"]) == ("ሰላም።\n", "")


def test_mapping_off_types_latin_marks_at_once():
    assert type_into_app(list("selam."), punctuation_mapping=False) == ("ሰላም.", "")


@pytest.mark.parametrize(
    "typed", ["selam", "amarNa", "kremt", "gebr'El", "Tena yistlN", "selam. selam, selam;"]
)
def test_matches_the_composer(typed):
    doc, marked = type_into_app(list(typed))
    assert doc + marked == transliterate(typed)
