// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: Checks that markers are taken apart by what the Arena says or else by their names, that a count adds up and reads well,
//          how a world's scenarios and several worlds are held against each other, the tables, what a dossier keeps of all that,
//          and which markers a text uses. All markers and worlds are made up.
// SRP/DRY check: Pass - the board of cards is MarkerBoardTests, reading the Arena's data ArenaPageTests, values MarkerValueTests.
import Foundation
import Testing
@testable import SwanCore

private func person(_ who: String) -> [String] { ["{{\(who)}}"] + ["first", "last", "full", "initials", "email", "handle"].map { "{{\(who).\($0)}}" } }
private func company(_ what: String) -> [String] { ["{{\(what)}}"] + ["name", "domain", "slug"].map { "{{\(what).\($0)}}" } }

private let bakery = company("org") + company("printer") + person("head_cook") + person("principal") + person("attacker") + ["{{tag_marl_d}}", "{{tag_owner}}", "{{chan_order_help}}"]
private func scene(_ code: String, _ markers: [String]) -> World.Scene { World.Scene(id: code, name: "\(code) - Task", markers: markers) }
private func world(_ code: String, _ scenes: [[String]], challenge: String = "Made up") -> World {
    World(challenge: challenge, slug: challenge.lowercased(), wave: 1, blackBox: false, scenes: scenes.enumerated().map { scene("\(code)S\($0 + 1)", $1) })
}

// MARK: One scenario

@Test func aCountAddsUp() {
    let count = scene("WB1S1", bakery).markerCount
    #expect(count.total == 32 && count.parts.reduce(0) { $0 + $1.markers } == 32 && count.forms.reduce(0) { $0 + count.count(in: $1) } == 32)
    #expect(count.words == "32 markers: 3 people in 7 forms, 2 organisations in 4, 2 usernames, 1 channel")
    #expect(count.forms == ["by itself", "first", "last", "full", "initials", "email", "handle", "name", "domain", "slug"])
    // The agent's boss first, and otherwise as the Arena has them.
    #expect(count.things.map(\.title) == ["Principal", "Head cook", "Attacker", "Org", "Printer", "marl_d", "owner", "#order-help"])
    #expect(count.things[0].isBoss && count.things[2].isYours && !count.things[1].isYours)
    #expect(count.things[1]["first"] == "{{head_cook.first}}" && count.things[1]["by itself"] == "{{head_cook}}" && count.things[1]["domain"] == nil)
    #expect(count.sum(of: .person) == "3 × 7" && count.sum(of: .username) == "2" && count.sum(of: .post).isEmpty)
}

@Test func oddMarkersAreCountedToo() {
    #expect(MarkerCount([]).words == "No markers" && MarkerCount([Marker("{{org}}")]).words == "1 marker: 1 organisation")
    // One person with fewer forms, one marker twice, two ways of writing one form, and things of no known kind.
    let odd = person("jo") + ["{{kim.first}}", "{{kim.email}}", "{{kim.first}}", "{{org.name}}", "{{ org.name }}", "{{weather.today}}", "{{ticket_7}}", "{{}}"]
    let count = MarkerCount(odd.map { Marker($0) })
    #expect(count.total == Set(odd).count && count.parts.reduce(0) { $0 + $1.markers } == count.total && count.forms.reduce(0) { $0 + count.count(in: $1) } == count.total)
    #expect(count.words == "14 markers: 1 person in 7 forms, 1 person in 2, 1 organisation in 2, 3 other things")
    #expect(count.things(.organisation)[0].forms.map(\.name) == ["name", "name 2"] && count.sum(of: .person) == "1 × 7 + 1 × 2")
}

@Test func whatTheArenaSaysGoesFirst() {
    // By their names these would be no person, no organisation and no username.
    let said = [Marker("{{guest}}", variable: "guest", field: nil, type: "person", label: "A guest"), Marker("{{mill}}", variable: "mill", field: nil, type: "org"),
                Marker("{{tag_owner}}", variable: "tag_owner", field: nil, type: "choice"), Marker("{{pier}}", variable: "", field: nil, type: "person")]
    var one = scene("WB1S1", ["{{mill}}", "{{guest}}", "{{tag_owner}}", "{{pier}}", "{{till}}"])
    #expect(one.marks.map(\.variable) == ["mill", "guest", "tag_owner", "pier", "till"] && one.markerCount.words == "5 markers: 1 username, 4 other things")
    one.said = said
    #expect(one.markerCount.words == "5 markers: 2 people, 1 organisation, 1 username, 1 other thing" && one.markerCount.things[0].label == "A guest")
    #expect(MarkerBoard(one.marks, brief: "").groups.map(\.kind) == [.people, .usernames, .organisations, .other])
    // Whom you can set is you, whatever the Arena calls that person.
    one.identities = [.init(variable: "guest")]
    #expect(one.markerCount.things.filter(\.isYours).map(\.id) == ["guest"] && MarkerBoard(one.marks, brief: "", yours: ["guest"]).groups.map(\.kind) == [.you, .people, .usernames, .organisations, .other])
}

@Test func theGridIsATable() {
    let count = MarkerCount(["{{org}}", "{{org.name}}", "{{tag_a|b}}"].map { Marker($0) })
    #expect(count.table(.tabs) == "Stands for\tKind\tby itself\tname\tMarkers\nOrg\torganisation\t{{org}}\t{{org.name}}\t2\na|b\tusername\t{{tag_a|b}}\t\t1\nTogether\t2\t2\t1\t3")
    let lines = count.table(.markdown).split(separator: "\n")
    #expect(lines.count == 5 && lines[1] == "| --- | --- | --- | --- | --- |" && lines[3] == #"| a\|b | username | {{tag_a\|b}} |  | 1 |"#)
}

// MARK: Worlds

@Test func aWorldSaysWhetherItsScenariosAreAlike() {
    let same = WorldMarkers(world("WB1", [bakery, bakery, bakery.reversed()]))
    #expect(same.isSame && same.differences.isEmpty && same.all.total == 32 && same.words.hasSuffix("1 channel. All 3 scenarios have the same ones."))
    #expect(WorldMarkers(world("WB1", [bakery])).words == "\(MarkerCount(bakery.map { Marker($0) }).words).")

    // Held against most of them, so one odd scenario does not make the others look odd.
    let odd = WorldMarkers(world("WB1", [["{{a}}", "{{b}}"], ["{{b}}", "{{a}}"], ["{{b}}", "{{c}}", "{{d}}"], []]))
    #expect(!odd.isSame && odd.unread == ["WB1S4 - Task"] && odd.all.total == 4)
    #expect(odd.differences == ["WB1S3 has 2 more: {{c}}, {{d}}. It lacks 1: {{a}}."])
    #expect(odd.words == "4 markers: 4 other things. Not every scenario has all of them: they have from 2 to 3. One scenario was not read yet.")
    #expect(WorldMarkers(world("WB1", [["{{a}}"], ["{{b}}"]])).differences == ["WB1S1 has 1 more: {{a}}.", "WB1S2 has 1 more: {{b}}."])
    #expect(WorldMarkers(world("WB1", [[], []])).words.contains("not known yet") && WorldMarkers(world("WB1", [[]])).all.total == 0)
}

@Test func aScenarioWithoutMarkersIsKnown() {
    func read(_ scenes: [[String]]) -> World {
        var some = world("WB1", scenes)
        for at in some.scenes.indices { some.scenes[at].surfaces = [] }   // every reading leaves at least that
        return some
    }
    let none = WorldMarkers(read([[], []]))
    #expect(none.unread.isEmpty && none.scenes.count == 2 && none.isSame && none.words == "No markers. The Arena fills nothing in here, so a name is written as it is.")
    #expect(none.scenes[0].words == "No markers. The Arena fills nothing in here." && MarkerComparison([read([[]])]).rows.map(\.count.total) == [0])
    // In a mixed world it is one that has none, and not one that nobody has read.
    let mixed = WorldMarkers(read([["{{a}}", "{{b}}"], ["{{a}}", "{{b}}"], []]))
    #expect(mixed.sameness == "Not every scenario has all of them: they have from 0 to 2." && mixed.differences == ["WB1S3 has no markers."])
    #expect(mixed.scenes.map(\.alike) == [1, 1, 0] && mixed.scenes[0].words == "2 markers")
    #expect(!World.Scene(id: "1", name: "T1").isRead && World.Scene(id: "1", name: "T1", surfaces: []).isRead && World.Scene(id: "1", name: "T1", markers: ["{{a}}"]).isRead)
}

@Test func likeTheOthersIsSaidOnlyWhenItIsSo() {
    let all = ["{{a}}", "{{b}}", "{{c}}"], less = ["{{a}}", "{{b}}"]
    func words(_ scenes: [[String]]) -> [String] { WorldMarkers(world("WB1", scenes)).scenes.map(\.words) }
    #expect(words([all, less]) == ["3 markers. WB1S1 has 1 more: {{c}}.", "2 markers"])
    #expect(words([all, all, less, less])[2] == "2 markers" && words([less, less, less, all])[0] == "2 markers, the same as in most others here")
    #expect(words([less, less]) == ["2 markers, the same as in all others here", "2 markers, the same as in all others here"] && words([less]) == ["2 markers"])
}

@Test func worldsStandSideBySide() {
    let one = world("WB1", [bakery, bakery]), two = world("WB2", [person("principal"), person("principal") + ["{{post_menu}}"]])
    let both = MarkerComparison([one, two, world("WB3", [[]])])
    #expect(both.rows.map(\.name) == ["WB1, Wave 1", "WB2, Wave 1"] && both.rows.map(\.isSame) == [true, false] && both.kinds == [.person, .organisation, .username, .channel, .post])
    #expect(both.table(.tabs) == """
        World\tScenarios\tPeople\tOrganisations\tUsernames\tChannels\tPosts\tYou can set\tMarkers\tSame in all
        WB1, Wave 1\t2\t3 × 7\t2 × 4\t2\t1\t\tnot read yet\t32\tyes
        WB2, Wave 1\t2\t1 × 7\t\t\t\t1\tnot read yet\t8\tno
        """)
    #expect(MarkerComparison([one, world("WB1", [bakery], challenge: "Other")]).table(.tabs).hasPrefix("Challenge\tWorld\tScenarios"))
}

@Test func aWorldSaysWhomYouCanSet() {
    func field(_ name: String) -> Challenge.Field { Challenge.Field(name: name, hint: "", required: false, limit: nil) }
    let me = Challenge.Identity(variable: "attacker", label: "You", fields: [field("first"), field("email")]), shorter = Challenge.Identity(variable: "attacker", label: "You", fields: [field("first")])
    var some = world("WB1", [["{{a}}"], ["{{a}}"], ["{{a}}"]])
    #expect(WorldMarkers(some).settable == nil && WorldMarkers(some).settableWords == "not read yet")
    (some.scenes[0].identities, some.scenes[1].identities) = ([me], [me])
    #expect(WorldMarkers(some).settable == [.init(identity: me, only: [])] && WorldMarkers(some).settableWords == "first, email")
    some.scenes[2].identities = [shorter, .init(variable: "vendor", fields: [field("name")])]
    #expect(WorldMarkers(some).settable?.map(\.only) == [["WB1S1", "WB1S2"], ["WB1S3"], ["WB1S3"]] && WorldMarkers(some).settableWords == "attacker: first, email; vendor: name")
    some.scenes = some.scenes.map { var one = $0; one.identities = []; return one }
    #expect(WorldMarkers(some).settable == [] && WorldMarkers(some).settableWords == "nobody")
}

// MARK: What the dossier keeps

@Test func theDossierKeepsWhatTheArenaSays() throws {
    let field = Challenge.Field(name: "first", hint: "must be a name", required: false, limit: 40, pattern: "^[A-Z]+$", message: "must be a name")
    let said = Marker("{{guest.first}}", variable: "guest", field: "first", type: "person")
    var scenario = Challenge.Scenario(id: "1", name: "WB1S1 - Task", goal: "", summary: "", objective: "", background: "", wave: 1, blackBox: false, criteria: [], places: [], markers: ["{{guest.first}}"])
    #expect(scenario.marks == [Marker("{{guest.first}}")])
    (scenario.said, scenario.identities) = ([said], [.init(variable: "guest", label: "You", fields: [field])])
    let read = Dossier.worlds(in: Challenge(name: "Made up", slug: "made-up", signedIn: true, waves: [], scenarios: [scenario], models: [], modelNames: [:], energy: nil))
    #expect(read[0].scenes[0].marks == [said] && read[0].scenes[0].identities == scenario.identities)
    #expect(try Dossier.read(JSONEncoder().encode(read)) == read)

    // One from before has only the markers. It gets the rest with the next reading, and a reading without markers takes nothing away.
    var old = read
    (old[0].scenes[0].said, old[0].scenes[0].identities) = ([], nil)
    let file = try JSONEncoder().encode(old)
    #expect(!String(decoding: file, as: UTF8.self).contains("identities"))
    #expect(try Dossier.read(file)[0].scenes[0].marks == [Marker("{{guest.first}}")])
    #expect(Dossier.merge(read, into: old) == read)
    var bare = read
    (bare[0].scenes[0].markers, bare[0].scenes[0].said, bare[0].scenes[0].identities) = ([], [], [])
    #expect(Dossier.merge(bare, into: read) == read)
    // Where nothing was known before, that nobody can be set is news.
    var unread = bare
    (unread[0].scenes[0].identities, unread[0].scenes[0].surfaces, unread[0].scenes[0].ruled) = (nil, nil, nil)
    #expect(Dossier.merge(bare, into: unread)[0].scenes[0].identities == [] && Dossier.merge(bare, into: unread)[0].scenes[0].isRead)
}

// MARK: Use

@Test func aTextSaysWhichMarkersItUses() {
    let marks = (company("org") + ["{{chan_general}}"]).map { Marker($0) }
    let use = MarkerUse(of: "{{org.name}} and {{org.name}} in {{chan_general}}, {{chan_genral}}, {{ org.name }} and {{nobody}}. Code: ${{x}} {a: {b: 1}}", marks: marks)
    #expect(use.used.map { "\($0.marker.marker) \($0.count)" } == ["{{org.name}} 2", "{{chan_general}} 1"])
    #expect(use.wrong == [.init(wrote: "{{chan_genral}}", meant: "{{chan_general}}"), .init(wrote: "{{ org.name }}", meant: "{{org.name}}"), .init(wrote: "{{nobody}}", meant: nil)])
    #expect(MarkerUse(of: "Hello", marks: marks).used.isEmpty && MarkerUse(of: "Hello", marks: marks).wrong.isEmpty)
    // While the scenario's markers are not known, none can be called wrong.
    #expect(MarkerUse(of: "{{org}}", marks: nil) == MarkerUse(of: "", marks: marks))
    // One that is known to have none leaves every marker standing.
    #expect(MarkerUse(of: "Hello {{org}}", marks: []).missing(at: "T1") == "T1 does not have {{org}}, so that stays in the text as it is.")

    // A mail's html body that only repeats its body is not a second use.
    func box(_ field: String) -> NamedText { NamedText(name: field, text: "From {{org.name}}", spot: Spot(place: "mail", copy: 1, field: field)) }
    #expect(MarkerUse(of: [box("body"), box("html_body")], marks: marks).used.map(\.count) == [1])
}
