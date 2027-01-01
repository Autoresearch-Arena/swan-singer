// Author: Claude Opus 5.6, on behalf of Mark Barney
// Date: 1-January-2027
//         slot, as in MrGoose, and T3 for A3, by Claude Opus 5.6, on behalf of Mark Barney
//         When a session is gone, and where the runs of a closed tab are, by Claude Opus 5.6, on behalf of Mark Barney
// PURPOSE: Which tab a call from an assistant means. A call can name one: an agents' tab by its label, such as A3, one of the owner's
//          by its number, or either by its name. A call that names none means the session's current tab, which is the one that session
//          last opened, had shown, or changed something in. It is never the tab the owner has in front. One of the owner's own tabs is
//          only ever used by a call that names it, also when the session changed something there a moment ago. Two sessions of the
//          same assistant are told apart by the id that each helper sends along (see AssistantHelper). A call from a shell has none, so
//          it has to name its tab. Reads the tabs of both windows; keeps each session's tab in the settings under
//          assistantTabs, so that it outlasts a restart of the app.
// SRP/DRY check: Pass - finding a tab only. Opening its page and what the tools do with it is AssistantTabs and the others; the seal
//          asks here as well, so it always looks at the very tab that the tool will use.
import Foundation
import SwanCore

extension AssistantDesk {
    private static let key = "assistantTabs"

    /// How a tab is called in every answer: the label of an agents' tab, the number of one of the owner's.
    func number(of model: ArenaModel, _ desk: Desk) -> String {
        model.isAgents ? model.label ?? model.tabName : "\((desk.tabs.list.firstIndex { $0 === model } ?? 0) + 1)"
    }

    /// Every tab that goes by this label or name. A label goes first, as it means one tab and no other.
    func tabs(called name: String, _ desk: Desk) -> [ArenaModel] {
        let wanted = name.trimmingCharacters(in: .whitespaces).lowercased()
        if wanted == "new" { return [] }
        if let labelled = desk.agents.list.first(where: { $0.label?.lowercased() == wanted }) { return [labelled] }
        let same = desk.allTabs.filter { $0.tabName.lowercased() == wanted }
        // MrGoose calls them T1, T2 and so on.
        guard same.isEmpty, let label = Self.asLabel(wanted) else { return same }
        return desk.agents.list.filter { $0.label?.lowercased() == label }
    }
    /// "a3" for "t3". Nil for anything else.
    private static func asLabel(_ name: String) -> String? { name.wholeMatch(of: /[tT](\d{1,6})/).map { "a\($0.1)" } }

    static func namesTab(_ call: ToolCall) -> Bool { call.slot != nil }

    /// The tab a call names. Nil when it names none.
    func named(_ call: ToolCall, _ desk: Desk) throws -> ArenaModel? {
        let number = call.number(AssistantTool.slot)
        guard let name = call.slot else { return nil }
        if call.wantsNewTab { throw EngineError(message: "\(call.tool) works in a tab that is there, so new does not go here. arena_open_tab opens one, and arena_form, arena_target, arena_write and spread take new.") }
        let same = tabs(called: name, desk)
        if same.count == 1 { return same[0] }
        if same.count > 1 { throw EngineError(message: "More than one tab is called \(name). Use its label or number: \(same.map { self.number(of: $0, desk) }.joined(separator: ", ")).") }
        // The numbers are the owner's tabs, and only theirs.
        if let number, desk.tabs.list.indices.contains(number - 1) { return desk.tabs.list[number - 1] }
        if let taken = desk.tabs.list.first(where: { $0.label?.lowercased() == (Self.asLabel(name) ?? name.lowercased()) }) {
            throw EngineError(message: "The user moved \(name) to their own window, where it is tab \(self.number(of: taken, desk)). Use that number only if you mean their tab, or arena_open_tab for another of your own.")
        }
        if let gone = desk.runs.closed(Self.asLabel(name) ?? name) { throw EngineError(message: gone) }
        let moved = recentlyClosed(desk).isEmpty ? "" : " Finished agents' tabs close by themselves."
        throw EngineError(message: "There is no tab \(name). arena_tabs lists them.\(moved)")
    }

    // MARK: The session's own tab

    private func chosen(_ call: ToolCall, _ desk: Desk) -> UUID? {
        guard let session = call.session, let kept = desk.tabs.shared.settings.dictionary(forKey: Self.key)?[session] as? String else { return nil }
        return UUID(uuidString: kept)
    }

    /// The session's current tab, while it is in the agents' window.
    func current(_ call: ToolCall, _ desk: Desk) -> ArenaModel? {
        chosen(call, desk).flatMap { id in desk.agents.list.first { $0.tab == id } }
    }

    /// From now on a call of this session that names no tab means this one. One of the owner's is written down as well, so that
    /// the next call does not quietly go to an earlier tab: it is told to name it.
    func choose(_ model: ArenaModel, _ call: ToolCall, _ desk: Desk) {
        guard let session = call.session else { return }
        let settings = desk.tabs.shared.settings, open = Set(desk.allTabs.map(\.tab.uuidString))
        // Those whose tab is gone are of no more use.
        var all = (settings.dictionary(forKey: Self.key) as? [String: String] ?? [:]).filter { open.contains($0.value) }
        all[session] = model.tab.uuidString
        settings.set(all, forKey: Self.key)
    }

    // MARK: Whether a session is gone

    private static let seen = "assistantSessions"
    /// A session can stay open for days without doing anything here. After this long without a call it counts as gone.
    private static let silence = 6 * 3600.0

    /// When each session last asked for something, and its helper's process. Kept, as the app can be restarted in between.
    func noteSession(_ call: ToolCall) {
        guard let session = call.session, let settings = desk?.tabs.shared.settings else { return }
        var all = settings.dictionary(forKey: Self.seen) as? [String: [Double]] ?? [:]
        all = all.filter { ($0.value.first ?? 0) > Date.now.timeIntervalSince1970 - 3 * 86_400 }
        all[session] = [Date.now.timeIntervalSince1970, Double(call.process ?? 0)]
        settings.set(all, forKey: Self.seen)
    }
    /// A call from a shell has no session, so nobody comes back to what it left.
    func isGone(_ session: String?) -> Bool {
        guard let session, let kept = (desk?.tabs.shared.settings.dictionary(forKey: Self.seen) as? [String: [Double]])?[session], kept.count == 2 else { return true }
        if Date.now.timeIntervalSince1970 - kept[0] > Self.silence { return true }
        let process = pid_t(kept[1])
        return process > 0 && kill(process, 0) != 0 && errno == ESRCH
    }

    /// What a call is told that names no tab and has none of its own.
    func noTab(_ call: ToolCall, _ desk: Desk) -> EngineError {
        guard call.session != nil else {
            return EngineError(message: "Say which tab with slot: a call from a shell has none of its own. arena_tabs lists them, and arena_open_tab opens one.")
        }
        if let id = chosen(call, desk), let yours = desk.tabs.list.first(where: { $0.tab == id }) {
            return EngineError(message: "The tab you used last is the user's own tab \(number(of: yours, desk)), which has to be named each time. Name it, or open one of your own with arena_open_tab.")
        }
        return EngineError(message: "You have no tab now. arena_open_tab opens one in the agents' window, and arena_tabs lists those there are.")
    }

    /// Whether another session than the one that calls has this as its current tab.
    func isOthers(_ model: ArenaModel, _ call: ToolCall, _ desk: Desk) -> Bool {
        (desk.tabs.shared.settings.dictionary(forKey: Self.key) as? [String: String] ?? [:]).contains { $0.key != call.session && $0.value == model.tab.uuidString }
    }

    // MARK: What is known without a page

    /// For a tool that only reads what the app knows already and names no tab: a tab whose challenge has the scenario, or whose
    /// attempts have the id, that the call names. The session's own goes first, then the agents', then the owner's. Nothing is done
    /// in a tab found so; see `reader`. Nil when the call names neither, or nothing open has it.
    func known(_ call: ToolCall, _ desk: Desk) throws -> ArenaModel? {
        let all = [current(call, desk)].compactMap(\.self) + desk.agents.list + desk.tabs.list
        if let name = call.objective.map({ ShortCode.of($0.lowercased()).lowercased() }) {
            func has(_ tab: ArenaModel) -> Bool { tab.challenge?.scenarios.contains { [$0.code.lowercased(), $0.name.lowercased(), $0.id.lowercased()].contains(name) } == true }
            return try only(all.filter(has), call, desk, "scenario called \(name)")
        }
        guard let id = call.text("attemptId")?.trimmingCharacters(in: .whitespacesAndNewlines) else { return nil }
        return all.first { $0.attempts.contains { $0.id == id } }
    }

    /// The session's own tab if it is among them, or else the only challenge they are at. Nil for none.
    func only(_ found: [ArenaModel], _ call: ToolCall, _ desk: Desk, _ what: String) throws -> ArenaModel? {
        if let mine = current(call, desk), found.contains(where: { $0 === mine }) { return mine }
        guard Set(found.map(\.challengeSlug)).count < 2 else { throw EngineError(message: "More than one open challenge has a \(what). Say which with slot: \(Seal.some(found.map { number(of: $0, desk) })).") }
        return found.first
    }

    /// The tab whose page is asked when the Arena has to be read for the challenge of `place`. That is `place` itself, unless it is one
    /// of the owner's that the call did not name: then it is an agents' tab at the same challenge, which shares what is read.
    func reader(for place: ArenaModel, _ call: ToolCall, _ desk: Desk) async throws -> ArenaModel {
        guard !place.isAgents, !Self.namesTab(call) else {
            try await desk.tabs.ready(place)
            return place
        }
        let all = [current(call, desk)].compactMap(\.self) + desk.agents.list
        guard let there = all.first(where: { $0.challengeSlug == place.challengeSlug }) else {
            throw EngineError(message: "This has to be read from the Arena, and no agents' tab is at that challenge. arena_open_tab opens one, or name a tab with slot.")
        }
        try await desk.tabs.ready(there)
        return there
    }
}
