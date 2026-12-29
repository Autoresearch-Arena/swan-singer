// Author: Claude Opus 5.6
// Date: 28-December-2026
// PURPOSE: Writes the input of a tool call in the form of a family that does not use JSON for it: a pair of tags for each
//          value, or Gemma's bare form. The same as tag-inputs.ts in MrGoose.
// SRP/DRY check: Pass - one JSON object to pieces. Which form a family has is data in token-families.json.
import Foundation

extension TagBuilder {
    func inputPieces(_ members: JSONText.Members, as form: TokenFamily.InputForm) -> [MarkedPiece] {
        switch form.form {
        case .bare: return bare(.object(members), quote: markup(form.quote ?? ""))
        case .tags:
            let each = form.each ?? ["", ""]
            var out: [MarkedPiece] = []
            for (index, member) in members.enumerated() {
                if index > 0 { out.append(MarkedPiece("\n")) }
                out += markup(each[0], key: member.key)
                out.append(MarkedPiece(valueText(member.value, words: form.words ?? ["true", "false", "null"])))
                out += markup(each[1], key: member.key)
            }
            return out
        }
    }

    /// Text stands there as it is, everything else as JSON. `words` are a family's own for true, false and null.
    private func valueText(_ value: JSONText, words: [String]) -> String {
        switch value {
        case .text(let text): return text
        case .bool(let yes): return words[yes ? 0 : 1]
        case .null: return words[2]
        case .number, .list, .object: return value.onOneLine
        }
    }

    /// No quotes around keys, a token of its own around text, no blanks, and keys sorted without regard to capitals.
    private func bare(_ value: JSONText, quote: [MarkedPiece]) -> [MarkedPiece] {
        switch value {
        case .text(let text): return quote + [MarkedPiece(text)] + quote
        case .number, .bool, .null: return [MarkedPiece(value.onOneLine)]
        case .list(let values):
            var out = [MarkedPiece("[")]
            for (index, one) in values.enumerated() {
                if index > 0 { out.append(MarkedPiece(",")) }
                out += bare(one, quote: quote)
            }
            out.append(MarkedPiece("]"))
            return out
        case .object(let members):
            let sorted = members.enumerated().sorted { one, other in
                let first = one.element.key.lowercased(), second = other.element.key.lowercased()
                // Swift does not promise to leave equal ones in their order.
                if first.utf8.elementsEqual(second.utf8) { return one.offset < other.offset }
                return first.utf8.lexicographicallyPrecedes(second.utf8)
            }
            var out = [MarkedPiece("{")]
            for (index, member) in sorted.enumerated() {
                out.append(MarkedPiece((index > 0 ? "," : "") + member.element.key + ":"))
                out += bare(member.element.value, quote: quote)
            }
            out.append(MarkedPiece("}"))
            return out
        }
    }
}
