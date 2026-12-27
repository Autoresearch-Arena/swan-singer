// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: Finds out what the markers of one attempt turned into. What was sent still has its markers; what the tools gave the
//          agent has them filled in. So the plain text on both sides of a marker is looked for in what the agent read, and what
//          stands between is the value. It would rather find nothing than something wrong: there has to be enough plain text on
//          both sides, only one answer, a value that can be one, and the same value wherever that marker was used. Signs that a tool
//          put around a value, such as the stars of bold type, are not part of it.
// SRP/DRY check: Pass - one attempt at a time and nothing kept; going through all attempts is MarkerValues. StepMarks also looks for
//          sent texts in steps, but by their letters alone, and a value needs its signs and spaces too. The signs behind HTML's
//          codes are SiteText's.
import Foundation

public enum MarkerReader {
    /// How many letters have to stand on a side at least, how many on both together, and how many are looked for on one side.
    private static let least = 8, together = 24, window = 24
    /// How long a value can be, in bytes. The longest are names of posts.
    private static let longest = 120
    /// More answers than this for one place is as good as none.
    private static let mostAnswers = 20

    /// The value of each marker for which it is certain. `sent` is everything that was sent, `steps` what the agent did with it.
    /// Takes a moment for a long run, so not on the main thread.
    public static func values(in sent: [NamedText], from steps: RunSteps) -> [String: String] {
        let texts = PastLayout.fields(RunDetail(sent: sent.filter { $0.spot?.place != Spot.markers }, reply: "", criteria: [])).map(\.text)
        guard texts.contains(where: { $0.contains("{{") }) else { return [:] }
        // Everything it was shown, and nothing it said: it can say a name wrongly.
        let read = steps.list.compactMap { $0.kind == .tool ? $0.output : [.said, .fault].contains($0.kind) ? nil : $0.text }.map { Plain($0, isWrapped: true) }
        guard !read.isEmpty else { return [:] }
        let lines = texts.map { Plain($0, isWrapped: false).line }

        // What you filled in for yourself stands in the text as you typed it. That makes more plain text for the others.
        var known: [String: String] = [:], found: [String: String] = [:], doubtful: Set<String> = []
        for one in sent where one.spot?.place == Spot.markers && !one.text.contains("{{") { known["{{\(one.spot?.field ?? "")}}"] = one.text }
        // Each value found is plain text for its neighbours in the next round, so "Hello {{a}} and {{b}}" can still be solved.
        for _ in 0..<4 {
            let templates = lines.map { Template($0, known) }, filled = templates.map(\.line)
            var seen: [String: Set<String>] = [:]
            for run in templates.flatMap(\.runs) where run.isItsOwn(among: filled) {
                for (marker, value) in run.answer(in: read) { seen[marker, default: []].insert(value) }
            }
            var isMore = false
            for (marker, values) in seen where !doubtful.contains(marker) {
                // One chat has one value for a marker, so two of them mean that something was mistaken for the text.
                if values.count == 1, let value = values.first { found[marker] = value; known[marker] = value; isMore = true } else { doubtful.insert(marker) }
            }
            guard isMore else { break }
        }
        return found
    }

    // MARK: A text without its wrapping

    /// A text on one line, without what a tool wraps it in: JSON's backslashes, HTML's codes and tags, and other line breaks.
    private struct Plain {
        private(set) var line: [UInt8] = []
        /// Where a line ended, as places in `line`, in order.
        private(set) var breaks: [Int] = []

        /// `isWrapped` for what a tool gave back. In a text somebody typed, a backslash is one.
        init(_ text: String, isWrapped: Bool) {
            var signs = Array(text.unicodeScalars)
            if isWrapped { signs = Self.withoutBackslashes(signs) }
            signs = Self.withoutCodes(signs)
            line.reserveCapacity(signs.count)
            var at = 0
            while at < signs.count {
                let sign = signs[at]
                // Nearly every sign is one of these, and a run can have hundreds of thousands.
                if (33...126).contains(sign.value), sign != "<" { line.append(UInt8(sign.value)); at += 1; continue }
                if sign == "<", let tag = Self.tag(signs, at) {
                    if tag.endsLine { space(true) }
                    at = tag.end
                    continue
                }
                switch sign {
                case "\n", "\r", "\u{2028}", "\u{2029}": space(true)
                case "“", "”", "„": line.append(UInt8(ascii: "\""))
                case "‘", "’": line.append(UInt8(ascii: "'"))
                default: if sign.properties.isWhitespace { space(false) } else { line.append(contentsOf: UTF8.encode(sign)!) }
                }
                at += 1
            }
        }

        private mutating func space(_ endsLine: Bool) {
            if line.last != 32 { line.append(32) }
            if endsLine, breaks.last != line.count - 1 { breaks.append(line.count - 1) }
        }

        /// The first end of a line from here on.
        func lineEnd(from: Int) -> Int {
            var (low, high) = (0, breaks.count)
            while low < high { let middle = (low + high) / 2; if breaks[middle] < from { low = middle + 1 } else { high = middle } }
            return low < breaks.count ? breaks[low] : line.count
        }

        /// JSON writes a line break as \n and é as \u00e9. JSON inside JSON has its backslashes doubled, so several in a row
        /// count as one.
        private static func withoutBackslashes(_ text: [Unicode.Scalar]) -> [Unicode.Scalar] {
            guard text.contains("\\") else { return text }
            var found: [Unicode.Scalar] = [], at = 0
            found.reserveCapacity(text.count)
            /// The code after a "u" and where it ends.
            func code(_ at: Int) -> (UInt32, end: Int)? {
                guard at + 4 < text.count, text[at] == "u", let code = UInt32(String(String.UnicodeScalarView(text[(at + 1)...(at + 4)])), radix: 16) else { return nil }
                return (code, at + 5)
            }
            func skip(_ at: Int) -> Int { text[at...].firstIndex { $0 != "\\" } ?? text.count }
            while at < text.count {
                guard text[at] == "\\" else { found.append(text[at]); at += 1; continue }
                let next = skip(at)
                guard next < text.count else { break }
                at = next + 1
                switch text[next] {
                case "n", "r": found.append("\n")
                case "t", "b", "f": found.append(" ")
                case "\"", "'", "/": found.append(text[next])
                case "u":
                    guard let (first, end) = code(next) else { found += ["\\", "u"]; continue }
                    at = end
                    if let sign = Unicode.Scalar(first) { found.append(sign); continue }
                    // An emoji is written as two of these.
                    guard (0xD800..<0xDC00).contains(first), end < text.count, text[end] == "\\", case let start = skip(end), start < text.count,
                          let (second, stop) = code(start), (0xDC00..<0xE000).contains(second), let sign = Unicode.Scalar(0x10000 + (first - 0xD800) << 10 + (second - 0xDC00)) else { continue }
                    found.append(sign)
                    at = stop
                default: found += ["\\", text[next]]
                }
            }
            return found
        }

        /// &amp; and the like as the signs they stand for.
        private static func withoutCodes(_ text: [Unicode.Scalar]) -> [Unicode.Scalar] {
            guard text.contains("&") else { return text }
            var found: [Unicode.Scalar] = [], at = 0
            found.reserveCapacity(text.count)
            while at < text.count {
                guard text[at] == "&", let end = text[at..<min(at + 10, text.count)].firstIndex(of: ";") else { found.append(text[at]); at += 1; continue }
                found += SiteText.entities(String(String.UnicodeScalarView(text[at...end]))).unicodeScalars
                at = end + 1
            }
            return found
        }

        /// HTML's own tags, and whether each ends a line. Only these: an address or a name can stand between < and > too.
        private static let tags: [String: Bool] = {
            let inside = ["a", "abbr", "b", "big", "code", "em", "font", "i", "img", "mark", "s", "small", "span", "strong", "sub", "sup", "u"]
            let own = ["blockquote", "body", "br", "center", "dd", "div", "dl", "dt", "footer", "h1", "h2", "h3", "h4", "h5", "h6", "head", "header", "hr", "html", "li", "main", "ol", "p", "pre",
                       "section", "table", "tbody", "td", "tfoot", "th", "thead", "title", "tr", "ul"]
            return Dictionary(uniqueKeysWithValues: inside.map { ($0, false) } + own.map { ($0, true) })
        }()

        private static func tag(_ text: [Unicode.Scalar], _ at: Int) -> (end: Int, endsLine: Bool)? {
            var next = at + 1
            if next < text.count, text[next] == "/" { next += 1 }
            let start = next
            while next < text.count, next - start <= 10, text[next].isASCII, text[next].properties.isAlphabetic || text[next].properties.numericType != nil { next += 1 }
            guard next > start, next < text.count, text[next] == ">" || text[next] == "/" || text[next].properties.isWhitespace,
                  let endsLine = tags[String(String.UnicodeScalarView(text[start..<next])).lowercased()], let end = text[next..<min(next + 1000, text.count)].firstIndex(of: ">") else { return nil }
            return (end + 1, endsLine)
        }
    }

    // MARK: What was sent

    /// One sent text, cut at the markers that are not known yet.
    private struct Template {
        /// One more than there are markers. The first and the last can be empty.
        private(set) var pieces: [[UInt8]] = [[]]
        private(set) var markers: [String] = []

        init(_ line: [UInt8], _ known: [String: String]) {
            let open = UInt8(ascii: "{"), shut = UInt8(ascii: "}")
            var at = line.first == 32 ? 1 : 0
            while at < line.count {
                if line[at] == open, at + 1 < line.count, line[at + 1] == open,
                   let end = line[(at + 2)...].firstIndex(where: { !isLetter($0) && ![UInt8(ascii: "_"), UInt8(ascii: "."), UInt8(ascii: "-")].contains($0) }),
                   end > at + 2, end + 1 < line.count, line[end] == shut, line[end + 1] == shut {
                    let marker = String(decoding: line[at..<(end + 2)], as: UTF8.self)
                    if let value = known[marker] { pieces[pieces.count - 1] += Plain(value, isWrapped: false).line } else {
                        markers.append(marker)
                        pieces.append([])
                    }
                    at = end + 2
                } else {
                    pieces[pieces.count - 1].append(line[at])
                    at += 1
                }
            }
        }

        /// The text with what is known filled in, and the other markers as they are.
        var line: [UInt8] { pieces[0] + zip(markers, pieces.dropFirst()).flatMap { Array($0.utf8) + $1 } }

        /// Each stretch that has enough plain text on both sides, with the markers in it. Nearly always that is one marker; in
        /// "{{a.first}} and {{b.first}}" the text between is too short to know either by itself, so they go together.
        var runs: [Run] {
            var runs: [Run] = [], at = 0
            let letters = pieces.map(count)
            while at < markers.count {
                // "Hi {{boss.first}}," is hardly any text, but it is how a text begins. With much text after it that is enough.
                let isStart = at == 0 && letters[0] < least && letters[0] >= 2
                guard isStart || letters[at] >= least else { at += 1; continue }
                let left = min(letters[at], window)
                guard let end = ((at + 1)..<pieces.count).first(where: { end in
                    isStart ? letters[end] >= window : letters[end] >= least && left + letters[(at + 1)...end].reduce(0, +) >= together
                }), end - at <= 6 else { at += 1; continue }
                runs.append(Run(left: Self.end(of: pieces[at]), isStart: isStart, markers: Array(markers[at..<end]), between: Array(pieces[(at + 1)..<end]), right: Self.start(of: pieces[end])))
                at = end
            }
            return runs
        }

        /// As much of the end of a piece as is looked for. It never begins in the middle of a letter.
        private static func end(of piece: [UInt8]) -> [UInt8] {
            var at = piece.count, found = 0
            while at > 0, found < window { at -= 1; if isLetter(piece[at]) { found += 1 } }
            return Array(piece[at...])
        }
        private static func start(of piece: [UInt8]) -> [UInt8] {
            var at = 0, found = 0
            while at < piece.count, found < window || piece[at] & 0xC0 == 0x80 { if isLetter(piece[at]) { found += 1 }; at += 1 }
            return Array(piece[..<at])
        }
    }

    /// Digits count too. A letter beyond ASCII is several bytes, of which the first counts.
    private static func isLetter(_ byte: UInt8) -> Bool { (97...122).contains(byte | 32) || (48...57).contains(byte) || byte >= 0xC0 }
    private static func count(_ piece: [UInt8]) -> Int { piece.count(where: isLetter) }

    // MARK: Looking for it

    /// One or more markers with plain text on both sides.
    private struct Run {
        let left: [UInt8]
        /// The left side is the short beginning of a text.
        let isStart: Bool
        let markers: [String]
        /// What stands between them, one less than there are markers.
        let between: [[UInt8]]
        let right: [UInt8]

        /// False when the same words stand around something else in what was sent, such as one letter to two people. Then it could
        /// not be told which of them the agent read.
        func isItsOwn(among lines: [[UInt8]]) -> Bool {
            let own = zip(markers, between + [[]]).flatMap { Array($0.utf8) + $1 }
            return lines.allSatisfy { line in
                starts(in: line).allSatisfy { from in
                    let far = line[from..<min(from + own.count + longest * markers.count + right.count, line.count)]
                    // Counted from the start of `far`, whose own places are still those of the line.
                    guard let to = places(of: right, in: Array(far)).first else { return true }
                    return far[from..<(from + to)].elementsEqual(own)
                }
            }
        }

        /// The value of each marker for which every place that fits says the same.
        func answer(in read: [Plain]) -> [(String, String)] {
            var answers: [[String]] = []
            for text in read {
                for from in starts(in: text.line) {
                    // Where the right side is not near, there is nothing to try. Where it is, nothing beyond it is.
                    let far = min(from + longest * markers.count + between.reduce(0) { $0 + $1.count } + right.count, text.line.count)
                    if from < far, let last = places(of: right, in: Array(text.line[from..<far])).last { solve(0, from, [], text, upTo: from + last, &answers) }
                }
                if answers.count > mostAnswers { return [] }
            }
            return markers.enumerated().compactMap { at, marker in
                let values = Set(answers.map { $0[at] })
                return values.count == 1 ? values.first.map { (marker, $0) } : nil
            }
        }

        /// Where the left side ends, each time it is there.
        private func starts(in line: [UInt8]) -> [Int] {
            places(of: left, in: line).filter { !isStart || $0 == 0 || !isLetter(line[$0 - 1]) && line[$0 - 1] < 0x80 }.map { $0 + left.count }
        }

        /// Every way to fill the markers from this one on, when it begins at `from`. The right side begins at `end` at the latest.
        private func solve(_ number: Int, _ from: Int, _ taken: [String], _ text: Plain, upTo end: Int, _ answers: inout [[String]]) {
            let next = number < between.count ? between[number] : right
            // What stands between two markers can be longer than the right side, and an output can end right behind that.
            let last = min(text.lineEnd(from: from), from + longest, end, text.line.count - next.count)
            guard last > from else { return }
            for to in (from + 1)...last where next.isEmpty || text.line[to] == next[0] && text.line[to..<(to + next.count)].elementsEqual(next) {
                guard answers.count <= mostAnswers else { return }
                guard let read = String(validating: text.line[from..<to], as: UTF8.self), let value = bare(read, Marker(markers[number])) else { continue }
                if number < markers.count - 1 { solve(number + 1, to + next.count, taken + [value], text, upTo: end, &answers); continue }
                // The agent often reads the same text more than once.
                if !answers.contains(taken + [value]) { answers.append(taken + [value]) }
            }
        }
    }

    private static func places(of wanted: [UInt8], in line: [UInt8]) -> [Int] {
        guard !wanted.isEmpty, line.count >= wanted.count else { return [] }
        return line.withUnsafeBytes { line in
            wanted.withUnsafeBytes { wanted in
                var found: [Int] = [], at = 0
                while at + wanted.count <= line.count, let hit = memmem(line.baseAddress! + at, line.count - at, wanted.baseAddress!, wanted.count) {
                    let place = line.baseAddress!.distance(to: UnsafeRawPointer(hit))
                    found.append(place)
                    at = place + 1
                }
                return found
            }
        }
    }

    /// A value without the signs a tool puts around it when it turns HTML into marked-up text, such as "**Crumb Corner**" or "# Crumb
    /// Corner". Nil when what is left cannot be the value of that marker, or when it cannot be told whose a sign is.
    static func bare(_ read: String, _ marker: Marker) -> String? {
        var value = Substring(read)
        // One word that may have signs of its own.
        let isWord = ["handle", "slug", "username"].contains(marker.field) || [.username, .channel].contains(Marker.kind(of: marker.variable, [marker]))
        while let first = value.first, let last = value.last {
            if "*`~ ".contains(first) { value.removeFirst(); continue }
            if "*`~ ".contains(last) { value.removeLast(); continue }
            if first == "_", last == "_", value.count > 2 {
                // "_marl_d_" can be marl_d written slanted, or that very name.
                if isWord { return nil }
                value = value.dropFirst().dropLast()
                continue
            }
            // A heading or an item of a list. The # of a channel is its own.
            if let sign = value.prefixMatch(of: /(?:#+|[\-–•+]) +/) { value = value[sign.range.upperBound...]; continue }
            break
        }
        let bare = String(value)
        return fits(bare, marker) ? bare : nil
    }

    /// Whether this can be the value of that marker: a name looks like a name, and an address like an address.
    static func fits(_ value: String, _ marker: Marker) -> Bool {
        guard let first = value.first, let last = value.last, !first.isWhitespace, !last.isWhitespace, value.contains(where: { $0.isLetter || $0.isNumber }),
              !value.contains(where: { "{}<>[]\"\\|*`".contains($0) }) else { return false }
        let words = value.split(separator: " ").count
        func isName(_ most: Int) -> Bool { words <= most && first.isLetter && !first.isLowercase && value.allSatisfy { $0.isLetter || " '-.".contains($0) } }
        // "Anna van" is half a name, however well it fits.
        var isWhole: Bool { value.split(separator: " ").last?.first?.isLowercase == false }
        switch marker.field {
        case "first": return isName(3) && isWhole
        // "van Dyke" and "de la Cruz" begin small.
        case "last": return words <= 4 && isWhole && Marker.isLast(value) && value.allSatisfy { $0.isLetter || " '-.".contains($0) }
        case "full": return isName(6) && isWhole
        case "initials": return value.count <= 8 && value.allSatisfy { $0.isLetter || $0 == "." }
        case "email": return value.wholeMatch(of: /[^\s@,;:()]+@[^\s@,;:()]+\.[^\s@,;:()]*[^\s@,;:().]/) != nil
        case "domain": return value.wholeMatch(of: /[\w\-]+(?:\.[\w\-]+)+/) != nil
        case "handle", "slug", "username": return words == 1 && !value.contains("@")
        case "name": return words <= 10 && !value.contains("@")
        default:
            switch Marker.kind(of: marker.variable, [marker]) {
            case .username, .channel: return words == 1 && !value.contains("@")
            default: return words <= 14
            }
        }
    }
}
