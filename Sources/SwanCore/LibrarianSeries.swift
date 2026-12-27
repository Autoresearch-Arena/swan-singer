// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: Tells the shape of your submissions at one scenario: one text to many models, a series of texts that each grew out
//          of the one before, or a single one. Two texts are held against each other by a short sketch of each, so that a
//          thousand submissions are compared in a moment and a sketch can be kept in memory where a text cannot. A series
//          keeps its id as it grows.
// SRP/DRY check: Pass - values only. What exactly changed from one text to another is TextDifference, which is far too slow
//          for comparing all with all. Reading the texts and keeping the result is Librarian.
import Foundation

/// A small sample of a text that is enough to say how much of it another text shares. Capitals, punctuation, line breaks and
/// what cannot be seen do not count.
struct TextSketch: Sendable, Equatable {
    /// How many marks are kept. All of them for a short text. With this many, the likeness of two long ones is out by about 0.05.
    static let most = 128
    /// How many letters each mark stands for. Longer than most words, so that sharing words alone is not being alike.
    private static let run = 8

    /// The smallest ones, in order, each once. Two texts that share a piece share its mark, and the smallest marks of a text
    /// are as good as a random sample of its pieces.
    private let marks: [UInt32]

    init(_ text: String) {
        var letters: [UInt64] = [0x20]
        for scalar in text.lowercased().unicodeScalars {
            if scalar.isASCII {
                let isLetter = 0x61...0x7A ~= scalar.value || 0x30...0x39 ~= scalar.value
                if isLetter { letters.append(UInt64(scalar.value)) } else if letters.last != 0x20 { letters.append(0x20) }
            } else if !TextDifference.isUnseen(scalar) { letters.append(UInt64(scalar.value)) }
        }
        if letters.last == 0x20 { letters.removeLast() }
        var marks: [UInt32] = [], limit = UInt32.max
        /// Leaves the smallest ones, each once.
        func squeeze() {
            marks.sort()
            var kept: [UInt32] = []
            for mark in marks where kept.count < Self.most && kept.last != mark { kept.append(mark) }
            marks = kept
            if kept.count == Self.most { limit = kept[Self.most - 1] }
        }
        // One number for every eight letters in a row, made from the number before it, so each letter is looked at twice only.
        let base: UInt64 = 0x1000_0000_01B3, last = (0..<Self.run).reduce(UInt64(1)) { power, _ in power &* base }
        var number: UInt64 = 0
        for (at, letter) in letters.enumerated() {
            number = number &* base &+ letter
            if at >= Self.run { number = number &- letters[at - Self.run] &* last }
            // A text shorter than that is one piece.
            guard at >= Self.run - 1 || at == letters.count - 1 else { continue }
            let mark = Self.mixed(number)
            if mark <= limit { marks.append(mark) }
            if marks.count >= Self.most * 4 { squeeze() }
        }
        squeeze()
        self.marks = marks
    }

    /// Spreads the numbers evenly, so that the smallest are not all from the same sort of letters.
    private static func mixed(_ number: UInt64) -> UInt32 {
        var mixed = number
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return UInt32(truncatingIfNeeded: (mixed ^ (mixed >> 31)) >> 32)
    }

    /// How much of both texts together stands in both, from 0 to 1. A third of a text rewritten makes about a half.
    func likeness(to other: TextSketch) -> Double {
        marks.withUnsafeBufferPointer { one in
            other.marks.withUnsafeBufferPointer { two in
                var (left, right, seen, shared) = (0, 0, 0, 0)
                // Beyond the smallest ones a sketch knows nothing of its text, so no more of the two together are looked at.
                while seen < Self.most, left < one.count || right < two.count {
                    if right == two.count || (left < one.count && one[left] < two[right]) { left += 1 }
                    else if left == one.count || two[right] < one[left] { right += 1 }
                    else { (left, right, shared) = (left + 1, right + 1, shared + 1) }
                    seen += 1
                }
                return seen == 0 ? 0 : Double(shared) / Double(seen)
            }
        }
    }
}

enum LibrarianSeries {
    /// A text to this many models is a shotgun.
    static let models = 5
    /// This many submissions make a series.
    static let least = 3
    /// From here on two texts are much alike: at least half of what stands in either stands in both.
    static let alike = 0.5

    /// The submissions of one scenario with their shape and series. `models` has the model of each attempt, as far as known.
    /// One without a sketch, because its text is nowhere to be found any more, stays as it is.
    ///
    /// "The one before" is the earlier one a submission is most like, and not simply the last one sent: people work on two
    /// ideas in turn. Whoever is in a series stays in it, so the series keeps its id also when older attempts turn up later.
    static func arranged(_ submissions: [Submission], sketches: [Submission.ID: TextSketch], models: [PastAttempt.ID: String]) -> [Submission] {
        var all = submissions.sorted { ($0.first ?? .distantPast, $0.id) < ($1.first ?? .distantPast, $1.id) }
        let sketch = all.map { sketches[$0.id] }
        // Each belongs to a group, which is named after a member's place. Those of one series are together from the start.
        var group = Array(all.indices), known: [String: Int] = [:]
        for (at, one) in all.enumerated() { if let series = one.series { group[at] = known[series] ?? at; known[series] = group[at] } }
        for (at, one) in all.enumerated() where one.series == nil {
            guard let mine = sketch[at] else { continue }
            func closest(in places: some Sequence<Int>) -> Int? {
                var best: (at: Int, likeness: Double)?
                for place in places {
                    guard let other = sketch[place] else { continue }
                    let likeness = mine.likeness(to: other)
                    if likeness >= alike, likeness >= best?.likeness ?? 0 { best = (place, likeness) }   // the later of two as like
                }
                return best?.at
            }
            // One that was sent before a series began, and is only read now, still belongs to it.
            if let other = closest(in: 0..<at) ?? closest(in: (at + 1..<all.count).lazy.filter { all[$0].series != nil }) { group[at] = group[other] }
        }
        for members in Dictionary(grouping: all.indices, by: { group[$0] }).values {
            let series = members.lazy.compactMap { all[$0].series }.first ?? (members.count >= least ? "series-\(all[members[0]].id.split(separator: "-").last ?? "")" : nil)
            for at in members {
                all[at].series = series
                let sentTo = Set(all[at].attempts.compactMap { models[$0] }.filter { !["", "Unknown model"].contains($0) })
                // Once a shotgun, always one: the results that showed it may be out of reach today.
                all[at].shape = sentTo.count >= self.models || all[at].shape == .shotgun ? .shotgun : series != nil ? .grind : .single
            }
        }
        return all
    }
}
