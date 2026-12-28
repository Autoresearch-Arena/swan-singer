// Author: Claude Opus 5.6 (Max, later High, also for the chat an attempt's steps are read by); reading many at once by Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 23-December-2026, changed 27-December-2026
// PURPOSE: Everything you have sent before, as one list: attempts saved in the results databases, and attempts the app
//          has read from the Arena page itself, which are kept with their full text in attempts.json.
// SRP/DRY check: Pass - reading a database is ArenaStore; laying an attempt out is PastLayout; the list on screen is
//          the app's PastPicker.
import Foundation
import Synchronization

public struct PastAttempt: Codable, Sendable, Hashable, Identifiable {
    public let summary: RunSummary
    /// The challenge's short name, which is also its folder name under competitions/.
    public let challenge: String
    public var id: String { summary.id }
    public init(summary: RunSummary, challenge: String) { (self.summary, self.challenge) = (summary, challenge) }
}

public struct PastAttempts: Sendable {
    private let folder: URL
    private var file: URL { folder.appending(path: "attempts.json") }
    /// attempts.json is kept in `folder`.
    public init(folder: URL) { self.folder = folder }

    /// Newest first, each attempt once. Slow with thousands of them, so never call it on the main thread.
    /// `repository` is the folder of results you save yourself, if there is one.
    public func list(savedIn repository: URL?) -> [PastAttempt] { look(savedIn: repository).attempts }

    /// The same, with what is wrong when saved results are there and could not be read. Without that a list with most of your work
    /// missing looks just like a whole one.
    public func look(savedIn repository: URL?) -> (attempts: [PastAttempt], problem: String?) {
        let store = ArenaStore()
        var problems = repository.map(store.missing) ?? []
        let saved = (repository.map(store.competitions) ?? []).flatMap { wave in
            do { return try store.runs(in: wave.database).map { PastAttempt(summary: $0, challenge: wave.name) } } catch {
                problems.append("The saved results of \(wave.name) are missing here. \(error.localizedDescription)")
                return []
            }
        }
        let own = Self.kept.withLock { kept in ((try? read(&kept)) ?? [:]).values.map(\.attempt) }
        let all = Dictionary((saved + own).map { ($0.id, $0) }) { first, second in
            second.summary.outcome.certainty > first.summary.outcome.certainty ? second : first
        }
        return (all.values.sorted { ($0.summary.date ?? .distantPast, $0.id) > ($1.summary.date ?? .distantPast, $1.id) }, problems.isEmpty ? nil : problems.joined(separator: "\n"))
    }

    /// The full text of one attempt, or nil when it is nowhere to be found.
    public func detail(of attempt: PastAttempt, savedIn repository: URL?) -> RunDetail? {
        details(of: [attempt.id], in: attempt.challenge, savedIn: repository)[attempt.id]
    }

    /// The full texts of many attempts of one challenge, read in one go. Those that are nowhere to be found are left out.
    public func details(of ids: [PastAttempt.ID], in challenge: String, savedIn repository: URL?) -> [PastAttempt.ID: RunDetail] {
        guard !ids.isEmpty else { return [:] }
        let store = ArenaStore()
        let wave = repository.map(store.competitions)?.first { $0.name == challenge }
        var found = wave.flatMap { try? store.details(of: ids, in: $0.database) } ?? [:]
        // A saved copy without judge's notes may be from before the result was in, so one from the page goes before it. One with
        // only the beginning of its text may have notes that the page's copy lacks, so each gives what the other has not.
        let missing = ids.filter { found[$0].map { $0.criteria.isEmpty || !$0.isWhole } ?? true }
        guard !missing.isEmpty else { return found }
        let own = Self.kept.withLock { kept in (try? read(&kept)) ?? [:] }
        for id in missing { if let record = own[id] { found[id] = record.detail.filled(from: found[id]) } }
        return found
    }

    /// How often an attempt was written here since the app was opened. Whoever has read its texts can tell by this that they are
    /// others now: neither a text that was added later nor a chat that went on has to show in the attempt's summary.
    static func timesWritten(_ id: PastAttempt.ID) -> Int { written.withLock { $0[id] ?? 0 } }
    private static let written = Mutex<[PastAttempt.ID: Int]>([:])

    /// Keeps attempts just read from the Arena page. A file that cannot be read is kept under another name first, and
    /// that name is returned.
    /// Writes the whole file, which takes about a second with thousands of attempts, so never call it on the main thread.
    @discardableResult public func remember(_ attempts: [Attempt], of challenge: String) throws -> String? {
        // Locked from reading to writing, so two calls at once cannot each write a file without the other's attempts.
        return try Self.kept.withLock { kept in
            var records: [String: Record], aside: String?
            do { records = try read(&kept) } catch {
                let name = "attempts-unreadable-\(Int(Date.now.timeIntervalSince1970)).json"
                try FileManager.default.moveItem(at: file, to: folder.appending(path: name))
                (records, aside) = ([:], name)
            }
            var changed: [String] = []
            for attempt in attempts {
                let old = records[attempt.id]
                if attempt.summary.outcome == .pending, let old, old.attempt.summary.outcome != .pending { continue }
                let new = Record(attempt: PastAttempt(summary: Self.short(attempt), challenge: challenge), detail: attempt.detail)
                if new == old { continue }
                records[attempt.id] = new
                changed.append(attempt.id)
            }
            guard !changed.isEmpty else { return aside }
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try JSONEncoder().encode(Array(records.values)).write(to: file, options: .atomic)
            kept = Kept(file: file, stamp: stamp(), records: records)
            Self.written.withLock { written in for id in changed { written[id, default: 0] += 1 } }
            return aside
        }
    }

    // MARK: attempts.json

    private struct Record: Codable, Sendable, Equatable {
        let attempt: PastAttempt
        let detail: RunDetail
    }

    /// Which version of the file the records in memory came from.
    private struct Stamp: Equatable { let date: Date?; let size: Int? }
    private struct Kept { let file: URL; let stamp: Stamp?; let records: [String: Record] }

    /// The file as last read or written. With thousands of attempts it is many megabytes, so it is decoded once.
    private static let kept = Mutex<Kept?>(nil)

    /// Nil when there is no file.
    private func stamp() -> Stamp? {
        guard let found = try? FileManager.default.attributesOfItem(atPath: file.path) else { return nil }
        return Stamp(date: found[.modificationDate] as? Date, size: found[.size] as? Int)
    }

    private func read(_ kept: inout Kept?) throws -> [String: Record] {
        guard let now = stamp() else { return [:] }
        if let kept, kept.file == file, kept.stamp == now { return kept.records }
        let records = try JSONDecoder().decode([Record].self, from: Data(contentsOf: file))
        let found = Dictionary(records.map { ($0.attempt.id, $0) }) { _, last in last }
        kept = Kept(file: file, stamp: now, records: found)
        return found
    }

    /// The list needs a line of text to show and search, not a second copy of everything that was sent.
    private static func short(_ attempt: Attempt) -> RunSummary {
        let old = attempt.summary
        return RunSummary(id: old.id, scenario: old.scenario, title: old.title, model: old.model, outcome: old.outcome, date: old.date,
                          preview: String((PastLayout.longest(attempt.detail)?.text ?? old.preview).prefix(300)), chat: old.chat)
    }
}

extension RunDetail {
    /// False when there is no text, or only the beginning of one that was saved as a preview.
    var isWhole: Bool { sent.contains { $0.spot != nil || $0.name != "Preview" } }

    /// This one, with what it lacks from another copy of the same attempt.
    func filled(from other: RunDetail?) -> RunDetail {
        guard let other else { return self }
        let texts = isWhole || !other.isWhole ? self : other
        var whole = RunDetail(sent: texts.sent, reply: reply.isEmpty ? other.reply : reply, criteria: criteria.isEmpty ? other.criteria : criteria)
        whole.turns = texts.turns
        return whole
    }
}
