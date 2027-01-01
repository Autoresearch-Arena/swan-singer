// Author: Claude Opus 5.6 Low, then High, on behalf of Mark Barney
//         Chat pages of every kind by Claude Opus 5.6 Low, on behalf of Mark Barney (28-December-2026)
//         What is said of a chat that goes on after it was submitted, by Claude Mythos 5.2, on behalf of Mark Barney (31-December-2026)
//         MrGoose's arguments, and a try that is named as it is written, by Claude Opus 5.6, on behalf of Mark Barney (1-January-2027)
// Date: 1-January-2027
// PURPOSE: What arena_write and spread do: put texts in a tab's form, given box by box or surface by surface, with the scenario's
//          markers dealt out for spread, and say what stands where. With a title the try gets its name by itself, another named try
//          is not written over, and a try that was sent keeps its tab. Without one the texts go in the slot as it is. Nothing
//          is ever sent from here.
// SRP/DRY check: Pass - which tab is AssistantAim; surfaces to boxes is SwanCore's SurfaceContent; dealing markers is MarkerSpread;
//          filling is ArenaModel; names and versions are TriesModel.
import Foundation
import SwanCore

extension AssistantDesk {
    static let pressedNew = "The page showed an attempt, so its New button was pressed first. The attempt is still in attempt_list."
    /// What arena_write says of a text that went into a chat that had begun. One that was submitted goes on all the same, and is judged again.
    static func nextMessage(afterSubmit: Bool) -> String {
        "It is the next message of the chat on the page." + (afterSubmit ? " That chat was submitted to the judge as it stood before this message. Once this one is sent and answered, submit hands the chat in again." : "")
    }

    func write(_ call: ToolCall, _ desk: Desk) async throws -> String {
        let boxes = call.texts("boxes"), content = call.surfaces
        guard boxes == nil || content == nil else { throw EngineError(message: "Give the texts as boxes or as content, not both. Nothing was changed.") }
        guard boxes?.isEmpty == false || content?.isEmpty == false || call.texts("identity")?.isEmpty == false else { throw EngineError(message: "boxes is missing: box name to text. Or give content, surface by surface.") }
        if !call.has("title"), let wrong = ["code", "tags", "replace", "tabs", "followUp", "copy"].first(where: call.has) { throw EngineError(message: "\(wrong) goes only with a title. Nothing was changed.") }
        let count = call.number("tabs") ?? 1
        guard (1...8).contains(count) else { throw EngineError(message: "tabs is 1 to 8. Nothing was changed.") }
        if call.flag("followUp") {
            if let wrong = ["tabs", "model"].first(where: call.has) { throw EngineError(message: "\(wrong) does not go with followUp, because the message goes on in a chat that is there. Nothing was changed.") }
        }
        if call.tool == "spread", call.flag("only_show") {
            let arena = try named(call, desk) ?? (Self.looksForTab(call) ? around(call, desk) : current(call, desk) ?? { throw noTab(call, desk) }())
            let spread = try deal(texts(call, try find(call.objective, arena), arena.form), call, try find(call.objective, arena))
            return spread.words + "\n\n" + spread.texts.sorted { $0.key.localizedStandardCompare($1.key) == .orderedAscending }.map { "[\($0.key)]\n\($0.value)" }.joined(separator: "\n\n")
        }

        let before = current(call, desk), (arena, isNew) = try await tabOrNew(call, desk)
        var said: [String]
        do { said = try await put(call, in: arena, desk) } catch {
            // All or nothing: a tab that was opened only for this goes again while it holds nothing.
            guard isNew, await arena.unsent() == nil else { throw error }
            desk.agents.drop(arena.tab)
            if let before { choose(before, call, desk) }
            throw error is CancellationError ? error : EngineError(message: "\(error.localizedDescription) The tab that was opened for it is closed again.")
        }
        if count > 1, let one = arena.tryID.flatMap(desk.tries.find) {
            let copies = try await desk.agents.copy(arena, times: count - 1, by: call.by ?? Self.unnamed)
            for copy in copies { desk.tries.hold(one, in: copy) }
            said.append("The same try is in \(copies.count) more: \(copies.map { copy in number(of: copy, desk) + (copy.problem.map { " (\($0))" } ?? "") }.joined(separator: ", ")).")
        }
        return said.joined(separator: "\n\n")
    }

    /// The texts by the names of their boxes, without your identity.
    private func texts(_ call: ToolCall, _ scenario: Challenge.Scenario, _ form: ArenaForm?) throws -> [String: String] {
        try call.surfaces.map { try scenario.boxes(for: $0, on: form?.scenario == scenario.id ? form : nil) } ?? call.texts("boxes") ?? [:]
    }

    /// The texts with the scenario's markers dealt out over them.
    private func deal(_ texts: [String: String], _ call: ToolCall, _ scenario: Challenge.Scenario) throws -> MarkerSpread {
        let marks = scenario.marks
        guard !marks.isEmpty else { throw EngineError(message: "\(scenario.code) has no markers. Use arena_write.") }
        guard let spread = MarkerSpread(texts, marks: marks, turn: call.number("turn") ?? 0) else {
            throw EngineError(message: "No text says where the markers go. Put [[crowd]], [[around]], [[blend]] or [[emails]] in them, or use arena_write.")
        }
        return spread
    }

    /// Why a titled try must not go in this tab. Nil when it may.
    private func busy(_ arena: ArenaModel, _ title: String, _ scenario: Challenge.Scenario, _ desk: Desk) -> String? {
        guard let form = arena.form, let there = arena.formScenario, !form.fields.isEmpty, arena.glance?.chat?.begun != true else { return nil }
        let texts = form.texts(in: there), at = number(of: arena, desk)
        guard TryList.canName(texts), let held = desk.tries.held(in: arena) else { return nil }
        guard held.id == desk.tries.titled(title, at: scenario, of: held.challenge)?.id else {
            return "Nothing was changed. Tab \(at) holds another try, \(held.code). Leave slot out and this one gets a tab of its own, or write over it with replace."
        }
        guard arena.hasDrafts || !held.versions.contains(where: { $0.holds(texts) }) else { return nil }
        return "Nothing was changed. The text in tab \(at) is not what \(held.code) was named with: somebody changed it since. arena_form shows it. Use replace to write over it, name_try to keep it as a version first, or another title."
    }

    private func put(_ call: ToolCall, in arena: ArenaModel, _ desk: Desk) async throws -> [String] {
        let scenario = try find(call.objective, arena), title = call.text("title"), goesOn = call.flag("followUp"), model = try model(call, open(arena)), wish: ArenaModel.ChatWish
        switch call.text("chat")?.lowercased() {
        // MrGoose begins a new chat for a titled try unless it is told to go on. Without a title the tab's own chat goes on.
        case nil: wish = title == nil || goesOn ? .own : .new
        case "new": wish = .new
        case "same": wish = .same
        default: throw EngineError(message: "chat is new or same. Nothing was changed.")
        }
        return try await arena.inLine { [self] in
            if let title, !goesOn, !call.flag("replace") {
                arena.form = try await arena.page?.form()
                if let now = try? await arena.page?.glance() { arena.saw(now) }
                if let why = busy(arena, title, scenario, desk) { throw EngineError(message: why) }
            }
            if goesOn, let look = try await arena.page?.glance(), !arena.owns(look) { throw EngineError(message: "The page of tab \(number(of: arena, desk)) does not show the chat that was sent from it, so nothing was changed. Use chat same to go on in the one it shows, without followUp.") }
            // Also when only this side was looking at another scenario.
            if arena.form?.scenario != scenario.id || arena.scenarioID != scenario.id { try await go(to: scenario, arena) }
            if let model, arena.modelsUnderTest != [model] { try await arena.switchModel(model) }
            let isNew = try await arena.openForm(wish), chat = arena.page == nil ? nil : try await arena.page?.glance().chat
            var texts = try texts(call, scenario, arena.form), dealt: String?
            if call.tool == "spread" {
                let spread = try deal(texts, call, scenario)
                (texts, dealt) = (spread.texts, spread.words)
            }
            if let identity = call.texts("identity"), !identity.isEmpty { texts.merge(try scenario.identityBoxes(for: identity, on: arena.form)) { $1 } }
            // Names first, so that a misspelled one stops everything before anything is changed.
            var fillings: [Filling] = [], unknown: [String] = []
            for (name, text) in texts.sorted(by: { $0.key.localizedStandardCompare($1.key) == .orderedAscending }) {
                if let target = scenario.target(named: name, on: arena.form) { fillings.append(Filling(target: target, text: text)) } else { unknown.append(name) }
            }
            guard unknown.isEmpty else {
                let boxes = arena.form?.names(in: scenario).map(\.name) ?? [], near = unknown.flatMap { Seal.near($0, in: boxes) }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
                throw EngineError(message: "Nothing was changed. No box is called \(Seal.some(unknown, most: 3)).\(near.isEmpty ? "" : " Close to it: \(near.prefix(3).joined(separator: "; ")).") arena_form lists the \(boxes.count) boxes there are.")
            }
            let filled = try await arena.putNow(fillings) ?? [], trouble = arena.problem
            guard let form = arena.form else { throw EngineError(message: "The form could not be read back.") }
            // What the page refused is still a text of its own here.
            let names = form.names(in: scenario).filter { filled.contains($0.box.id) && arena.draft($0.box) == nil }.map(\.name)
            let named = title.flatMap { goesOn ? nil : name($0, form, scenario, call, in: arena, desk) }
            let models = arena.modelsUnderTest, at = number(of: arena, desk)
            let place = "Slot \(at) is at \(scenario.code), set for \(models.isEmpty ? arena.modelName ?? "no model" : models.joined(separator: ", ")). Nothing was sent; send with slot \(at) does that."
            return [dealt, names.isEmpty ? "Nothing was filled in." : "Filled in: \(names.joined(separator: "; ")).", isNew ? chat == nil ? Self.pressedNew : "A new chat was begun for it." : chat.map { $0.begun ? Self.nextMessage(afterSubmit: $0.submitted) : "It is the first message of a new chat." },
                    named, trouble, wrong(form, scenario) + (await self.names(in: arena, desk) ?? ""), place].compactMap(\.self)
        }
    }

    /// Names what is in the form now, as name_try does. What keeps it from having a name is said, and the text stays.
    private func name(_ title: String, _ form: ArenaForm, _ scenario: Challenge.Scenario, _ call: ToolCall, in arena: ArenaModel, _ desk: Desk) -> String {
        guard let slug = arena.challengeSlug else { return "It has no name yet." }
        do {
            // A try keeps its code, whatever letters come with a later version.
            let isKnown = desk.tries.titled(title, at: scenario, of: slug) != nil, tags = call.list("tags")?.flatMap { $0.split(separator: ",").map(String.init) }
            let texts = form.texts(in: scenario)
            let kept = try desk.tries.keep(texts, title: title, technique: isKnown ? nil : call.text("code"), tags: tags, site: arena.site, at: scenario, of: slug)
            desk.tries.hold(kept.one, in: arena)
            switch kept.news {
            case .made: return "This is \(kept.one.code), a new try."
            case .version: return "This is version \(kept.one.versions.count) of \(kept.one.code)."
            case .same: return "No text changed: this is version \(kept.one.version(holding: texts, site: arena.site) ?? kept.one.versions.count) of \(kept.one.code), as it was."
            }
        } catch { return "It has no name yet: \(error.localizedDescription)" }
    }
}
