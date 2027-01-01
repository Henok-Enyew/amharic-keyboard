// Amharic SERA composition, ported line for line from engine/composer.py and
// engine/rules.py. Both platforms read the same engine/rules.json, and
// macos/test.sh checks this port against the Python one.

import Foundation

struct Rules: Decodable {
    let orderOffset: [String: Int]
    let consonantBases: [String: Int]
    let labializedSpecial: [String: String]
    let hasWaAtOffset7: [String]
    let loneVowels: [String: String]
    let pharyngealA: [String: String]?
    let punctuationMap: [String: String]

    enum CodingKeys: String, CodingKey {
        case orderOffset = "order_offset"
        case consonantBases = "consonant_bases"
        case labializedSpecial = "labialized_special"
        case hasWaAtOffset7 = "has_wa_at_offset_7"
        case loneVowels = "lone_vowels"
        case pharyngealA = "pharyngeal_a"
        case punctuationMap = "punctuation_map"
    }

    static func load(from url: URL) throws -> Rules {
        try JSONDecoder().decode(Rules.self, from: Data(contentsOf: url))
    }
}

struct CompositionState {
    var committed = ""
    var pendingLatin = ""
    var preview = ""
    var apostropheArmed = false
    var lastPunctLatin: String?
    var punctuationMapping = true
}

final class Composer {
    let rules: Rules
    private let baseKeysLongestFirst: [String]
    private let loneVowelKeysLongestFirst: [String]
    private let wa: Set<String>

    init(rules: Rules) {
        self.rules = rules
        baseKeysLongestFirst = rules.consonantBases.keys.sorted { $0.count > $1.count }
        loneVowelKeysLongestFirst = rules.loneVowels.keys.sorted { $0.count > $1.count }
        wa = Set(rules.hasWaAtOffset7)
    }

    // MARK: rules.py

    private func char(_ codePoint: Int) -> String? {
        Unicode.Scalar(UInt32(codePoint)).map { String(Character($0)) }
    }

    func syllable(latinBase: String, order: Int) -> String? {
        guard let cp = rules.consonantBases[latinBase],
              let offset = rules.orderOffset[String(order)] else { return nil }
        return char(cp + offset)
    }

    func labialized(latinBase: String, labialOrder: Int) -> String? {
        if let special = rules.labializedSpecial["\(latinBase)|\(labialOrder)"], !special.isEmpty {
            return special
        }
        if labialOrder == 4 && wa.contains(latinBase) {
            guard let cp = rules.consonantBases[latinBase] else { return nil }
            return char(cp + 7)
        }
        return nil
    }

    // MARK: composer.py

    private enum Suffix {
        case order(Int, consumed: Int)
        case labial(Int, consumed: Int)
    }

    private func parseBase(_ pending: String) -> (String, [Character])? {
        for key in baseKeysLongestFirst where pending.hasPrefix(key) {
            return (key, Array(pending.dropFirst(key.count)))
        }
        return nil
    }

    private func parseVowelSuffix(_ rest: [Character]) -> Suffix? {
        if rest.isEmpty { return .order(6, consumed: 0) }

        if rest[0] == "u" || rest[0] == "U" {
            let afterU = Array(rest.dropFirst())
            if afterU.isEmpty { return .order(2, consumed: 1) }
            if afterU.count == 2 && "iI".contains(afterU[0]) && "eE".contains(afterU[1]) {
                return .labial(5, consumed: 3)
            }
            switch String(afterU) {
            case "E": return .labial(5, consumed: 2)
            case "e": return .labial(1, consumed: 2)
            case "u", "U": return .labial(2, consumed: 2)
            case "i", "I": return .labial(3, consumed: 2)
            case "a", "A": return .labial(4, consumed: 2)
            default: return nil
            }
        }

        if rest.count >= 2 && "iI".contains(rest[0]) && "eE".contains(rest[1]) {
            return .order(5, consumed: 2)
        }
        if rest[0] == "E" { return .order(5, consumed: 1) }

        switch rest[0] {
        case "e": return .order(1, consumed: 1)
        case "u", "U": return .order(2, consumed: 1)
        case "i", "I": return .order(3, consumed: 1)
        case "a", "A": return .order(4, consumed: 1)
        case "o", "O": return .order(7, consumed: 1)
        default: return nil
        }
    }

    func matchSyllable(_ pending: String) -> String? {
        if pending.isEmpty { return nil }

        if let parsed = parseBase(pending) {
            let (base, rest) = parsed
            guard let suffix = parseVowelSuffix(rest) else { return nil }
            switch suffix {
            case let .order(order, consumed):
                return consumed == rest.count ? syllable(latinBase: base, order: order) : nil
            case let .labial(order, consumed):
                return consumed == rest.count ? labialized(latinBase: base, labialOrder: order) : nil
            }
        }

        if let vowel = rules.loneVowels[pending] { return vowel }

        if pending.first == "A" && pending.count > 1 {
            return rules.pharyngealA?[pending]
        }
        return nil
    }

    private func canExtend(_ prefix: String, _ next: Character) -> Bool {
        matchSyllable(prefix + String(next)) != nil
    }

    private func canBePendingStart(_ s: String) -> Bool {
        if s.isEmpty { return false }
        if matchSyllable(s) != nil { return true }
        if baseKeysLongestFirst.contains(where: { $0.hasPrefix(s) }) { return true }
        if loneVowelKeysLongestFirst.contains(where: { $0.hasPrefix(s) }) { return true }
        return s.first == "A"
    }

    private func splitPending(_ pending: String) -> (String, String)? {
        let chars = Array(pending)
        guard chars.count > 1 else { return nil }
        for length in stride(from: chars.count - 1, through: 1, by: -1) {
            let prefix = String(chars[..<length])
            let rest = String(chars[length...])
            if let c = matchSyllable(prefix), !canExtend(prefix, chars[length]),
               matchSyllable(rest) != nil || canBePendingStart(rest) {
                return (c, rest)
            }
        }
        for length in stride(from: chars.count - 1, through: 1, by: -1) {
            let prefix = String(chars[..<length])
            if let c = matchSyllable(prefix), !canExtend(prefix, chars[length]) {
                return (c, String(chars[length...]))
            }
        }
        return nil
    }

    private func resolvePending(_ pending: String) -> (committed: String, pending: String, preview: String) {
        var extra = ""
        var current = pending
        while !current.isEmpty {
            if let full = matchSyllable(current) { return (extra, current, full) }
            guard let split = splitPending(current) else { return (extra, current, "") }
            extra += split.0
            current = split.1
        }
        return (extra, "", "")
    }

    func flushPending(_ state: CompositionState) -> CompositionState {
        if state.preview.isEmpty && state.pendingLatin.isEmpty { return state }
        var s = state
        s.committed += s.preview
        s.pendingLatin = ""
        s.preview = ""
        return s
    }

    func processBackspace(_ state: CompositionState) -> CompositionState {
        var s = state
        if !s.pendingLatin.isEmpty || !s.preview.isEmpty {
            s.pendingLatin = ""
            s.preview = ""
        } else if !s.committed.isEmpty {
            s.committed.unicodeScalars.removeLast()
        } else {
            return state
        }
        s.apostropheArmed = false
        s.lastPunctLatin = nil
        return s
    }

    private func processPunctuation(_ state: CompositionState, _ key: String) -> CompositionState {
        var s = flushPending(state)
        s.apostropheArmed = false
        guard state.punctuationMapping, let mapped = rules.punctuationMap[key], !mapped.isEmpty else {
            s.committed += key
            s.lastPunctLatin = nil
            return s
        }
        if s.lastPunctLatin == key && s.committed.unicodeScalars.hasSuffix(mapped.unicodeScalars) {
            s.committed.unicodeScalars.removeLast(mapped.unicodeScalars.count)
            s.committed += key
            s.lastPunctLatin = nil
        } else {
            s.committed += mapped
            s.lastPunctLatin = key
        }
        return s
    }

    func processKeystroke(_ state: CompositionState, _ ch: Character) -> CompositionState {
        let key = String(ch)

        if ch == "'" {
            if state.apostropheArmed && state.pendingLatin.isEmpty && state.preview.isEmpty {
                var s = state
                s.committed += "'"
                s.apostropheArmed = false
                s.lastPunctLatin = nil
                return s
            }
            var s = flushPending(state)
            s.apostropheArmed = true
            s.lastPunctLatin = nil
            return s
        }

        if ch == " " || (ch.isASCII && ch.isNumber) {
            var s = flushPending(state)
            s.committed += key
            s.apostropheArmed = false
            s.lastPunctLatin = nil
            return s
        }

        if rules.punctuationMap[key] != nil { return processPunctuation(state, key) }
        if ".,;:!?".contains(ch) {
            var s = flushPending(state)
            s.committed += key
            s.apostropheArmed = false
            s.lastPunctLatin = nil
            return s
        }

        let resolved = resolvePending(state.pendingLatin + key)
        var s = state
        s.committed += resolved.committed
        s.pendingLatin = resolved.pending
        s.preview = resolved.preview
        s.apostropheArmed = false
        s.lastPunctLatin = nil
        return s
    }

    /// Keys the composer understands. Anything else is typed as itself.
    func composes(_ ch: Character) -> Bool {
        guard ch.isASCII else { return false }
        return ch.isLetter || ch.isNumber || ch == " " || ch == "'"
            || ".,;:!?".contains(ch) || rules.punctuationMap[String(ch)] != nil
    }
}

extension String.UnicodeScalarView {
    func hasSuffix(_ suffix: String.UnicodeScalarView) -> Bool {
        count >= suffix.count && Array(self.suffix(suffix.count)) == Array(suffix)
    }
}
