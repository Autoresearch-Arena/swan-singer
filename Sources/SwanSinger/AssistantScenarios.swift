// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 1-January-2027
// PURPOSE: The one place where a scenario that an assistant calls by a long name, the Arena's own id or its title, becomes the code that
//          all tools and the seal go by. AssistantDesk's answer(_:) does this to every call before anything else looks at it. Also
//          gathers the names of all scenarios the app knows, by challenge, for that and for taking long names out of answers. Reads the open
//          tabs, the Dossier and the workbench; opens no page and changes nothing.
// SRP/DRY check: Pass - what counts as the same name, and what the short code is, is SwanCore's ScenarioNames.
import Foundation
import SwanCore

extension Challenge {
    /// By code, title, id or short code. For a challenge whose page is there, where every name can be recognised.
    func scenario(called name: String) -> Scenario? { names.code(for: name).flatMap { code in scenarios.first { $0.code == code } } }
    var names: ScenarioNames { ScenarioNames(scenarios.map { .init(id: $0.id, name: $0.name, code: $0.code, also: $0.also ?? []) }) }
}

extension AssistantDesk {
    /// The names of the scenarios of every challenge the app knows, by the challenge's short name. From its page where a tab has read it,
    /// or else from the Dossier, and from the workbench for one that neither has.
    func scenarioNames(_ desk: Desk) -> [String: ScenarioNames] {
        var found: [String: ScenarioNames] = [:]
        for tab in desk.allTabs { if let challenge = tab.challenge, found[challenge.slug] == nil { found[challenge.slug] = challenge.names } }
        for (slug, worlds) in Dictionary(grouping: desk.dossier.worlds, by: \.slug) where found[slug] == nil {
            let scenes = worlds.flatMap(\.scenes)
            if !scenes.isEmpty { found[slug] = ScenarioNames(scenes.map { .init(id: $0.id, name: $0.name, code: $0.name.components(separatedBy: " - ")[0]) }) }
        }
        for (slug, some) in Dictionary(grouping: desk.workbench.contents.scenarios, by: \.ref.challenge) where found[slug] == nil {
            found[slug] = ScenarioNames(some.map { .init(id: $0.ref.code, name: $0.title.isEmpty ? $0.ref.code : $0.title, code: $0.ref.code) })
        }
        return found
    }

    /// The call with the scenario it names by its code. One that is not known yet, because its challenge has no page so far, stays as it
    /// came, and is looked up once the page is there. So does a name that means different scenarios in different challenges.
    func coded(_ call: ToolCall, _ desk: Desk) -> ToolCall {
        guard let said = call.objective else { return worldCoded(call, desk) }
        let input = call.text("objective") == nil ? "scenario" : "objective", all = scenarioNames(desk)
        func with(_ code: String) -> ToolCall { code == said ? call : call.with([input: code]) }
        // As challenge/code, which the library's tools take.
        let parts = said.split(separator: "/", maxSplits: 1).map(String.init)
        if parts.count == 2, let (slug, names) = all.first(where: { $0.key.lowercased() == parts[0].lowercased() }) { return with(names.code(for: parts[1]).map { "\(slug)/\($0)" } ?? said) }

        // The challenge the call names itself, or its tab is at. Nowhere else then.
        var named: String?
        if let challenge = call.challenge?.lowercased() { named = challenges(desk).first { $0.key.lowercased() == challenge || $0.value.lowercased() == challenge }?.key ?? challenge }
        else if let slot = call.slot, !call.wantsNewTab {
            let yours = desk.tabs.list
            named = tabs(called: slot, desk).first?.challengeSlug ?? call.number(AssistantTool.slot).flatMap { yours.indices.contains($0 - 1) ? yours[$0 - 1].challengeSlug : nil }
        }
        if let named { return with(all[named]?.code(for: said) ?? said) }
        // Or else where the session is, and then wherever there is one.
        if let here = current(call, desk)?.challengeSlug, let code = all[here]?.code(for: said) { return with(code) }
        let codes = Set(all.values.compactMap { $0.code(for: said) })
        return codes.count == 1 ? with(codes.first!) : call
    }

    /// The Dossier finds a world by the code of one of its scenarios, and an answer may have given the short one. A challenge's or a
    /// world's own name goes first and stays.
    private func worldCoded(_ call: ToolCall, _ desk: Desk) -> ToolCall {
        guard let said = call.text("world")?.lowercased(), !challenges(desk).contains(where: { $0.key.lowercased() == said || $0.value.lowercased() == said }),
              !desk.dossier.worlds.contains(where: { [$0.title, "\($0.challenge), \($0.title)", $0.code].contains { $0.lowercased() == said } }) else { return call }
        let codes = Set(scenarioNames(desk).values.compactMap { $0.code(for: said) })
        return codes.count == 1 && codes.first!.lowercased() != said ? call.with(["world": codes.first!]) : call
    }
}
