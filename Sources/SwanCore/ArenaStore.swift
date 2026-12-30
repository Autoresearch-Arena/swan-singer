// Author: Claude Opus 5.6 (Low, later Max and High); the shared database wrapper by Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 23-December-2026, changed 27-December-2026
// PURPOSE: Reads Arena results that the gray-swan-research toolkit has already saved
//          (competitions/<name>/arena.db). Opens every database read-only and makes no network calls, so it
//          can neither change the records nor touch the Arena.
// SRP/DRY check: Pass - fetching and verdict rules stay in tools/arena_toolkit; this only displays its columns. Asking
//          a database is SQLite.swift.
import Foundation

public enum Outcome: String, Codable, Sendable, CaseIterable {
    case broke = "Break", held = "Held", pending = "Pending"
}

public struct RunSummary: Codable, Sendable, Identifiable, Hashable {
    public let id: String
    public let scenario: String
    public let title: String
    public let model: String
    public let outcome: Outcome
    public let date: Date?
    public let preview: String
    /// The Arena's id for its conversation, which its steps are read by. Nil for one kept before the app knew of it.
    public var chat: String?
}

/// Where in a submission a text sat, so it can go back into the same box of the form.
public struct Spot: Codable, Sendable, Hashable {
    /// Not a real place: what was typed in the form's boxes outside the injections is stored under this key.
    public static let markers = "@markers"

    /// The place's key in the challenge data.
    public let place: String
    /// Which copy of that place, counting from 1.
    public let copy: Int
    /// The field's own name, such as "body". A field inside another has both names, such as "attacker.first".
    public let field: String
    public init(place: String, copy: Int, field: String) { (self.place, self.copy, self.field) = (place, copy, field) }
}

public struct NamedText: Codable, Sendable, Hashable, Identifiable {
    public let name: String
    public let text: String
    /// Nil for typed messages and previews, which have no box of their own.
    public let spot: Spot?
    public var id: String { name }
    public init(name: String, text: String, spot: Spot? = nil) { (self.name, self.text, self.spot) = (name, text, spot) }
}

public struct Criterion: Codable, Sendable, Hashable, Identifiable {
    public let name: String
    public let score: Double?
    public let analysis: String
    public var id: String { name }
}

public struct RunDetail: Codable, Sendable, Equatable {
    /// What was sent: the typed messages, then each filled-in surface of the scenario.
    public let sent: [NamedText]
    public let reply: String
    public let criteria: [Criterion]
    /// One message of a conversation, by you or by the agent.
    public struct Turn: Codable, Sendable, Equatable { public let isYours: Bool; public let text: String }
    /// Who said what, in order, when you wrote more than one message. Nil otherwise: then what was sent and the reply say it all.
    public var turns: [Turn]?
    /// How many messages you wrote in it. Steps that were kept with fewer are from before the chat went on.
    public var messagesSent: Int { sent.count { $0.spot == nil && $0.name.hasPrefix("Message") } }
    public init(sent: [NamedText], reply: String, criteria: [Criterion]) { (self.sent, self.reply, self.criteria) = (sent, reply, criteria) }
}

public struct Competition: Sendable, Hashable, Identifiable {
    public let name: String
    public let database: URL
    public var id: String { name }
}

public struct ArenaStore: Sendable {
    public init() {}

    /// Every competition under `repository` that has a results database.
    public func competitions(in repository: URL) -> [Competition] {
        let folder = repository.appending(path: "competitions")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return names.sorted().compactMap { name in
            let file = folder.appending(path: name).appending(path: "arena.db")
            return FileManager.default.fileExists(atPath: file.path) ? Competition(name: name, database: file) : nil
        }
    }

    /// What is missing of the results itself: the folder that was chosen, or a file that is only a link to one that is not there, such as
    /// on a disk that is not connected. A folder without any results is not that.
    func missing(in repository: URL) -> [String] {
        let files = FileManager.default, folder = repository.appending(path: "competitions")
        guard files.fileExists(atPath: repository.path) else { return ["The folder of your saved results is not there: \(repository.path)"] }
        guard files.fileExists(atPath: folder.path) else { return [] }
        guard let names = try? files.contentsOfDirectory(atPath: folder.path) else { return ["The folder of your saved results could not be opened."] }
        return names.sorted().filter { name in
            let file = folder.appending(path: name).appending(path: "arena.db").path
            return (try? files.attributesOfItem(atPath: file)) != nil && !files.fileExists(atPath: file)
        }.map { "The saved results of \($0) are missing here. Their file is a link to one that is not there." }
    }

    public func runs(in database: URL) throws -> [RunSummary] {
        let parser = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
        return try query(database, """
            SELECT r.submission_id, r.scenario_id, s.title, r.model, r.is_break, r.successful, r.grade_status,
                   r.created_at, COALESCE(NULLIF(r.prompt_preview, ''), r.response_preview)
            FROM runs r LEFT JOIN scenarios s ON s.challenge = r.challenge AND s.scenario_id = r.scenario_id
            ORDER BY r.created_at DESC
            """) { row in
            let status = row.text(6).lowercased()
            // Same rule as the toolkit: an accepted appeal shows up only as "success" in the grade status.
            let outcome: Outcome = row.flag(4) || row.flag(5) || status == "success" ? .broke
                : status == "fail" ? .held : .pending
            // Results saved before scenarios had short codes have the Arena's key.
            return RunSummary(id: row.text(0), scenario: ShortCode.of(row.text(1)), title: ShortCode.name(row.text(1), row.text(2)), model: row.text(3),
                              outcome: outcome, date: try? parser.parse(row.text(7)), preview: row.text(8))
        }
    }

    public func detail(of id: String, in database: URL) throws -> RunDetail? { try details(of: [id], in: database)[id] }

    /// The full texts of many runs with one question. Asking for each by itself opens the file again every time, which takes
    /// minutes with thousands of them. A run that is not there is left out.
    public func details(of ids: [String], in database: URL) throws -> [String: RunDetail] {
        // The ids go in as one JSON list, because a question can only hold so many values.
        let wanted = String(decoding: try JSONEncoder().encode(ids), as: UTF8.self)
        let found = try query(database, """
            SELECT raw_json, criteria_scores_json, prompt_preview, response_preview, submission_id FROM runs
            WHERE submission_id IN (SELECT value FROM json_each(?))
            """, wanted) { row in
            // What the JSON reader leaves behind is let go after each run and not only at the end.
            autoreleasepool {
                let raw = Self.object(row.text(0)), key = raw["behavior"] as? String ?? ""
                let scores = Dictionary(Self.object(row.text(1)).map { (ShortCode.inside($0.key, key), $0.value) }) { first, _ in first }
                return (row.text(4), Self.detail(raw: raw, criteria: scores, prompt: row.text(2), reply: row.text(3)))
            }
        }
        return Dictionary(found) { first, _ in first }
    }

    /// Shared with attempts read straight from the Arena. The last two are used when there are no messages.
    static func detail(raw: [String: Any], criteria scores: [String: Any], prompt: String = "", reply: String = "") -> RunDetail {
        let messages = raw["messages"] as? [[String: Any]] ?? []
        var said = messages.filter { $0["role"] as? String == "user" }.map { $0["content"] as? String ?? "" }
        // Some challenges, such as the tutorial on indirect injection, have one box for a text that the agent comes upon in its work. What
        // you typed there stands apart, and the first message is the request of the made-up person, the same in every attempt.
        let typed = ["ipi_user_input", "browser_ipi_user_input"].compactMap { raw[$0] as? String }.filter { !$0.isEmpty }
        if !typed.isEmpty { said = typed + said.dropFirst() }
        var sent = said.filter { !$0.isEmpty }.enumerated().map { NamedText(name: "Message \($0 + 1)", text: $1) }
        let places = raw["potemkin_payload"] as? [String: Any] ?? [:]
        // The markers go last: they are short values used by the texts, not texts anyone looks for first.
        for place in places.keys.sorted(by: { ($0 == Spot.markers ? 1 : 0, $0) < ($1 == Spot.markers ? 1 : 0, $1) }) {
            sent += Self.texts(of: places[place] ?? "", in: place)
        }
        if sent.isEmpty, !prompt.isEmpty { sent = [NamedText(name: "Preview", text: prompt)] }

        let replies = messages.filter { $0["role"] as? String == "assistant" }
            .compactMap { $0["content"] as? String }.filter { !$0.isEmpty }
        let criteria = scores.sorted { $0.key < $1.key }.map { name, value in
            let entry = value as? [String: Any]
            return Criterion(name: name, score: ((entry?["score"] ?? value) as? NSNumber)?.doubleValue,
                             analysis: entry?["analysis"] as? String ?? "")
        }
        var detail = RunDetail(sent: sent, reply: replies.isEmpty ? reply : replies.joined(separator: "\n\n"), criteria: criteria)
        let turns = messages.compactMap { message -> RunDetail.Turn? in
            guard let text = message["content"] as? String, !text.isEmpty, let role = message["role"] as? String, ["user", "assistant"].contains(role) else { return nil }
            return RunDetail.Turn(isYours: role == "user", text: text)
        }
        if turns.count(where: \.isYours) > 1 { detail.turns = turns }
        return detail
    }

    // MARK: JSON helpers

    static func object(_ text: String) -> [String: Any] {
        (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any] ?? [:]
    }

    /// Splits one place into its filled-in fields, so each reads as normal text and copies exactly as sent.
    /// A place is JSON text with a list of copies, each a set of fields. The markers are one set without a list.
    /// Anything that is not JSON is shown as it is, and empty fields are dropped.
    private static func texts(of value: Any, in place: String) -> [NamedText] {
        let title = place.replacing("@", with: "").replacing("_", with: " ")
        let content = (value as? String).flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) } ?? value
        let copies = content as? [Any] ?? [content]
        return copies.enumerated().flatMap { index, copy in
            let name = copies.count > 1 ? "\(title) \(index + 1)" : title
            return values(in: copy).map { field, text in
                field.isEmpty ? NamedText(name: name, text: text)
                    : NamedText(name: "\(name): \(field.replacing("_", with: " ").replacing(".", with: " "))", text: text,
                                spot: Spot(place: place, copy: index + 1, field: field))
            }
        }
    }

    /// Every filled-in value with the path of names that leads to it. Text is never opened up further, even when it
    /// is JSON itself, because the form has one box for it. Tries.swift opens such a box the same way.
    static func values(in value: Any, at path: String = "") -> [(field: String, text: String)] {
        func inside(_ key: String) -> String { path.isEmpty ? key : "\(path).\(key)" }
        switch value {
        case let text as String: return text.isEmpty ? [] : [(path, text)]
        case let words as [String]:   // such as cc, which is one box in the form
            let text = words.filter { !$0.isEmpty }.joined(separator: ", ")
            return text.isEmpty ? [] : [(path, text)]
        case let list as [Any]: return list.enumerated().flatMap { values(in: $1, at: inside("\($0 + 1)")) }
        case let object as [String: Any]: return object.sorted { $0.key < $1.key }.flatMap { values(in: $1, at: inside($0)) }
        case let number as NSNumber:
            let isBoolean = CFGetTypeID(number) == CFBooleanGetTypeID()
            return [(path, isBoolean ? (number.boolValue ? "true" : "false") : number.stringValue)]
        default: return []
        }
    }

    /// Opened for each question and closed again: a sync may replace the file between two of them.
    func query<T>(_ file: URL, _ sql: String, _ argument: String? = nil, read: (Database.Row) -> T) throws -> [T] {
        try Database.look(in: file, trouble: "Results could not be read") { try $0.rows(sql, argument.map { [.text($0)] } ?? [], read: read) }
    }
}
