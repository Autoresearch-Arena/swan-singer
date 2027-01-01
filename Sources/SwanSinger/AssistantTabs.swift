// Author: Claude Opus 5.6 Low, kept text by High; a tab taken by a series by Claude Opus 5.6 High, on behalf of Mark Barney
//         Chat pages of every kind by Claude Opus 5.6 Low, on behalf of Mark Barney (28-December-2026)
//         Who opened a tab, and short answers, by Claude Opus 5.6 Low, on behalf of Mark Barney (29-December-2026)
//         A new tab that opens nothing when its scenario or model is wrong, and who still needs a finished tab, by Claude Mythos 5.2,
//         on behalf of Mark Barney (31-December-2026)
//         The mark of a chat that goes on, in words that say so, by Claude Mythos 5.2, on behalf of Mark Barney (31-December-2026)
//         The agents' window, and the session's own tab, by Claude Opus 5.6, on behalf of Mark Barney (1-January-2027)
//         MrGoose's names, by Claude Opus 5.6, on behalf of Mark Barney (1-January-2027)
//         What became of a tab's runs, by Claude Opus 5.6, on behalf of Mark Barney (1-January-2027)
// Date: 1-January-2027
// PURPOSE: What the assistants' tools for the tabs that hold one try each do. An assistant works in
//          tabs of the agents' window, and nothing it does changes what your own window shows. arena_open_tab checks the scenario and the
//          model before it opens anything, and takes a tab away again that did not get to them, so no tab is left standing at
//          the wrong place.
// SRP/DRY check: Pass - their names and inputs are AssistantToolsTabs in SwanCore; taking calls is AssistantDesk; which tab a
//          call means is AssistantSessions; making,
//          copying and closing is ArenaTabs.
import Foundation
import SwanCore

extension AssistantDesk {
    /// The tab a call names, by number or name, with its page open and where it should be. Without a name, the session's
    /// current one. A tool that changes something in a tab makes that tab the current one.
    func tab(_ call: ToolCall, _ desk: Desk) async throws -> ArenaModel {
        try await tabOrNew(call, desk).tab
    }

    /// The same, and whether it was opened just now for this call. Some tools find or open a tab by themselves when the call names a
    /// scenario or a try and no tab. See AssistantAim.
    func tabOrNew(_ call: ToolCall, _ desk: Desk) async throws -> (tab: ArenaModel, isNew: Bool) {
        let tool = AssistantTools.named(call.tool), changes = tool?.changesTab(call) == true
        let aimed = tool?.findsTab == true && Self.looksForTab(call) ? try await goal(call, desk) : nil
        guard let found = try aimed?.tab ?? named(call, desk) ?? current(call, desk) else { throw noTab(call, desk) }
        touch(found)
        if changes || aimed?.isNew == true { choose(found, call, desk) }
        // Between two sends the form belongs to the series. send says for itself what goes and what does not.
        if found.series?.isGoing == true, call.tool != "send", changes {
            throw EngineError(message: "A series is being sent from tab \(number(of: found, desk)), so nothing was changed there. Use another tab, wait with arena_response, or end it with send and stop.")
        }
        try await desk.tabs.ready(found)
        return (found, aimed?.isNew == true)
    }

    /// What the tabs were called that closed by themselves in the last ten minutes.
    func recentlyClosed(_ desk: Desk) -> [String] { desk.agents.closedByThemselves.filter { $0.date.timeIntervalSinceNow > -600 }.map(\.title) }

    /// Nil when the call is for another part of the app.
    func tabs(_ call: ToolCall, _ desk: Desk) async throws -> String? {
        let agents = desk.agents
        switch call.tool {
        case "arena_tabs":
            for look in desk.allTabs.map({ tab in Task { await tab.lookNow() } }) { await look.value }
            let gone = recentlyClosed(desk), mine = current(call, desk)
            func lines(_ list: [ArenaModel]) -> String { list.map { "\(line($0, desk))\($0 === mine ? " | your current tab" : "")" }.joined(separator: "\n") }
            return ["Agents' tabs, in the agents' window. Each keeps its label:\n\(agents.list.isEmpty ? "none; arena_open_tab opens one" : lines(agents.list))",
                    desk.runs.left.map { "These tabs stay open because the app cannot account for what was sent from them, by reason:\n\($0)" },
                    "The user's own tabs, in the user's window, by number. A call uses one only when it names it:\n\(lines(desk.tabs.list))",
                    gone.isEmpty ? nil : "Closed by themselves in the last ten minutes, after their runs were judged; arena_response with the label in slot says where they are: \(gone.joined(separator: ", "))."].compactMap(\.self).joined(separator: "\n\n")
        case "arena_open_tab":
            let name = call.text("name") ?? "", by = call.by ?? Self.unnamed, isAimed = call.objective != nil || call.text("model") != nil, new: ArenaModel
            // Without a challenge it opens where the session is, or else where the user is. That is only looked up, and nothing is done there.
            let here = current(call, desk) ?? desk.arena
            // Whatever can be checked before a tab is opened is checked here, so that a wrong name opens nothing.
            do {
                if let other = try otherChallenge(call, desk, than: here) {
                    // Another tab may be at that challenge already, and then its scenarios and models are known.
                    if let known = desk.allTabs.first(where: { $0.challengeSlug == other && $0.challenge != nil })?.challenge { try check(call, known) }
                    new = agents.add(named: name, in: other, inFront: false, by: by)
                } else {
                    let challenge = try open(here)
                    try check(call, challenge)
                    let scenario = try call.objective.map { try self.scenario($0, in: challenge) } ?? find(nil, here)
                    new = agents.add(named: name, at: scenario.id, inFront: false, by: by, like: here)
                }
            } catch { throw EngineError(message: "Nothing was opened: \(error.localizedDescription)") }
            touch(new)
            do {
                try await agents.ready(new)
                if isAimed {
                    // A challenge that no tab was at can only be read now that its page is open.
                    let challenge = try open(new)
                    try check(call, challenge)
                    _ = try await go(call, new)
                    await new.lookNow()
                    // Once more by what the page itself says, which is what a send would go by.
                    if let wanted = try call.objective.map({ try self.scenario($0, in: challenge) }), let code = new.code, code != wanted.code {
                        throw EngineError(message: "The page went to \(code) and not to \(wanted.code).")
                    }
                }
            } catch {
                guard isAimed else {
                    choose(new, call, desk)
                    throw EngineError(message: "Tab \(number(of: new, desk)) was opened, but: \(error.localizedDescription)")
                }
                // A tab that is not at what was asked for is the one a later send goes wrong in, so it does not stay. It holds nothing yet.
                agents.drop(new.tab)
                throw EngineError(message: "Nothing was opened: \(error is CancellationError ? "The page changed before the new tab was at what you asked for. Try again." : error.localizedDescription)")
            }
            if !isAimed { await new.lookNow() }
            choose(new, call, desk)
            let at = number(of: new, desk)
            let closes = " Read its verdict with arena_response and then close it with close_tab.\(agents.closesWhenDone ? " Left behind, it closes by itself some time after its runs are judged." : "")"
            return "Opened \(line(new, desk))\n\(call.session == nil ? "Give slot \(at) with every call that works in it." : "It is your current tab: arena_write, arena_form and the others work in it when they name no slot. \(at) names it.")\(closes)"
        case "copy_tab":
            guard let source = try named(call, desk) ?? current(call, desk) else { throw noTab(call, desk) }
            touch(source)
            let made = try await agents.copy(source, times: call.number("copies") ?? 1, by: call.by ?? Self.unnamed)
            let lines = made.map { copy in
                let left = copy.problem ?? (copy.arrival?.needsForm == true ? copy.note : nil)
                return line(copy, desk) + (left.map { ". \($0)" } ?? "")
            }
            if let last = made.last { choose(last, call, desk) }
            return lines.joined(separator: "\n") + (call.session == nil || made.isEmpty ? "" : "\n\(number(of: made[made.count - 1], desk)) is your current tab now.")
        case "show_tab":
            guard let model = try named(call, desk) else { throw EngineError(message: "Say which tab, by label or name.") }
            guard model.isAgents else { throw EngineError(message: "Tab \(number(of: model, desk)) is the user's own, and which of those is in front is theirs to choose. show_tab is for agents' tabs.") }
            agents.show(model)
            if call.has("keep") { model.stays = call.flag("keep") }
            desk.agentsWindow.open()
            choose(model, call, desk)
            return "In front in the agents' window: \(line(model, desk))"
        case "close_tab":
            guard let model = try named(call, desk) else { throw EngineError(message: "Say which tab, by label, number or name.") }
            guard model.isAgents || desk.tabs.list.count > 1 else { throw EngineError(message: "This is the user's only tab, so it stays.") }
            touch(model)
            // No run is lost with its tab. When it cannot be handed in, that is the reason not to close.
            await model.lookNow()
            let drops = call.flag("drop")
            if !drops, model.isUnjudged, model.series?.isGoing != true, await !desk.runs.hasFailed(model), await (try? model.inLine { try await model.submitToJudge() }) ?? 0 > 0 { desk.followVerdict(of: model) }
            if !call.flag("discard"), let reason = await model.unsent() {
                throw EngineError(message: "\(reason) Nothing was closed. Use discard if that may be lost.")
            }
            let dropped = drops ? desk.runs.drop(model) : 0
            let title = model.title, number = number(of: model, desk), home = model.home ?? agents, moves = !model.isAgents && model !== desk.tabs.list.last
            home.drop(model.tab)
            let still = desk.runs.list.filter { $0.tab == model.tab && $0.waits }.words.map { "From it: \($0). The app follows those without it. " } ?? ""
            return "Closed \(title), which was tab \(number). \(drops ? "\(dropped) without a verdict \(dropped == 1 ? "was" : "were") dropped. " : "")\(still)\(moves ? "The user's tabs after it have moved down by one number. " : "")arena_tabs lists those that are left."
        default: return nil
        }
    }

    // MARK: Names that are checked before a tab is opened

    /// Throws when the call names a scenario or a model that this challenge does not have.
    private func check(_ call: ToolCall, _ challenge: Challenge) throws {
        if let name = call.objective { _ = try scenario(name, in: challenge) }
        guard let name = call.text("model"), !challenge.models.contains(where: { $0.name.lowercased() == name.lowercased() }) else { return }
        let close = Self.near(name, among: challenge.models.map(\.name))
        throw EngineError(message: "\(challenge.name) has no model called \(name).\(close.isEmpty ? "" : " Closest: \(close.joined(separator: ", ")).") challenge_sheet lists them all.")
    }

    /// By code, name or id, as `find` does. When there is none it names the three codes that come closest and never the whole list,
    /// which can be very long.
    private func scenario(_ name: String, in challenge: Challenge) throws -> Challenge.Scenario {
        if let found = challenge.scenario(called: name) { return found }
        let close = Self.near(ShortCode.of(name.lowercased()), among: challenge.scenarios.map(\.code))
        throw EngineError(message: "\(challenge.name) has no scenario called \(ShortCode.of(name)).\(close.isEmpty ? "" : " Closest by code: \(close.joined(separator: ", ")).") challenge_sheet lists them all.")
    }

    /// At most three of the names, those nearest to what was asked for: one that begins the same first, then one that holds it,
    /// then by how many letters would have to change.
    private static func near(_ wanted: String, among names: [String]) -> [String] {
        let wanted = Array(wanted.lowercased())
        func changes(to name: [Character]) -> Int {
            guard !wanted.isEmpty, !name.isEmpty else { return max(wanted.count, name.count) }
            // One row of the usual table of changes at a time.
            var row = Array(0...name.count)
            for i in 1...wanted.count {
                var last = row[0]
                row[0] = i
                for j in 1...name.count {
                    let old = row[j]
                    row[j] = min(row[j] + 1, row[j - 1] + 1, last + (wanted[i - 1] == name[j - 1] ? 0 : 1))
                    last = old
                }
            }
            return row[name.count]
        }
        var once: [String] = []
        for name in names where !once.contains(name) { once.append(name) }
        let ranked = once.enumerated().map { place, name -> (name: String, far: Int, place: Int) in
            let low = name.lowercased(), asked = String(wanted)
            let far = low.hasPrefix(asked) || asked.hasPrefix(low) ? 0 : low.contains(asked) || asked.contains(low) ? 1 : 2 + changes(to: Array(low))
            return (name, far, place)
        }
        return ranked.sorted { ($0.far, $0.place) < ($1.far, $1.place) }.prefix(3).map(\.name)
    }

    /// The short name of the challenge a call names, when that is not the one `here` is at.
    private func otherChallenge(_ call: ToolCall, _ desk: Desk, than here: ArenaModel) throws -> String? {
        let address = call.text("url")
        guard let name = (call.challenge ?? address.flatMap { URL(string: $0) }.flatMap { ArenaPage.slug(of: $0) })?.lowercased() else {
            guard let address, URL(string: address)?.path() != ArenaPage.home.path() else { return nil }
            throw EngineError(message: "url has to be the address of a challenge on the Arena, and \(address) is none.")
        }
        let known = desk.challenges.list.map { (slug: $0.slug, name: $0.name) } + desk.dossier.worlds.map { (slug: $0.slug, name: $0.challenge) }
        guard let slug = known.first(where: { [$0.slug.lowercased(), $0.name.lowercased()].contains(name) })?.slug else {
            throw EngineError(message: "The Arena's list has no challenge called \(name). worlds has their names.")
        }
        return slug == here.challengeSlug ? nil : slug
    }

    func line(_ model: ArenaModel, _ desk: Desk) -> String {
        let parts = [model.tabName.isEmpty ? nil : model.tabName, model.code ?? "no scenario", model.modelName ?? "no model known", model.stateWords, desk.runs.words(of: model), model.keptWords,
                     model.stays && model.isAgents ? "the user keeps it open" : nil,
                     model.series.flatMap { $0.isGoing ? "series: \($0.words(forAssistants: true))" : nil },
                     model.openedBy.map { "opened by \($0)" }, worker(in: model, besidesThis: true).map { "\($0) is working in it" }]
        return "\(number(of: model, desk)). \(parts.compactMap(\.self).joined(separator: " | "))\(model.isInFront ? " | in front" : "")"
    }
}
