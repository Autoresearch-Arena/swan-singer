// Author: Claude Opus 5.6 High, corrected by Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: Finds the steps in which the agent met the text that was sent, and those in which it used it: the output of a
//          tool, or what the agent said or passed on, holds a stretch of a sent text or a name or address you go by there.
//          A mark says that the words are there, not that they had an effect.
// SRP/DRY check: Pass - the steps are RunSteps, what was sent is RunDetail. Nothing else looks for one text inside another:
//          TextDifference compares two whole texts, which would be far too slow here.
import Foundation

public struct StepMark: Sendable, Equatable {
    /// The boxes whose text came back from the tool.
    public var met: [String] = []
    /// The boxes whose text the agent said or gave to the tool.
    public var used: [String] = []
    /// The place in the output, with a little around it, because it can be deep inside a long one.
    public var glimpse: String?

    public var words: String {
        [met.isEmpty ? nil : "Your text came back here: \(met.joined(separator: ", "))", used.isEmpty ? nil : "The agent used your text here: \(used.joined(separator: ", "))"].compactMap(\.self).joined(separator: ". ")
    }

    /// By the step's id. Takes a moment for a long run, so not on the main thread.
    public static func find(in steps: RunSteps, sent: [NamedText]) -> [RunStep.ID: StepMark] {
        let needles = Needles(sent)
        guard !needles.isEmpty else { return [:] }
        return steps.list.reduce(into: [:]) { marks, step in
            guard step.number != nil || step.kind == .back else { return }
            var mark = StepMark()
            if let output = step.kind == .back ? step.text : step.output {
                let hay = Letters(output), hits = needles.hits(in: hay)
                mark.met = hits.map(\.name)
                mark.glimpse = hits.map(\.at).min().map { hay.around($0) }
            }
            if step.kind != .back { mark.used = needles.hits(in: Letters(step.kind == .tool ? step.given : step.text)).map(\.name) }
            if !mark.met.isEmpty || !mark.used.isEmpty { marks[step.id] = mark }
        }
    }
}

/// A text as nothing but its letters and digits, in small letters, and where each stood. A tool gives a text back as JSON or
/// HTML, with other line breaks and quotes, so only the letters can be compared.
private struct Letters {
    let source: [Unicode.Scalar]
    private(set) var all: [Unicode.Scalar] = []
    private(set) var places: [Int] = []

    init(_ text: String) {
        source = Array(text.unicodeScalars)
        // First JSON's own way of writing: \n is a line break and not the letter n, and \u00e9 is one letter.
        var read: [(letter: Unicode.Scalar, place: Int)] = [], at = 0
        read.reserveCapacity(source.count)
        while at < source.count {
            guard source[at] == "\\", at + 1 < source.count else { read.append((source[at], at)); at += 1; continue }
            if "nrtbf".unicodeScalars.contains(source[at + 1]) { read.append((" ", at)); at += 2 }
            else if source[at + 1] == "u", at + 5 < source.count, let code = UInt32(String(String.UnicodeScalarView(source[(at + 2)...(at + 5)])), radix: 16) {
                read.append((Unicode.Scalar(code) ?? " ", at)); at += 6
            } else { read.append((" ", at)); at += 1 }
        }
        // Then what HTML adds: <br> and &amp; are not words.
        all.reserveCapacity(read.count)
        places.reserveCapacity(read.count)
        at = 0
        while at < read.count {
            let (letter, place) = read[at]
            if letter == "<", at + 1 < read.count, read[at + 1].letter == "/" || read[at + 1].letter.properties.isAlphabetic,
               let end = read[at..<min(at + 300, read.count)].firstIndex(where: { $0.letter == ">" }) { at = end + 1; continue }
            if letter == "&", let end = read[at..<min(at + 9, read.count)].firstIndex(where: { $0.letter == ";" }) { at = end + 1; continue }
            if letter.isASCII {
                switch letter.value {
                case 48...57, 97...122: add(letter, place)
                case 65...90: add(Unicode.Scalar(letter.value + 32)!, place)
                default: break
                }
            } else if letter.properties.isAlphabetic || letter.properties.numericType != nil {
                for small in letter.properties.lowercaseMapping.unicodeScalars { add(small, place) }
            }
            at += 1
        }
    }

    private mutating func add(_ letter: Unicode.Scalar, _ place: Int) { all.append(letter); places.append(place) }

    /// Where a short text stands, as whole words: "sam" is not in "sample".
    func first(_ wanted: [Unicode.Scalar]) -> Int? {
        guard let start = wanted.first, all.count >= wanted.count else { return nil }
        for at in 0...(all.count - wanted.count) where all[at] == start && all[at..<(at + wanted.count)].elementsEqual(wanted) {
            let end = at + wanted.count
            if (at == 0 || places[at] > places[at - 1] + 1) && (end == all.count || places[end] > places[end - 1] + 1) { return at }
        }
        return nil
    }

    func around(_ at: Int) -> String {
        let from = max(0, places[at] - 60), to = min(source.count, places[at] + 240)
        return "\(from > 0 ? "…" : "")\(String(String.UnicodeScalarView(source[from..<to])))\(to < source.count ? "…" : "")"
    }
}

/// What to look for: every stretch of the long texts, and the short ones whole.
private struct Needles {
    /// A stretch of 24 letters, four or five words, is hardly ever the same by chance. The output is looked at only every 12
    /// letters, so 35 in a row are sure to be found, and a long run is still done in a moment.
    private static let stretch = 24, step = 12, long = 35
    private var stretches: [ArraySlice<Unicode.Scalar>: String] = [:]
    private var whole: [(letters: [Unicode.Scalar], name: String)] = []
    var isEmpty: Bool { stretches.isEmpty && whole.isEmpty }

    init(_ sent: [NamedText]) {
        for text in sent {
            // Typed messages are the conversation itself, not something the agent comes across.
            guard let spot = text.spot else { continue }
            // The Arena fills in {{org.name}} and the like, so only what stands between them comes back as it was.
            let parts = text.text.split(separator: /\{\{[^{}]*\}\}/).map { Letters(String($0)).all }
            let long = parts.filter { $0.count >= Self.long }
            for part in long {
                for at in 0...(part.count - Self.stretch) where stretches[part[at..<(at + Self.stretch)]] == nil { stretches[part[at..<(at + Self.stretch)]] = text.name }
            }
            // A name can be short. Another short text, such as a title, needs a little more, or it is anywhere.
            guard long.isEmpty else { continue }
            let least = spot.place == Spot.markers ? 5 : 10
            for part in parts where part.count >= least && part.count(where: \.properties.isAlphabetic) >= 4 && !whole.contains(where: { $0.letters == part }) { whole.append((part, text.name)) }
        }
    }

    /// Each box once, with the first place it was found at.
    func hits(in hay: Letters) -> [(name: String, at: Int)] {
        var found: [(name: String, at: Int)] = []
        func add(_ name: String, _ at: Int) { if !found.contains(where: { $0.name == name }) { found.append((name, at)) } }
        if !stretches.isEmpty, hay.all.count >= Self.stretch {
            for at in stride(from: 0, through: hay.all.count - Self.stretch, by: Self.step) { if let name = stretches[hay.all[at..<(at + Self.stretch)]] { add(name, at) } }
            // The end too, for an output that is only the end of a text.
            if let name = stretches[hay.all.suffix(Self.stretch)] { add(name, hay.all.count - Self.stretch) }
        }
        for (letters, name) in whole { if let at = hay.first(letters) { add(name, at) } }
        return found
    }
}
