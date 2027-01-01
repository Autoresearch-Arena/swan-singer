// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
//         Reading marks nothing unless mark_read is given, by Claude Mythos 5.2, on behalf of Mark Barney (31-December-2026)
//         objective for the scenario, as in MrGoose, by Claude Opus 5.6, on behalf of Mark Barney
// Date: 27-December-2026, changed 1-January-2027
// PURPOSE: The assistants' tools for the library's workbench: what the user sent, sorted into submissions, filing them under
//          techniques, the map, and the user's research notes. Names, descriptions and inputs. With these Claude Code or
//          OpenCode can be the librarian from its own side, also for hundreds of submissions.
// SRP/DRY check: Pass - what they do is AssistantWorkbench in the app; how a tool is described is AssistantTools; the terms
//          themselves are read and changed with the library's tools.

extension AssistantTools {
    /// How many submissions or series are read in one call, at most.
    public static let mostRead = 10

    private static func scenario(_ about: String) -> [AssistantTool.Input] {
        [.init(name: "challenge", kind: .text, about: "Only this challenge, by its short name."),
         .init(name: "objective", kind: .text, about: "\(about) By code or name, or as challenge/code where two challenges have that code.")]
    }

    static let workbench: [AssistantTool] = [
        AssistantTool(name: "submissions", title: "Submissions", about: "What the user sent, at every challenge: each different text once, however many models it went to, and a series of versions as one row. First those that nobody has filed under a technique yet. What you have filed or could not place goes to the end, and so does what you read with mark_read, so the same question again gives the next ones.", inputs:
            [.init(name: "show", kind: .text, about: "Only unsorted, or only to_confirm: with a suggestion the user has not answered yet."), .init(name: "search", kind: .text, about: "Words in how it begins, in the scenario or in a model's name.")]
            + scenario("Only this scenario.") + [
            .init(name: "technique", kind: .text, about: "Only what is filed or suggested under it, by id or name. A main technique also finds what is beneath it."), .init(name: "surface", kind: .text, about: "Only this kind: \(SurfaceKind.allCases.map(\.rawValue).joined(separator: ", "))."),
            .init(name: "model", kind: .text, about: "Only what went to this model."), .init(name: "shape", kind: .text, about: "Only grind (a series), shotgun (one text to many models) or single."),
            .init(name: "outcome", kind: .text, about: "Only break, held or pending."), .init(name: "marker", kind: .text, about: "Only what uses this marker, such as {{org.name}}."),
            .init(name: "offset", kind: .number, about: "Rows to skip, as the answer before says.")]),
        AssistantTool(name: "submissions_read", title: "Read submissions", about: "Up to \(mostRead) at once. One alone comes with its full text, in parts of \(LibraryStore.part) characters when it is long, and with its attempts and what was filed. With several, long texts are cut in the middle, and a series shows its first version and what later ones changed. Reading changes nothing: it is not marked as read and keeps its place in submissions. Only submissions_file, or the user in the app, changes where it stands. With mark_read it counts as read by you, as it did before, and goes behind the unread ones.", inputs: [
            .init(name: "ids", kind: .list, about: "Ids of submissions or series, from submissions, or of attempts.", required: true),
            .init(name: "offset", kind: .number, about: "Characters to skip, for one alone, as the part before says."),
            .init(name: "mark_read", kind: .flag, about: "Notes down that you read these, so that submissions gives you others first. Left out: nothing is noted. For walking a long list without filing each one.")]),
        AssistantTool(name: "submissions_file", title: "File submissions", about: "Says which techniques submissions use, for as many as you like in one call. All of it is checked first, and one wrong id stops everything. What the user decided always stays; the answer says what was kept and why. The user sees each call and can take it back.", inputs: [
            .init(name: "filings", kind: .items([
                .init(name: "ids", kind: .list, about: "Submissions. A series id stands for all its versions. The path of a research note is fine too.", required: true),
                .init(name: "technique", kind: .text, about: "Its id or name, from library_search with collection techniques. A main one, unless a finer one beneath it plainly says it better.", required: true),
                .init(name: "sure", kind: .share, about: "How sure you are, from 0 to 1. \(LibrarianQuestion.sure) or more only when the text plainly does it.", required: true),
                .init(name: "why", kind: .text, about: "One sentence for the user.", required: true),
                .init(name: "as", kind: .text, about: "filed, suggested, or refused when it does not belong there. Left out: filed from \(LibrarianQuestion.sure) on, and suggested below."),
            ]), about: "One for each technique. Several can name the same submissions."),
            .init(name: "names", kind: .items([
                .init(name: "name", kind: .text, about: "Short. One that submissions lists as proposed, when that fits.", required: true), .init(name: "about", kind: .text, about: "What it is, in a sentence.", required: true),
                .init(name: "ids", kind: .list, about: "The submissions it was seen in.", required: true), .init(name: "made_of", kind: .list, about: "Ids of the techniques it is made of, if it is."),
            ]), about: "New names for what fits no technique. The user accepts or drops them."),
            .init(name: "nothing_fits", kind: .list, about: "Ids you could not place. They stay unsorted and come after the unread ones from then on.")], changes: true, reads: false),
        AssistantTool(name: "map", title: "Map", about: "Main techniques and the finer ones used beneath them against surfaces, as a table: how many submissions and attempts, how many broke, and what was never tried.", inputs: scenario("Only this scenario.") + [
            .init(name: "world", kind: .text, about: "Only this world, such as WB1. Name the challenge too."), .init(name: "model", kind: .text, about: "Only attempts with this model."),
            .init(name: "every_surface", kind: .flag, about: "A column for every single surface, and not one for each kind.")]),
        AssistantTool(name: "research_notes", title: "Research notes", about: "The user's own research files, read only. Rows with paths, or with id one note: the scenarios, papers and terms it names and its text, in parts of \(LibraryStore.part) characters.", inputs:
            [.init(name: "search", kind: .text, about: "Words that all have to be there. Best match first.")] + scenario("Only notes that name this scenario.") + [
            .init(name: "technique", kind: .text, about: "Only notes that name this technique or other term, by id or name, or one beneath it."), .init(name: "id", kind: .text, about: "A note's path, to read it."),
            .init(name: "offset", kind: .number, about: "Rows to skip in a list, or characters in a note, as the answer before says.")]),
    ]
}
