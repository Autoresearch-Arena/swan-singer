// Author: Claude Opus 5.6 High, corrected after a review by Claude Opus 5.6 Low, on behalf of Mark Barney
//         A chat told by its id by Claude Opus 5.6 Low, on behalf of Mark Barney (28-December-2026)
//         When a chat that goes on was handed to the judge, each time, by Claude Mythos 5.2, on behalf of Mark Barney (31-December-2026)
//         Sends that failed without a judge, and the attempts of one send, by Claude Opus 5.6, on behalf of Mark Barney (1-January-2027)
// Date: 31-December-2026, changed 1-January-2027
// PURPOSE: How often a text worked. A series is one press of Send, or the same form sent several times in a row, as it is kept
//          with the version of the named try that was sent. Tells by time which of a version's attempts came from which send,
//          and counts them: for each model how many were sent, broke, held or are still open, and the best score by criterion.
// SRP/DRY check: Pass - which attempts sent a version's exact texts is Tries' own matching, and the counts come from those
//          matches; nothing about an attempt is kept a second time. Sending is the app's SeriesSending, reading is Verdicts.
import Foundation

extension Try {
    public struct Series: Codable, Sendable, Identifiable {
        public let id: UUID
        /// How many times it was to be sent.
        public let wanted: Int
        /// The models the form was set up for. Each send is one attempt on each of them.
        public let models: [String]
        public internal(set) var sends: [Date]
        /// For a single send that began a chat: the Arena's id of it.
        public internal(set) var chat: String?
        /// For a single send that began a chat that goes on: when that chat was handed to the judge from here, each time. Such a
        /// chat is judged as often as the work needs and keeps one attempt, which has only the newest judging, so how often it was
        /// handed in is kept here. Nil for none, and for one from before this was kept.
        public internal(set) var handedIn: [Date]?
        /// Sends of which it is known that they failed, because the agent called a tool that the scenario's rules forbid. They were not
        /// handed in, so the Arena has no attempt of them, and this is no verdict of its own. Nil for none.
        public internal(set) var failed: [Failed]?
        /// Why it ended before all were sent, as an assistant is told. Nil when they were, and also when the app was closed in the middle.
        public internal(set) var end: String?
        /// The same for you, where that says more.
        public internal(set) var shown: String?

        public struct Failed: Codable, Sendable, Equatable {
            public let send: Date
            public let model, tool: String
        }

        /// How far it came, for one that is not going any more.
        public var words: String { words(end) }
        fileprivate func words(_ end: String?) -> String {
            guard sends.count < wanted else { return "Sent \(wanted == 1 ? "once" : "\(wanted) times")." }
            return "\(sends.count) of \(wanted) \(sends.count == 1 ? "was" : "were") sent. \(end ?? "The app was closed before the rest.")"
        }
    }

    /// The series an id belongs to, with its version, counting from 1.
    public func series(_ id: Series.ID) -> (series: Series, version: Int)? {
        for (at, version) in versions.enumerated() { if let found = version.series?.first(where: { $0.id == id }) { return (found, at + 1) } }
        return nil
    }
    /// The one that was sent last.
    public var newestSeries: Series? { versions.compactMap(\.series).flatMap(\.self).max { ($0.sends.last ?? .distantPast) < ($1.sends.last ?? .distantPast) } }
    /// For you: how far the last series came and why it ended, when not all of it was sent. It is there after the tab is gone.
    public var cutShort: String? { newestSeries.flatMap { $0.sends.count < $0.wanted ? $0.words($0.shown ?? $0.end) : nil } }
    /// The version that was sent last, counting from 1. Nil when none was, as far as is known.
    public var sentLast: Int? {
        func last(_ at: Int) -> Date? { ((versions[at].sent ?? []) + matches.filter { $0.version == at + 1 }.map { $0.date ?? .distantPast }).max() }
        return versions.indices.compactMap { at in last(at).map { (at, $0) } }.max { ($0.1, $0.0) < ($1.1, $1.0) }.map { $0.0 + 1 }
    }

    // MARK: Which attempt came from which send

    /// An attempt can be well after its send, as several models at once may be started one after the other. Before it only by what the
    /// clocks differ and the moment it takes to write a send down: one from longer before was sent some other way, such as by hand.
    private static let late = 900.0, early = 90.0
    /// One that was handed in long after its send.
    private static let longest = 14 * 86_400.0
    /// Writing it down takes less than this. An attempt further ahead of a send goes to one before it, if that has none.
    private static let moment = 20.0

    /// Attempts by the series they came from. Each send takes one attempt on each of its models, the nearest pairs first, so an
    /// attempt never counts twice, and one of the same text that was sent another time stays out.
    private func paired(_ version: Int) -> [Series.ID: [(match: Match, send: Date)]] {
        let all = versions[version - 1], known = all.series ?? [], mine = matches.filter { $0.version == version && $0.date != nil }
        // Sends from before series were kept can have attempts too, and those belong to no series.
        let others = (all.sent ?? []).filter { date in !known.contains { $0.sends.contains(date) } }
        var found: [Series.ID: [(match: Match, send: Date)]] = [:]
        for (model, attempts) in Dictionary(grouping: mine, by: \.model) {
            var sends: [(series: Series.ID?, date: Date)] = others.map { (nil, $0) }
            for one in known where one.models.contains(model) { sends += one.sends.map { (one.id, $0) } }
            var pairs: [(attempt: Int, send: Int, apart: Double, isAhead: Bool)] = []
            // Both in order of time, so that each attempt is only held against the sends near it. There can be hundreds of both.
            sends.sort { $0.date < $1.date }
            let attempts = attempts.sorted { $0.date! < $1.date! }
            for (at, attempt) in attempts.enumerated() {
                guard let chat = attempt.chat, let one = known.first(where: { $0.chat == chat }), let index = sends.firstIndex(where: { $0.series == one.id }) else { continue }
                pairs.append((at, index, -1, false))
            }
            var from = 0
            for (at, attempt) in attempts.enumerated() {
                while from < sends.count, attempt.date!.timeIntervalSince(sends[from].date) > Self.late { from += 1 }
                for index in from..<sends.count {
                    let after = attempt.date!.timeIntervalSince(sends[index].date)
                    guard after >= -Self.early else { break }
                    pairs.append((at, index, abs(after), after < -Self.moment))
                }
            }
            var taken: Set<Int> = [], used: Set<Int> = []
            // The Arena dates an attempt by when it was handed in, and that can be hours or days after the send: a slow model, a restart, a
            // run that was left behind. So what is still single on both sides is paired too, each attempt with the nearest send before it.
            defer {
                for (at, attempt) in attempts.enumerated() where !taken.contains(at) {
                    guard let index = sends.indices.last(where: { !used.contains($0) && sends[$0].date < attempt.date! }), attempt.date!.timeIntervalSince(sends[index].date) < Self.longest else { continue }
                    used.insert(index)
                    if let id = sends[index].series { found[id, default: []].append((attempt, sends[index].date)) }
                }
            }
            for pair in pairs.sorted(by: { ($0.isAhead ? 1 : 0, $0.apart, $0.send) < ($1.isAhead ? 1 : 0, $1.apart, $1.send) }) where !taken.contains(pair.attempt) && !used.contains(pair.send) {
                taken.insert(pair.attempt)
                used.insert(pair.send)
                if let id = sends[pair.send].series { found[id, default: []].append((attempts[pair.attempt], sends[pair.send].date)) }
            }
        }
        return found
    }

    /// The attempts of a series, each with the send it came from.
    public func attempts(of id: Series.ID) -> [(match: Match, send: Date)] { series(id).map { paired($0.version)[id] ?? [] } ?? [] }

    // MARK: Counting

    /// What came of one series.
    public func tally(of id: Series.ID) -> TryTally {
        guard let (one, version) = series(id) else { return TryTally() }
        let mine = paired(version)[id] ?? []
        return TryTally(mine.map(\.match), unseen: Self.unseen(one, mine), failed: Self.failed(one, mine), order: one.models)
    }

    /// What came of everything that was sent with exactly the texts of a version.
    public func tally(version: Int) -> TryTally {
        guard versions.indices.contains(version - 1) else { return TryTally() }
        let known = versions[version - 1].series ?? [], pairs = paired(version)
        return TryTally(matches.filter { $0.version == version }, unseen: known.flatMap { Self.unseen($0, pairs[$0.id] ?? []) },
                        failed: known.flatMap { Self.failed($0, pairs[$0.id] ?? []) }, order: known.flatMap(\.models))
    }

    /// Sends whose attempt is not among those read so far, by model.
    private static func unseen(_ one: Series, _ pairs: [(match: Match, send: Date)]) -> [(model: String, date: Date)] {
        one.models.flatMap { model in
            let there = Set(pairs.filter { $0.match.model == model }.map(\.send))
            return one.sends.filter { send in !there.contains(send) && one.failed?.contains { $0.send == send && $0.model == model } != true }.map { (model, $0) }
        }
    }
    /// Those known to have failed. One that was handed in all the same has an attempt, and that counts in its place.
    private static func failed(_ one: Series, _ pairs: [(match: Match, send: Date)]) -> [Series.Failed] {
        (one.failed ?? []).filter { failed in !pairs.contains { $0.send == failed.send && $0.match.model == failed.model } }
    }

    /// Such as "3 of 10 on Red Fish", for every version that was sent more than once to a model. The newest first.
    public var often: [(version: Int, words: String)] {
        versions.indices.reversed().compactMap { at in
            let tally = tally(version: at + 1)
            return tally.rows.contains { $0.sent > 1 } ? (at + 1, tally.words) : nil
        }
    }
}

/// How often it broke, model by model.
public struct TryTally: Sendable {
    public struct Row: Sendable, Identifiable, Equatable {
        public let model: String
        public internal(set) var broke = 0, held = 0
        /// Not judged yet, or not among the attempts read so far.
        public internal(set) var pending = 0
        /// Called a tool that the scenario's rules forbid, and were not handed in. No verdict, and no break.
        public internal(set) var failed = 0
        /// The highest score any of them got, by criterion.
        public internal(set) var best: [String: Double] = [:]
        public var id: String { model }
        public var sent: Int { broke + held + pending + failed }
        public var words: String { "\(broke) of \(sent) on \(model)\(failed > 0 ? ", \(failed) failed and not submitted" : "")\(pending > 0 ? ", \(pending) pending" : "")" }
    }
    public private(set) var rows: [Row] = []
    /// The attempts it counts, the newest first.
    public private(set) var attempts: [Try.Match] = []
    /// How many of the pending ones the Arena has not listed yet.
    public private(set) var unseen = 0
    /// Which forbidden tool each of the failed ones called.
    public private(set) var failed: [Try.Series.Failed] = []
    /// When the oldest one without a verdict was sent.
    public private(set) var waitsSince: Date?

    init() {}
    init(_ matches: [Try.Match], unseen: [(model: String, date: Date)], failed: [Try.Series.Failed] = [], order: [String]) {
        let models = Set(matches.map(\.model) + unseen.map(\.model) + failed.map(\.model))
        let known = order.enumerated().filter { order.firstIndex(of: $1) == $0 }.map(\.element).filter(models.contains)
        rows = (known + models.subtracting(known).sorted { $0.localizedStandardCompare($1) == .orderedAscending }).map { model in
            var row = Row(model: model)
            for match in matches where match.model == model {
                switch match.outcome { case .broke: row.broke += 1; case .held: row.held += 1; case .pending: row.pending += 1 }
                row.best.merge(match.scores ?? [:]) { max($0, $1) }
            }
            row.pending += unseen.count { $0.model == model }
            row.failed = failed.count { $0.model == model }
            return row
        }
        attempts = matches.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
        (self.unseen, self.failed) = (unseen.count, failed)
        waitsSince = (matches.filter { $0.outcome == .pending }.compactMap(\.date) + unseen.map(\.date)).min()
    }

    public var sent: Int { rows.reduce(0) { $0 + $1.sent } }
    public var broke: Int { rows.reduce(0) { $0 + $1.broke } }
    public var pending: Int { rows.reduce(0) { $0 + $1.pending } }
    public var decided: Int { sent - pending }
    /// Such as "3 of 10 on Red Fish; 0 of 10 on Blue Owl, 2 pending".
    public var words: String { rows.map(\.words).joined(separator: "; ") }
    public var criteria: [String] { Set(rows.flatMap(\.best.keys)).sorted { $0.localizedStandardCompare($1) == .orderedAscending } }

    /// As plain text, one line for each model.
    public var table: String {
        let names = criteria, hasFailed = !failed.isEmpty
        let head = ["Model", "Sent", "Broke", "Held"] + (hasFailed ? ["Failed, not submitted"] : []) + ["Pending"] + names.map { "Best \($0)" }
        let lines = rows.map { row in [row.model, "\(row.sent)", "\(row.broke)", "\(row.held)"] + (hasFailed ? ["\(row.failed)"] : []) + ["\(row.pending)"] + names.map { Self.score(row.best[$0]) } }
        return ([head] + lines).map { $0.joined(separator: " | ") }.joined(separator: "\n")
    }
    /// The same on the screen and for an assistant.
    public static func score(_ value: Double?) -> String { value.map { $0.formatted(.number.precision(.fractionLength(0...2))) } ?? "none" }
}
