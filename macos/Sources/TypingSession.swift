// What the input method does with each key, kept apart from InputMethodKit so
// macos/test.sh can drive it without a real app.

import Foundation

enum SessionKey: Equatable {
    case character(Character)
    case backspace
    case escape
    /// Return, Enter and Tab: finish the word, then let the app have the key.
    case newline
    /// Arrows, function keys and shortcuts: finish the word, then let the app have the key.
    case other
}

struct SessionOutput: Equatable {
    /// Finished text to type into the app.
    var insert = ""
    /// Text still being composed, shown underlined.
    var marked = ""
    /// False when the app should also handle the key itself.
    var handled = false
}

final class TypingSession {
    let composer: Composer
    private(set) var state = CompositionState()

    init(composer: Composer) {
        self.composer = composer
    }

    var punctuationMapping: Bool {
        get { state.punctuationMapping }
        set { state.punctuationMapping = newValue }
    }

    var isComposing: Bool {
        !state.pendingLatin.isEmpty || !state.preview.isEmpty || !state.committed.isEmpty
    }

    func handle(_ key: SessionKey) -> SessionOutput {
        switch key {
        case let .character(ch) where composer.composes(ch):
            state = composer.processKeystroke(state, ch)
            return settle()
        case let .character(ch):
            // Symbols the rules don't cover (- % @ ...) are typed as themselves.
            var out = finish()
            out.insert += String(ch)
            out.handled = true
            return out
        case .backspace, .escape:
            guard isComposing else {
                // The app deletes the last letter; forget the apostrophe and
                // punctuation taps, as the composer does.
                if key == .backspace {
                    state.apostropheArmed = false
                    state.lastPunctLatin = nil
                }
                return SessionOutput()
            }
            state = composer.processBackspace(state)
            return settle()
        case .newline, .other:
            return finish()
        }
    }

    /// Types everything still being composed and starts fresh.
    func finish() -> SessionOutput {
        state = composer.flushPending(state)
        let out = SessionOutput(insert: state.committed)
        let mapping = state.punctuationMapping
        state = CompositionState()
        state.punctuationMapping = mapping
        return out
    }

    /// Sends finished text to the app. A mapped mark (. to ።) stays underlined
    /// until the next key, because typing it again turns it back into the
    /// Latin mark, and text already in the app can't be taken back.
    private func settle() -> SessionOutput {
        var hold = ""
        if let latin = state.lastPunctLatin,
           let mapped = composer.rules.punctuationMap[latin],
           state.committed.unicodeScalars.hasSuffix(mapped.unicodeScalars) {
            hold = mapped
        }
        var ready = state.committed
        ready.unicodeScalars.removeLast(hold.unicodeScalars.count)
        state.committed = hold
        return SessionOutput(insert: ready, marked: hold + state.preview, handled: true)
    }
}
