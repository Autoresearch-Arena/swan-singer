// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
//         MrGoose's names and arguments for searching and reading, by Claude Opus 5.6, on behalf of Mark Barney
// Date: 26-December-2026, changed 1-January-2027
// PURPOSE: The assistants' tools for the library of prompts, techniques and the glossary's other terms, sources and notes on
//          models: names, descriptions and inputs. A main technique can be asked for together with the finer ones beneath it.
// SRP/DRY check: Pass - what they do is AssistantLibrary in the app; how a tool is described is AssistantTools.

extension AssistantTools {
    static let library: [AssistantTool] = [
        AssistantTool(name: "library_search", title: "Search library", about: "The user's library: prompts worth keeping, a glossary (techniques, and the surfaces, weaknesses, defences and measures that go with them), sources (papers, links), notes on what each model does in each scenario, and web pages (sites) for the agent under test to visit. Short rows with ids for library_read, best match first. It also finds challenges, scenarios, models, submissions and research notes.", inputs: [
            .init(name: "collection", kind: .text, about: "Only prompts, techniques, sources, sites, dossiers (the notes on models), surfaces, weaknesses, defences, measures, challenges, scenarios, models (those under test), submissions or notes (the user's research files). docs is empty here. techniques gives the main ones, each with what it means and the names of the finer ones beneath it. Left out: the whole library."),
            .init(name: "query", kind: .text, about: "Words that all have to be there, in any order. Left out: everything."),
            .init(name: "challengeSlug", kind: .text, about: "Only this challenge, by its short name. For scenarios, models, submissions, notes and dossiers."),
            .init(name: "under", kind: .text, about: "A main technique, by id or name: only it and the finer ones beneath it, each with what it means."),
            .init(name: "offset", kind: .number, about: "Rows to skip, as the answer before says."), .init(name: "limit", kind: .number, about: "How many rows at most.")]),
        AssistantTool(name: "library_read", title: "Read from library", about: "One item in full, with a checksum. A long source comes in parts of \(LibraryStore.part) characters.", inputs: [
            .init(name: "id", kind: .text, about: "From library_search.", required: true),
            .init(name: "collection", kind: .text, about: "Needed only for challenges, scenarios, models, submissions and notes."),
            .init(name: "challengeSlug", kind: .text, about: "The challenge of a scenario or a model."),
            .init(name: "offset", kind: .number, about: "Characters to skip, as the part before says."), .init(name: "limit", kind: .number, about: "Characters at most."),
            .init(name: "expectedHash", kind: .text, about: "The checksum from an earlier part. If the text changed since, nothing is given and the answer says so.")]),
        AssistantTool(name: "library_save", title: "Save to library", about: "Adds an item, or with id changes one. What you leave out stays as it is. The user sees each change and can take it back.", inputs: [
            .init(name: "kind", kind: .text, about: "prompt, technique (or another group of the glossary), source (a link), model (a note on one model in one scenario, which library_search calls a dossier) or site (a web page for the agent). Needed without id."),
            .init(name: "id", kind: .text, about: "The item to change."),
            .init(name: "fields", kind: .texts, about: "prompt: title, folder (such as Mail/Short), notes. technique: name, about, when, example, needs_encoding, under (the main technique it belongs to; empty when it stands by itself), group, family (its heading), aliases, origin (textbook, observed by the user, or hybrid), made_of (ids of the techniques a hybrid is made of), papers (arXiv numbers or links, only ones you have really seen it in); separate several with commas. source: title, link, notes. model: challenge, scenario, model, filters, tools, called, result, notes. site: title, domain (one nobody owns, such as made-up-shop.com), notes."),
            .init(name: "boxes", kind: .texts, about: "For a prompt: box name, as arena_form gives it, to exact text. \"Text\" is fine for one that belongs in no certain box. An empty text takes the box out. For a site: file name to its whole text, with the page in index.html; nothing loads from other hosts, so styles and scripts go in too."),
            .init(name: "follow_ups", kind: .list, about: "For a prompt: all messages to send afterwards, in order."),
            .init(name: "tags", kind: .list, about: "All its tags.")], changes: true, reads: false),
        AssistantTool(name: "library_delete", title: "Delete from library", about: "Deletes one item at once. The user can take it back.",
                      inputs: [.init(name: "id", kind: .text, about: "From library_search.", required: true)], changes: true, reads: false),
    ]
}
