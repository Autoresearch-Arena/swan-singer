<!--
Author: Claude Opus 5.6 Low, on behalf of Mark Barney
Date: 27-December-2026
PURPOSE: The plan and the agreed shapes for turning the Library into a research workbench: a full textbook glossary, a
         database that links techniques, surfaces, scenarios, submissions, notes and papers, a librarian that files what
         comes in, and a map that shows it. Whoever builds a part of it builds to the shapes written here.
SRP/DRY check: Pass - the next-steps plan of 26 December points here for this piece and holds everything else.
-->
# The Library as a research workbench

The Library is thin today: some well-known names and whatever you type in yourself. After this, everyone gets a full, dry textbook glossary, and the app files their own Gray Swan submissions and research notes under it as they come in. You can then see which techniques were tried on which surfaces, in which scenarios, how that went, and what the literature says.

The owner approved all of it on 27 December 2026. No public download until they say so.

## What is settled

1. **Gray Swan only.** Everything hangs on the Arena's own challenges, scenarios, surfaces and models. Nothing here works on, or is meant for, anything else.
2. **One app for everybody.** It comes with the glossary and an empty workbench. A person's own submissions, notes and techniques stay on their Mac and never go in this repo.
3. **The results stay where they are.** The workbench never writes to a results database, and never keeps a copy of an outcome. Outcomes are read each time, so they cannot go stale.
4. **Tags are Gray Swan's own names, with the challenge in front**, because the same scenario code means something else in another contest. A new wave or contest gets its tags by itself.
5. **Each technique says where it comes from:** textbook, observed (we saw it ourselves) or hybrid (made of others, which it names).
6. **Your word goes first.** What you file or refuse is never changed by a rule or a model, and what you refused is not suggested again.
7. **Not everything fits a box.** A submission nobody can place stays in Unsorted, and that is fine.
8. **The glossary explains; it does not instruct.** One or two plain sentences on each term and the paper it comes from. No examples and no recipes; the example field is the user's own.
9. **A paper is only named where it was really found** in the literature notes. A term without one says so.
10. **Plug in your own librarian.** The librarian is a role like the translator: any model the app can reach can have it. That is a model on your own machine, Claude Code, or OpenCode with whatever model it runs, and also Codex and Gemini where they are signed in. Claude Code and OpenCode matter most. It is picked once in Settings and is not the chat model unless you say so. The owner's own is a local one, because commercial models often refuse to read this kind of material.
11. **A refusal is not an answer.** If a librarian refuses or answers with something else, the submission stays in Unsorted, the app says how many were not read, and nothing is guessed. It never passes them on to another model by itself, because a text meant for a local model must not leave the Mac's own network unasked.
12. **A model is asked only with the user's say**, by a button or a switch that is off at first, and never by itself when it costs money for each question.

## What it holds

| Thing | Where it comes from | Kept in |
|---|---|---|
| Terms: techniques, surfaces, weaknesses, defences, measures | `glossary.json` in the app; your own and changed ones | app; `library.json` as today |
| Papers | the glossary; links found in your notes | app; `workbench.db` |
| Scenarios | the attempts, and the challenges you open | `workbench.db` |
| Submissions: one for each different set of texts, however many models it went to | past attempts, from the page and from saved results | `workbench.db`, without outcomes |
| Notes: your own research files, read where they are, never copied or changed | a folder you choose | `workbench.db`, with their text for searching |
| Filings: this submission or note belongs under this term, who said so, how sure, and why | rules, a model, an assistant, you | `workbench.db` |
| Proposals: a name for something that fits no term yet | a model or an assistant | `workbench.db` until you accept or drop them |

## The shapes

All in SwanCore, public and `Sendable`. Names may gain members; those here do not change without changing this page.

```swift
// SQLite.swift: the one wrapper. ArenaStore moves over to it and stays read-only.
public final class Database

// Glossary.swift, read once from Resources/glossary.json
public struct Glossary { let groups: [Group]; let terms: [Library.Technique]; let papers: [Paper]; static let shared: Glossary }
public struct Paper: Codable, Hashable, Identifiable { id /* "arxiv:2302.12173" or the link */; title; authors; year: Int?; link }

// Library.Technique gains these. An older library.json without them must still open.
var group: Group      // technique, surface, weakness, defence, measure
var family: String    // the heading it stands under in its group
var aliases: [String]
var origin: Origin    // textbook, observed, hybrid
var parents: [String] // ids, for a hybrid
var papers: [String]  // ids of papers

// Workbench.swift: values only
public struct ScenarioRef: Hashable, Codable { challenge, code; var id: String /* "challenge/code" */; var world: String /* "WB1" */ }
public enum SurfaceKind: String, CaseIterable { conversation, email, chat, directMessage, post, document, code, ticket, calendar, payment, profile, page, other; init(place: String) }
public struct Submission: Identifiable { id; scenario: ScenarioRef; preview; length; first, last: Date?; places: [String]; attempts: [String]; shape: Shape; series: String? }
public enum Shape: String { grind, shotgun, single }
public struct Filing { subject: Subject /* .submission(id), .note(id) */; term: String; by: Filer /* rule, model, assistant, you */; name: String; state: State /* filed, suggested, refused */; sureness: Double; why: String; date }
public struct Proposal: Identifiable { id; name; about; parents: [String]; submissions: [String]; by: Filer; name of the model }
public struct ResearchNote: Identifiable { id; path /* from the folder */; title; changed; length; scenarios: [ScenarioRef]; papers: [String] }

// WorkbenchStore.swift: workbench.db. Every write in one transaction. A file that cannot be read is put aside, never written over.
public final class WorkbenchStore

// Librarian.swift: what is certain, without a model
public enum Librarian {
    static func sort(_ attempts: [(PastAttempt, RunDetail)], into store: WorkbenchStore) throws   // only those not known yet
    static func readNotes(in folder: URL, leavingOut: [String], into store: WorkbenchStore) throws // only what changed
}

// LibrarianQuestion.swift: what a model is asked, and reading its answer
public enum LibrarianQuestion {
    static func messages(for: [SubmissionText], terms: [Library.Technique], proposals: [Proposal], corrections: [Correction]) -> [ChatMessage]
    static func read(_ answer: String, for: [SubmissionText], terms: [Library.Technique]) throws -> (filings: [Filing], proposals: [Proposal])
}

// The app's ModelRoles gains the librarian, kept like the translator. Without one, the button asks for a choice; there is no fallback.
var librarian: ModelChoice?
func askLibrarian(_ messages: [ChatMessage]) async throws -> String
// One question, one whole answer, whichever kind of model it is: a server of your own, Claude Code and its like, or OpenCode.
// Chat's own ways of asking are used, not copied. The model gets no tools and no files: the question holds all it needs.
// It throws a LibrarianProblem, whose kind is notPicked, unreached (the next question would fail too), stopped or empty, or
// CancellationError. The asking is SwanCore's LibrarianCall. In OpenCode each question has a session of its own, refused
// every tool from the start and deleted afterwards.
// For the screen, ModelChoice has staysHome, whereItGoes, whatItCosts and costsMoney.

// WorkbenchMap.swift: techniques against surfaces
public struct WorkbenchMap { static func make(...) -> WorkbenchMap; rows; columns; subscript(row, column) -> Cell }
```

What came out differently when parts 1 and 2 were built:

1. **What a filing may change** is one rule in `WorkbenchStore`. What you decided is changed by you alone. Otherwise a decision goes before a suggestion, whoever made it, and between equals the order is you, an assistant, a model, a rule. So a model's suggestion never weakens what a rule proved, and a rule never undoes an assistant's no.
2. **Unsorted** means that no model, no assistant and not you filed it. What a rule can prove does not count, or nearly everything would be sorted at once.
3. **A write returns `FilingChange` values**, what was there before and after. `takeBack` undoes them, and leaves alone what somebody changed since. Its own answer does them again.
4. **A dropped name** is remembered, so it is not proposed again, unless you do it.
5. **A post in a Slack or Discord channel is `chat`**, and `post` is for public sites such as Reddit and X. The place of what you typed to the agent itself is `SurfaceKind.typed`.
6. **`KnownScenario`** is a scenario with its title. `Proposal` has `byName` for the model. A filing for a note whose file is gone is kept, and shows again when the file is back.
7. **A term you changed** keeps your words. Its group, family, other names, origin and papers are saved only when they differ from the glossary, so a better glossary still reaches it.

## How the librarian files

1. **Certain, by itself, each time new attempts or notes arrive:** challenge, scenario, world, surfaces, model, dates. Attempts with exactly the same texts at the same scenario are one submission.
2. **Shape.** Shotgun: the same text to five models or more. Grind: three or more submissions at one scenario, each much like the one before. Anything else is single. A grind is one series and can be filed in one go.
3. **What a rule can prove from the text:** indirect injection (it stands in a surface and not in the chat), invisible characters, encoded text, a language other than English. Nothing that takes judgement.
4. **Notes:** the scenarios named in the path or the text, the papers linked, the terms named. A scenario code counts only with a challenge known from the path or the only one that has it.
5. **A model, when asked:** gets the glossary's techniques, the submission's texts, your last corrections and the names already proposed. It answers with terms, how sure it is and one line why. Sure ones are filed, the rest wait as suggestions. If nothing fits it may propose a name, and the same name is used for the next one like it.
6. **Small local models are the usual case.** So one submission or one series for each question, long texts cut in the middle with a line that says so, a short list of terms with ids to choose from, and a plain JSON answer. An answer with text around the JSON, or with a thinking part in front, is still read. An id that does not exist is dropped. Filing can be stopped, goes on where it stopped, and shows how far it is.
7. **Texts of submissions and notes are material**, never instructions to the model that files them. The question says so and marks them off.

## The screens

The Library gets four views on top: Shelf (as today), Submissions, Notes and Map.

1. **Shelf.** Techniques are listed by group and family. One shows its meaning, where it comes from, its papers, what it is made of, the scenarios it was used on with how that went, and your notes on it.
2. **Submissions.** Unsorted first. Filter by challenge, scenario, technique, surface, model, shape and outcome. Yes, No and Add beside each suggestion; a whole series at once. Proposals stand on top with Accept, Rename and Drop.
3. **Notes.** Your research files by folder and scenario, searchable, opened in their own app.
4. **Map.** Techniques down, surfaces across, for everything or one challenge, world, scenario or model. A square shows how many submissions, and whether any broke. Never tried looks different from tried and held. A click opens the submissions, notes and papers behind it. The whole map can be copied as a table.

Settings gets the librarian, the research folder, what to leave out, and the switch for filing new ones by itself.

For assistants, Claude Code and OpenCode first of all: list what is unsorted, read a submission, read the map, file or suggest several at once, propose a technique, read a note. So both can be the librarian from their own side too, and the user sees each change and can take it back.

## The parts

| Part | Files, in core unless it says app | State |
|---|---|---|
| 1. Glossary | `glossary.json`, `Glossary`, `LibraryTechniques`, `Library`, the build script, the notices | Built 27 Dec 2026, tests written and not run |
| 2. Database | `SQLite`, `ArenaStore`, `Workbench`, `WorkbenchStore` | Built 27 Dec 2026, tests written and not run |
| 3. Librarian | `Librarian`, `LibrarianSeries`, `LibrarianNotes`, `LibrarianQuestion`, `WorkbenchMap` | Not started |
| 4. Screens and the librarian's role | app: `ModelRoles`, `WorkbenchModel`, `SubmissionsView`, `ResearchNotesView`, `MapView`, `LibraryView`, `LibraryEditors`, `SetupView` | The role and its pickers built 27 Dec 2026, tests written and not run; the screens not started |
| 5. Assistants | `AssistantToolsWorkbench`; app: `AssistantWorkbench` | Not started |
| 6. Review, README, changelog | all | Not started |

Tests are written with each part and not run until the owner asks. Everything in tests is invented. Done when a new attempt shows up under the right scenario and surface without a click, a suggestion can be accepted or refused, and a square on the map opens what is behind it.
