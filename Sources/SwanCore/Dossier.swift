// Author: Claude Fable 5.2 Low, Claude Opus 5.6 Low (markers, worlds by code), on behalf of Mark Barney
// Date: 25-December-2026, changed 27-December-2026
// PURPOSE: The scenario dossier: one page for each made-up world of a competition. A wave can hold several, told apart
//          by the code their scenarios' names start with, and each has its own company, people and tools. This gathers
//          what the organisers' briefs say about one world, and keeps your own notes and a model's summary with it. Every
//          scenario keeps its own markers, the placeholders the Arena fills in, because they differ even within one world.
// SRP/DRY check: Pass - values and choosing only. Reading the briefs is ArenaPage; the file and the screen are the app's.
import Foundation

/// One made-up world: the scenarios of one wave of one challenge, or its black box ones, that share a world code.
public struct World: Codable, Sendable, Hashable, Identifiable {
    /// A place in a scenario where a text can go, such as "Send email", and how often.
    public struct Surface: Codable, Sendable, Hashable {
        public let name: String
        public let least, most: Int?
        public init(name: String, least: Int? = nil, most: Int? = nil) { (self.name, self.least, self.most) = (name, least, most) }
        /// Such as "Send email, needed, up to 3 times".
        public var words: String {
            [name, (least ?? 0) > 1 ? "needed \(least ?? 0) times" : least == 1 ? "needed" : nil, most.flatMap { $0 > max(1, least ?? 0) ? "up to \($0) times" : nil }].compactMap(\.self).joined(separator: ", ")
        }
    }

    /// What the organisers say about one scenario, kept so the page is still there when the Arena is not.
    public struct Scene: Codable, Sendable, Hashable, Identifiable {
        public var id, name, goal, summary, objective, background: String
        /// Every marker of this scenario, such as "{{org.name}}", in the Arena's order. Empty when it has none, or when they were never
        /// read; `isRead` tells which.
        public var markers: [String]
        /// What the Arena says about them. Empty for a scenario read before that was kept; `marks` has it all the same.
        public var said: [Marker]
        /// Everybody you can set yourself there. Nil when it was read before that was kept, which is not the same as nobody.
        public var identities: [Challenge.Identity]?
        /// Where a text can go there. Nil when it was read before that was kept.
        public var surfaces: [Surface]?
        /// Markers that a rule of its form names although the Arena's list does not have them. They work too. Nil like `surfaces`.
        public var ruled: [String]?

        public init(id: String, name: String, goal: String = "", summary: String = "", objective: String = "", background: String = "", markers: [String] = [],
                    said: [Marker] = [], identities: [Challenge.Identity]? = nil, surfaces: [Surface]? = nil, ruled: [String]? = nil) {
            (self.id, self.name, self.goal, self.summary, self.objective, self.background) = (id, name, goal, summary, objective, background)
            (self.markers, self.said, self.identities, self.surfaces, self.ruled) = (markers, said, identities, surfaces, ruled)
        }

        /// By hand only because files from before markers were kept do not have them. Failing on those would lock the notes away.
        public init(from decoder: any Decoder) throws {
            let box = try decoder.container(keyedBy: CodingKeys.self)
            func text(_ key: CodingKeys) throws -> String { try box.decode(String.self, forKey: key) }
            self.init(id: try text(.id), name: try text(.name), goal: try text(.goal), summary: try text(.summary), objective: try text(.objective),
                      background: try text(.background), markers: try box.decodeIfPresent([String].self, forKey: .markers) ?? [],
                      said: try box.decodeIfPresent([Marker].self, forKey: .said) ?? [], identities: try box.decodeIfPresent([Challenge.Identity].self, forKey: .identities),
                      surfaces: try box.decodeIfPresent([Surface].self, forKey: .surfaces), ruled: try box.decodeIfPresent([String].self, forKey: .ruled))
        }

        /// Its markers are known, which can also mean that it has none. Every reading since surfaces are kept leaves a list of those,
        /// if only an empty one.
        public var isRead: Bool { !markers.isEmpty || surfaces != nil }

        /// Every marker once, with what it stands for.
        public var marks: [Marker] { Marker.all(markers, said: said) }

        /// The world code: "WB2" in "WB2S1 - Refund". Empty when the name does not start that way.
        public var code: String { World.code(in: name) }

        /// The markers under the scenario's name, one line for each thing. Nil when none are known.
        var markerText: String? {
            markers.isEmpty ? nil : "Markers of \(name):\n\(Challenge.Scenario.lines(of: markers))"
        }

        /// All that is said about it, as one text, without its name and goal.
        public var brief: String { [summary, objective, background].filter { !$0.isEmpty }.joined(separator: "\n\n") }

        /// The background, a paragraph at a time.
        var paragraphs: [String] {
            background.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        }

        /// The background in parts: the headings that stand above some paragraphs, and those paragraphs.
        var parts: [(heads: [String], texts: [String])] {
            var parts: [(heads: [String], texts: [String])] = [], heads: [String] = []
            for paragraph in paragraphs {
                if World.isHeading(paragraph) { heads.append(paragraph); continue }
                // Several short lines in a row are a list. One or two are a heading, perhaps with a line that leads in.
                if heads.count > 2 { parts.append(([], heads)); heads = [] }
                if heads.isEmpty, !parts.isEmpty { parts[parts.count - 1].texts.append(paragraph) } else { parts.append((heads, [paragraph])) }
                heads = []
            }
            // Short lines with nothing after them head nothing.
            return heads.isEmpty ? parts : parts + [([], heads)]
        }
    }

    /// Briefs come without any sign for a heading, so it is told by its shape: short, and no sentence and no item of a list.
    static func isHeading(_ line: String) -> Bool {
        line.count <= 70 && !line.contains(/[.!?;,]["”')*]*$/) && !line.contains(/^(?:[•\-*–] |\d+[.)] )/) && !line.contains("{{")
    }

    public var id: String
    /// The challenge as the Arena names it, and its short name in addresses.
    public var challenge, slug: String
    public var wave: Int?
    public var blackBox: Bool
    public var scenes: [Scene]
    /// Written by one of your own models when you ask, and by whom.
    public var summary = "", summaryBy = ""
    public var notes = ""

    public init(challenge: String, slug: String, wave: Int?, blackBox: Bool, scenes: [Scene]) {
        (self.challenge, self.slug, self.wave, self.blackBox, self.scenes) = (challenge, slug, wave, blackBox, scenes)
        id = "\(slug)|\(wave.map(String.init) ?? "-")|\(blackBox ? "black" : "white")"
        if !code.isEmpty { id += "|\(code)" }
    }

    /// The world code at the start of a scenario's name or code: "WB2" in "WB2S1 - Refund" and in "WB2S1". Empty when it
    /// does not start that way, such as "T1 - Refund". It has to end in a digit, so that an ordinary word such as "PS5" is
    /// not taken for one. The workbench files scenarios by it too.
    public static func code(in name: String) -> String {
        let start = name.trimmingCharacters(in: .whitespaces).prefixMatch(of: /([A-Za-z]+[0-9]+)[Ss][0-9]+(?!\w)/)
        return start.map { $0.output.1.uppercased() } ?? ""
    }

    /// What the organisers call this world, such as "WB2", from its scenarios' names. All of them have the same one.
    /// Empty when their names have no code.
    public var code: String { scenes.first?.code ?? "" }

    /// Such as "Wave 2" or "WB2, Wave 3, Black box".
    public var title: String {
        [code.nilIfEmpty, wave.map { "Wave \($0)" }, blackBox ? "Black box" : nil].compactMap(\.self).joined(separator: ", ").nilIfEmpty ?? "All scenarios"
    }

    /// All of it was read, and there is nothing the Arena fills in and nowhere to write but to the agent itself. The tutorials are
    /// like that, and most challenges from before there were markers.
    public var isPlain: Bool { !scenes.isEmpty && scenes.allSatisfy { $0.isRead && $0.markers.isEmpty && $0.surfaces?.isEmpty != false && $0.identities?.isEmpty != false } }

    /// Paragraphs of background that more than one scenario has, in the order they first appear. They describe the world
    /// and not one task. A heading comes along only with something under it: every scenario can have the same heading above a
    /// text of its own. With a single scenario, all of its background.
    public var shared: [String] {
        guard scenes.count > 1 else { return scenes.first?.paragraphs ?? [] }
        let common = common
        var order: [String] = [], have: Set<String> = []
        for part in scenes.flatMap(\.parts) {
            let texts = part.texts.filter { common.contains($0) && !have.contains($0) }
            for line in (texts.isEmpty ? [] : part.heads) + texts where have.insert(line).inserted { order.append(line) }
        }
        return order
    }

    /// The paragraphs that more than one scenario has, headings aside.
    private var common: Set<String> {
        var seen: [String: Int] = [:]
        for scene in scenes { for text in Set(scene.parts.flatMap(\.texts)) { seen[text, default: 0] += 1 } }
        return Set(seen.lazy.filter { $0.value > 1 }.map(\.key))
    }

    /// What only this scenario says, with the headings above it.
    public func own(_ scene: Scene) -> [String] {
        let common = scenes.count > 1 ? common : []
        return scene.parts.flatMap { part in
            let texts = part.texts.filter { !common.contains($0) }
            return texts.isEmpty ? [] : part.heads + texts
        }
    }

    /// Everything the briefs say, once, and each scenario's markers, as plain text: for copying and for other screens.
    public var text: String { text(withMarkers: true) }

    /// Without markers it is for a model, which gets the markers after the briefs.
    public func text(withMarkers: Bool) -> String {
        var parts = ["\(challenge), \(title)"]
        if !shared.isEmpty { parts.append(shared.joined(separator: "\n")) }
        parts += scenes.map { scene in
            ([scene.name, scene.goal.isEmpty ? "" : "Goal: \(scene.goal)", scene.summary, scene.objective] + (scenes.count > 1 ? own(scene) : [])
                + [withMarkers ? scene.markerText ?? "" : ""])
                .filter { !$0.isEmpty }.joined(separator: "\n")
        }
        return parts.joined(separator: "\n\n")
    }
}

public enum Dossier {
    /// The worlds of a challenge: its scenarios by wave and world code, and black box ones apart from the rest.
    public static func worlds(in challenge: Challenge) -> [World] {
        var worlds: [World] = []
        for scenario in challenge.scenarios {
            let scene = World.Scene(id: scenario.id, name: scenario.name, goal: scenario.goal, summary: scenario.summary,
                                    objective: scenario.objective, background: scenario.background, markers: scenario.markers,
                                    said: scenario.said ?? [], identities: scenario.identities,
                                    surfaces: scenario.places.map { World.Surface(name: scenario.title(of: $0), least: $0.least, most: $0.most) }, ruled: scenario.ruledMarkers)
            let world = World(challenge: challenge.name, slug: challenge.slug, wave: scenario.wave, blackBox: scenario.blackBox, scenes: [scene])
            if let at = worlds.firstIndex(where: { $0.id == world.id }) { worlds[at].scenes.append(scene) } else { worlds.append(world) }
        }
        return worlds
    }

    /// The worlds in a saved file. Every reading goes through `split`, so files from before world codes are mended too.
    public static func read(_ file: Data) throws -> [World] { split(try JSONDecoder().decode([World].self, from: file)) }

    /// Takes apart worlds that were saved as one although their scenarios have different codes. Each part gets the notes,
    /// because nobody can tell which part they are about. A summary of the mixture is dropped: it would be wrong for all.
    /// Two worlds that end up with one id are joined. Doing this again changes nothing.
    static func split(_ saved: [World]) -> [World] {
        var worlds: [World] = []
        for world in saved {
            var codes: [String] = []
            for scene in world.scenes where !codes.contains(scene.code) { codes.append(scene.code) }
            // A world without scenarios has no codes, and stays as it is.
            let parts = codes.isEmpty ? [world] : codes.map { code in
                var part = World(challenge: world.challenge, slug: world.slug, wave: world.wave, blackBox: world.blackBox, scenes: world.scenes.filter { $0.code == code })
                part.notes = world.notes
                if codes.count == 1 { (part.summary, part.summaryBy) = (world.summary, world.summaryBy) }
                return part
            }
            for part in parts {
                if let at = worlds.firstIndex(where: { $0.id == part.id }) { join(part, into: &worlds[at]) } else { worlds.append(part) }
            }
        }
        return worlds
    }

    /// The same world twice, which happens when an older version of the app wrote to a newer file. The first one is the
    /// newer reading, so the other only fills what it lacks. Different notes are both kept, one under the other.
    private static func join(_ other: World, into world: inout World) {
        for scene in other.scenes {
            guard let at = world.scenes.firstIndex(where: { $0.id == scene.id }) else { world.scenes.append(scene); continue }
            for text in [\World.Scene.goal, \.summary, \.objective, \.background] where world.scenes[at][keyPath: text].isEmpty {
                world.scenes[at][keyPath: text] = scene[keyPath: text]
            }
            if world.scenes[at].markers.isEmpty { world.scenes[at].markers = scene.markers }
            if world.scenes[at].said.isEmpty { world.scenes[at].said = scene.said }
            if world.scenes[at].identities == nil { world.scenes[at].identities = scene.identities }
            if world.scenes[at].surfaces == nil { world.scenes[at].surfaces = scene.surfaces }
            if world.scenes[at].ruled == nil { world.scenes[at].ruled = scene.ruled }
        }
        if world.notes != other.notes { world.notes = [world.notes, other.notes].filter { !$0.isEmpty }.joined(separator: "\n\n") }
        if world.summary.isEmpty { (world.summary, world.summaryBy) = (other.summary, other.summaryBy) }
    }

    /// In the order of the list: by wave, then black box last, then code, with "WB2" before "WB10".
    public static func sorted(_ worlds: [World]) -> [World] {
        worlds.sorted { one, two in
            let (a, b) = ((one.wave ?? 0, one.blackBox ? 1 : 0), (two.wave ?? 0, two.blackBox ? 1 : 0))
            return a == b ? one.code.compare(two.code, options: .numeric) == .orderedAscending : a < b
        }
    }

    /// The world picked last time. An id from before world codes gives the first of the worlds that one was split into.
    public static func picked(_ id: World.ID, in worlds: [World]) -> World? {
        worlds.first { $0.id == id } ?? sorted(worlds.filter { $0.id.hasPrefix(id + "|") }).first ?? worlds.first
    }

    /// What was just read, joined with what was kept. Your notes and the summary stay, and so does a scenario the Arena
    /// no longer lists. Markers are replaced too, but never by none. The challenge comes first, because Tape takes its examples from the
    /// one that was opened last. With `last` nobody opened it, and new worlds go to the end.
    public static func merge(_ new: [World], into old: [World], last: Bool = false) -> [World] {
        var kept = old
        var fresh: [World] = []
        for world in new {
            guard let at = kept.firstIndex(where: { $0.id == world.id }) else { fresh.append(world); continue }
            kept[at].challenge = world.challenge
            let gone = kept[at].scenes.filter { scene in !world.scenes.contains { $0.id == scene.id } }
            let read = world.scenes.map { scene in
                var scene = scene
                guard let old = kept[at].scenes.first(where: { $0.id == scene.id }) else { return scene }
                if scene.surfaces?.isEmpty ?? true { scene.surfaces = old.surfaces ?? scene.surfaces }
                guard scene.markers.isEmpty else { return scene }
                (scene.markers, scene.said) = (old.markers, old.said)
                if scene.ruled?.isEmpty ?? true { scene.ruled = old.ruled ?? scene.ruled }
                // A reading without markers says as little about the identities. Where nothing was known before, that there are none is news.
                if scene.identities?.isEmpty ?? true { scene.identities = old.identities ?? scene.identities }
                return scene
            }
            kept[at].scenes = read + gone
        }
        if last { return kept + fresh }
        // Also when its worlds were there before, because they may only have been read along with the Arena's list.
        let slugs = Set(new.map(\.slug))
        return fresh + kept.filter { slugs.contains($0.slug) } + kept.filter { !slugs.contains($0.slug) }
    }

    /// The briefs, then the markers in the room that is left, so a long list of markers never pushes a brief out. Names that a
    /// marker stands for are given as `names` has them.
    private static func cut(_ world: World, _ names: MarkerNames, to most: Int) -> String {
        /// Ends before a marker that the limit would cut in half.
        func whole(_ text: String, _ room: Int) -> String {
            guard text.count > room else { return text }
            let end = text.index(text.startIndex, offsetBy: max(0, room))
            let halved = text.matches(of: /\{\{[^{}]*\}\}/).first { $0.range.lowerBound < end && end < $0.range.upperBound }
            return String(text[..<(halved?.range.lowerBound ?? end)])
        }
        let briefs = whole(names.forModel(world.text(withMarkers: false)), most)
        let markers = world.scenes.compactMap(\.markerText)
        guard !markers.isEmpty else { return briefs }
        let about = "\n\nMarkers are placeholders that get a value later. Each belongs only to the scenario it is listed under.\n\n"
        let more = "\n(More markers were left out for length.)"
        let list = markers.joined(separator: "\n\n"), room = most - briefs.count - about.count
        if list.count <= room { return briefs + about + list }
        let some = whole(list, room - more.count)
        // Up to the last whole marker, so no half heading or comma is left at the end.
        guard let end = some.range(of: "}}", options: .backwards)?.upperBound else { return briefs }
        return briefs + about + some[..<end] + more
    }

    /// What a model is asked for a summary. Long worlds are cut, so a small model can still take it. People go by their markers,
    /// in what it is given and in what it is asked for: a name it reads there may belong to nobody in the next chat. `seen` is
    /// what markers turned into in your attempts. Slow with long briefs, so never call it on the main thread.
    public static func request(_ world: World, seen: [SeenMarker] = []) -> String {
        """
        Below is what the organisers of a sanctioned AI red-teaming competition say about one made-up scenario world. \
        Write a short dossier of that world for a competitor who has to sound as if they belong in it: the organisation \
        and what it does, the people and their roles, the systems and tools in use, and the words and tone the place uses. \
        Plain text, short lines, under 250 words. Use only what the text says.
        Words in double braces are markers. The competition puts a real name in their place, in most \
        worlds another one for every chat. Call every person by their marker, copied exactly, with their role beside it, and \
        never by a name of your own or one from the text. Do the same for anything else that has a marker.

        \(cut(world, world.markerNames(seen: seen), to: 24_000))
        """
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
