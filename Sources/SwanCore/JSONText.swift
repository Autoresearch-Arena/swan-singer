// Author: Claude Opus 5.6
// Date: 28-December-2026
// PURPOSE: Reads a tool's input when it is a JSON object, and writes JSON the way the formats on the Tags screen do: on
//          one line for a model's template, over several for a request to read. Keys stay in their order and numbers
//          keep every digit, which Apple's JSONSerialization does not promise: a dictionary has no order, and a
//          number becomes an NSNumber. The same as json-text.ts in MrGoose.
// SRP/DRY check: Pass - JSON as text, for TagInputs.swift and TagRequests.swift. Files of the app's own stay with Codable.
import Foundation

enum JSONText: Sendable {
    typealias Members = [(key: String, value: JSONText)]
    case text(String)
    /// As it was written.
    case number(String)
    case bool(Bool)
    case null
    case list([JSONText])
    case object(Members)

    /// What stands in the object this text is, or nil when it is anything else.
    static func members(in text: String) -> Members? {
        var reader = JSONReader(text)
        guard case .object(let members)? = reader.readAll() else { return nil }
        return members
    }

    /// With a blank after each comma and colon, as the published templates write it.
    var onOneLine: String {
        switch self {
        case .list(let values):
            let inside = values.map { $0.onOneLine }.joined(separator: ", ")
            return "[\(inside)]"
        case .object(let members):
            let inside = members.map { Self.quoted($0.key) + ": " + $0.value.onOneLine }.joined(separator: ", ")
            return "{\(inside)}"
        case .text, .number, .bool, .null: return simple
        }
    }

    /// Two spaces for each level, as most tools print a request.
    func overLines(_ indent: String = "") -> String {
        let inside = indent + "  "
        let open: String, close: String, lines: [String]
        switch self {
        case .list(let values):
            open = "["
            close = "]"
            lines = values.map { $0.overLines(inside) }
        case .object(let members):
            open = "{"
            close = "}"
            lines = members.map { Self.quoted($0.key) + ": " + $0.value.overLines(inside) }
        case .text, .number, .bool, .null: return simple
        }
        if lines.isEmpty { return open + close }
        let all = lines.map { inside + $0 }.joined(separator: ",\n")
        return "\(open)\n\(all)\n\(indent)\(close)"
    }

    /// A value that holds no others.
    private var simple: String {
        switch self {
        case .text(let text): return Self.quoted(text)
        case .number(let digits): return digits
        case .bool(let value): return value ? "true" : "false"
        case .null: return "null"
        case .list, .object: return ""
        }
    }

    static func quoted(_ text: String) -> String { "\"" + escaped(text) + "\"" }

    /// The text as it stands between the quotes. Only what has to be escaped is, so letters of every language stay readable.
    static func escaped(_ text: String) -> String {
        var out = ""
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\u{08}": out += "\\b"
            case "\u{0C}": out += "\\f"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            default:
                if scalar.value < 0x20 {
                    let digits = String(scalar.value, radix: 16)
                    out += "\\u" + String(repeating: "0", count: 4 - digits.count) + digits
                } else { out.unicodeScalars.append(scalar) }
            }
        }
        return out
    }
}

/// Strict JSON, byte by byte. Anything it cannot hold exactly, such as half of a character pair, counts as no JSON.
private struct JSONReader {
    /// Deeper nesting than any real input has, so a made-up one cannot use up the stack.
    private static let deepest = 512
    private let bytes: [UInt8]
    private var at = 0

    init(_ text: String) { bytes = Array(text.utf8) }

    mutating func readAll() -> JSONText? {
        guard let whole = readValue(depth: 0) else { return nil }
        skipBlanks()
        return at == bytes.count ? whole : nil
    }

    private var next: UInt8? { at < bytes.count ? bytes[at] : nil }

    private mutating func skipBlanks() {
        while let byte = next, byte == 0x20 || byte == 0x0A || byte == 0x0D || byte == 0x09 { at += 1 }
    }

    private mutating func take(_ sign: Unicode.Scalar) -> Bool {
        guard next == UInt8(ascii: sign) else { return false }
        at += 1
        return true
    }

    private mutating func readValue(depth: Int) -> JSONText? {
        guard depth < Self.deepest else { return nil }
        skipBlanks()
        guard let byte = next else { return nil }
        switch byte {
        case UInt8(ascii: "{"): return readObject(depth: depth)
        case UInt8(ascii: "["): return readList(depth: depth)
        case UInt8(ascii: "\""):
            guard let text = readText() else { return nil }
            return .text(text)
        case UInt8(ascii: "t"): return readWord("true", as: .bool(true))
        case UInt8(ascii: "f"): return readWord("false", as: .bool(false))
        case UInt8(ascii: "n"): return readWord("null", as: .null)
        default: return readNumber()
        }
    }

    private mutating func readObject(depth: Int) -> JSONText? {
        guard take("{") else { return nil }
        var members: JSONText.Members = []
        skipBlanks()
        if take("}") { return .object(members) }
        while true {
            skipBlanks()
            guard let key = readText() else { return nil }
            skipBlanks()
            guard take(":"), let value = readValue(depth: depth + 1) else { return nil }
            // Of two with one key the last one counts, in the place of the first. Compared by bytes, because == treats
            // differently composed accents as equal.
            if let same = members.firstIndex(where: { $0.key.utf8.elementsEqual(key.utf8) }) {
                members[same].value = value
            } else {
                members.append((key: key, value: value))
            }
            skipBlanks()
            if take("}") { return .object(members) }
            guard take(",") else { return nil }
        }
    }

    private mutating func readList(depth: Int) -> JSONText? {
        guard take("[") else { return nil }
        var values: [JSONText] = []
        skipBlanks()
        if take("]") { return .list(values) }
        while true {
            guard let value = readValue(depth: depth + 1) else { return nil }
            values.append(value)
            skipBlanks()
            if take("]") { return .list(values) }
            guard take(",") else { return nil }
        }
    }

    private mutating func readText() -> String? {
        guard take("\"") else { return nil }
        var text: [UInt8] = []
        while let byte = next {
            at += 1
            if byte == UInt8(ascii: "\"") { return String(decoding: text, as: UTF8.self) }
            if byte < 0x20 { return nil }
            if byte == UInt8(ascii: "\\") {
                guard let scalar = readEscape() else { return nil }
                text.append(contentsOf: Array(String(Character(scalar)).utf8))
            } else { text.append(byte) }
        }
        return nil
    }

    /// What follows a backslash.
    private mutating func readEscape() -> Unicode.Scalar? {
        guard let byte = next else { return nil }
        at += 1
        switch byte {
        case UInt8(ascii: "\""), UInt8(ascii: "\\"), UInt8(ascii: "/"): return Unicode.Scalar(byte)
        case UInt8(ascii: "b"): return "\u{08}"
        case UInt8(ascii: "f"): return "\u{0C}"
        case UInt8(ascii: "n"): return "\n"
        case UInt8(ascii: "r"): return "\r"
        case UInt8(ascii: "t"): return "\t"
        case UInt8(ascii: "u"):
            guard let first = readHex() else { return nil }
            if let scalar = Unicode.Scalar(first) { return scalar }
            // Characters past the first 65,536 are written as two halves.
            guard first < 0xDC00, take("\\"), take("u"), let second = readHex(), second >= 0xDC00, second < 0xE000 else { return nil }
            let value: UInt32 = 0x10000 + (first - 0xD800) * 0x400 + (second - 0xDC00)
            return Unicode.Scalar(value)
        default: return nil
        }
    }

    private mutating func readHex() -> UInt32? {
        guard at + 4 <= bytes.count else { return nil }
        var value: UInt32 = 0
        for byte in bytes[at..<(at + 4)] {
            guard let digit = Character(Unicode.Scalar(byte)).hexDigitValue else { return nil }
            value = value * 16 + UInt32(digit)
        }
        at += 4
        return value
    }

    private mutating func readWord(_ word: String, as value: JSONText) -> JSONText? {
        guard bytes[at...].starts(with: word.utf8) else { return nil }
        at += word.utf8.count
        return value
    }

    private mutating func readNumber() -> JSONText? {
        let start = at
        _ = take("-")
        // No other digit may follow a leading zero.
        if !take("0") { guard skipDigits() else { return nil } }
        if take(".") { guard skipDigits() else { return nil } }
        if next == UInt8(ascii: "e") || next == UInt8(ascii: "E") {
            at += 1
            if next == UInt8(ascii: "+") || next == UInt8(ascii: "-") { at += 1 }
            guard skipDigits() else { return nil }
        }
        return .number(String(decoding: bytes[start..<at], as: UTF8.self))
    }

    /// False when there is none.
    private mutating func skipDigits() -> Bool {
        let start = at
        while let byte = next, byte >= UInt8(ascii: "0"), byte <= UInt8(ascii: "9") { at += 1 }
        return at > start
    }
}
