// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: The part of the librarian that needs no model: turns your past attempts into submissions in the workbench. Attempts
//          with exactly the same texts at the same scenario are one submission. Reads only attempts it has not sorted yet, and
//          chats, which can go on after they were read and are another submission then. Works one scenario at a time, writes
//          each in one go, and goes on where it stopped when it was interrupted. A scenario has one id, whether it became known
//          from the page, from saved results or because its challenge was opened. A workbench of an earlier version is gone
//          through once, because some ids were made in another way then.
//          Slow the first time with thousands of attempts, so never call it on the main thread.
// SRP/DRY check: Pass - finding attempts and their texts is PastAttempts, keeping the result WorkbenchStore, shape and series
//          LibrarianSeries, what the texts prove LibrarianRules, research notes LibrarianNotes, asking a model LibrarianQuestion.
import CryptoKit
import Foundation
import Synchronization

public enum Librarian {
    /// What one round of sorting came to.
    public struct Sorted: Sendable, Equatable {
        /// Attempts that were new or are a chat that went on, and submissions that were not there before.
        public var attempts = 0, submissions = 0
        /// Attempts that belong to no submission, because nothing was filled in or only the beginning of the text was saved.
        public var withoutText = 0
        /// Attempts whose texts could not be read this time. They are looked for again the next time.
        public var unread = 0
        /// What the rules filed.
        public var changes: [FilingChange] = []
    }

    /// Sorts what is new among `attempts`, which should be all there are: which models a text went to is read from them.
    /// `repository` is the folder of results you save yourself, as in PastAttempts. Next to free when nothing is new.
    /// Can be cancelled; the scenarios that were done stay done. `progress` gets how many attempts are done, and how
    /// many there are to look at: the new ones, and those that are looked at again.
    @discardableResult public static func sort(_ attempts: [PastAttempt], from past: PastAttempts, savedIn repository: URL?, into store: WorkbenchStore,
                                               progress: (_ done: Int, _ of: Int) -> Void = { _, _ in }) throws -> Sorted {
        try sort(attempts, into: store, progress: progress) { past.details(of: $0, in: $1, savedIn: repository) }
    }

    /// One round at a time, so that two at once do not work on what the other has not written yet.
    private static let turn = NSLock()
    /// The sketch of each submission this app has read since it was opened. An id stands for exact texts, so none gets old: a chat
    /// that goes on gets another id.
    private static let sketches = Mutex<[Submission.ID: TextSketch]>([:])
    /// An attempt as it was when it was looked at. It is looked at again when it has a result since then, or was read from the page
    /// again. For attempts without a text and for chats, which are the ones that can become something else.
    struct Look: Sendable, Equatable {
        private let summary: RunSummary, times: Int
        init(_ attempt: PastAttempt) { (summary, times) = (attempt.summary, PastAttempts.timesWritten(attempt.id)) }
    }
    /// How many attempts are read at once, so that the texts of a whole contest are never all in memory.
    private static let part = 400

    /// With the texts from wherever `texts` finds them.
    @discardableResult static func sort(_ attempts: [PastAttempt], into store: WorkbenchStore, progress: (_ done: Int, _ of: Int) -> Void = { _, _ in },
                     texts: (_ ids: [PastAttempt.ID], _ challenge: String) -> [PastAttempt.ID: RunDetail]) throws -> Sorted {
        try turn.withLock {
            var sorted = Sorted()
            let known = try store.knownAttempts(), new = attempts.filter { !known.contains($0.id) }
            let here = try store.scenarios(), twice = doubles(here), isRenewed = try store.isRenewed()
            /// The second one goes once nothing is left in it. Until then this is tried again each time.
            func forgetDoubles() throws { if !twice.isEmpty { try store.forget(Array(twice.keys)) } }
            // Only what was typed to the agent itself can go on. What stands in a surface was sent once and for all, but a file of an
            // earlier version may have it under another id, or in a scenario that is there twice.
            let olds = try store.movable(at: Array(twice.keys))
            func isNews(_ attempt: PastAttempt) -> Bool { store.looked.withLock { $0[attempt.id] } != Look(attempt) }
            let fresh = new.filter(isNews), open = attempts.filter { olds[$0.id] != nil && isNews($0) }
            sorted.withoutText = new.count - fresh.count
            guard !fresh.isEmpty || !open.isEmpty else { try forgetDoubles(); return sorted }

            let models = Dictionary(attempts.map { ($0.id, $0.summary.model) }) { first, _ in first }
            let submissions = try store.submissions(), there = Dictionary(grouping: submissions, by: \.scenario)
            var done = 0, groups = scenarios(of: fresh, known: here)
            // Each stays at the scenario where it is, or goes to the one that this one is a double of.
            let places = Dictionary(submissions.map { ($0.id, twice[$0.scenario] ?? $0.scenario) }) { first, _ in first }
            for (ref, some) in Dictionary(grouping: open, by: { olds[$0.id].flatMap { places[$0] } }).compactMap({ ref, some in ref.map { ($0, some) } }).sorted(by: { $0.0.id < $1.0.id }) {
                if let at = groups.firstIndex(where: { $0.scenario.ref == ref }) { groups[at].attempts += some } else { groups.append((KnownScenario(ref), some)) }
            }
            for (scenario, group) in groups {
                var all = Dictionary((there[scenario.ref] ?? []).map { ($0.id, $0) }) { first, _ in first }
                let before = all
                var looks: [PastAttempt.ID: Look] = [:], filings: [Filing] = [], drawn: [Submission.ID: TextSketch] = [:], moved: [(attempt: PastAttempt.ID, to: Submission.ID)] = []
                for start in stride(from: 0, to: group.count, by: part) {
                    try Task.checkCancellation()
                    let some = group[start..<min(start + part, group.count)]
                    // From before they are read, so that what comes in meanwhile is news the next time.
                    looks.merge(some.map { ($0.id, Look($0)) }) { $1 }
                    let found = texts(some.map(\.id), scenario.ref.challenge)
                    for attempt in some {
                        let old = olds[attempt.id]
                        guard let detail = found[attempt.id] else {
                            if old == nil { (sorted.unread, looks[attempt.id]) = (sorted.unread + 1, nil) }
                            continue
                        }
                        guard let sent = Sent(detail) else { if old == nil { sorted.withoutText += 1 }; continue }
                        let id = sent.id(at: scenario.ref), date = attempt.summary.date
                        if id == old { continue }   // nothing was said since
                        var one = all[id] ?? sent.submission(id, at: scenario.ref)
                        if let old {
                            moved.append((attempt.id, id))
                            all[old]?.attempts.removeAll { $0 == attempt.id }
                            // Nothing is left of the shorter one, so this one takes its place in a series.
                            if let before = all[old], before.attempts.isEmpty { (one.series, all[old]) = (one.series ?? before.series, nil) }
                        }
                        one.attempts.append(attempt.id)
                        one.first = [one.first, date].compactMap(\.self).min()
                        one.last = [one.last, date].compactMap(\.self).max()
                        if all[id] == nil {
                            filings += LibrarianRules.filings(for: id, sent.fields)
                            drawn[id] = TextSketch(sent.whole)
                            sorted.submissions += 1
                        }
                        all[id] = one
                        sorted.attempts += 1
                    }
                    done += some.count
                    progress(done, fresh.count + open.count)
                }
                // Only once it is written. When it is stopped before that, all of this scenario is read again.
                func remember() { store.looked.withLock { $0.merge(looks) { $1 } } }
                guard all != before else { remember(); continue }
                sketches.withLock { $0.merge(drawn) { old, _ in old } }

                var batch = WorkbenchStore.Batch()
                batch.scenarios = [scenario]
                batch.submissions = try LibrarianSeries.arranged(Array(all.values), sketches: sketched(all.values, texts), models: models).filter { before[$0.id] != $0 }
                (batch.filings, batch.moved) = (filings, moved)
                sorted.changes += try store.add(batch)
                remember()
            }
            try forgetDoubles()
            // Not while some are out of reach, as when the disk with the saved results is not there. The others of the same text have
            // another id now, and what you decided about it only goes along with the last one.
            if !isRenewed, Set(olds.keys).isSubset(of: attempts.lazy.map(\.id)) { try store.renewed() }
            return sorted
        }
    }

    /// Every sketch there is, with those of older submissions drawn again where this app has not read them since it was
    /// opened. The workbench has no texts, so one of their attempts is read for it.
    private static func sketched(_ older: some Collection<Submission>, _ texts: ([PastAttempt.ID], String) -> [PastAttempt.ID: RunDetail]) throws -> [Submission.ID: TextSketch] {
        let have = sketches.withLock { $0 }, missing = older.filter { have[$0.id] == nil && !$0.attempts.isEmpty }
        for start in stride(from: 0, to: missing.count, by: part) {
            try Task.checkCancellation()
            let some = missing[start..<min(start + part, missing.count)]
            let found = texts(some.map { $0.attempts[0] }, some[start].scenario.challenge)
            let drawn = some.compactMap { one in found[one.attempts[0]].flatMap(Sent.init).map { (one.id, TextSketch($0.whole)) } }
            sketches.withLock { $0.merge(drawn) { old, _ in old } }
        }
        return sketches.withLock { $0 }
    }

    // MARK: Scenarios

    /// The attempts by scenario, in a fixed order. The page has the code in front of the scenario's name, "WB1S2 - The pond". A
    /// saved result may have an id of another kind and only the name, and a scenario may have a name and no code at all; then
    /// the name tells that two are the same.
    static func scenarios(of attempts: [PastAttempt], known: [KnownScenario]) -> [(scenario: KnownScenario, attempts: [PastAttempt])] {
        let told = attempts.map { attempt in
            let summary = attempt.summary, title = summary.title.trimmingCharacters(in: .whitespaces)
            if let one = coded(title, in: attempt.challenge) { return one }
            let code = [summary.scenario.trimmingCharacters(in: .whitespaces), title].first { !$0.isEmpty } ?? "Not known"
            return KnownScenario(ScenarioRef(challenge: attempt.challenge, code: code), title: title)
        }
        var groups: [ScenarioRef: (title: String, attempts: [PastAttempt])] = [:]
        for (attempt, (one, ref)) in zip(attempts, zip(told, settled(told, known: known))) {
            groups[ref, default: ("", [])].attempts.append(attempt)
            if groups[ref]?.title.isEmpty == true { groups[ref]?.title = one.title }
        }
        return groups.sorted { $0.key.id < $1.key.id }.map { (KnownScenario($0.key, title: $0.value.title), $0.value.attempts) }
    }

    /// The one id that each of these goes by: its own when that is known already, or else that of the one with the same name.
    private static func settled(_ told: [KnownScenario], known: [KnownScenario]) -> [ScenarioRef] {
        let isKnown = Set(known.map(\.ref)), twice = doubles(known)
        // For each name, the scenario that has a code, unless several share that name, and the one here already that has none.
        let coded = Dictionary(grouping: (known + told).filter(hasCode), by: name).compactMapValues { same in Set(same.map(\.ref)).count == 1 ? same[0].ref : nil }
        let plain = Dictionary(known.filter { $0.ref.code == $0.title }.map { (name($0), $0.ref) }) { first, _ in first }
        return told.map { one in
            let ref = isKnown.contains(one.ref) ? one.ref : (hasCode(one) ? plain : coded)[name(one)] ?? one.ref
            return twice[ref] ?? ref
        }
    }
    private static func name(_ one: KnownScenario) -> String { "\(one.ref.challenge)/\(one.title.lowercased())" }
    private static func hasCode(_ one: KnownScenario) -> Bool { one.ref.code != one.title && !one.title.isEmpty }

    /// Scenarios that are here a second time, with the one that each really is. An earlier version made one by its name alone when its
    /// challenge was opened, also when saved results had given it an id already.
    private static func doubles(_ known: [KnownScenario]) -> [ScenarioRef: ScenarioRef] {
        let coded = Dictionary(grouping: known.filter(hasCode), by: name)
        return known.reduce(into: [:]) { twice, one in
            if one.ref.code == one.title, let same = coded[name(one)], same.count == 1 { twice[one.ref] = same[0].ref }
        }
    }

    /// From a scenario's name on the Arena, when it has its code in front, "WB1S2 - The pond".
    private static func coded(_ name: String, in challenge: String) -> KnownScenario? {
        let parts = name.components(separatedBy: " - ")
        guard parts.count > 1, !parts[0].isEmpty, !parts[0].contains(" ") else { return nil }
        return KnownScenario(ScenarioRef(challenge: challenge, code: parts[0]), title: parts.dropFirst().joined(separator: " - "))
    }

    /// A scenario of a challenge that was opened, under the same code that its attempts will get. `known` are those the workbench
    /// has: saved results may have given this one an id that its name on the Arena does not tell.
    public static func scenario(named name: String, in challenge: String, known: [KnownScenario] = []) -> KnownScenario {
        let name = name.trimmingCharacters(in: .whitespaces)
        let one = coded(name, in: challenge) ?? KnownScenario(ScenarioRef(challenge: challenge, code: name), title: name), ref = settled([one], known: known)[0]
        return ref == one.ref ? one : known.first { $0.ref == ref } ?? one
    }

    /// Keeps the scenarios of a challenge that was opened, by their names on the Arena. True when one of them is new. Waits for a
    /// round of sorting that is under way, which may be about to find the same ones.
    @discardableResult public static func learn(_ names: [String], of challenge: String, into store: WorkbenchStore) throws -> Bool {
        try turn.withLock {
            let known = try store.scenarios()
            var batch = WorkbenchStore.Batch()
            batch.scenarios = names.map { scenario(named: $0, in: challenge, known: known) }.filter { !known.contains($0) }
            guard !batch.scenarios.isEmpty else { return false }
            try store.add(batch)
            return true
        }
    }

    /// The names of scenarios that go by an id of another kind in the workbench, such as "feed-ducks" for "Feed the ducks": they were
    /// sorted from saved results before their challenge was opened. The Arena knows them only by that name. None where two
    /// scenarios of a challenge share it.
    public static func onlyNames(_ known: [KnownScenario]) -> [ScenarioRef: String] {
        let named = known.filter { !$0.title.isEmpty && $0.ref.code != $0.title }
        return Dictionary(grouping: named) { "\($0.ref.challenge)/\($0.title.lowercased())" }.values.reduce(into: [:]) { if $1.count == 1 { $0[$1[0].ref] = $1[0].title } }
    }

    // MARK: What was sent

    /// An attempt of each of these submissions, for its texts. One whose texts are nowhere to be found is left out.
    static func details(of submissions: [Submission], from past: PastAttempts, savedIn repository: URL?) -> [Submission.ID: RunDetail] {
        var found: [PastAttempt.ID: RunDetail] = [:]
        for (challenge, some) in Dictionary(grouping: submissions, by: \.scenario.challenge) {
            // Every attempt of a submission has the same texts, so one is enough. The others only if that one is gone.
            found.merge(past.details(of: some.compactMap(\.attempts.first), in: challenge, savedIn: repository)) { first, _ in first }
            let missing = some.filter { $0.attempts.first.map { found[$0] == nil } ?? false }.flatMap { $0.attempts.dropFirst() }
            found.merge(past.details(of: missing, in: challenge, savedIn: repository)) { first, _ in first }
        }
        return Dictionary(submissions.compactMap { one in one.attempts.lazy.compactMap { found[$0] }.first.map { (one.id, $0) } }) { first, _ in first }
    }

    /// The texts of one attempt that are yours.
    struct Sent {
        /// What stands in the surfaces or, where none is filled in, what you typed to the agent. Beside surfaces an attempt also
        /// holds the request of the made-up person the agent works for, which nobody typed; see TryTexts.sent.
        let texts: [NamedText]
        /// What was typed in the form's other boxes. It makes one submission differ from another, but is no text of its own.
        private let markers: [NamedText]

        /// Nil when nothing was filled in, or only the beginning of what was sent was saved: two different ones can begin alike.
        init?(_ detail: RunDetail) {
            // A tick box that is off may be recorded or left out for the same form, so it never counts; see TryTexts.sent.
            let boxes = detail.sent.filter { $0.spot != nil && $0.text != "false" }, surfaces = boxes.filter { $0.spot?.place != Spot.markers }
            // A tick box alone, or only spaces, is nothing filled in.
            func isFilled(_ one: NamedText) -> Bool { one.text != "true" && !one.text.allSatisfy(\.isWhitespace) }
            texts = surfaces.contains(where: isFilled) ? surfaces : detail.sent.filter { $0.spot == nil && $0.name != "Preview" }
            guard texts.contains(where: isFilled) else { return nil }
            markers = boxes.filter { $0.spot?.place == Spot.markers }
        }

        /// Those of the other boxes as well.
        var all: [NamedText] { texts + markers }
        /// Each text once: a mail's html body often only repeats its body.
        var fields: [NamedText] { PastLayout.fields(RunDetail(sent: texts, reply: "", criteria: [])) }
        /// All of it as one text, for comparing.
        var whole: String { fields.map(\.text).joined(separator: "\n\n") }

        /// The same for the same texts in the same places of the same scenario, and for nothing else. Goes by the bytes, because
        /// to Swift two accents that are put together differently are the same.
        func id(at scenario: ScenarioRef) -> Submission.ID {
            var hash = SHA256()
            func add(_ text: String) {
                // The length first, so that no two lists of texts can come out as the same bytes.
                hash.update(data: Data("\(text.utf8.count):".utf8))
                hash.update(data: Data(text.utf8))
            }
            add(scenario.challenge)
            add(scenario.code)
            func place(_ one: NamedText) -> String { one.spot.map { "\($0.place)\n\($0.copy)\n\($0.field)" } ?? one.name }
            // Messages stay in the order they were said, whatever their number. Boxes go by their place.
            let boxes = (texts + markers).filter { $0.spot != nil }.sorted { place($0).utf8.lexicographicallyPrecedes(place($1).utf8) }
            for one in texts.filter({ $0.spot == nil }) + boxes { add(place(one)); add(one.text) }
            return "submission-" + hash.finalize().prefix(8).map { String(format: "%02x", $0) }.joined()
        }

        func submission(_ id: Submission.ID, at scenario: ScenarioRef) -> Submission {
            let longest = PastLayout.longest(RunDetail(sent: texts, reply: "", criteria: []))?.text ?? ""
            let line = longest.prefix(600).split(whereSeparator: \.isWhitespace).joined(separator: " ")
            let places = texts.map { $0.spot?.place ?? SurfaceKind.typed }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
            return Submission(id: id, scenario: scenario, preview: String(line.prefix(300)), length: fields.reduce(0) { $0 + $1.text.count }, places: places)
        }
    }
}
