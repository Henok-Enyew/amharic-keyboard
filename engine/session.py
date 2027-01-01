"""What the engine does with each key, kept apart from IBus so it can be tested
without a desktop. macos/Sources/TypingSession.swift is the same logic."""

from __future__ import annotations

from dataclasses import dataclass, replace

from composer import (
    CompositionState,
    EngineOptions,
    create_initial_state,
    flush_pending,
    process_backspace,
    process_keystroke,
    set_options,
)
from rules import PUNCTUATION_MAP


@dataclass
class SessionOutput:
    # Finished text to type into the app.
    insert: str = ""
    # Text still being composed, shown underlined.
    marked: str = ""
    # False when the app should also handle the key itself.
    handled: bool = False


def composes(ch: str) -> bool:
    """Keys the composer understands. Anything else is typed as itself."""
    if len(ch) != 1 or not ch.isascii():
        return False
    return ch.isalnum() or ch in " '.,;:!?" or ch in PUNCTUATION_MAP


class TypingSession:
    def __init__(self, punctuation_mapping: bool = True) -> None:
        self.state = self._fresh(punctuation_mapping)

    @staticmethod
    def _fresh(punctuation_mapping: bool) -> CompositionState:
        return create_initial_state(
            options=EngineOptions(punctuation_mapping=punctuation_mapping)
        )

    def set_punctuation_mapping(self, on: bool) -> None:
        self.state = set_options(self.state, punctuation_mapping=on)

    @property
    def is_composing(self) -> bool:
        s = self.state
        return bool(s.pending_latin or s.preview or s.committed)

    def character(self, ch: str) -> SessionOutput:
        if composes(ch):
            self.state = process_keystroke(self.state, ch)
            return self._settle()
        # Symbols the rules don't cover (- % @ ...) are typed as themselves.
        out = self.finish()
        out.insert += ch
        out.handled = True
        return out

    def backspace(self) -> SessionOutput:
        if not self.is_composing:
            # The app deletes the last letter; forget the apostrophe and
            # punctuation taps, as the composer does.
            self.state = replace(
                self.state, apostrophe_armed=False, last_punct_latin=None
            )
            return SessionOutput()
        self.state = process_backspace(self.state)
        return self._settle()

    def escape(self) -> SessionOutput:
        if not self.is_composing:
            return SessionOutput()
        self.state = process_backspace(self.state)
        return self._settle()

    def finish(self) -> SessionOutput:
        """Types everything still being composed and starts fresh."""
        state = flush_pending(self.state)
        assert state.options is not None
        self.state = self._fresh(state.options.punctuation_mapping)
        return SessionOutput(insert=state.committed)

    def _settle(self) -> SessionOutput:
        """Sends finished text to the app. A mapped mark (. to ።) stays
        underlined until the next key, because typing it again turns it back
        into the Latin mark, and text already in the app can't be taken back."""
        s = self.state
        hold = ""
        mapped = PUNCTUATION_MAP.get(s.last_punct_latin or "")
        if mapped and s.committed.endswith(mapped):
            hold = mapped
        ready = s.committed[: len(s.committed) - len(hold)]
        self.state = replace(s, committed=hold)
        return SessionOutput(insert=ready, marked=hold + s.preview, handled=True)
