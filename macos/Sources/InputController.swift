// InputMethodKit adapter: turns key events into TypingSession calls and
// applies the result to the app as typed text plus underlined marked text.

import Carbon
import Cocoa
import InputMethodKit

@objc(AmharicInputController)
final class AmharicInputController: IMKInputController {
    static let composer: Composer = {
        guard let url = Bundle.main.url(forResource: "rules", withExtension: "json"),
              let rules = try? Rules.load(from: url) else {
            fatalError("rules.json is missing from the app bundle")
        }
        return Composer(rules: rules)
    }()

    private lazy var session = TypingSession(composer: Self.composer)
    private var hasMarkedText = false

    override func recognizedEvents(_ sender: Any!) -> Int {
        Int(NSEvent.EventTypeMask([.keyDown, .flagsChanged]).rawValue)
    }

    override func handle(_ event: NSEvent!, client sender: Any!) -> Bool {
        guard let event, let client = sender as? IMKTextInput else { return false }

        // Command, Control and Option shortcuts always reach the app, with the
        // word finished first so a copy or save sees the real text.
        let shortcut = !event.modifierFlags.intersection([.command, .control, .option]).isEmpty
        if event.type == .flagsChanged {
            if shortcut && session.isComposing { apply(session.finish(), to: client) }
            return false
        }
        guard event.type == .keyDown else { return false }
        if shortcut {
            apply(session.finish(), to: client)
            return false
        }
        return apply(session.handle(key(for: event)), to: client)
    }

    override func activateServer(_ sender: Any!) {
        super.activateServer(sender)
        session.punctuationMapping = Settings.punctuationMapping
    }

    override func deactivateServer(_ sender: Any!) {
        if let client = sender as? IMKTextInput { apply(session.finish(), to: client) }
        super.deactivateServer(sender)
    }

    override func commitComposition(_ sender: Any!) {
        if let client = sender as? IMKTextInput { apply(session.finish(), to: client) }
    }

    private func key(for event: NSEvent) -> SessionKey {
        switch Int(event.keyCode) {
        case kVK_Delete: return .backspace
        case kVK_Escape: return .escape
        case kVK_Return, kVK_ANSI_KeypadEnter, kVK_Tab: return .newline
        default: break
        }
        guard let chars = event.characters, chars.count == 1, let ch = chars.first,
              let scalar = ch.unicodeScalars.first,
              scalar.value >= 0x20, scalar.value != 0x7F,
              !(0xF700...0xF8FF).contains(scalar.value) // arrows and function keys
        else { return .other }
        return .character(ch)
    }

    @discardableResult
    private func apply(_ out: SessionOutput, to client: IMKTextInput) -> Bool {
        let noReplacement = NSRange(location: NSNotFound, length: 0)
        if !out.insert.isEmpty {
            // Replaces any marked text, as typed text does.
            client.insertText(out.insert, replacementRange: noReplacement)
            hasMarkedText = false
        }
        if !out.marked.isEmpty {
            let length = (out.marked as NSString).length
            let text = NSAttributedString(string: out.marked, attributes: [
                .underlineStyle: NSUnderlineStyle.single.rawValue,
                .markedClauseSegment: 0,
            ])
            client.setMarkedText(text, selectionRange: NSRange(location: length, length: 0),
                                 replacementRange: noReplacement)
            hasMarkedText = true
        } else if hasMarkedText {
            client.setMarkedText("", selectionRange: NSRange(location: 0, length: 0),
                                 replacementRange: noReplacement)
            hasMarkedText = false
        }
        return out.handled
    }
}

/// Reads the same config file as the Linux engine.
enum Settings {
    static var punctuationMapping: Bool {
        let url = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config/amharic-ibus/config.json")
        guard let data = try? Data(contentsOf: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return true
        }
        return json["punctuation_mapping"] as? Bool ?? true
    }
}
