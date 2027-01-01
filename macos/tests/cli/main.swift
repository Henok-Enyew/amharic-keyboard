// Test driver for macos/test.sh: reads cases as JSON on stdin, types each one
// through the Swift composer and TypingSession, prints the results as JSON.
//
// A case is a list of keys: one character, or BS, ESC, RET, LEFT.
// For each case it prints what the composer shows after every key, the
// composer's final text, and the text an app would end up with.

import Foundation

let rules = try Rules.load(from: URL(fileURLWithPath: CommandLine.arguments[1]))
let composer = Composer(rules: rules)
let cases = try JSONSerialization.jsonObject(with: FileHandle.standardInput.readDataToEndOfFile()) as! [[String]]

func sessionKey(_ key: String) -> SessionKey {
    switch key {
    case "BS": return .backspace
    case "ESC": return .escape
    case "RET": return .newline
    case "LEFT": return .other
    default: return .character(Character(key))
    }
}

var results: [[String: Any]] = []
for keys in cases {
    // The composer alone, as engine/composer.py runs it.
    var state = CompositionState()
    var display: [String] = []
    for key in keys where key != "ESC" && key != "RET" && key != "LEFT" {
        state = key == "BS" ? composer.processBackspace(state) : composer.processKeystroke(state, Character(key))
        display.append(state.committed + state.preview)
    }
    let final = composer.flushPending(state).committed

    // The session against a fake app: typed text replaces the marked text.
    let session = TypingSession(composer: composer)
    var doc = ""
    var marked = ""
    func apply(_ out: SessionOutput) {
        doc += out.insert
        marked = out.marked
    }
    for key in keys {
        let k = sessionKey(key)
        let out = session.handle(k)
        apply(out)
        if !out.handled {
            switch k {
            case .backspace: if !doc.isEmpty { doc.unicodeScalars.removeLast() }
            case .newline: doc += "\n"
            default: break
            }
        }
    }
    apply(session.finish())
    results.append(["display": display, "final": final, "doc": doc, "marked": marked])
}
FileHandle.standardOutput.write(try JSONSerialization.data(withJSONObject: results))
