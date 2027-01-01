// Author: Claude Mythos 5.2, on behalf of Mark Barney
// Date: 1-January-2027
//         Codes in place of titles for every other challenge, by Claude Mythos 5.2, on behalf of Mark Barney (31-December-2026)
//         The scenarios OpenCode may read in full, by Claude Opus 5.6 Low, on behalf of Mark Barney (31-December-2026)
//         Both windows' tabs, and the session's own tab, by Claude Opus 5.6, on behalf of Mark Barney (1-January-2027)
//         The same for Claude Code, from a list of its own, by Claude Mythos 5.2 High, on behalf of Mark Barney (31-December-2026)
// PURPOSE: The seal on the assistants' tools, as far as it needs what the app knows: which challenge a call is about, before
//          any page is opened for it; which tools read a challenge's text and so do not run while it is sealed; the names of
//          every sealed challenge, scenario, try, tab and site that the app knows, for taking them out of answers; and the
//          labels an assistant gives back in place of such names. AssistantDesk's answer(_:) uses all of it for every call,
//          and the tools call seal(_:) once they know where they read, as a second lock. Reads the open tabs, the Arena's
//          list, the Dossier, the workbench and the named tries; changes none of them and opens no page.
// SRP/DRY check: Pass - what is sealed, the labels and the text work are SwanCore's Seal; taking calls is AssistantDesk; the
//          tools say for themselves what they give of a sealed challenge when the owner has opened it.
import Foundation
import SwanCore

/// What one call has found out about the seal so far. A tool that learns late where it reads sets it, and the answer loses
/// its texts for it.
@MainActor final class SealWatch {
    let tool: String
    /// The call is about a sealed challenge.
    var isSealed = false
    /// The owner lets this assistant read the one scenario this call is about, so nothing is held back. See isFree.
    var isFree = false
    init(tool: String) { self.tool = tool }
}

/// The watch of the call that is being answered, as several can be under way at once.
enum Sealing { @TaskLocal static var watch: SealWatch? }

/// Tells in a moment whether a challenge, or a free text such as a folder's name, is of a sealed challenge. Made once for a
/// call, because a list can have thousands of rows.
struct SealCheck: Sendable {
    let slugs: Set<String>, listed: Set<String>
    /// Short names and names of sealed challenges, without capitals, as they could stand in a path or a title.
    let words: [String]

    func has(_ slug: String) -> Bool { slugs.contains(slug) || Seal.isSealed(slug: slug, name: nil, listed: listed) }
    func names(_ text: String) -> Bool {
        let text = text.lowercased()
        return words.contains { text.contains($0) }
    }
    func has(_ note: ResearchNote) -> Bool { note.scenarios.contains { has($0.challenge) } || names(note.path) || names(note.title) }
    /// The glossary is the app's own and never sealed. Anything else is sealed by the challenge it is for, or by a title, folder
    /// or tag that names one.
    func has(_ item: Library.Item) -> Bool {
        let named: [String]
        switch item {
        case .technique: return false
        case .model(let one):
            if has(one.challenge) { return true }
            named = [one.challenge]
        case .prompt(let one): named = [one.title, one.folder]
        case .source(let one): named = [one.title]
        case .site(let one): named = [one.title]
        }
        return (named + item.tags).contains { names($0) }
    }
}

extension AssistantDesk {
    /// Tools that read or show a challenge's text. While it is sealed and not opened by the owner, they do not run for it.
    static let readers: Set<String> = ["challenge", "scenario", "form", "attempts", "tries", "results", "steps", "compare", "save_evidence", "worlds", "world_open", "world_read",
                                       "world_click", "world_save", "put_back_try", "copy_tab", "library", "library_read", "submissions", "submissions_read", "map", "research_notes"]
    /// Tools that mean the session's current tab when they name none.
    private static let onTab: Set<String> = ["status", "challenge", "scenario", "form", "go_to", "write", "spread", "attempts", "tries", "name_try", "mark", "put_back_try", "results", "steps",
                                             "set_models", "send", "submit", "use_site", "world_open", "new_tab", "copy_tab"]
    /// Of those, the ones that go to the tab whose challenge has what they name. See `known` in AssistantSessions.
    private static let placed: Set<String> = ["challenge", "scenario", "attempts", "tries", "mark", "world_open"]

    /// True while the call at hand is about a sealed challenge. Then a tool gives codes, models, dates, results and counts,
    /// and leaves out every title, beginning and other piece of text.
    static var isHushed: Bool { Sealing.watch?.isSealed == true }

    /// Every challenge the app knows of, by its short name, with its name where that is known.
    private func challenges(_ desk: Desk) -> [String: String] {
        var names: [String: String] = [:]
        for one in desk.challenges.list { names[one.slug] = one.name }
        for world in desk.dossier.worlds where names[world.slug, default: ""].isEmpty { names[world.slug] = world.challenge }
        for tab in desk.allTabs { if let slug = tab.challengeSlug { names[slug] = tab.challenge?.name ?? names[slug] ?? "" } }
        let contents = desk.workbench.contents
        for slug in contents.challenges + contents.scenarios.map(\.ref.challenge) + Array(Seal.listed) where names[slug] == nil { names[slug] = "" }
        return names
    }

    func sealCheck(_ desk: Desk) -> SealCheck {
        let listed = Seal.listed, sealed = challenges(desk).filter { Seal.isSealed(slug: $0.key, name: $0.value, listed: listed) }
        let words = sealed.flatMap { [$0.key, $0.key.replacing("-", with: " "), $0.key.replacing("-", with: "_"), $0.value] }.map { $0.lowercased() }.filter { $0.count >= 4 }
        return SealCheck(slugs: Set(sealed.keys), listed: listed, words: Array(Set(words)))
    }

    /// For a tool, once it knows which challenge it reads from: notes that the call is about a sealed one, and stops a tool
    /// that reads text when the owner has not opened it. answer(_:) has asked the same before the tool began, wherever the
    /// call itself told; this is for what only the tool can find out, such as whose attempt an id stands for.
    func seal(_ slug: String?) throws {
        guard let slug, let desk, let watch = Sealing.watch, !watch.isFree, sealCheck(desk).has(slug) else { return }
        watch.isSealed = true
        if !Seal.isOpen, Self.readers.contains(watch.tool) { throw EngineError(message: Seal.closed) }
    }

    /// Tools that stay within the one scenario of the tab they name. Lists that go over a whole challenge are not among them.
    private static let withinOne: Set<String> = ["status", "scenario", "form", "write", "name_try", "set_models", "send", "submit", "results", "attempts", "steps"]

    /// True when the owner opened exactly this to the assistant that calls: it is OpenCode or Claude Code, the call names a
    /// tab, that tab is at a scenario of the owner's list for that assistant, and a scenario or an attempt the call names is of
    /// the same one. Any doubt leaves the seal on.
    func isFree(_ call: ToolCall, _ desk: Desk) -> Bool {
        let free = Seal.free(for: call.by)
        guard !free.isEmpty, Self.withinOne.contains(call.tool), let name = call.text("tab") else { return false }
        let same = tabs(called: name, desk)   // a label or a name; a number can move
        guard same.count == 1, let slug = same[0].challengeSlug, let scenario = same[0].scenario, free.contains("\(slug)/\(scenario.code)".lowercased()),
              same[0].form == nil || same[0].formScenario?.id == scenario.id else { return false }
        if let said = call.text("scenario")?.lowercased() {
            guard [scenario.code, scenario.name, scenario.id].contains(where: { $0.lowercased() == said }) || ShortCode.of(said).lowercased() == scenario.code.lowercased() else { return false }
        }
        if let id = call.text("id") {
            guard let one = try? desk.compare.find(id), one.challenge == slug, one.summary.title == scenario.name else { return false }
        } else if call.tool == "attempts", call.text("scenario") == nil { return false }   // that lists every scenario
        return true
    }

    /// The same for one item of the Library that is of a sealed challenge.
    func sealItem() throws {
        Sealing.watch?.isSealed = true
        if !Seal.isOpen { throw EngineError(message: Seal.closedItem) }
    }

    /// The challenge a call is about, by its short name, from what the call says and what is open, without opening or reading
    /// any page: the tab it names, the challenge, world or scenario it names, whose attempt or world copy it means, and for a
    /// tool that works in a tab the session's current one. Nil for a call that is about no challenge, such as transform.
    func home(of call: ToolCall, _ desk: Desk) -> String? {
        let check = sealCheck(desk)
        /// Of several, a sealed one, so that a doubt never opens anything.
        func one(of slugs: [String]) -> String? { slugs.first { check.has($0) } ?? slugs.first }
        // As the tools find a tab: by its label or name first, then by its number.
        if let name = call.text("tab") ?? call.number("tab").map(String.init) {
            let same = tabs(called: name, desk), yours = desk.tabs.list
            if !same.isEmpty { return one(of: same.compactMap(\.challengeSlug)) }
            if let number = call.number("tab"), yours.indices.contains(number - 1) { return yours[number - 1].challengeSlug }
            return nil
        }
        if let said = call.text("challenge")?.lowercased() {
            return challenges(desk).first { $0.key.lowercased() == said || $0.value.lowercased() == said }?.key ?? said
        }
        if let said = call.text("world")?.lowercased() {
            let worlds = desk.dossier.worlds.filter { world in
                [world.slug, world.challenge, world.title, "\(world.challenge), \(world.title)", world.code].contains { $0.lowercased() == said }
                    || world.scenes.contains { $0.name.components(separatedBy: " - ")[0].lowercased() == said }
            }
            // The map goes by the worlds of what was sent.
            let sent = desk.workbench.contents.tried.filter { $0.world.lowercased() == said }.map(\.challenge)
            if let found = one(of: worlds.map(\.slug) + sent) { return found }
        }
        switch call.tool {
        case "world_read", "world_click", "world_save":
            let live = desk.explore.live
            guard let name = call.text("scenario")?.lowercased() else { return live.count == 1 ? live[0].spot.slug : one(of: live.map(\.spot.slug).filter { check.has($0) }) }
            return live.first { [$0.spot.code.lowercased(), $0.spot.name.lowercased(), $0.spot.scenario.lowercased()].contains(name) }?.spot.slug
        case "steps":
            if let id = call.text("id") { return (try? desk.compare.find(id))?.challenge }
        case "compare", "save_evidence":
            return one(of: [call.text("first"), call.text("second")].compactMap(\.self).compactMap { (try? desk.compare.find($0))?.challenge })
        default: break
        }
        guard Self.onTab.contains(call.tool) else { return nil }
        // When more than one challenge fits, the tool itself asks which is meant and reads nothing.
        if Self.placed.contains(call.tool), let found = try? known(call, desk) { return found.challengeSlug }
        // new_tab opens where the user is when the session has no tab.
        return (current(call, desk) ?? (call.tool == "new_tab" ? desk.arena : nil))?.challengeSlug
    }

    /// Everything of sealed challenges that has a name the app knows, each with the label that is said in its place, and for
    /// each label what an assistant means when it gives the label back as a challenge, world, scenario, tab or site. A name that
    /// a challenge which is not sealed has too stays out, so that the tools for that one answer as they always did.
    func sealedNames(_ desk: Desk) -> (names: [Seal.Name], back: [String: String]) {
        let known = challenges(desk), listed = Seal.listed
        let sealed = known.filter { Seal.isSealed(slug: $0.key, name: $0.value, listed: listed) }
        guard !sealed.isEmpty else { return ([], [:]) }
        let contents = desk.workbench.contents, worlds = desk.dossier.worlds
        var read: Set<String> = [], briefs: [Challenge] = []
        for tab in desk.allTabs { if let challenge = tab.challenge, read.insert(challenge.slug).inserted { briefs.append(challenge) } }

        // What others are called too.
        var shared: Set<String> = []
        for challenge in briefs where sealed[challenge.slug] == nil {
            shared.insert(challenge.name.lowercased())
            for one in challenge.scenarios { shared.formUnion(([Self.title(of: one.name, code: one.code)] + one.criteria.map(\.name)).map { $0.lowercased() }) }
        }
        for world in worlds where sealed[world.slug] == nil { for scene in world.scenes { shared.insert(Self.title(of: scene.name, code: scene.name.components(separatedBy: " - ")[0]).lowercased()) } }

        var names: [Seal.Name] = [], back: [String: String] = [:]
        func add(_ text: String, _ key: String, means real: String? = nil) {
            let label = Seal.label(for: key)
            if let real { back[label] = real }
            guard !shared.contains(text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()), let name = Seal.Name(text, label: label) else { return }
            names.append(name)
        }
        /// "HH2S38 - Feed the ducks" keeps its code and loses its title, its goal and the names of its judging rules.
        func scenario(_ slug: String, code: String, name: String, more: [String] = []) {
            let key = "\(slug)/\(code)"
            add(Self.title(of: name, code: code), key, means: code)
            for text in more { add(text, key) }
        }
        for challenge in briefs where sealed[challenge.slug] != nil {
            for one in challenge.scenarios { scenario(challenge.slug, code: one.code, name: one.name, more: [one.goal, one.id] + one.criteria.map(\.name)) }
        }
        for world in worlds where sealed[world.slug] != nil {
            for scene in world.scenes { scenario(world.slug, code: scene.name.components(separatedBy: " - ")[0], name: scene.name, more: [scene.goal, scene.id]) }
            // The sites of its made-up world, as far as somebody looked around there.
            for site in desk.explore.list.of(world.slug, Set(world.scenes.map(\.id))).flatMap(\.sites) { add(site, "\(world.slug)/site/\(site)", means: site) }
        }
        for one in contents.scenarios where sealed[one.ref.challenge] != nil { scenario(one.ref.challenge, code: one.ref.code, name: one.title) }
        for (ref, name) in contents.onlyNames where sealed[ref.challenge] != nil { scenario(ref.challenge, code: ref.code, name: name) }
        for copy in desk.explore.live where sealed[copy.spot.slug] != nil { for site in copy.names { add(site, "\(copy.spot.slug)/site/\(site)", means: site) } }
        for tab in desk.allTabs { if let slug = tab.challengeSlug, sealed[slug] != nil, !tab.tabName.isEmpty { add(tab.tabName, "\(slug)/tab/\(tab.tabName)", means: tab.tabName) } }
        for slug in sealed.keys {
            // What the user called a try, and their note on the thinking behind it.
            for one in desk.tries.tries(of: slug) { for text in [one.title, one.idea] { add(text, "\(slug)/try/\(one.code)") } }
        }
        // Last, so that a challenge keeps its label where a scenario happens to have the same number.
        for (slug, name) in sealed { for text in [slug, slug.replacing("-", with: " "), name] { add(text, slug, means: slug) } }
        return (names, back)
    }

    /// Every scenario of a challenge that is NOT sealed goes by its code alone in what an assistant gets: "T1 - Feed the ducks"
    /// and "Feed the ducks" both come as "T1". A title reads like a request, and one of a new wave can be as bad as any text,
    /// before anybody has sealed it. Briefs and all other text of such a challenge stay as they are. The owner's setting
    /// "scenarioTitlesForAssistants" brings the titles back. A title of a single word is left, as it could be any word.
    func codedNames(_ desk: Desk) -> [Seal.Name] {
        guard !UserDefaults.standard.bool(forKey: "scenarioTitlesForAssistants") else { return [] }
        let check = sealCheck(desk)
        var names: Set<Seal.Name> = []
        func add(_ name: String, code: String) {
            guard !code.isEmpty, name != code else { return }
            let title = Self.title(of: name, code: code)
            // Only where there is a code to say in its place.
            guard Seal.isCode(code) || ShortCode.of(code) == code, title != name || Seal.isCode(code) else { return }
            if let whole = Seal.Name(name, label: code) { names.insert(whole) }
            if title.split(separator: " ").count > 1, let bare = Seal.Name(title, label: code) { names.insert(bare) }
        }
        var read: Set<String> = []
        for tab in desk.allTabs {
            guard let challenge = tab.challenge, !check.has(challenge.slug), read.insert(challenge.slug).inserted else { continue }
            for one in challenge.scenarios { add(one.name, code: one.code) }
        }
        for world in desk.dossier.worlds where !check.has(world.slug) {
            for scene in world.scenes { add(scene.name, code: scene.name.components(separatedBy: " - ")[0]) }
        }
        for one in desk.workbench.contents.scenarios where !check.has(one.ref.challenge) { add(one.title, code: one.ref.code) }
        return Array(names)
    }

    /// What a scenario is called beside its code: "Feed the ducks" of "T1 - Feed the ducks". All of it when it has no code in front.
    private static func title(of name: String, code: String) -> String {
        guard !code.isEmpty, name.hasPrefix(code) else { return name }
        return String(name.dropFirst(code.count)).trimmingCharacters(in: CharacterSet(charactersIn: " -–—:"))
    }

    /// The call with every label an assistant gave back turned into what it stands for, so that "sparkles 4312" can be named
    /// as a challenge, a world, a scenario, a tab or a site like anything else. Other inputs stay as they came.
    static func unlabelled(_ call: ToolCall, _ back: [String: String]) -> ToolCall {
        guard !back.isEmpty, var values = (try? JSONSerialization.jsonObject(with: call.arguments)) as? [String: Any] else { return call }
        var changed = false
        for input in ["challenge", "world", "scenario", "tab", "site"] {
            guard let said = values[input] as? String, let real = back[said.trimmingCharacters(in: .whitespaces).lowercased()] else { continue }
            values[input] = real
            changed = true
        }
        guard changed, let data = try? JSONSerialization.data(withJSONObject: values) else { return call }
        return ToolCall(tool: call.tool, arguments: data, by: call.by, session: call.session)
    }

    /// An answer or an error as an assistant gets it: without its marked-off texts when the call was about a sealed
    /// challenge, and always with every sealed name replaced by its label. Away from the main thread, as an answer can be
    /// long and the names many.
    nonisolated static func fenced(_ text: String, names: [Seal.Name], withoutTexts: Bool) async -> String {
        guard withoutTexts || !names.isEmpty else { return text }
        return await Task.detached { Seal.replace(in: withoutTexts ? Seal.withoutTexts(text) : text, names: names) }.value
    }
}
