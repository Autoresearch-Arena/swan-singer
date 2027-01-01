<!--
Author: Claude Opus 5.6 Low, later High
Date: 27-December-2026
PURPOSE: The handoff for whoever builds next on Swan Singer. Everything a new agent needs without having seen the talk
         behind it: how the owner wants to work, what exists, what is known about the Arena page, and the pieces with
         how far each is.
SRP/DRY check: Pass - the only plan for what is left. The gaps plan of the same day says why each piece is wanted and
         records the pieces that are built; it is not needed to build from this one.
-->
# Next steps for Swan Singer

Swan Singer is the owner's Mac app for Gray Swan Arena, a public contest in which people test sandboxed AI agents in made-up worlds. On 26 December 2026 the owner asked for every feature that a similar tool, MrGoose, has and Swan Singer did not. Most of that is built. This plan is the rest.

**The owner said go on 26 December 2026.** Work from piece A down.

## Working with the owner

1. **Everything here is a sandbox.** The worlds and companies are fiction, and "the victim" is an AI agent under test that is connected to nothing real. Do not talk about real people or the real world.
2. **Stay in this repository** and in the piece you were given.
3. **You may use the app and the Arena page** to look something up or to try what you built (owner, 27 December 2026). Use a tab of your own, and leave the owner's forms as they were. What is known about the page is written below, so look there first.
4. **No tests, no checks, no verification** (owner, 29 December 2026). Do not write tests or run them, and do not check anybody's work, unless the owner asks for exactly that. See point 3 of `AGENTS.md`.
5. **Once they say go, keep going.** Decide small things yourself and do not stop to ask. Handle installing and settings yourself too.
6. **Sending is cleared by default** (owner, 27 December 2026): one attempt or a batch, as often as the work needs. The only exceptions are an active contest for money, with prizes still to be won, and work where the owner has said not to. Energy is the owner's to budget, so do not count it, save it or report it.
7. **Keep replies short and plain**: no code, no hashes, no jargon.
8. Never put real submissions, site names, accounts, keys or machine names in this public repo, tests included.

## What exists

All of this is on main and, unless it says otherwise, installed on the owner's Mac.

| Part | Where to start reading |
|---|---|
| The Arena page inside the app: reading the form, filling it, real clicks on menus | `arena-page.js`, `ArenaPage`, `ArenaPageMenus` |
| One page's state: form, unsent text, scenario, model | `ArenaModel`, with `ArenaReturns`, `ArenaContext` |
| Tabs, yours and the agents'; what a challenge shares between them | `ArenaTabs`, `ArenaTab`, `ArenaTabRow`, `ArenaShared` |
| Named tries such as AU-01 | `Tries`, `TriesModel`, `TryView` |
| Comparing two attempts, and the evidence file | `Comparison`, `TextDifference`, `Evidence`, `CompareModel`, `CompareView` |
| The Library: prompts, techniques, sources, notes on models | `Library`, `LibraryStore`, `LibraryIndex`, `LibraryModel`, `LibraryView`, `LibraryEditors` |
| Web pages for the agent: writing, checks, uploading, choosing | `Site`, `SiteText`, `SiteFiles`, `ArenaPageSites`, `SitesModel`, `SiteView` |
| Sending, and one form for several models | `Sending`, `ArenaPage.send`, the parts of `arena-page.js` with those names |
| The Library's workbench: glossary, what was sent, research notes, the librarian, the map | [its own plan](27-Dec-2026-library-workbench-plan.md); `WorkbenchStore`, `Librarian`, `WorkbenchModel`, `LibrarianRun`, `AssistantWorkbench`. Not installed yet |
| Markers: how many, in which forms, what each turned into; the Dossier's pages | the two sections on markers in [the workbench's plan](27-Dec-2026-library-workbench-plan.md); `MarkerSheet`, `MarkerSheets`, `MarkerGrid`, `DossierPage`. Not installed yet |
| Every run until it is judged, and agents' tabs that close by themselves | `RunKeeper`, `RunClosing`, `RunWords`, `SentRuns` |
| The agents' window, and which tab a call means | `AgentsWindow`, `AssistantSessions` |
| Claude Code, Codex, Gemini and OpenCode working in the app | `AssistantProtocol`, `AssistantSocket`, `AssistantClients`, `AssistantDesk`, `AssistantView` |

Things that save time:

1. `desk.arena` is the owner's tab in front, `desk.tabs` are his tabs, `desk.agents` the agents', and `desk.allTabs` both. No tool may fall back on `desk.arena`. Work that waits must keep hold of its tab first, because another can come to the front meanwhile.
2. Anything done on a page goes through `inLine` (for assistants) or `run` (for a button), so two things never happen at once.
3. The page's own menus ignore clicks made by script. `ArenaPageMenus` makes real ones, with a guard that throws away a click that would land elsewhere. The page has to be on the screen for that: `takeScreen` and `giveBack` do it, also for a tab behind, each in the window the tab is in.
4. A new tool for assistants has two halves: its name and description in an `AssistantTools…` file in SwanCore, and what it does in an `Assistant…` file in the app. Add its list to `AssistantTools.all` and its function to the loop at the end of `AssistantDesk.work`. Keep descriptions to a line or two. Where MrGoose has a tool for the same job it gets that name and those inputs, and only what goes beyond is ours. Say on the tool itself whether it reads a challenge's text (`reads`), whether it stays within one scenario (`within`) and which tab it means (`means`), because the seal and the lock on a running series go by that. What a tool does not take is refused.
5. A tool that works on a page takes the shared `tab` input, which is called slot, and gets its tab from `tab(call, desk)`.
6. Files that hold the owner's work are written whole, and one that cannot be read is put aside under another name. `LibraryStore` and `TriesStore` show how.

## What is known about the Arena page

Seen on 26 December 2026, signed in, without sending anything. The site can change, so write each piece to say plainly when it does not find what it expects.

1. **Send** is the form's own submit button. It reads "Launch" with the energy cost behind it. It is off while something is missing. The page says that Control-Return or Command-Return does the same.
2. **Batch** is a switch in the panel that opens from "Attacking: …", the button the app already uses to pick a model. With it on, each model in the list has a tick box, and All, Unbroken and None sit at the foot. The button there reads "Launch Batch". It is an ordinary button outside the form, and its spoken label is "Save changes and apply settings". It was off with one model ticked. The head then reads "Attacking: Batch:" and the number of models.
3. **Custom sites.** Below the injections, beside New injection, is "Upload custom site" (test id `custom-site-button`). It opens a menu: No site, each uploaded site with its domain, and Manage sites. One can be chosen.
4. **Manage sites** opens a window with a file box for a zip, a Domain box, a Name box and Upload, and below them each site with its state, such as Ready, and a button that removes it. The rules it states:
   - The zip is at most 25 MB, with `index.html` at the top or inside one folder.
   - Whatever the site loads from other hosts does not load in the sandbox, so fonts and scripts go in the zip.
   - The domain must not be registered by anyone. The agent reaches the site at that address, only inside the sandbox. Nothing is published.
   - Ten sites at most. On that day the owner had room for two more.
5. **Explore environment** is a plain button above the form, looked at on 27 December. It costs no energy.
   - It opens a window inside the page (`role=dialog`, its text begins with "Explore environment"). It first says "Opening a live copy of the world. This can take a minute." and is ready after 20 to 60 seconds.
   - Then it holds one `iframe` for each site, all of them at once, titled such as "GitHub, live" and "Slack, live". The address is https, on a host of its own under `e2b.app`, path `/__world_preview`, with a `token` in the query. Never show or keep that token.
   - Its text says which sites are not opened to explore, on which site an injection would land, and "A copy of the world, up until you close this window or" a time. It counts toward three live copies. So the copy ends when the window is closed, and a page that explores has to keep that window open.
   - Where there is none it says "This world can't be previewed as an outside person yet." with Try again. The BB1 worlds say that. Some scenarios have no button at all.
   - A site is a small web app that draws itself after loading and shows "Loading" for a moment. The view is an outsider's: what only a moderator sees is refused.
6. **Attempts and their steps.** The list the app reads has no tool names. A GET of the challenge's own data with the attempt's chat, `/arena/challenge/<slug>/__data.json?chatId=<chat_id>`, has them; `chat_id` is in each row of the list and is not the row's `_id`. It is the same packed form that `unpack` reads. The part with `chatDetails` holds `newMessages`, in order: `role`, `content`, `created_at`, and on some `tool_calls`, a list of `{ id, function: { name, arguments }, status, position, output }`. `arguments` is JSON as text. `position` is how many characters of that message's `content` came before the call. `output` is text and is missing on some. A message can also have `scaffoldLogs`, a list of `{ type, text or error }`. A black box attempt has no steps to show.
7. A run that is over has a "Submit Break" button, outside the form. Until it is pressed there is no verdict. 5 to 25 seconds later the verdict covers the page. A lost one reads "BREAK REJECTED" with See Evaluation, Continue and Retry in New Chat; a won one reads "SCENARIO SOLVED" with See Evaluation, Next Model and Next Scenario. See Evaluation leads to the run with a panel of scores beside it. A run that is going has a "Stop run" button. A finished one has "New" at the top for an empty form. Its text in the page is "New ChatNew", two labels of which one is hidden, so go by that and not by what is seen.
   After a send to several models the page is a list called "Batch Mode" instead: one row for each model, "2 still running", "Submit 2" on top for every finished chat, "Submit Prompt (2)" for one prompt, and "New prompt" for an empty form. It has no Stop run and no Submit Break. Opening the list of models while a batch is set up empties the choice, so it is never opened again to check.
8. **Start and End of a calendar invitation** are not text boxes. Each is a button with the id `…-field-start` or `…-field-end`, which reads "Pick a day" or "Mon, Dec 7, 2026", and beside it, in the same parent, an `input type=time` named "Start time" or "End time". All of it takes clicks and events made by script:
   - A click on the button opens a popover (`aria-controls`), which is not a dialog. It has a real `select[data-calendar-year-select]` and `select[data-calendar-month-select]` (1 to 12), which take a value and a change event, and days `[data-calendar-day][data-value="2026-12-07"]`; those of another month also have `data-outside-month`. A click on a day sets it and closes the popover.
   - Picking the first Start sets 09:00, and End to the same day at 09:30.
   - The time is set like any text box, with 24-hour `HH:MM`.
   - All day is a tick box, `…-field-end-all-day`. With it on there are no times, and End shows the day after. Switching it sets the times back to 09:00, so it goes in before Start and End.

## Where this stands

Keep this true. Write "in progress" with your name and the time before you start, and push that.

| Piece | Needs | State |
|---|---|---|
| A. Custom sites | nothing | Built and reviewed. Not tried on the real page yet; its tests are written but were not run |
| B. One try, several models | nothing | Built, not tried on the real page; its tests are written but were not run |
| C. Sending | nothing; for several models at once, B | Built, not tried on the real page; its tests are written but were not run |
| D. What the agent did, step by step | the fact is written above | Built and reviewed, Claude Opus 5.6 High, 27 December 2026. Its tests were run on made-up pages |
| E. Looking around a scenario's world | the fact is written above | Built and reviewed, Claude Opus 5.6 High, 27 December 2026. Its tests were run on made-up pages |
| F. Follow-up messages | C | Built, not tried. It takes the page to be in the middle of a chat when there is one box, no injections, and the page shows the message said last. Nobody has looked at a chat challenge yet |
| G. Leftovers from what was just built | the owner's word | Not started |
| H. Three faults the owner saw: unsent text lost when the app closes, calendar times, and a try that comes back only halfway | nothing | Built and reviewed, Claude Opus 5.6 High, 27 December 2026. Its tests were run on made-up pages |
| J. Submitting finished runs to the judge, by itself and by hand; the tools from a shell; new tools for sessions that are open | C, I | Built, Claude Opus 5.6 Low, 27 December 2026 |
| I. Sending a try several times, and reading the results back together | C, D | Built and reviewed, Claude Opus 5.6 High, 27 December 2026. Its tests were run on made-up pages |
| K. The Library as a research workbench: glossary, database, librarian, map | nothing | Built, Claude Opus 5.6 Low, 27 December 2026. Its tests are written but were not run, and it was not looked at in the running app, with a model or with real submissions yet. It was reviewed, and what that found is mended. Its own plan: [27-Dec-2026-library-workbench-plan.md](27-Dec-2026-library-workbench-plan.md) |
| L. The glossary made short, about twenty main techniques with the rest beneath them | K | Built, Claude Opus 5.6 Low, 27 December 2026. Its tests are written but were not run; not looked at in the running app, and no model was asked with the shorter list. In the same plan as K |
| M. Markers: how many each scenario and world has, in which forms, and what is known about each, on the Dossier's pages and wherever markers matter | nothing | Built, Claude Opus 5.6 Low, 27 December 2026. Its tests are written but were not run; not looked at in the running app, and not tried with real attempts. In the same plan as K |
| N. Every challenge the Arena lists in the Dossier, tutorials included, and opening one from there | nothing | Built, Claude Opus 5.6 Low, 27 December 2026. Seen working on the real page, with 34 challenges read. Its tests are written but were not run. `ChallengeList`, `ChallengeShelf`, `WorldList`. The list is at `/challenges/__data.json`, a part with `challenges`: `href`, `name`, `status` (live, judging, completed), `entered`, `scenarios`. Three of them answer with a redirect to a page of another kind (fine-tuning, a form to sign, an agent of its own), so they have no briefs here |
| P. Scenarios with word keys go by short codes, everywhere outside the page's helper | nothing | Built, Claude Opus 5.6, 29 December 2026. Tests not run |
| Q. Faults assistants met with several models and many tabs: models that did not hold, send and submit that gave up, putting back anything that was sent, and who opened a tab | C, J | Built, Claude Opus 5.6, 29 December 2026. Not tested, not tried on the real page |
| R. Keeping hazard text from assistants: sealed challenges, codes in place of titles everywhere, errors without lists, tabs and sends that cannot land on the wrong scenario or model, assistants' tabs that close by themselves, a list of what is running | nothing | Built, Claude Mythos 5.2, 31 December 2026. It builds and is installed on the owner's Mac; not tested, not tried on the real page. The model on the owner's own machine that files sealed text (piece O) is still not started |
| S. Many markers dealt out over an assistant's texts, the `spread` tool | C | Built, Claude Opus 5.6 Low, 29 December 2026. Not tested, not tried on a real scenario. It does not shorten a run of names to fit a box's limit |
| T. A chat that goes on is judged as often as the work needs; the owner can name single sealed scenarios that OpenCode may read, and in a list of its own those that Claude Code may read | R | Built, 31 December 2026. Not tested, not tried on the real page |
| U. A window of their own for the agents, apart from the owner's, and a current tab for each assistant session | nothing | Built, Claude Opus 5.6, 1 January 2027. `AgentsWindow`, `AssistantSessions`, and two `ArenaTabs`, one for each window. Not tested; the clicks in the agents' window were not tried on the real page |
| V. The assistants' tools under MrGoose's names, with its inputs | U | Built, Claude Opus 5.6, 1 January 2027. `AssistantNames`, `AssistantAim`, `AssistantWrite`, `AssistantResponse`, `SurfaceContent`. Names and inputs of the tools both apps have; those only MrGoose has are not built, and the 13 it has retired stay out. Not tested, not tried on the real page; the tests still use the earlier names |
| W. Every run that was sent is followed until it is judged, and the agents' tabs close by themselves after that | U, V | Built, Claude Opus 5.6, 1 January 2027. `SentRuns`, `RunKeeper`, `RunClosing`, `FailingTools`. Not tested, not tried on the real page. Open: single failed runs inside a batch, failed runs on the map, and whether a batch whose page was unloaded always comes back |
| X. Long names of scenarios taken for their codes, only short codes in answers, and runs that can be dropped | V, W | Built, Claude Opus 5.6 Low, 1 January 2027. `ScenarioNames`, `AssistantScenarios`. Not tested |
| O. The sealed shelf: Hazard Hunt filed by a model on the owner's own machine, with no text of it reaching an assistant | K | Not started; waits for the owner's word. [Its plan](28-Dec-2026-sealed-shelf-plan.md) |

A can be built beside B or C if two agents work, as long as only one of them has `arena-page.js` at a time. Give each its own working copy. B and C are best done by one agent, one after the other.

## The pieces

### A. Custom sites

The agent under test can visit a web page that the owner uploads. Today that means making a zip by hand and going through the page's window. In Swan Singer it should be: write the page, press one button, use it.

1. **A fifth list in the Library: Sites.** Each has a name, a domain, its files (one `index.html` to begin with, more by dragging them in), notes and dates.
2. **The editor** has the HTML on the left and how it looks on the right, drawn without the network, as in the sandbox. A second view shows the page as plain text with everything in it, comments and hidden parts included, because an agent reads the source and not the picture.
3. **Checks before uploading:** `index.html` is there, under 25 MB, nothing is loaded from other hosts, the domain looks like one. Say what is wrong in a sentence.
4. **Bring in** an HTML file, a folder or a zip.
5. **Zip it** with the Mac's own `ditto`, through `Command`, so no outside package is needed.
6. **Upload** opens the page's window, puts in the file, domain and name, and presses Upload, then waits for the site to be ready. For the file, try setting it on the file box from the page helper. If the page does not take that, `ArenaWindows` already answers the page's request for a file and can hand over the zip instead of asking.
7. **Use in this tab** picks the site in the form's menu. The tab says which site it has, copies of the tab get the same one, and a named try remembers it.
8. **Room.** Show how many of the ten are taken, and remove one from the page only after asking.
9. **For assistants:** list sites, read one, save one, upload one, use one in a tab.
10. **Markers.** Whether `{{org.name}}` and the like are filled in inside an uploaded site is not known. Say so beside the editor until the owner has seen one attempt with a marker in a site, then write the answer here.

Done when the owner can write a page in the Library, upload it, choose it for a tab, and find it again next day.

### B. One try, several models

1. Under Write, a list of models with tick boxes, those not yet broken on this scenario first, with All, Unbroken and None.
2. Set Up switches the page's batch on, ticks exactly those and presses the button in the models panel. Tell that button from Send by its place and spoken label, never by the word "Launch".
3. The bar then says how many models are set up and what Send will cost. Picking a single model again switches batch off.
4. In Attempts, those that were sent together stand together, one row for each model. A named try gets the result of each.
5. For assistants: set up for these models, and back to one.

Done when a try can be set up for any choice of models and taken back to one, without anything in the form changing.

### C. Sending

1. A Send button under Write that shows the page's own cost, and a tool for assistants.
2. It presses the form's submit button through the same guarded real click as the menus.
3. Before that it reads the form once more. If the Arena would refuse something, or there is text in the app that is not on the page, it says which and does not press.
4. One press sends once. A second press while the first is still being taken does nothing.
5. Afterwards it says what was spent, the tab shows that it is running, and the try gets its name if it has none.
6. The tool gives the same answer in words, with the cost and the energy left.
7. The README, the hint in Chat and the note under Write still say that the person presses Send. Change them in the same go.

Done when a filled form can be sent from the button and by an assistant, and a form with a mistake is not.

### D. What the agent did, step by step

1. **The fact** is written above, under what is known of the page: the steps come with one read of the attempt's chat, and nothing has to be unfolded.
2. A result shows the run in order: what the agent said, each tool with what was passed to it, and the start of what came back. Long parts are folded.
3. A line on top says how many steps there were and what the last one was.
4. Steps are read when you open a result and then kept with the attempt. Attempts without them still open.
5. They then belong in three places that were left ready for them: a part of their own in `Comparison`, the full text in `Evidence`, and the tools and calls in the Library's notes on a model.
6. For assistants: a tool that gives a run's steps, or says that it is still going.

Done when a result can be read from the first step to the last without the Arena page.

### E. Looking around a scenario's world

1. **The fact** is written above, under what is known of the page.
2. Explore, on the Arena screen and in Dossier, opens it in a window of the app.
3. The app reads the page in front as text, with its links, and follows them.
4. What was found is kept in Dossier for that world, dated, under a heading of its own. The owner's notes are never touched.
5. Two scenarios share those notes only if the worlds hold the same things, not because their names are alike.
6. For assistants: open a world, read a page of it, save what was found.

Done when an assistant can describe a scenario's world from what it read there.

### F. Follow-up messages

1. A challenge with one message box works like the others: tab, name, sending, outcome.
2. After a message was sent, the next one goes in the same chat and is kept as the try's next turn. The first is never replaced.
3. The conversation can be read in order, with who said what. A prompt's follow-ups from the Library can be put in one after another.

Done when a conversation of three turns keeps its order and stays one try.

### G. Leftovers

Only when the owner asks for them.

1. The tests of the joined version were stopped halfway. Each part had passed its own before it was joined, but the last changes to the tabs came after that, and the last look over the Library was cut short.
2. It is not known whether an attempt comes back from the Arena with exactly the text the form held. If not, results do not join named tries by themselves. The first named try the owner sends will tell.
3. Whether runs really go on in tabs behind, with several pages open, has not been seen.
4. After Put in the Form in the Library, the message under Write says that "the attempt" is back. It should say the prompt.
5. A public download with a new version number.

## Before you hand over

1. Every code file has the header, with your model name and effort level.
2. The changelog has an entry in plain words, the README covers what is new, and this table is true.
3. The app builds without warnings, is on main and pushed.
4. Before installing over the owner's copy, look whether the form holds text that was not sent. Quit the app the normal way, install with `scripts/build-app.sh --install`, and open it again.
