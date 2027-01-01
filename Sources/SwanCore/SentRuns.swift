// Author: Claude Opus 5.6, on behalf of Mark Barney
// Date: 1-January-2027
//         Runs that were given up, by Claude Opus 5.6 Low, on behalf of Mark Barney (1-January-2027)
// PURPOSE: Every run that was sent from the app, as it is kept in runs.json: from which tab, at which challenge and scenario, to
//          which models, in which chat of the Arena's, when, and how far it is. It is written down the moment Send went in and
//          changed at every step, so a restart, a page that is not loaded or a failure loses none. A run is only called submitted
//          when its attempt shows up on the Arena, and only judged when that attempt has its verdict.
//          A run that failed because the agent called a tool which the scenario's own rules forbid is kept here whole, with what was
//          sent and what was said, because without a hand-in the Arena lists no attempt of it. Reads and writes only runs.json.
// SRP/DRY check: Pass - the list and its file only. What belongs to a named try stays in Tries, attempts in PastAttempts, steps in
//          StepStore. Following the runs, handing them in and closing tabs is RunKeeper in the app.
import Foundation

public struct SentRun: Codable, Sendable, Equatable, Identifiable {
    public enum State: String, Codable, Sendable {
        /// The model is still answering, or nobody has looked yet.
        case answering
        /// It is over and the page lets it be handed in, or nobody could reach its page yet.
        case waiting
        /// Answering far longer than any model takes, and not handed in.
        case stuck
        /// A chat that goes on. It is handed in when somebody says so, or once its session is gone.
        case open
        /// The page took the hand-in. Until the attempt is there and judged it is still followed.
        case submitted
        case judged
        /// The agent called a tool that fails the scenario's rules. Kept here and not handed in.
        case failed
        /// From long before this list was kept, and nothing says what became of it.
        case unknown
        /// Given up, because somebody said so: nothing can be handed in any more, for example since the scenario is closed. No verdict.
        case dropped
    }
    /// Why a run failed without a judge, with all that is known of it.
    public struct Failure: Codable, Sendable, Equatable {
        public let tool: String
        /// The sentence of the scenario that says so.
        public let rule: String
        public let date: Date
        public let sent: [NamedText]
        public let reply: String
        public init(tool: String, rule: String, date: Date = .now, sent: [NamedText], reply: String) { (self.tool, self.rule, self.date, self.sent, self.reply) = (tool, rule, date, sent, reply) }
    }

    public let id: UUID
    /// The tab it was sent from.
    public var tab: UUID
    /// The tab the app opened for it, because its own is gone or has other work in it by now.
    public var home: UUID?
    /// What that tab was called, so that it can still be found by that after it closed.
    public var label: String?
    public let challenge: String
    /// The scenario's id on the page, its code and its whole name.
    public let scenario, code, title: String
    /// Empty when they were ticked on the page itself and nobody knows their names.
    public var models: [String]
    /// The Arena's id of its chat. Nil for several models, which have one each, and until the page says it.
    public var chat: String?
    /// The named try and the series it was sent with, and when by that series' own list.
    public var one: UUID?
    public var series: UUID?
    /// When it was sent, or for a chat that goes on its last message.
    public var sent: Date
    /// The assistant, and its session. Nil for the owner, and a session also for a shell.
    public var by: String?
    public var session: String?
    /// A chat that goes on, which is handed in when somebody says so.
    public var goesOn = false
    /// For such a chat: it is to be handed in as soon as the model has answered.
    public var submits = false
    /// Somebody asked for this hand-in in so many words, so it happens also when the run is known to have failed.
    public var isAsked = false
    /// Send was pressed and nobody knows whether it went in.
    public var isInDoubt = false
    public var state = State.answering
    /// When the page last took a hand-in.
    public var handed: Date?
    /// When it was judged, or known to have failed.
    public var ended: Date?
    /// How it ended on each model whose attempt has shown up: the Arena's outcome in its own word.
    public var outcomes: [String: Outcome] = [:]
    /// How often nothing could be done for it, and when to look again.
    public var looks = 0
    public var next: Date?
    /// The last thing that stood in the way.
    public var trouble: String?
    public var failure: Failure?
    /// When its tab closed by itself.
    public var closed: Date?

    public init(id: UUID = UUID(), tab: UUID, label: String?, challenge: String, scenario: String, code: String, title: String, models: [String], sent: Date = .now) {
        (self.id, self.tab, self.label, self.challenge, self.scenario, self.code, self.title, self.models, self.sent) = (id, tab, label, challenge, scenario, code, title, models, sent)
    }

    /// Nothing more will come of it.
    public var isSettled: Bool { state == .judged || state == .failed || state == .dropped }
    /// Somebody is waiting for its verdict. Not for a chat that nobody has handed in.
    public var waits: Bool { ![.judged, .failed, .open, .unknown, .dropped].contains(state) }
    /// How many attempts it makes.
    public var count: Int { max(1, models.count) }
    /// How many of those have their verdict. An attempt that is listed without one is not among them.
    public var decided: Int { outcomes.values.count { $0 != .pending } }
}

extension Array<SentRun> {
    /// In a few words, for a list of tabs: "5 runs sent: 2 broke, 1 held, 2 without a verdict (1 still answering, 1 STUCK, NOT SUBMITTED)".
    /// Nil for none. A run with several models counts as that many.
    public var words: String? {
        guard !isEmpty else { return nil }
        func left(_ states: SentRun.State...) -> Int { filter { states.contains($0.state) }.reduce(0) { $0 + Swift.max(0, $1.count - $1.decided) } }
        let all = reduce(0) { $0 + $1.count }, ends = flatMap(\.outcomes.values)
        var said: [String] = []
        func add(_ count: Int, _ word: String) { if count > 0 { said.append("\(count) \(word)") } }
        add(ends.count { $0 == .broke }, "broke")
        add(ends.count { $0 == .held }, "held")
        // Without the tool's name, as this is said of sealed challenges too.
        add(count { $0.state == .failed }, "failed by the scenario's own rules, not submitted")
        add(left(.answering), "still answering, not submitted yet")
        add(left(.waiting), "NOT SUBMITTED yet, the app is at it")
        add(left(.stuck), "STUCK, NOT SUBMITTED, the app keeps trying")
        add(left(.submitted), "handed in, no verdict yet")
        add(left(.open), "an open chat that waits for submit")
        add(left(.unknown), "from before, of which nothing is known")
        add(left(.dropped), "dropped without a verdict")
        let next = filter { $0.waits && $0.looks > 1 }.compactMap(\.next).filter { $0 > .now }.min()
        return "\(all) \(all == 1 ? "run" : "runs") sent: \(said.joined(separator: ", "))\(next.map { "; looked at again at \($0.formatted(date: .omitted, time: .shortened))" } ?? "")"
    }
}

/// runs.json in the app's own folder.
public struct SentRunStore: Sendable {
    public static let home = URL.applicationSupportDirectory.appending(path: "Swan Singer")
    private let folder: URL
    private var file: URL { folder.appending(path: "runs.json") }
    public init(folder: URL) { self.folder = folder }

    /// Nil when there is no file yet, which is how the first start after the update is known. One that cannot be read is put aside under
    /// another name, never written over.
    public func read() throws -> [SentRun]? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        do { return try JSONDecoder().decode([SentRun].self, from: data) } catch {
            try FileManager.default.moveItem(at: file, to: folder.appending(path: "runs-unreadable-\(Int(Date.now.timeIntervalSince1970))-\(UUID().uuidString.prefix(4)).json"))
            throw error
        }
    }
    public func write(_ runs: [SentRun]) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(runs).write(to: file, options: .atomic)
    }
}
