// Author: Claude Opus 5.6 Low, kept text by High; a tab taken by a series by Claude Opus 5.6 High, on behalf of Mark Barney
//         Chat pages of every kind by Claude Opus 5.6 Low, on behalf of Mark Barney (28-December-2026)
//         Who opened a tab, and short answers, by Claude Opus 5.6 Low, on behalf of Mark Barney (29-December-2026)
// Date: 29-December-2026
// PURPOSE: What the assistants' tools for the tabs that hold one try each do, and which tab any other tool means. An
//          assistant works in tabs behind yours; only show_tab changes the one in front.
// SRP/DRY check: Pass - their names and inputs are AssistantToolsTabs in SwanCore; taking calls is AssistantDesk; making,
//          copying and closing is ArenaTabs.
import SwanCore

extension AssistantDesk {
    func number(of model: ArenaModel, _ desk: Desk) -> Int { (desk.tabs.list.firstIndex { $0 === model } ?? 0) + 1 }

    /// The tab a call names, by number or name, with its page open and where it should be. Without a name, the one in front.
    func tab(_ call: ToolCall, _ desk: Desk) async throws -> ArenaModel {
        let found = try named(call, desk) ?? desk.arena
        touch(found)
        // Between two sends the form belongs to the series. send says for itself what goes and what does not.
        if found.series?.isGoing == true, call.tool != "send", AssistantTools.all.contains(where: { $0.name == call.tool && $0.changesTab }) {
            throw EngineError(message: "A series is being sent from tab \(number(of: found, desk)), so nothing was changed there. Use another tab, wait with results, or end it with send and stop.")
        }
        try await desk.tabs.ready(found)
        return found
    }

    private func named(_ call: ToolCall, _ desk: Desk) throws -> ArenaModel? {
        let all = desk.tabs.list, number = call.number("tab")
        guard let name = call.text("tab") ?? number.map(String.init) else { return nil }
        let same = all.filter { $0.tabName.lowercased() == name.lowercased() }
        if same.count == 1 { return same[0] }
        if same.count > 1 { throw EngineError(message: "More than one tab is called \(name). Use its number: \(same.map { "\(self.number(of: $0, desk))" }.joined(separator: ", ")).") }
        if let number, all.indices.contains(number - 1) { return all[number - 1] }
        throw EngineError(message: "There is no tab \(name). There \(all.count == 1 ? "is 1" : "are \(all.count)"); tabs lists them.")
    }

    /// Nil when the call is for another part of the app.
    func tabs(_ call: ToolCall, _ desk: Desk) async throws -> String? {
        let tabs = desk.tabs
        switch call.tool {
        case "tabs":
            for look in tabs.list.map({ tab in Task { await tab.lookNow() } }) { await look.value }
            return tabs.list.map { line($0, desk) }.joined(separator: "\n")
        case "new_tab":
            let name = call.text("name") ?? "", by = call.by ?? Self.unnamed, wantsScenario = call.text("scenario") != nil, new: ArenaModel
            if let other = try otherChallenge(call, desk) { new = tabs.add(named: name, in: other, inFront: false, by: by) } else {
                let scenario = try find(call.text("scenario"), desk.arena)
                _ = try model(call, open(desk.arena))   // before a tab is opened for nothing
                new = tabs.add(named: name, at: scenario.id, inFront: false, by: by)
            }
            touch(new)
            let number = number(of: new, desk)
            do {
                try await tabs.ready(new)
                if wantsScenario || call.text("model") != nil { _ = try await go(call, new) }
            } catch { throw EngineError(message: "Tab \(number) was opened, but: \(error.localizedDescription)") }
            await new.lookNow()
            return "Opened \(line(new, desk))\nUse tab \(number) with write, form and the others."
        case "copy_tab":
            let source = try named(call, desk) ?? desk.arena
            touch(source)
            let made = try await tabs.copy(source, times: call.number("copies") ?? 1, by: call.by ?? Self.unnamed)
            let lines = made.map { copy in
                let left = copy.problem ?? (copy.arrival?.needsForm == true ? copy.note : nil)
                return line(copy, desk) + (left.map { ". \($0)" } ?? "")
            }
            return lines.joined(separator: "\n")
        case "show_tab":
            guard let model = try named(call, desk) else { throw EngineError(message: "Say which tab, by number or name.") }
            if desk.screen == .chat { desk.chat.showsPage = true } else { desk.screen = .arena }
            tabs.show(model)
            return "In front: \(line(model, desk))"
        case "close_tab":
            guard let model = try named(call, desk) else { throw EngineError(message: "Say which tab, by number or name.") }
            guard tabs.list.count > 1 else { throw EngineError(message: "This is the only tab, so it stays.") }
            touch(model)
            // No run is lost with its tab. When it cannot be handed in, that is the reason not to close.
            await model.lookNow()
            if model.isUnjudged, model.series?.isGoing != true, await (try? model.inLine { try await model.submitToJudge() }) ?? 0 > 0 { desk.followVerdict(of: model) }
            if !call.flag("discard"), let reason = await model.unsent() {
                throw EngineError(message: "\(reason) Nothing was closed. Use discard if that may be lost.")
            }
            let title = model.title, number = number(of: model, desk), isLast = number == tabs.list.count
            tabs.drop(model.tab)
            return "Closed \(title), which was tab \(number). \(tabs.list.count == 1 ? "1 tab is" : "\(tabs.list.count) tabs are") left\(isLast ? "" : ", and those after it have moved down by one number"). tabs lists them."
        default: return nil
        }
    }

    /// The short name of the challenge a call names, when that is not the one in front.
    private func otherChallenge(_ call: ToolCall, _ desk: Desk) throws -> String? {
        guard let name = call.text("challenge")?.lowercased() else { return nil }
        let known = desk.challenges.list.map { (slug: $0.slug, name: $0.name) } + desk.dossier.worlds.map { (slug: $0.slug, name: $0.challenge) }
        guard let slug = known.first(where: { [$0.slug.lowercased(), $0.name.lowercased()].contains(name) })?.slug else {
            throw EngineError(message: "The Arena's list has no challenge called \(name). worlds has their names.")
        }
        return slug == desk.arena.challengeSlug ? nil : slug
    }

    private func line(_ model: ArenaModel, _ desk: Desk) -> String {
        let parts = [model.tabName.isEmpty ? nil : model.tabName, model.code ?? "no scenario", model.modelName ?? "no model known",
                     model.page != nil ? model.state.words : model.arrival?.kept != nil ? "page not open yet" : "\(model.state.words), page not open yet", model.keptWords,
                     model.series.flatMap { $0.isGoing ? "series: \($0.words(forAssistants: true))" : nil },
                     model.openedBy.map { "opened by \($0)" }, worker(in: model, besidesThis: true).map { "\($0) is working in it" }]
        return "\(number(of: model, desk)). \(parts.compactMap(\.self).joined(separator: " | "))\(model.isInFront ? " | in front" : "")"
    }
}
