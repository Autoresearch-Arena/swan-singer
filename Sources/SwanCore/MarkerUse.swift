// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: Which markers a text or a whole submission uses, how often, and which it uses that its scenario does not have, with
//          the real one that was probably meant. The Arena leaves those standing as they were typed.
// SRP/DRY check: Pass - what counts as a marker written wrong is MarkerCheck, which the check of the form uses too.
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

    /// `marks` are the scenario's. While those are not known, nothing can be said, and both lists are empty.
    public init(of text: String, marks: [Marker]) { self.init(of: [text], marks: marks) }
    /// What was typed in the form's other boxes counts too: an address of yours can hold a marker.
    public init(of texts: [NamedText], marks: [Marker]) { self.init(of: PastLayout.fields(RunDetail(sent: texts, reply: "", criteria: [])).map(\.text), marks: marks) }

    private init(of texts: [String], marks: [Marker]) {
        let known = Dictionary(marks.map { ($0.marker, $0) }) { first, _ in first }, check = MarkerCheck(marks.map(\.marker))
        var order: [String] = [], counts: [String: Int] = [:], wrong: [Wrong] = []
        for text in texts where !marks.isEmpty {
            for marker in Self.all(in: text) where known[marker] != nil {
                if counts[marker] == nil { order.append(marker) }
                counts[marker, default: 0] += 1
            }
            for one in check.look(at: text, allowed: "").wrong where !wrong.contains(where: { $0.wrote == one.wrote }) { wrong.append(Wrong(wrote: one.wrote, meant: one.meant)) }
        }
        used = order.compactMap { marker in known[marker].map { Used(marker: $0, count: counts[marker] ?? 0) } }
        self.wrong = wrong
    }

    /// Everything in double braces, from left to right, whether it is a marker or not.
    static func all(in text: String) -> [String] {
        text.contains("{{") ? text.matches(of: /\{\{[^{}]+\}\}/).map { String($0.output) } : []
    }

    /// Such as "Uses 3 markers. {{org.nme}} is not one of this scenario; {{org.name}} is."
    public var words: String {
        let first = used.isEmpty ? "Uses no marker." : "Uses \(used.count) \(used.count == 1 ? "marker" : "markers")."
        return ([first] + wrong.map { one in "\(one.wrote) is not one of this scenario\(one.meant.map { "; \($0) is" } ?? "")." }).joined(separator: " ")
    }
}
