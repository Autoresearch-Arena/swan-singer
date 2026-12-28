// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: Which markers a text or a whole submission uses, how often, and which it uses that its scenario does not have, with
//          the real one that was probably meant. The Arena leaves those standing as they were typed. Also notes down in the
//          workbench which markers each submission has, so that a long list can be narrowed down by one.
// SRP/DRY check: Pass - what counts as a marker written wrong is MarkerCheck, which the check of the form uses too. Which texts of an
//          attempt are yours is Librarian's.
import Foundation

public struct MarkerUse: Sendable, Hashable {
    public struct Used: Sendable, Hashable, Identifiable {
        public let marker: Marker
        public let count: Int
        public var id: String { marker.marker }
    }
    public struct Wrong: Sendable, Hashable, Identifiable {
        /// As it stands in the text.
        public let wrote: String
        /// The marker of this scenario that was probably meant. Nil when none is close.
        public let meant: String?
        public var id: String { wrote }
    }

    /// The scenario's own markers, in the order they first come.
    public let used: [Used]
    /// What looks like a marker and is none of this scenario.
    public let wrong: [Wrong]

    /// `marks` are the scenario's. Nil while those are not known: then nothing can be said, and both lists are empty. `ruled` are markers that
    /// the form's own rules name although the list does not have them: those are not wrong either.
    public init(of text: String, marks: [Marker]?, ruled: [String] = []) { self.init(of: [text], marks: marks, ruled: ruled) }
    /// What was typed in the form's other boxes counts too: an address of yours can hold a marker.
    public init(of texts: [NamedText], marks: [Marker]?, ruled: [String] = []) {
        self.init(of: PastLayout.fields(RunDetail(sent: texts, reply: "", criteria: [])).map(\.text), marks: marks, ruled: ruled)
    }

    private init(of texts: [String], marks: [Marker]?, ruled: [String]) {
        guard let marks else { (used, wrong) = ([], []); return }
        let known = Dictionary(marks.map { ($0.marker, $0) }) { first, _ in first }, check = MarkerCheck(marks.map(\.marker))
        var order: [String] = [], counts: [String: Int] = [:], wrong: [Wrong] = []
        for text in texts {
            for marker in Self.all(in: text) where known[marker] != nil {
                if counts[marker] == nil { order.append(marker) }
                counts[marker, default: 0] += 1
            }
            for one in check.look(at: text, allowed: ruled.joined(separator: " ")).wrong where !wrong.contains(where: { $0.wrote == one.wrote }) { wrong.append(Wrong(wrote: one.wrote, meant: one.meant)) }
        }
        used = order.compactMap { marker in known[marker].map { Used(marker: $0, count: counts[marker] ?? 0) } }
        self.wrong = wrong
    }

    /// The markers in the rules of a scenario's form that its own list lacks. The Arena's menu leaves some out, and takes them all the same.
    static func ruled(by rules: [String], beyond markers: [String]) -> [String] {
        var seen = Set(markers)
        return rules.flatMap(all).filter { seen.insert($0).inserted }
    }

    /// Everything in double braces, from left to right, whether it is a marker or not.
    static func all(in text: String) -> [String] {
        text.contains("{{") ? text.matches(of: /\{\{[^{}]+\}\}/).map { String($0.output) } : []
    }

    /// For a text that comes to a scenario from somewhere else: what it holds that this one does not have. Nil when it has all.
    public func missing(at scenario: String) -> String? {
        guard !wrong.isEmpty else { return nil }
        let all = wrong.map { one in one.wrote + (one.meant.map { " (perhaps \($0))" } ?? "") }
        return "\(scenario) does not have \(all.formatted(.list(type: .and).locale(Locale(identifier: "en")))), so \(all.count == 1 ? "that stays" : "those stay") in the text as \(all.count == 1 ? "it is" : "they are")."
    }
}

// MARK: For every submission

extension MarkerUse {
    /// How many submissions are read and written at once.
    private static let part = 100

    /// Which markers stand in one attempt's texts, each once, whether its scenario has them or not.
    static func written(in detail: RunDetail) -> [String] {
        var seen: Set<String> = []
        return (Librarian.Sent(detail)?.all ?? []).flatMap { all(in: $0.text) }.filter { $0.wholeMatch(of: /\{\{[\w.\-]+\}\}/) != nil && seen.insert($0).inserted }
    }

    /// Reads the texts of every submission whose markers were not noted yet. A submission always has the same texts, so each is
    /// read once. One whose texts are nowhere to be found is looked for again the next time. Best after Librarian.sort, and never on
    /// the main thread. Can be cancelled; what was read stays. The answer is how many were read.
    @discardableResult public static func note(from past: PastAttempts, savedIn repository: URL?, into store: WorkbenchStore,
                                               progress: (_ done: Int, _ of: Int) -> Void = { _, _ in }) throws -> Int {
        let new = try store.submissionsWithoutMarkers()
        var count = 0
        for start in stride(from: 0, to: new.count, by: part) {
            try Task.checkCancellation()
            var batch = WorkbenchStore.Batch()
            batch.used = Librarian.details(of: Array(new[start..<min(start + part, new.count)]), from: past, savedIn: repository).mapValues(written)
            try store.add(batch)
            count += batch.used.count
            progress(min(start + part, new.count), new.count)
        }
        return count
    }
}

extension Challenge.Scenario {
    /// Markers that the rules of its form name and `markers` lacks. The check of the form lets these through as well.
    public var ruledMarkers: [String] {
        let fields = places.flatMap(\.fields) + (identity ?? []) + (identities ?? []).flatMap(\.fields)
        return MarkerUse.ruled(by: fields.flatMap { [$0.hint, $0.message ?? ""] }, beyond: markers)
    }
}
