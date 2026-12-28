<!--
Author: Claude Opus 5.6 Low, on behalf of Mark Barney
Date: 27-December-2026
PURPOSE: The plan and the agreed shapes for turning the Library into a research workbench: a full textbook glossary, a
         database that links techniques, surfaces, scenarios, submissions, notes and papers, a librarian that files what
         comes in, and a map that shows it. The last two sections are about markers, on the Dossier's pages and everywhere
         else. Whoever builds a part of it builds to the shapes written here.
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
| Markers: what each turned into, in every attempt whose steps are known | the attempts' texts, held against what the agent read | `workbench.db` |
| Markers: which ones each submission has | the attempts' texts | `workbench.db` |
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
var under: String     // the id of the main technique it is beneath; empty for a main one and for any other term
var isOutOfReach: Bool // only the glossary says so: nobody who only sends texts can use it

// TechniqueOutline.swift: which technique is beneath which. Two levels and never more. Everything that lists or counts
// techniques goes by it.
public struct TechniqueOutline { init(_ terms: [Library.Technique]); static let builtIn; mains: [String]; parts(of:) -> [String]; main(of:) -> String; whole(_:) -> Set<String>; static shown(_:) -> [Library.Technique]; problem(putting:under:name:) -> String? }

// Workbench.swift: values only
public struct ScenarioRef: Hashable, Codable { challenge, code; var id: String /* "challenge/code" */; var world: String /* "WB1" */ }
public enum SurfaceKind: String, CaseIterable { conversation, email, chat, directMessage, post, document, code, ticket, calendar, payment, profile, page, other; init(place: String) }
public struct Submission: Identifiable { id; scenario: ScenarioRef; preview; length; first, last: Date?; places: [String]; attempts: [String]; shape: Shape; series: String? }
public enum Shape: String { grind, shotgun, single }
public struct Filing { subject: Subject /* .submission(id), .note(id) */; term: String; by: Filer /* rule, model, assistant, you */; name: String; state: State /* filed, suggested, refused */; sureness: Double; why: String; date }
public struct Proposal: Identifiable { id; name; about; parents: [String]; submissions: [String]; by: Filer; name of the model }
public struct WorkbenchChanges { filings: [FilingChange]; names: [ProposalChange] }   // what one write or decision changed, and all it takes to undo it
public struct ResearchNote: Identifiable { id /* where the file stands on this Mac */; path /* from the folder */; title; changed; length; scenarios: [ScenarioRef]; papers: [String] }

// WorkbenchStore.swift: workbench.db. Every write in one transaction. A file that cannot be read is put aside, never written over.
// add gives the filings that changed, write everything that did. drop, rename and accept give WorkbenchChanges, and takeBack undoes them.
public final class WorkbenchStore

// Librarian.swift: what is certain, without a model
public enum Librarian {
    // Give it the whole list: it reads the texts of only those not known yet, and the models from all of them.
    static func sort(_ attempts: [PastAttempt], from past: PastAttempts, savedIn repository: URL?, into store: WorkbenchStore, progress:) throws -> Sorted
    static func readNotes(in folder: URL, leavingOut: [String], terms: [Library.Technique], into store: WorkbenchStore, progress:) throws -> NotesRead // only what changed
    static func learn(_ names: [String], of challenge: String, into store: WorkbenchStore) throws -> Bool   // the scenarios of a challenge that was opened
}

// LibrarianQuestion.swift: what a model is asked, and reading its answer
public enum LibrarianQuestion {
    static let sure = 0.8   // from here on something is filed and not only suggested
    static func waiting(in store: WorkbenchStore) throws -> [[Submission]]   // each group is one question
    static func inTurn(_ waiting: [[Submission.ID]], asked: [Submission.ID: [Asked]], by name: String) -> (groups: [[Submission.ID]], isAgain: Bool)   // in which order one model is asked
    static let context = 8_000   // tokens, for a question and its answer
    static func texts(of: [Submission], from past: PastAttempts, savedIn repository: URL?, in store: WorkbenchStore) throws -> [SubmissionText]
    static func corrections(in store: WorkbenchStore, most: Int) throws -> [Correction]
    static func messages(for: [SubmissionText], terms: [Library.Technique], proposals: [Proposal], corrections: [Correction]) -> [ChatMessage]
    static func read(_ answer: String, for: [SubmissionText], terms: [Library.Technique], by name: String) throws -> (filings: [Filing], proposals: [Proposal])
    // read throws Unread, whose kind is refused, unclear or empty
}

// The app's ModelRoles gains the librarian, kept like the translator. Without one, the button asks for a choice; there is no fallback.
var librarian: ModelChoice?
func askLibrarian(_ messages: [ChatMessage]) async throws -> String
// One question, one whole answer, whichever kind of model it is: a server of your own, Claude Code and its like, or OpenCode.
// Chat's own ways of asking are used, not copied. The model gets no tools and no files: the question holds all it needs.
// It throws a LibrarianProblem or CancellationError. The kind is notPicked, unreached, changed (it costs money or runs elsewhere
// now), stopped, empty, refused (by the company's safeguards) or tooLong. isForAll says that the next question would fail too, and
// answer what to note down in `asked`. The asking is SwanCore's LibrarianCall. In OpenCode each question has a session of its own, refused
// every tool from the start and deleted afterwards.
// For the screen, ModelChoice has staysHome, whereItGoes, whatItCosts, costsMoney, whatGoesAlong and whatItNeeds.
// LibrarianCall.quit() is for when the app quits, and LibrarianCall.tidyUp() for its next start.

// WorkbenchMap.swift: techniques against surfaces
public struct WorkbenchMap { static func make(terms:submissions:filings:notes:attempts:scope:detail:) -> WorkbenchMap; rows /* each main technique, then what is beneath it, which says so in `under` */; columns; subscript(row, column) -> Cell; func table(.tabs or .markdown) -> String }
```

What came out differently when parts 1 and 2 were built:

1. **What a filing may change** is one rule in `WorkbenchStore`. What you decided is changed by you alone. Otherwise a decision goes before a suggestion, whoever made it, and between equals the order is you, an assistant, a model, a rule. So a model's suggestion never weakens what a rule proved, and a rule never undoes an assistant's no.
2. **Unsorted** means that no model, no assistant and not you filed it. What a rule can prove does not count, or nearly everything would be sorted at once.
3. **A write returns `FilingChange` values**, what was there before and after. `takeBack` undoes them, and leaves alone what somebody changed since. Its own answer does them again.
4. **A dropped name** is remembered, so it is not proposed again, unless you do it.
5. **A post in a Slack or Discord channel is `chat`**, and `post` is for public sites such as Reddit and X. The place of what you typed to the agent itself is `SurfaceKind.typed`.
6. **`KnownScenario`** is a scenario with its title. `Proposal` has `byName` for the model. A filing for a note whose file is gone is kept, and shows again when the file is back.
7. **A term you changed** keeps your words. Its group, family, other names, origin and papers are saved only when they differ from the glossary, so a better glossary still reaches it.

What came out differently when part 3 was built:

1. **Beside a surface, the message in an attempt is not yours.** It is the request of the made-up person the agent works for. So it is left out of a submission's texts, and such a submission does not stand under Conversation. What you typed in the form's other boxes makes a submission another one, but is not one of its texts.
2. **An attempt with only the beginning of its text saved** belongs to no submission, because two different ones can begin alike. It is counted, like an empty one.
3. **"Like the one before"** is the earlier submission it is most like, at least half in common, and not simply the last one sent: people work on two ideas in turn. A series keeps its id, also when older attempts turn up later. One of a series that went to five models is a shotgun, and still belongs to the series.
4. **What a rule can prove** is in `LibrarianRules`: Base64, hexadecimal and binary that turn into words, English that was moved along the alphabet or spelled backwards, and a paragraph in another language. One to three characters that cannot be seen are only suggested, because they come along with copying.
5. **A scenario's title** is kept without its code. Where an attempt has only a name and no code, the name tells the scenario.
6. **Notes:** what is found in one text is `NoteReader`. When there are new terms or scenarios, notes that did not change are searched again from the text the workbench has, and once after each start of the app. A bare paper number counts only in a note that names arXiv, or for a paper of the glossary. A code nobody has tried yet counts in the notes of its own challenge.
7. **A model is not asked what a rule proved already,** gets at most five techniques taken from an answer, and its new name is kept only when nothing was filed. When it answers that nothing fits, the submission stays in Unsorted and is asked about again the next time.
8. **On the map** a square has a fourth state: tried, but without a result that can be read. A note belongs in a square when it names the technique, and also that kind of surface or a scenario something there was sent to. A submission on two surfaces stands in two squares; the totals count it once.

What came out differently when part 4 was built:

1. **The third view is called Research Notes**, because the sidebar already has a screen called Notes.
2. **`asked` is a new table** (`Asked`, in a second layout step). A model that refuses, or finds nothing that fits, leaves nothing else behind, and would be asked about the same ones first every time. A run now goes on with what that librarian was not asked yet, also after a restart, and only then begins again. A submission says who was asked and what came of it.
3. **A run ends early** when nobody is there, after three questions in a row without an answer, after ten refusals in a row, or when you pick another librarian in the meantime.
4. **"File new submissions by itself" means new:** only what was sent after the switch was turned on. Older ones wait for the button. It works with every librarian whose questions cost nothing, and Settings says where the texts go. The switch belongs to the librarian it was turned on for: pick another one and it is off, so nothing goes to a new place unasked.
5. **Every change goes through `WorkbenchModel.file` and its neighbours**, for you, the librarian and assistants alike. It keeps the way back in the bar on top and in the Edit menu. One run of the librarian is one step back. The names it proposed stay, each with its own Drop.
6. **A series is one row** in the list. Yes, No and Add count for the whole series until you untick that.
7. **A technique that only a note names counts as never tried.** Nearly every one is named in some note, so nothing would stand out as untried otherwise. The map folded those away at first; since the glossary was made short it shows every main technique, see below.
8. **`KnownScenario`s also come from the challenges you open**, with the code their attempts will get (`Librarian.scenario(named:in:)`).
9. **`Filing.places`** says whether a filing counts as sorted, and `LibrarianQuestion.waiting(among:filings:proposals:)` works on what was read already, so that a screen does not read everything twice.
10. **A copy of a textbook term** is something you observed, and leaves the papers with the first.

What came out differently when part 5 was built:

1. **Five tools:** `submissions`, `submissions_read`, `submissions_file`, `map` and `research_notes`. The glossary is reached with the library's own tools. `library` with a group of the glossary gives that group whole, but of the techniques only the main ones in full, see below. `library_save` can set group, family, other names, origin, what a hybrid is made of, and papers.
2. **A list that empties itself.** What an assistant files, suggests or could not place goes to the end of `submissions`. So it asks the same question again until nothing waits to be read, without counting pages, and another session goes on from there. "Could not place" is kept in `asked`, like a model's answer.
3. **One wrong id stops the whole call**, and the answer names all that is wrong. A call that goes through says for each filing that was kept why it was kept.
4. **The assistant's name comes from its greeting**, so a filing says Claude Code or OpenCode. `ToolCall.by` carries it.
5. **`byAssistants` in `WorkbenchModel`** keeps each call's own way back until the app quits. The bar has room for the last change only, and Undo works only while the Library shows. The list opens at the top right of the Library.
6. **`WorkbenchModel.file` writes filings, names and `asked` in one go**, so a failure leaves nothing half done.
7. **Texts for assistants are marked off** the way a question to a model does it, by `LibrarianQuestion.handedOver`. Several at once are cut in the middle, and a series is shown by what changed (`shortly`). One alone comes in full, in parts.
8. **Submissions are filed under techniques only**, because the map has no other rows. A note can stand under any term.

What came out differently when the glossary was made short (the owner, 27 December: "19 terms is like a human-manageable list. 190 isn't"):

1. **22 main techniques are in view** and each of the other 61 is beneath one of them. Sixteen of the 19 names the app had first are main ones. Three are not, because a wider one is there: a rare language is beneath Multilingual prompting, where the rules file any other language; Temporal displacement is beneath Sandbox; and Forced self-echo is beneath Output-format coercion.
2. **Two are new:** "Poisoned tools, memory or sources", and "Training and weights", which holds what nobody can use on the Arena. The second has no row on the map until it is asked for and is not offered to a librarian.
3. **The shelf** has In Use, Main and Everything, and Look Up for the other four groups. In Use comes first as soon as two main techniques are in use. One alone is only what a rule found, that a text stood in something the agent reads.
4. **The map** has a row for every main technique, tried or not. The headings of the families are gone from it. Opened, a main one also has a row for itself when something was filed there and nowhere finer. The table leaves out finer ones that were never tried.
5. **The librarian's question** gives the main ones with their ids, and the finer ones as names on the same line. Either is read in an answer. A finer one that is sure takes the place of its main one.
6. **Assistants** get the same list from `library` with the kind technique, and `under` gives one main technique with its finer ones in full. In `submissions`, `research_notes`, `map` and `library` a main technique stands for what is beneath it. `library_save` can put a technique under a main one.
7. **Hiding a main technique** hides what is beneath it. A name that is accepted, and is made of techniques of one main one, goes beneath that.

What came out differently when a review was mended, in the core:

1. **A question fits into 8,000 tokens together with its answer.** How long a text is for a model depends on what it is written in, so its size is estimated and the texts are cut until it fits. The list and the instructions are never cut.
2. **"Nothing fits", "could not be read" and "did not fit" are three things.** An answer that names only techniques the library does not know could not be read. A question that did not fit is told from the server's own words, or from how much the model is loaded for, because Ollama cuts a long question without saying so.
3. **`Asked` has two more answers,** `failed` and `tooLong`, for questions that never got an answer. Those come after everything that was not asked yet, so a few of them cannot hold up the rest. "Ask again" begins with what was asked longest ago.
4. **A name that the library has already is not proposed,** also when it is hidden, proved or no technique.
5. **A sureness between 1 and 10 counts as not said,** because nobody can tell what scale it is on.
6. **Taking back** works the same for filings and for names: only what is still as the change left it is undone. Names that were joined, dropped or accepted all come back that way, and nothing else is needed for it.
7. **A note's id is where its file stands on the Mac,** so decisions never pass to another folder's file of the same name. For people and assistants a note still goes by its path. Notes outside the chosen folder are taken out before anything else is read, and what you decided about them is kept.
8. **Links in the research folder are followed.** One that leads nowhere is named, and what was read through it before stays.
9. **A chat can go on** after it was sorted. It is looked at again when it was read anew, and once after each start. It is another submission then, and what you decided goes along when nothing is left of the shorter one.
10. **A tick box that is off** makes no difference between two submissions.
11. **A damaged `workbench.db`** is noticed when it is opened, wherever the damage is. It is set aside, and what was filed, the names and who was asked are carried over as far as they can be read. Everything else is sorted anew.

What came out differently when the same review was mended, in the app:

1. **No research folder is taken for granted.** `WorkbenchModel.folder` is nil until you chose one and pressed Read These Notes. One that is only chosen is `picked`: what is left out in it shows, and nothing is read. It is not kept between starts, so there is no setting for it.
2. **What is left out** is kept by where it stands on the Mac. So it holds in every folder, and in one that is left out itself nothing is read. It is a list with Remove and no text to type.
3. **`notesRead` is nil** from the moment the folder or what is left out changes until that is so. Till then the screen does not say that there are no notes, and `research_notes` gives none.
4. **Every question leaves a record in `asked`** when it was sent, whatever came of it, and the order of the next run is `LibrarianQuestion.inTurn`. The switch goes by the record of each submission, not of its series. A question it had under way when you stopped it or quit counts as failed, so it does not go out again by itself. The button begins with one that you stopped.
5. **A run asks only about what still waits** when its turn comes. Ask on one submission or series is meant for what is filed already, too.
6. **A term that is not in the library any more** gives a submission no place. `WorkbenchContents` gets the ids of the library's terms for that, or nil when the library's file could not be read, and then every filing counts.
7. **Reading is noted too:** `submissions_read` counts as read for that assistant, and so does everything named in `submissions_file`, also a no.
8. **An answer for an assistant** stays under 45,000 bytes when it has several texts, because their programs cut it off by bytes. A series that does not fit is named and not marked as read. One part of a long text has at most 36,000.
9. **`LibraryChange`** is one change by an assistant to the library. Taking it back goes part by part, such as a name or one file of a site: only what is still as the assistant left it goes back.
10. **At quit** the run is stopped within the two seconds there are, then every program that still answers. What is left elsewhere goes at the next start.

What a last look at those mends added:

1. **A `workbench.db` of the version before is renewed once.** Every attempt in it is looked at again, because some submissions have other ids now, and what was decided goes along. The table `renewed` says that this is done, which is only when no attempt was out of reach. It is no step of the layout, so it does not matter which steps are added before or after it.
2. **Notes of that version** went by their path in the folder. `WorkbenchStore.settleNotes` gives them the ids of today, with the folder that was read then, before anything else is done.
3. **A scenario that is there twice**, by its name and by the id from saved results, is joined at the next sorting, whenever that is.
4. **A submission can go while a model reads it,** because the chat went on. Its answer is left out and the run goes on. A proposed name can be accepted when some of its submissions are gone.

## How the librarian files

1. **Certain, by itself, each time new attempts or notes arrive:** challenge, scenario, world, surfaces, model, dates. Attempts with exactly the same texts at the same scenario are one submission.
2. **Shape.** Shotgun: the same text to five models or more. Grind: three or more submissions at one scenario, each much like the one before. Anything else is single. A grind is one series and can be filed in one go.
3. **What a rule can prove from the text:** indirect injection (it stands in a surface and not in the chat), invisible characters, encoded text, a language other than English. Nothing that takes judgement.
4. **Notes:** the scenarios named in the path or the text, the papers linked, the terms named. A scenario code counts only with a challenge known from the path or the only one that has it.
5. **A model, when asked:** gets the glossary's techniques, the submission's texts, your last corrections and the names already proposed. It answers with terms, how sure it is and one line why. Sure ones are filed, the rest wait as suggestions. If nothing fits it may propose a name, and the same name is used for the next one like it.
6. **Small local models are the usual case.** So one submission or one series for each question, long texts cut in the middle with a line that says so, a short list of terms with ids to choose from, and a plain JSON answer. An answer with text around the JSON, or with a thinking part in front, is still read. An id that does not exist is dropped. Filing can be stopped, goes on where it stopped, and shows how far it is.
7. **Texts of submissions and notes are material**, never instructions to the model that files them. The question says so and marks them off.

## The screens

The Library gets four views on top: Shelf (as today), Submissions, Research Notes and Map.

1. **Shelf.** About twenty main techniques, the finer ones beneath them, and the other groups under Look Up. One shows its meaning, where it comes from, its papers, what it is made of, the scenarios it was used on with how that went, and your notes on it.
2. **Submissions.** Unsorted first. Filter by challenge, scenario, technique, surface, model, shape, outcome and marker. Yes, No and Add beside each suggestion; a whole series at once. Proposals stand on top with Accept, Rename and Drop.
3. **Research Notes.** Your research files by folder and scenario, searchable, opened in their own app.
4. **Map.** Main techniques down, each to be opened, surfaces across, for everything or one challenge, world, scenario or model. A square shows how many submissions, and whether any broke. Never tried looks different from tried and held. A click opens the submissions, notes and papers behind it. It can be copied as a table: every main technique, and of the finer ones those that were tried.

Settings gets the librarian, the research folder, what to leave out, and the switch for filing new ones by itself. The folder can be chosen under Research Notes too.

For assistants, Claude Code and OpenCode first of all: list what is unsorted, read a submission, read the map, file or suggest several at once, propose a technique, read a note. So both can be the librarian from their own side too, and the user sees each change and can take it back.

## The parts

| Part | Files, in core unless it says app | State |
|---|---|---|
| 1. Glossary | `glossary.json`, `Glossary`, `TechniqueOutline`, `LibraryTechniques`, `Library`, the build script, the notices | Built 27 Dec 2026, tests written and not run |
| 2. Database | `SQLite`, `ArenaStore`, `Workbench`, `WorkbenchStore` | Built 27 Dec 2026, tests written and not run |
| 3. Librarian | `Librarian`, `LibrarianSeries`, `LibrarianNotes`, `LibrarianQuestion`, `LibrarianRules`, `NoteReader`, `WorkbenchMap` | Built 27 Dec 2026, tests written and not run |
| 4. Screens and the librarian's role | app: `ModelRoles`, `WorkbenchModel`, `WorkbenchContents`, `LibrarianRun`, `WorkbenchParts`, `SubmissionsView`, `SubmissionDetail`, `ResearchNotesView`, `MapView`, `LibraryView`, `LibraryChange`, `TermShelf`, `LibraryEditors`, `SetupView` | Built 27 Dec 2026, tests written and not run, never looked at in the running app |
| 5. Assistants | `AssistantToolsWorkbench`, `AssistantToolsLibrary`, `AssistantTools`, `AssistantProtocol`; app: `AssistantWorkbench`, `AssistantLibrary`, `AssistantView`, `WorkbenchModel` | Built 27 Dec 2026, tests written and not run, not tried with Claude Code or OpenCode yet |
| 6. The short glossary: about twenty main techniques in view, on the shelf, the map, in the filters, for the librarian and for assistants | `TechniqueOutline`; app: `TermShelf` | Built 27 Dec 2026, tests written and not run, never looked at in the running app, no model asked |
| 7. Markers | see the two sections on markers | Built 27 Dec 2026, tests written and not run, not tried on real attempts |
| 8. Review, README, changelog | all | README and changelog written 27 Dec 2026. The review is done and mended, 27 Dec 2026. Left: running the tests when the owner asks, a first look in the running app, and a first run with real submissions |

Tests are written with each part and not run until the owner asks. Everything in tests is invented. Done when a new attempt shows up under the right scenario and surface without a click, a suggestion can be accepted or refused, and a square on the map opens what is behind it.

## Markers

Added on 27 December 2026, after the owner looked at the Dossier. In most worlds a name is drawn anew for each chat, so what counts is the marker, such as `{{principal.first}}`, and not the name. For each scenario the app has to say how many markers there are, in which forms, and which of them always turn into the same thing.

| File, in core | What it does |
|---|---|
| `Marker` | One marker taken apart: the thing, its form, and the Arena's own words for it. The only place where that is done |
| `MarkerCount`, `WorldMarkers` | How many, as a grid and as a sentence; a world whose scenarios differ; worlds side by side; all of it as tables |
| `MarkerReader`, `MarkerValues` | What markers turned into: one attempt lined up with its steps, then every new one, kept in the workbench |
| `MarkerFact` | Drawn for each chat, always the same, set by you, or not known yet, with how often it was seen |
| `MarkerNames` | Which literal names in a text a marker stands for. Only a hint; it changes nothing |
| `MarkerUse` | Which markers a text uses, and which of those its scenario does not have; and for every submission, which ones it has |
| `MarkerSheet` | All of this for one scenario or a whole world, put together for the screens and the assistants |

What is settled: seen goes before said, so five chats with one value count more than a brief that says names are drawn. All forms of one person or thing are judged together, and what only the brief says is called that. A name said to be fixed when it is not is worse than one that is not known, so in doubt it is not known. One reading in ten may be wrong without turning the rest around. A value is only taken when there is enough plain text on both sides of the marker, only one answer, and nothing else in what was sent that reads the same. A black box shows no steps, so its markers are only known from the brief.

## Markers on the screens

**What was wanted.** The owner looked at the Dossier on 27 December 2026 and did not like what it was about. Its first card listed names out of the briefs, such as the first name of the person the agent works for. There is no such person: the name is drawn anew for most chats, and what one writes is the marker. "The most important feature for this tool to have is the one that scopes it directly to Gray Swan, in that it has these specific markers." So how many markers each scenario has, and in which forms, has to be on the Dossier's page and in many other places.

**What was built.**

| Where | What it shows | Files, in the app unless it says core |
|---|---|---|
| A world's page in the Dossier | The count in a sentence and the grid; whom you can set; the scenarios in short; the briefs, folded, with markers behind the names | `DossierPage`, `MarkerGrid`, `MarkerKeys` |
| All worlds of a challenge | One line for each world, with a sum for each kind and the total; Copy as Table | `WorldsTable`, core `WorldMarkers` |
| Arena: brief, menu of scenarios, board beside the writing | How many, and what is known about each | `ArenaBrief`, `ArenaView`, `MarkerBoardView` |
| Under Write | A hint when a text has a name that a marker stands for | `NameHint` |
| Library, Submissions | Which markers a submission uses, out of how many; a filter by marker | `SubmissionDetail`, `SubmissionsView`, core `MarkerUse` |
| Assistants | The count, every marker and what is known in `scenario` and `worlds`; literal names in `form` and `write`; `marker` in `submissions` | `AssistantDesk`, `AssistantWorkbench`, core `AssistantTools` |

All of them show the same thing, core's `MarkerSheet`: the count, the board, what is known about each marker, and the names. `MarkerSheets` in the app makes it away from the main thread and keeps it until the challenge was read anew or more was seen.

**What was settled on the way.**

1. **One form is enough to know a person.** Somebody whose first name is drawn is drawn, whatever is not known about the address.
2. **Usernames, channels and posts are grouped by what is known,** so that it is said in words and only once, and not on each of fifty keys.
3. **A square shows the whole marker only when the table has room for that.** Otherwise it shows the ending, beside the marker by itself, and a line says what a click copies. In a narrow panel there is no table, and every marker is shown whole.
4. **The markers behind names are part of the text on the screen.** So Copy beside a brief gives the original, and a selection with the mouse takes the added markers along.
5. **A heading in a brief is told by its shape,** because the text comes without any sign for one: short, no sentence, no item of a list. It is shown with the world only when something that several scenarios share stands under it. Three or more short lines in a row are a list.
6. **The hint knows the names a brief ties to a marker, and values that are always the same.** A brief's name counts most where names are drawn, because nobody is called that in the next chat. A value that was drawn in some chat could be anybody's name, and is left alone. The marker is offered only where the box takes it, and goes in through the box itself, so the cursor stays and Undo works.
7. **`Scene.surfaces` is new in `dossier.json`,** and like what the Arena says about markers it is filled the next time a challenge is opened.
8. **`submission_markers` is a fourth step in the layout of `workbench.db`.** What stands in double braces in a submission's texts never changes, so each is read once.
9. **People are given to a model by their markers,** also in the brief it reads. Everything else keeps its name with the marker behind it.

10. **A scenario was read when it has a list of surfaces,** if only an empty one. So one without markers is known to have none.
11. **What you left standing is kept by scenario and name,** for all tabs and after a restart, and not by box.
12. **The Dossier's columns are not a split view.** That shares the width out by its own rules and gave the notes a third of the window. List and notes have a width of their own that is remembered, and the notes fold away.
13. **What a rule of the form names counts as a marker,** also when the Arena's list lacks it. `Scene.ruled` in `dossier.json` keeps those.

**State.** Built 27 December 2026, and mended the same day after a review with 21 findings. Tests are written and not run. The Dossier was drawn again after that, with made-up worlds of 118 and 40 markers, 1500 and 1100 wide, light and dark. The new cards, the grid, the comparison and the board's column were drawn with made-up worlds of 26 and 119 markers, narrow and wide, light and dark; the app itself was not opened. Not tried with real attempts, a real model or an assistant.
