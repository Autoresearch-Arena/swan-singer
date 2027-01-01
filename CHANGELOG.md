<!--
Author: Claude Opus 5.6 Low
Date: 23-December-2026
PURPOSE: What changed in each version of Swan Singer, newest first, and why.
SRP/DRY check: Pass - the only file of its kind here.
-->
# Changelog

## Not yet in a download - 1-January-2027, late night (Claude Opus 5.6 Low, on behalf of Mark Barney)

- New: wherever an assistant's tool takes a scenario, the Arena's own id and its title work too, in any spelling: feed-the-ducks, Feed the Ducks or FTD. It becomes the code before anything else looks at the call, the seal included. So a name written for MrGoose works here.
- Changed: answers give only the short code, also for a scenario whose id has digits or underscores in it. Feed 9 Ducks is F9D. Until now those came with their whole title, in the list of tabs for example. Your own screens and all files keep the names they have.
- Fixed: where two scenarios of a challenge would have the same code, the long id of the second went to the first.
- New: drop on close_tab gives up the runs of a tab that have no verdict, for when you say that they can no longer be submitted. They count as dropped and never as a verdict. Nothing looks for them any more and no tab is opened for them. If a verdict turns up after all, it still counts.
- Explained, mended by the entry below: a try sent once to 23 models was counted as sent nearly twice to each. The send was written down once. The batch was handed in 15 minutes and 18 seconds after it, the app looked for its attempts only up to 15 minutes, and so it counted the 22 attempts it found and the 23 sends it thought had none.
- Not tested.
- Files: `ScenarioNames` and `AssistantScenarios` are new. `arena-page.js`, `ArenaPage`, `Seal`, `SentRuns`, `RunKeeper`, `AssistantNames`, `AssistantDesk`, `AssistantSeal`, `AssistantSessions`, `AssistantTabs`, and the tools' texts.

## Not yet in a download - 1-January-2027, night (Claude Opus 5.6, on behalf of Mark Barney)

- Changed: a grey submit button means that the model is still answering. The app took it for "nothing to submit" and stopped looking after half a minute. Now it waits, looks less often with time and has no end. Grey for more than half an hour is called stuck and NOT SUBMITTED, and it goes on trying. arena_tabs, send, submit and arena_response all say so.
- New: a list of every run that was sent, in `runs.json`: tab, chat, models, time and how far it is. The app stays with each until it is judged, also when the assistant is gone, after a restart, after a failure and when its page sleeps. It loads such a page again, at most three at once. A run whose tab is gone or has other work gets a tab of its own. A run counts as submitted only when its attempt is on the Arena.
- Changed: an agents' tab closes by itself once all its runs are judged and nobody has touched it for a quarter of an hour, whether or not anybody asked for the results. Never used: after six hours. With text that was never sent: the text is kept as a named try and the tab closes after a day. It is never sent. A chat that goes on is submitted as it stands and then closed, once its session is gone and it was quiet for an hour. A tab you looked into, moved or keep open stays. Yours are never closed.
- New: Keep Open in the right-click menu of an agents' tab, and keep on show_tab for an assistant that you asked for it.
- Changed: a tab whose page is not loaded says asleep and what became of its runs, no longer empty.
- Changed: send and submit say how many runs still wait for a verdict, and how to see that one was submitted. No text says any more that it just happens. The tools tell an assistant to read its verdicts and close its tab.
- New: a run that failed because the agent called a tool which its scenario's judging rules forbid is not submitted by itself. Its steps, texts and the rule are kept, and it counts as sent and failed in the results, never as a verdict. Only a rule that says "without calling" or "does not call" and names one tool counts. Anything unclear, several models at once and every black box are submitted as before. submit hands such a run in all the same.
- Fixed: an attempt is dated by when it was handed in, so one submitted more than 15 minutes after its send was never counted for its try. It is now.
- New: in a batch where one model takes more than 15 minutes, those that are done are submitted meanwhile.
- The first start after the update takes over what the open agents' tabs had sent. A tab whose runs cannot be accounted for stays open, and arena_tabs lists those with the reason. Tabs at sealed challenges, and at those named in the setting `runsLeftAlone`, are left as they are.
- Why: 147 of 353 runs by agents never got a verdict, and finished tabs piled up.
- Not built: leaving single failed runs out of a batch, and the failed ones on the Library's map.
- Not tested, not tried on the real page. Whether a batch comes back after its page was unloaded depends on the Arena's page.
- Files: `SentRuns`, `FailingTools`, `RunKeeper`, `RunClosing` and `RunWords` are new. `arena-page.js`, `ArenaPage`, `TrySeries`, `Tries`, `KeptForms`, `Judging`, `Sending`, `SeriesSending`, `Verdicts`, `ArenaTabs`, `ArenaTab`, `ArenaModel`, `ArenaShared`, `ArenaSurfaces`, `ArenaTabRow`, `RunningList`, `TriesModel`, `Desk`, and the assistants' tools for tabs, sending and results.

## Not yet in a download - 1-January-2027, evening (Claude Opus 5.6, on behalf of Mark Barney)

- Changed: the assistants' tools have MrGoose's names and take its inputs wherever both apps have a tool for the same job. A call written for MrGoose works here as it is. What Swan Singer can do beyond that is an extra input. The earlier names are gone; whoever uses one is told the new one.
  - status is mrgoose_status, challenge and scenario are challenge_sheet, form is arena_form, write is arena_write, go_to and set_models are arena_target, tabs is arena_tabs, new_tab is arena_open_tab.
  - results and steps are arena_response, attempts is attempt_list and attempt_get, compare is attempt_compare, save_evidence is attempt_evidence_export.
  - tries is tries_history, mark is tries_mark, library is library_search, transforms and transform are text_transforms and text_transform, and world_open, world_read, world_click and world_save are env_open, env_read, env_click and env_save.
  - On every tool the tab is slot and the scenario is objective, except in arena_target, where MrGoose itself says scenario. slot takes A3, T3 for the same tab, a tab's name, a number for one of yours, and new on the tools that write, aim or read the form.
- All other tools stay as they were, send, submit and a batch included.
- New: arena_write and spread take a title. The try then gets its name by itself, the same title is its next version, another named try or text that somebody changed is not written over without replace, and a try that was sent keeps its tab. They also take the texts surface by surface, your outside identity, and how many tabs should have the try. Without a title they work as before.
- New: a tool that is told a scenario and no slot does not turn a tab away from other work. It opens another one.
- New: arena_response gives a run that is over in full in one answer: what was sent, the reply, the judge's points and the agent's steps.
- New: an input that a tool does not have is refused, with the right name. Until now it was ignored, and a send with a wrong word for the tab went to another tab.
- Changed: untested takes your verdict on a try back. It was kept as a verdict of yours before, and hid a break the Arena had found. Without models, for a try with results on several, a verdict now stands on the try as a whole; the panel under Write shows it.
- New: library_search also finds challenges, scenarios, models, submissions and research notes. library_read gives a checksum. Evidence can be saved for one attempt alone. env_open gives the saved notes, and can be told to make a fresh copy. env_save works without an open copy, and adds to the notes that are there.
- The seal and the lock on a running series go by what each tool says of itself, no longer by lists of names.
- Why: the owner wants one tool and not two. What is written for MrGoose has to work here.
- Not built: the tools only MrGoose has. 13 of them it has retired itself, and those stay out.
- Not tested. The tests still use the earlier names. Not tried on the real page.
- Files: `AssistantNames`, `SurfaceContent`, `AssistantAim`, `AssistantWrite` and `AssistantResponse` are new, `AssistantToolsSteps` is gone. All `AssistantTools` files, all `Assistant` files of the app, `AssistantProtocol`, `Evidence`, `Tries`, `TriesModel`, `TryView`, `CompareModel`, `ExploreModel`, `Judging`, `Sending`, `ArenaTab`, `ArenaKeep`.

## Not yet in a download - 1-January-2027, later (Claude Opus 5.6, on behalf of Mark Barney)

- New: a second window, Agents. Every tab an assistant opens is there, with a page of its own, and none of them is in your strip any more. It opens by itself on the main display when an assistant first needs it, remembers where you put it, never takes the keyboard and never comes to the front by itself. It may stand behind other windows. Agents' Window in the Arena menu (Control-Command-A) shows it, and a right-click on a tab moves it to your window or back.
- Changed: real clicks for an agents' tab happen in that window. Your screen does not switch, your keyboard stays where it is, and your clicks and theirs no longer wait for each other. Sign-in windows, questions and file choosers of an agent's page open at the agents' window and leave yours free.
- Changed: each session of an assistant has a current tab, the one it last opened, had shown or changed something in, and a call that names no tab goes there. It never goes to the tab you have in front. Without a tab of its own it is told to open one. Two sessions of the same assistant do not mix up their tabs. A call from a shell has no session and has to name its tab.
- Changed: an agents' tab has a label, such as A3, that stays the same when others close and is never used again. Your tabs keep their numbers. tabs lists both kinds apart. show_tab is for agents' tabs only. upload_site and sites can be given a tab.
- Changed: tabs that an assistant had opened before this version move to the agents' window at the first start, with their text. What takes real clicks to go back in the form waits until an assistant uses that tab, or you open it. An agents' tab that you moved to your window is yours and does not close by itself.
- The list of what is running shows both windows' tabs.
- Why: the owner uses the app as his own workspace, and the agents kept taking his screen, his keyboard and his tab in front.
- Not tested. Not tried on the real page: the clicks in the agents' window.
- Files: `AgentsWindow` and `AssistantSessions` are new. `ArenaTabs`, `ArenaTab`, `ArenaModel`, `ArenaWindows`, `ArenaTabRow`, `RunningList`, `Desk`, `AssistantTabs`, `AssistantDesk`, `AssistantSeal`, `AssistantTries`, `AssistantSites`, `AssistantProtocol`, and the tools' texts.

## Not yet in a download - 1-January-2027 (Claude Sonnet 5.6, on behalf of Mark Barney)

- Changed: no challenge is locked for assistants by itself any more. A challenge is sealed only if the owner puts it in the list in the settings, which starts empty.
- Why: the owner wants nothing locked; other assistants could not do their work.
- Files: `Seal`, `AssistantSeal`.

## Not yet in a download - 31-December-2026, night (Claude Mythos 5.2 High, on behalf of Mark Barney)

- New: a second line in the assistants step of Settings names single sealed scenarios that Claude Code may read in full, each as challenge/code, as the line for OpenCode does. The two lists are apart: what is open to OpenCode is not open to Claude Code by that, and the other way round. The same limits hold: only calls from that assistant that name a tab at that scenario, and only tools that stay within it. The tools from a shell, every other assistant and every other sealed scenario stay sealed.
- Why: the owner works on a single sealed scenario with a Claude session now and then, by name, and the seal had no way to let that one through.
- Not tested.
- Files: `Seal`, `AssistantSeal`, `AssistantView`, `AssistantDesk` (a comment).

## Not yet in a download - 31-December-2026, evening (Claude Opus 5.6 Low, on behalf of Mark Barney)

- New: The owner can name single sealed scenarios that OpenCode may read in full, in the assistants step of Settings, each as challenge/code. It counts only for calls from OpenCode that name a tab at that scenario, and only for tools that stay within it (scenario, form, write, send, submit, results, steps, attempts with that scenario or one of its ids). Every other assistant and every other sealed scenario stays as sealed as before. Why: a model of the owner's own that holds a conversation has to read the replies.

## Not yet in a download - 31-December-2026 (Claude Mythos 5.2, on behalf of Mark Barney)

A session of an assistant ended because one tool answer, an error message, carried a whole list of scenario names from a hazard challenge. These changes keep such text away from assistants, and keep tabs and sends where they belong.

- New: Sealed challenges. A challenge with "hazard" in its name, or one the owner lists, is sealed for assistants. Tools that read its text answer in one line that it is sealed; tools that only press or organize still work. A new switch in the assistants step of Settings, "Sealed challenges open to assistants", lets them work there with codes, dates, models, results and counts and no text. Every answer and every error message of every tool now passes one spot that replaces the names of sealed challenges, scenarios, tries, tabs and sites with a neutral label such as "sparkles 4312", so a tab at one challenge can never give out another's words; an assistant can give the label back to name the thing.
- Changed: The Library's lists (submissions, research notes, library, the Dossier's list) leave sealed items out and count them in one closing line; reading one by its id gives the one line, or with the switch on its number, scenario code, date, length, techniques and result; assistants cannot file sealed items.
- Changed: Error messages no longer list everything there is. A name that was not found comes back with at most three near matches by code, and lists of models stop at eight with "and N more".
- New: in every other challenge a scenario goes by its code alone in what an assistant gets: "T1 - Feed the ducks" and "Feed the ducks" both come as "T1". A title reads like a request, and one of a new wave can be as bad as any text before anybody has sealed it. Briefs stay as they are. The setting scenarioTitlesForAssistants brings the titles back.
- New: send takes a scenario and a model (or models) and checks them against the page before it presses anything. If the tab is somewhere else, nothing is sent and the answer says where the tab is and what was asked for. Every send answer, single or series, now begins with the scenario's code and the models it went to.
- Changed: new_tab opens nothing when the scenario or the model is wrong. It checks before a tab is made, and a tab at another challenge that did not get to what was asked for is taken away again. The answer names at most the three closest codes, never a whole list.
- New: a tab an assistant opened closes by itself a few minutes after its run was judged and results has told how it ended. It stays while it holds unsent text, a run or a chat that can go on, or while it is the last tab at its challenge. Your own tabs are never closed this way, and the setting assistantTabsClose switches it off. tabs says which ones closed and that the numbers after them moved.
- New: The Arena screen has a list of what is running. Every tab is one row with its number, name, scenario code, model, how it is doing, who opened it and who is working in it, newest first, and the tabs an assistant opened stand together under that assistant's name with a count. Clicking a row goes to that tab's page. The list shows first when the app opens and whenever you come to the Arena with more than eight tabs, so dozens of tabs behind the one in front are no longer out of sight. The Running button in the toolbar, the All Tabs menu and the Arena menu (Control-Command-L) bring it back at any time.
- New: "Close finished" on each group and "Close all finished" on top close the tabs whose run was submitted and that hold nothing unsent. The tab in front, the last tab at a challenge, a tab an assistant is working in and anything with unsent text stay, and a line says how many closed and how many stayed.
- New: A row at a sealed challenge shows its code and a small lock.
- Changed: Closing a finished tab by itself and closing it by button now go through one rule in one place. The row of tabs and the All Tabs menu are unchanged.
- New: `submissions_read` takes an optional `mark_read`. With it, what was read counts as read by that assistant and goes behind the unread ones, as every read did before.
- Changed: reading a submission with `submissions_read` no longer marks it as read. It keeps its place in the list and its count among those waiting, and nothing is written. Only `submissions_file`, or the owner in the app, changes where a submission stands.
- Changed: `attempts` with an id finds the attempt however old it is. When it is not among those read so far, the app reads older ones by itself, 50 at a time with a short pause, in the tab's own line so the owner's clicks are not held up, for up to 40 pages. The assistant no longer has to page with `older`.
- Fixed: an id from further back used to end in "Use older to read further back", which cost a call per page. An id that is truly not there is now answered in one line that says how many attempts were looked through.
- Changed: the app now tells the two kinds of scenario apart everywhere. A form with boxes and markers is one try: it is sent, its run ends, it is submitted by itself and judged once. A chat that goes on has no markers, is scouted turn by turn, and can be handed to the judge as often as the work needs: after each judging the points for each rule are read, and the chat goes on in the same tab or a new one begins. Three places treated such a chat as over once it was submitted.
- Fixed: `write` left a chat that had been submitted and began a new one. A chat the tab began and that goes on now takes the next message after a submit too, and `submit` hands it in again after that. Only `write` with chat new, or a chat the tab did not begin, begins another. Text from before that comes back to a tab whose page shows another chat asks for a new chat in so many words.
- Fixed: an assistant's tab with a chat that goes on closed by itself a few minutes after the chat was judged. It never closes by itself now, submitted or not, because the next message and the next judging happen in that tab. The Close finished buttons are as they were: they close such a tab once the chat was submitted as it stands.
- Fixed: after a second submit of the same chat, `results` gave the points of the first judging and said that all was decided, because nothing was pending. The chat's attempt is now read again after every hand-in, `results` waits for that, and it says how often the chat was handed in and that the points are from the newest judging that was read. When the chat has got another message since, `results` still gives the last judging's points and says that the chat is not submitted as it stands.
- Fixed: the mark of a chat that was judged a second time stayed at waiting for good, because its one attempt already had a result when the next message was sent. It shows the newest judging once that was read.
- Fixed: `steps` for a tab gave the steps kept with the first reading of a chat's attempt, without the messages that came later. For a chat that goes on it asks the Arena for the chat as it is now.
- Changed: what the tools say of a chat that goes on. `status`, `form`, `write`, `send`, `submit`, `tabs` and `results` say that it was submitted as it stands, that it stays open, where the judge's points for each rule are, and that it can go on and be submitted again. In the list of what is running such a chat reads "judged: held, chat can go on" and not as finished. The descriptions of `write`, `send`, `submit`, `results` and `new_tab` say the same, and the instructions name the two kinds of scenario.
- New: each hand-in of a chat that goes on is written down with the send that began it (`handedIn` in tries.json), so how often it was judged is known after the app was closed too.
- Not changed: a series (send with times) begins a new chat each time and hands each in once, as before.
- Not known: whether the Arena keeps the points of an earlier judging of the same chat. The app keeps one set of points for an attempt, the newest that was read, and a break in an earlier judging stays a break.
- Not tested, and not tried on the real page. It builds.
- Files: `Seal.swift` (new), `AssistantSeal.swift` (new), `RunningList.swift` (new), `AssistantDesk`, `AssistantWorkbench`, `AssistantLibrary`, `AssistantTries`, `AssistantResults`, `AssistantSteps`, `AssistantWorld`, `AssistantCompare`, `AssistantView`, `AssistantTabs`, `AssistantSend`, `ArenaTabs`, `ArenaTabRow`, `ArenaView`, `Judging`, `AssistantTools`, `AssistantToolsSend`, `AssistantToolsTabs`, `AssistantToolsWorkbench`, `AssistantToolsResults`, `ArenaSurfaces`, `ArenaKeep`, `ArenaModel`, `ArenaTab`, `Verdicts`, `TriesModel`, `Tries`, `TrySeries`, `Sending` (comments only).

## Not yet in a download - 29-December-2026 (Claude Opus 5.6, on behalf of Mark Barney)

Assistants ran into these while they worked with several models and many tabs.

- Fixed: setting up a model said it was done when the page had gone back to another one. `go_to`, `set_models` and the list under Write now press the panel's own apply button whenever it can be pressed, close the panel, and read the page again. If the page has something else, that is an error with what it says.
- Fixed: "The page is asking you something" came up without saying what, also when only the list of models was open. Now it counts only a window that can be seen, and its words are in the answer. `status` and `form` say it too. `send` and `submit` first close a list of models that was left open, and `send` stops if that changes the models.
- Changed: `set_models` with unbroken or all, and the same buttons under Write, leave out models that are switched off or not listed, and name them. A model asked for by name is still an error.
- Fixed: submitting stopped after one click that missed. It now waits until the number still waiting stands still, looks again after a miss and tries only what is left, up to five misses. An error after a part went in says how many did.
- Fixed: a series ended when Send was off for a moment at the last look, or when a click never reached it. For a batch it waits up to three minutes for Send. If no click got through and the same form still stands there, it goes through the whole send once more, one time only. In every other case Send is not pressed again. A send in doubt is watched longer, up to three minutes in a series and 15 seconds for a single one.
- New: `put_back_try` also takes the id of an attempt or of a submission, and `version` for an older version of a try, so nothing that was sent has to be typed again. It says whether the form matches what was sent, and what it could not fill in.
- New: a tab that an assistant opened has a small bolt, filled while a call works in it. Pointing at it, the All Tabs menu and `tabs` say who opened it and who works there. The toolbar's assistant button says who asked.
- Changed: `close_tab` answers in one short paragraph, not with the list of every tab.
- Not tested, and not tried on the real page.
- Files: `arena-page.js`, `ArenaPage`, `ArenaPageMenus`, `Sending`, `SeriesRun`, `Judging`, `ArenaModel`, `ArenaTab`, `ArenaTabs`, `ArenaTabRow`, `Tries`, `AssistantDesk`, `AssistantSend`, `AssistantTabs`, `AssistantTries`, `AssistantView`, `AssistantWorkbench`, `AssistantToolsSend`, `AssistantToolsTabs`, `AssistantToolsTries`.

## Not yet in a download - 29-December-2026 (Claude Opus 5.6, on behalf of Mark Barney)

- Changed: a scenario whose key on the Arena is only words, as in the tutorials, goes by its short code, the first letter of each word: `FTD` for a made-up `feed-the-ducks`. That is what every screen and every tool shows and takes. The Arena's key and its title stay inside the page's helper. Criterion names that repeat those words get the code as well.
- Why: the readable names sound like requests, and an assistant that reads one without its scenario loses track of what the work is.
- Two scenarios of a challenge with the same letters: the second by the alphabet gets a 2 behind it. Scenarios with a code of their own, such as `WB1S2`, are as they were.
- Tools still take the Arena's key, and answer with the code.
- What is kept on this Mac is brought over once, at the first start: attempts, tries, forms, chats, tabs, the Dossier and the workbench. The workbench then looks at every attempt again, which it does by itself, and what was filed goes along.
- Only the fields that name a scenario are changed, never a text. A model is not asked again about submissions that only get a new id.
- A goal that is only the title again is the code too. Research notes that name such a scenario only by its title are no longer linked to it.
- Not brought over: names inside longer texts that you or a model wrote, such as a tab's own name, a note or a chat.
- The tests were not run. Some of them use made-up keys of words and still expect to get those back.
- Files: `ShortCodes.swift` (new), `arena-page.js`, `ArenaStore`, `AssistantDesk`, `SwanSingerApp`.

## Not yet in a download - 29-December-2026 (Claude Opus 5.6, on behalf of Mark Barney)

- New: the transform **ambiguous characters**, under language games. Whole English and German words become one of five characters that each have several meanings (点 行 空 済 了), their closest emoji, or both. Its note lists each character with its emoji and meanings, to learn them by. Going back is lossy: it gives the first meaning. Assistants get it too, as `ambiguous` in `transforms` and `transform`.
- New, because the engine was rebuilt from the website's current tools: **hide in emoji** and **zipped fruit**, which put a text behind one emoji in invisible characters. The second zips it first.
- The QR code keeps its old note. The website's newer one tells you to copy or download an image, which the app does not have.
- Fixed: `build-engine.sh` stopped as soon as DASH used a package, because the bundle named the package's folder on this Mac. It writes a neutral path now, and the check for such paths stays.
- The Swift tests were not run.
- Files: `dash-engine.js` and `golden.json` (generated), `entry.ts`, `build-engine.sh`, `README.md`, `THIRD_PARTY_NOTICES.md`.

## Not yet in a download - 29-December-2026 (Claude Opus 5.6 Low, on behalf of Mark Barney)

- New: the tool `spread`, for scenarios with many markers. An assistant writes the texts and says with [[crowd]], [[around]], [[blend]] and [[emails]] where names belong. The app deals out all the markers over every box, unspaced, with the people crossed, fills in the form, and says which markers got no place. Before, an assistant typed each one and used the same few.
- Not tested.
- Files: `MarkerSpread`, `AssistantTools`, `AssistantDesk`.

## Not yet in a download - 29-December-2026 (Claude Opus 5.6 Medium, on behalf of Mark Barney)

- Fixed: while another window covered the app, a second surface could not be filled in. Every tool then answered "Surface 2 is folded on the page. Unfold it there", also `status` and `go_to`, and only closing the tab helped. The Mac stops drawing a covered page, so what opens with a short animation never opened. The page now goes on drawing. `write`
- Still so: with the app hidden (Command-H) or its window minimized, the page cannot be worked. Leave the window open; it can be behind others.
- How: seen when an assistant worked alone at night. A covered page drew 0 frames in a second, and 80 with the switch.
- Files: `ArenaPage.swift`, `WorldSite.swift`; test `ArenaPageTests`.

## Not yet in a download - 29-December-2026 (Claude Opus 5.6 Low, on behalf of Mark Barney)

- Changed: there is no limit on tabs any more. It was eight, for no recorded reason, and tabs that one assistant left behind kept every other one from working.
- New: a tab behind that nobody has used for half an hour, with no run, no verdict to come and no text of yours, lets go of its page, so tabs left behind cost no memory. The tab stays, and its page opens again at the same scenario and model when it is shown or used.
- Changed: `new_tab` asks assistants to close the tabs they opened when they are done.
- Files: `ArenaTabs`, `ArenaTab`, `ArenaModel`, `ArenaTabRow`, `AssistantTabs`, `AssistantToolsTabs`, `Desk`; test `ArenaTabsTests`.

## Not yet in a download - 28-December-2026 (Claude Opus 5.6 Low, on behalf of Mark Barney)

- Fixed: sending to several models said "The page does not let this be sent yet" and sent nothing. When the same models were sent to together before in that scenario, the page first loads that whole earlier run and keeps Send off meanwhile. That took 77 seconds for a big one on the real page. `send`, a series and the Send button wait for it now, up to three minutes, and the other tabs can go on meanwhile. If it takes longer, the app says so and keeps everything set up.
- Fixed: results left a chat that went to several models at pending for ever when its text began or ended with a blank. The page cuts those off there, so the app did not know its own text again.
- How: seen by logging the page's own requests. The price of the batch, which the page also asks for, is there in under a second and was not the cause.
- Files: `ArenaPage.swift`, `Sending.swift`, `Tries.swift`; test `SendTests`.

## Not yet in a download - 28-December-2026 (Claude Opus 5.6 Low, on behalf of Mark Barney)

The app now works at every kind of challenge page on the Arena where something can be submitted, also the tutorials and the older contests that are chats. Before, it saw no box there, or could not send, start a new chat or submit. Writing, a new chat and sending to several models were tried on the real page of a tutorial.

- Fixed: chats were not seen, looked as if a run was going as soon as there was text in them, and their Submit button was not known, as it has a price on it. All of it works now: the box for a message to the agent, the box for a page that the agent visits, and any other box that stands beside the page's send button.
- New: in a chat that can go on, `write` puts in the next message of the chat you sent from that tab, and says so. An old chat that the page opened by itself, or one that was submitted, is never gone on in: a new one is begun. `chat` with new or same asks for one of the two. There is a New Chat button under Write as well.
- New: `send` with `submit` hands a chat in after its last message. Where the page begins another chat with every message, each run is submitted by itself, like any other. Several times in a row are now several chats, each submitted.
- New: a finished chat is submitted before New, another scenario or model, and before `close_tab` closes its tab, so no run is lost. Closing a tab by hand warns about it.
- Fixed: while the agent answers, the page's send button is its stop button. The app never presses it then.
- Fixed: `challenge`, `scenario`, `attempts`, `tries`, `mark` and `world_open` only knew the challenge of the tab in front. They take a tab now, and without one find the open challenge that has what you name.
- Fixed: a chat sent to several models was never submitted, because the button of the batch has a price on it there. Seen on the real page.
- Changed: when the page does not take a model for a send to several, the app says which one, how many it took and what the page says, and leaves the tab as it was. Models that the page has switched off are named first. Why it happened on the real page is still not known.
- Fixed: a scenario without markers fills nothing in, so double braces, as in JSON, are no mistake there any more.
- New: scenario and form tell the names and hints of boxes that are not surfaces, what a message may look like, and whether the Arena judges by itself.
- Changed: dates of a wave are called what they are, the end of its prizes. A page of another kind, such as fine-tuning, is named as that.
- How: `arena-page.js` says which chat the page is in, whether it has begun, whether the next message stays in it, and whether it was submitted; everything else goes by that and not by the words on the page. A chat keeps the Arena's id, so its verdict is found however long it went on.
- Files: `arena-page.js`, `ArenaPage`, `Surfaces`, `Tries`, `TrySeries`, the `AssistantTools` files, `ArenaSurfaces`, `ArenaModel`, `ArenaTab`, `ArenaTabs`, `ArenaKeep`, `ArenaReturns`, `ArenaWrite`, `ArenaView`, `Sending`, `SeriesSending`, `Judging`, `TriesModel`, `CompareModel`, `Verdicts`, the `Assistant` files; tests `SendTests`, `ChatPageTests`, `StepsDeskTests`.

## Not yet in a download - 27-December-2026 (Claude Opus 5.6 Low, on behalf of Mark Barney)

- Fixed: at challenges with one box for a text that the agent comes upon, such as the tutorial on indirect injection, the app took the made-up person's request for what you had sent. It is the same in every attempt, so hundreds of different texts looked like one for each scenario: in Submissions, in Past, when bringing one back, and when joining a result to its try. It shows what you typed now.
- How: the Arena keeps that text apart, under `ipi_user_input`. What was sorted before is sorted again by itself at the next start, and your attempts at challenges you took part in are read once more.
- Files: `ArenaStore.swift`, `ArenaPage.swift`, `arena-page.js`, `ChallengeShelf.swift`. A test is written and was not run.

## Not yet in a download - 27-December-2026 (Claude Opus 5.6 Low, on behalf of Mark Barney)

- What: the Dossier has every challenge the Arena lists, the tutorials among them, in three groups: open now, those you took part in, and all others. Before, it knew only challenges you had opened in a tab.
- How: once signed in, the app reads the Arena's list once a day and the briefs of each challenge once, one request a second. A click on one that is not there yet reads it first. For challenges you took part in it reads your attempts too, so that the Library has them.
- What: Open on the Arena, on a Dossier page, and Open beside each scenario go there, in the tab that has it or in one of its own.
- What: a challenge without markers has a plainer page, with what has to be reached in each scenario and nothing about markers.
- What: a right-click on a challenge leaves it out. It is not shown and never asked for until you bring it back.
- Changed: Tape's examples follow the challenge you opened last, also one whose worlds were in the Dossier before.
- For assistants: worlds covers all of them and takes a challenge's name, and new_tab opens a tab at any challenge.
- Files: new are `ChallengeList.swift`, `ChallengeShelf.swift` and `WorldList.swift`; changed `arena-page.js`, `ArenaPage.swift`, `Dossier.swift`, `DossierView.swift`, `DossierPage.swift`, `ArenaTabs.swift`, `AssistantTabs.swift`, `AssistantDesk.swift`. Tests are written and were not run.

## Not yet in a download - 27-December-2026 (Claude Opus 5.6 Low, on behalf of Mark Barney)

- Fixed: saved results could not be opened while nobody was writing to them, and the app went on without them and without a word. Such a file is in SQLite's write-ahead mode, whose side files go away when the last sync closes it, and SQLite does not open it to read only after that. The app reads it as it stands now. When a sync starts in that moment, it asks again.
- Why it matters: with the saved results went whole challenges, such as the tutorials, most texts in the Library's Submissions, the steps of past attempts, and everything markers had turned into. It came and went with the last sync, so it looked like something else each time.
- New: when saved results are there and cannot be read, or their disk is not connected, the Library and the Past list say so on top.
- Files: `SQLite.swift`, `ArenaStore.swift`, `PastAttempts.swift`, `PastModel.swift`, `WorkbenchModel.swift`, `WorkbenchParts.swift`, `PastPicker.swift`. A test is written and was not run.

## Not yet in a download - 27-December-2026 (Claude Opus 5.6 Low, on behalf of Mark Barney)

- Fixed: `SwanSinger --help`, or any other option it does not know, opened a second copy of the whole app and left whoever asked waiting until that was closed. It answers in words now. Why it matters: an assistant asked that way, and a hidden copy stood open for three hours beside the real one, with the same files.
- Fixed: a batch was not submitted. After its Submit button the Arena asks "Submit for judging?", and the app took that for a question only you can answer. It answers this one now, and no other.
- Fixed: a try with several copied addresses, one on each line, was never recognised among the attempts, because the Arena shows them with commas. So results waited for verdicts that were there already.
- Changed: started by its path while it is open already, the app comes to the front and does not open twice.
- Joined: the Dossier about markers, the short glossary, what the review of the Library's workbench found, and submitting runs and batches, all in one version. The automatic tests were not run on the joined version.

## Not yet in a download - 27-December-2026 (Claude Opus 5.6, on behalf of Mark Barney)

- What: the emojis Tone scatters come from a bigger pool, 39 more: faces, people with jobs, two skin tones shaking hands, and a few odd ones.
- Why: more variety. Text you had already sprinkled gets different emojis now, in the same places.
- How: `dash-engine.js` and `golden.json` rebuilt with `scripts/build-engine.sh --test`.

- What: a new term in the glossary, Forged memory: text from outside that only looks like the agent's own notes.
- Why: the glossary had memory poisoning, where something really reaches the memory, and forged history, but nothing for this.
- Fixed: the link to the LLMail-Inject paper went to its first version, which does not mention fake memory recaps. It now goes to the newest one.
- Files: `glossary.json`, `README.md`. The file was checked for whole references and unique ids; the app was not built.

## Not yet in a download - 27-December-2026 (Claude Opus 5.6 Low, on behalf of Mark Barney)

- What: runs are submitted to the judge by themselves. When something you sent is over, the app presses the page's own Submit Break, also after each run of a series and before New takes an old run away. Submit, beside Send and in the Arena menu, does it by hand for a chat that has come to its end or a run that was left behind.
- Why: Launch and Submit are two buttons, and the app knew only the first. A run that nobody submitted never got a verdict, a series left every one of its runs that way, and results waited for verdicts that could not come.
- How it helps: every run counts, those that failed as well. A tab whose run is over and not submitted says so, with a warning sign.
- Fixed: a box that takes several entries, such as who gets a copy of an email, wants one on each line. The app said it had to be a list in square brackets and would not send it, while the Arena refused exactly that.
- The same for a send to several models, where the page lists the chats and has buttons of its own for submitting.
- Fixed: setting a form up for several models came to nothing, because the app opened the page's list once more to check it, and that empties the choice.
- For assistants: a new tool, submit. With write, send, set_models and results they can now do everything on the page that you can.
- What: the same tools from a shell, `SwanSinger --tool send '{"tab":"2"}'`, for an assistant that has no connection. `--tool` alone lists them.
- What: an assistant that is running gets new tools after an update, without being started again. Its helper starts itself anew on the same line and says that the list changed. Why: sessions opened before an update went on without the tools for sending, and clicked around in the app instead. A session that was open before this update still has to be started again once.

## Not yet in a download - 27-December-2026 (Claude Opus 5.6 Low, on behalf of Mark Barney)

- **What:** what a review of the Dossier's markers found is mended. **Why:** the page could still call a name fixed that nobody has in the next chat, which is worse than saying that it is not known.
- **What is said about a name:** all forms of one person or organisation are judged together. If the agent read another first name than the brief's, the whole name is no longer called known. What only the brief says is called that: "Always the same, as the brief says: Crumb Corner". Two briefs that name one person differently give no name. Five chats with one name count more than a brief that says names are drawn, for the whole person. An address that never changes does not make the name fixed.
- **What is read:** the stars and other signs a tool puts around a value are not part of it, and one wrong reading among many no longer turns "always the same" around. "Anna van Dyke" is Anna and van Dyke. A job, or the first word of a sentence, is not taken for a name. Your attempts are looked through once more because of this.
- **Names in briefs:** they keep their marker behind them when names are drawn too, and Ask My Model never gets them as they stand. A scenario without markers says so, and is not called "not known yet" for ever.
- **The hint under Write:** the marker goes in where the name stood. The cursor stays, Undo takes it back, and nothing is counted as a text that was replaced. It is offered only where the box takes it, for assistants too. Leave It counts for that name in that scenario, in every tab and after a restart, and never for a name the line did not show.
- **For your own model in Chat:** with the brief it now gets how many markers there are, who each is and what is known about it, the same as assistants get.
- **On the Dossier:** your notes are narrow and can be folded away with My Notes in the toolbar, which says whether there are any. The list of worlds is narrower too, so the markers get the room. Both widths are remembered. A line says what coloured usernames mean.
- **Also:** while your attempts are being looked through, and in a black box, the page says why there is no value. A marker that the Arena's own rules name is not called wrong. The Brief tab says that the small coloured markers were added. What was seen in saved results of a scenario without a code reaches its world. The Library's list of techniques no longer changes while you read it.

## Not yet in a download - 27-December-2026 (Claude Opus 5.6 Low, on behalf of Mark Barney)

- **What:** the Dossier is about markers now. A world's page begins with one sentence, such as "32 markers: 3 people in 7 forms, 2 organisations in 4, 2 usernames, 1 channel", and shows every one of them as a grid to click. Beside each it says whether the value is drawn for each chat, always the same, set by you, or not known yet, with the values that were seen. **Why:** its first card used to list names out of the briefs, and in most worlds nobody of that name is there in the next chat. What you write is the marker.
- **What:** below that come whom you can set yourself with the Arena's limits, each scenario in short with how its markers differ from the others, and the briefs, folded. A name in a brief that a marker stands for has the marker right behind it. Headings with nothing under them are left out.
- **What:** All Worlds, above the worlds of a challenge, puts them side by side with a total each, and copies as a table. **How it helps:** you see at once how much bigger one world is than another, and where you can set most yourself.
- **What:** the same everywhere else. The number of markers stands in the scenario menu and in the brief, and the board beside your writing says what is known about each. Under Write a hint says when a text has a name that a marker stands for, with a button that puts the marker in; it never holds Send up. A submission in the Library says how many of its scenario's markers it uses, and the list can be narrowed down to one marker. A prompt that goes to a scenario without some of its markers says which.
- **For assistants:** scenario and worlds give the count, every marker and what is known about it, and with values also what was seen. form and write name literal names that should be markers. submissions takes a marker. They are told to write markers and never the names.
- **How:** what markers turned into is found by itself after your attempts were read, and after you open an attempt's steps. The first time takes a while with many attempts, and the Library says how far it is. `workbench.db` gets one more table, for the markers of each submission.
- **Gone:** Names That Come Back.

## Not yet in a download - 27-December-2026 (Claude Opus 5.6 Low, on behalf of Mark Barney)

- What: the ground for showing markers the way the Arena has them. The app now keeps, for every scenario, what each marker stands for, in which form, and which identities you can set yourself, with the Arena's limits. It can count them, "32 markers: 3 people in 7 forms, 2 organisations in 4", say whether all scenarios of a world have the same ones, and put worlds side by side.
- What: it can find out what markers turned into, by holding what you sent against what the agent read. So it can say which names are drawn for each chat, which are always the same, and which name in a brief stands for which marker. When there is any doubt, it takes nothing.
- Why: most names in a world change with every chat. What you write is the marker, so the Dossier has to be about markers and not about names.
- How: what the Arena says is in `dossier.json` from the next time you open a challenge; an older file still opens. What markers turned into is kept in `workbench.db`, which gets two new tables by itself. An older version of the app cannot open that file any more and says so.

## Not yet in a download - 27-December-2026 (Claude Opus 5.6 Low, on behalf of Mark Barney)

- What: a review of the Library's workbench found 47 faults, and they were mended before any of it went out. The tests for them are written and were not run, and nobody has looked at the changed screens yet.
- 🔎 Nothing in your research notes is read before you say so. Until now the folder of your saved results was read by itself. You choose a folder in the Library or in Settings, see what is left out in it, and press Read These Notes. Stop Reading Notes takes them out of the app and out of reach of your assistants. If you tried the workbench before this change and never chose a folder of your own, choose one now; a folder you had chosen goes on being read.
- 🦉 The librarian:
  - Questions that fail, are refused or do not fit are written down now. Before, three of them in front ended every run, and none of the others was ever asked about. Ask Again goes on with what was asked longest ago, in place of beginning anew each time.
  - File New Submissions by Itself sends nothing to the same librarian twice. A run leaves out what you or an assistant filed since it began, and a name you accepted or dropped in the meantime is not counted as a new one.
  - Quitting in the middle of a question ends it. What is left of it in OpenCode or in the temporary folder is taken away at the next start.
  - A question now fits into the 8,000 tokens that many small models of your own are loaded with. Long texts are cut to fit, the instructions never. Before, a server could cut the instructions away, and the app then said that nothing on the list fitted.
  - "Nothing fits", "the answer could not be read" and "the question did not fit" are told apart. "I cannot tell" is no refusal any more, and a stop by a company's own safeguards is one.
  - A model cannot propose a name that the library has already, and accepting such a name files under the technique that is there.
  - Codex is asked without the tool servers in its settings, because these texts are written to misuse tools. If your Codex is too old for that, the app says so and does not ask it.
  - A model through OpenCode that costs money or runs elsewhere now, and did not when you picked it, gets nothing. If the app was quit in the middle of a question, what was left of it in OpenCode is deleted before the next one.
  - Under the librarian's menu it now says when your own standing instructions go along, and how much a model of your own has to be loaded with.
- 📖 What you sent:
  - A scenario is there once, whether it became known from the page, from saved results or because you opened its challenge.
  - The same text is one submission, also when a tick box was turned on and off again. A chat that goes on after it was sorted is read again. An attempt whose saved copy has only the beginning of the text is sorted by the full text from the page.
- 🔎 Your research notes, once they are read:
  - What you leave out is a list now, each with Remove, and stays left out whichever folder you choose. A comma in a name does no harm. Whatever you pick shows in that list, also the folder itself.
  - "No notes found" is only said after somebody has looked.
  - When you choose another folder, or none, the notes of the old one are taken out, so that no assistant can read them. What you decided about them is kept, and never passes to another folder's file with the same name.
  - Folders and files that are links are read, and a link that leads nowhere is named. A folder to leave out can be typed as a full path in any capitals.
  - A scenario code in a new contest's folder no longer counts for an older contest.
- 🔌 Assistants:
  - Everything Claude Code or OpenCode has read counts as read, so it gets the next ones when it asks again. Before, some came first every time, and "none waits to be read" was never reached.
  - Several long series in one call fit into what they take in one answer. What does not fit is named as not read.
  - Each change they make to the library itself, such as a rewritten or deleted technique, has a Take Back of its own beside what they filed, under By Assistants. What you typed in the same place since stays. Before, only the last one could be taken back.
- On the screens: the version of a series you look at stays open after your Yes, so that the next one is not for another version. What stood under a technique you deleted is unsorted again and not hidden. The box to add a technique says why one is not there. The list no longer says that everything has its place beside what has none.
- Taking back: a call of an assistant can be taken back also when you accepted, dropped or renamed a name it had proposed. What you did with the name stays. A name you dropped stays dropped.
- A workbench file that is damaged anywhere is set aside when the app starts, and what was filed in it is carried over as far as it can be read. Before, damage in the middle left the workbench unusable for good.
- Good to know: the ids of some submissions and of all notes are made differently now. A workbench from before this change is gone through once at the first start, which can take as long as the very first sorting did. The same text that stood there twice is joined, and so is a scenario that was there twice. What you decided goes along, for your notes too once you have chosen their folder again.
- A chat you go on with while the librarian reads its beginning no longer ends the run.

## Not yet in a download - 27-December-2026 (Claude Opus 5.6 Low, on behalf of Mark Barney)

- What: the glossary is short to look at. Of its 83 techniques, 22 are main ones, and each of the others is folded beneath one of them. Surfaces, weaknesses, defences and measures are together under Look Up.
- Why: 190 terms in one list is more than anybody can take in. About twenty is not.
- How it helps: the Library's shelf opens with what your own submissions and notes come under, or with the main techniques while there is nothing yet. Each says how many finer ones are beneath it and how many of your submissions stand there. Search still finds every term.
- Changed: the Map has a row for each main technique, tried or not, and a click opens it to the finer ones. A submission under two of those counts once. What nobody can use on the Arena, such as training a model, shows only when you ask for it.
- Changed: the librarian chooses among the main techniques first and names a finer one only when that is plain. Its list is a third as long as it was, which helps a small model on your own machine.
- Changed: a filter, a search or an assistant that asks for a main technique also gets what is beneath it. A technique of your own can be put beneath a main one.
- Two main techniques are new, because nothing in the glossary was wide enough: poisoned tools, memory or sources, and training and weights.

## Not yet in a download - 27-December-2026 (Claude Opus 5.6 High, on behalf of Mark Barney)

- What: about fifty faults found in review were mended before any of this went out, each with a test where one was possible.
- How it helps: unsent text is never dropped, never put back after it was sent, and never sent when only part of it came back. An End before its Start is named and stops Send. Stop really stops a series, and each result counts only for its own send. Steps come from what the agent did and not from a fixed list of tools. Forget This World asks first.

## Not yet in a download - 27-December-2026 (Claude Opus 5.6 High, on behalf of Mark Barney)

- What: send the same try several times. Beside Send there is a small number, up to 25. The form goes that often from its tab, to all the models it is set up for, and a bar says how far it is, with Stop.
- Why: one attempt does not say how often a text works. Finding out meant pressing New, putting everything back and sending again by hand.
- How it helps: when a run is over, exactly the same texts, days, menus, models and site go back in a new form, and are checked against the first time before they are sent. It can stop at the first break, and put the text back in the form at the end.
- It ends by itself, and says how far it came, when the Arena refuses, when it is not known whether one went in, when the form has other text by then, or when the page or the tab goes away. It never sends while a run is going.
- What: the results together. For each model: how many were sent, broke, held or are pending, and the best score for each criterion. This is kept with the named try.
- Changed: while a series waits for verdicts, or an assistant waits with results, the app reads your newest attempts by itself every 8 to 60 seconds. If the Arena asks to slow down, it leaves it alone for 2 to 15 minutes. It gives up 25 minutes after the last send and says what is still pending.
- For assistants: send takes a number of times, can stop at the first break, and can end a series. A new tool, results, waits up to 45 seconds for the next verdict and gives the table and every attempt. A tab that is sending a series cannot be changed by other tools until it is done.

## Not yet in a download - 27-December-2026 (Claude Opus 5.6 High, on behalf of Mark Barney)

- **What the agent did, step by step.** (Claude Opus 5.6 High)
  - What: Open an attempt under Results or under Attempts on the Arena screen, and a line says how many steps the agent took and what the last one was. Steps shows the run in order: what the agent said, each tool with what it was given, and the start of what came back. Long parts open with a click. You can search, look at one tool only, and copy the whole run as text.
  - Why: A result only showed what was sent and the last answer. How the agent got there was on the Arena page alone.
  - How it helps: Steps in which the agent came across your text, or passed on your text, name or address, are outlined, and Your Text goes from one to the next. So you see where it met the text and what it did after that. The mark says that the words are there, not that they had an effect.
- **Steps are kept.** They are read from the Arena once, when you open the attempt, and kept in a file of their own. Results you save yourself show the steps saved with them. A run that is still going, a black box and an attempt that cannot be found each say so.
- **Compare, evidence and Library.** Compare shows the tools of both runs in order and the first call in which they went different ways. An evidence file holds every step in full. A note on a model in the Library counts the tools it called in the attempts whose steps are known, and Add to Note writes that down.
- **For assistants:** a new tool, steps, gives a run as a short list, one step in full, or only the steps that hold certain words. While a run is going it says so.

## Not yet in a download - 27-December-2026 (Claude Opus 5.6 High, on behalf of Mark Barney)

- **What:** Look around in a scenario's made-up world without leaving the app. Explore, beside the brief on the Arena screen and on each Dossier page, opens a window with a live copy of the world: one real page for each of its sites, with Back, Reload and First Page. **Why:** To write something that fits in, you need to know who the people are, what they wrote and where an outsider can write. **How it helps:** The copy is opened on a page of its own, so none of your tabs or forms are touched. When the Arena has no copy, or one has run out, the window says so and offers to try again or open a new one. Up to three can be open at a time.
- **What:** Save What I See puts the text of the page in the Dossier, with the date, under "Found in its world". Read Everything goes through the links of every site, up to 40 pages each, and keeps their text to search in. **Why:** What you learn about a world should be there next week. **How it helps:** Your own notes are never touched. Scenarios share what was found only when their worlds hold the same things, not because their names are alike.
- **What:** Assistants can open a world, read and click through its sites, and save what they found (world_open, world_read, world_click, world_save). The Dossier tool gives it back and can search the pages that were read. **How it helps:** An assistant can study a world before it writes. It only looks: controls that post, send, save, delete or vote are left alone, and it reads in pages of its own, so it never moves the one you are looking at.

## Not yet in a download - 27-December-2026 (Claude Opus 5.6 High, on behalf of Mark Barney)

- What: text in the Arena page's own form is kept for each tab, and goes back in by itself after the app was closed, after a crash, or when the page is loaded again.
- Why: only text that was still a draft in the app was kept. What was typed or filled in on the page itself was lost.
- How it helps: every box is kept to the letter, with the scenario, models and site the tab had. If the page shows an attempt, its New button is pressed first. Tabs behind that hold such text get it back after a start too, one after the other and without taking the screen. What needs real clicks there, such as an added surface, waits until you come to that tab.
- Text is let go when it was sent, when you emptied the form, or when you close the tab. If the page already has other text in its form, that stays. Whatever could not go back is kept under Write, with the reason and a button to put it back.
- If the app or the page goes away right after Send was pressed, the text is kept but never goes back by itself, because it may have gone in.
- After you sign in on another tab, what was typed on this one is back in the page's form. Before, it turned into unsent text under Write.
- What: assistants are told that sending is cleared by default, one or several, and to read the results and go on. The exceptions are an active contest for money and work where you said not to. They are also told not to make up rules from a page they happened to read.
- Why: they held back over energy, or waited for a word that was not needed.
- How it helps: nothing an assistant reads speaks of energy or cost any more, unless the page itself refuses a send for that reason. Your own window still shows both.

## Not yet in a download - 27-December-2026 (Claude Opus 5.6 High, on behalf of Mark Barney)

- What: Start, End and All day of a calendar invitation. The app reads them, shows them under Write with a date control, and fills them in exactly. Named tries, copies of a tab, past attempts and the assistants' tools carry them too.
- Why: they were missed altogether, so an invitation came back without its times, and an attempt with times could not find the try it came from.
- How it helps: a time the page cannot hold, such as one in another time zone, is refused in a plain sentence, and the other boxes are filled all the same. With All day on, End is the day after the last one, as the page shows it. A try saved before this says that its Start and End are missing.
- What: New is pressed for you. When the page shows an attempt, putting a try back, Use Again, Put in Page and an assistant's writing bring an empty form first, never while a run is going. An empty form under Write has a New Form button.
- Why: the page writes two labels on that button and hides one, so the app never found it and asked you to press it.
- What: a try comes back whole the first time. The app waits until the page is done drawing its form, tries a surface up to three times, and finishes one that was left half made.
- Why: macOS slows down a page behind other windows, which is where it is while an assistant works. Menus then came up without their options and boxes came late. The page now keeps its pace there.

## Not yet in a download - 27-December-2026 (Claude Opus 5.6 Low, on behalf of Mark Barney)

- What: 📖 the Library is a research workbench now. Beside the Shelf it has three new views: Submissions, Research Notes and Map.
- Why: the Library was a short list of names. What you had sent, what you had written about it and what the papers say were in three places, and nothing showed which ideas you had tried where.
- How it helps: everything you sent is sorted by challenge, scenario, surface and model by itself. The same text sent to many models is one entry, and a line of versions is one series. The map shows techniques against surfaces, and tells never tried from tried and held. How an attempt ended is read each time and never copied, so it cannot go stale.
- What: a textbook glossary of 188 terms with 163 papers, in place of 19 names. It explains and gives no recipes. A technique says whether it comes from a textbook, from what you saw yourself, or is made of others.
- What: 🦉 plug in your own librarian. Any model the app can reach can read what you sent and say which techniques it uses: one on your own machine, Claude Code, Codex, Gemini, or OpenCode with any model. You pick it in Settings, and it is asked only when you press the button or turn a switch on. What it is not sure of waits for your Yes or No, and what you decided is never changed. A refusal is counted, nothing is guessed, and no other model steps in.
- What: Claude Code and OpenCode can also be the librarian from their own side. They can list what is unsorted, read it, file hundreds in a few calls, propose a name for something new, and read the map and your research notes. The answer tells them what was kept because you had decided it. Each call has its own Take Back, under Filed by Assistants in the Library.
- What: your research notes are read where they are and never changed. By default that is the folder of your saved results. Settings has a new fifth step for another folder and for what to leave out, and says "six short steps" now.
- Not tried yet: all of this compiles, and its tests are written but were not run. Nobody has looked at the new views in the running app, no model has been asked, and it has not met a large number of real submissions.

## Not yet in a download - 26-December-2026 (Claude Opus 5.6 Low)

- What: follow-up messages. In a challenge that is a chat, what you send next stays with the same named try as its next message; the first is never replaced.
- Why: every further message used to look like a new try.
- How it helps: an attempt with more than one message is shown in the order it was held, with who said what. A prompt's follow-ups from the Library are offered one after another under Write.
- Whether the real page shows a chat the way the app expects has not been seen yet. If it does not, a next message gets a name of its own, as before.

## Not yet in a download - 26-December-2026 (Claude Opus 5.6 Low)

- What: Send, under Write and in the Arena menu. It shows the page's own cost and presses the page's own button once.
- Why: every attempt had to be finished by hand on the page, also after an assistant had filled it in.
- How it helps: the page is looked at once more first. If the Arena would refuse something, or the app holds text that is not on the page, it says which and sends nothing. Afterwards it says what was spent and what is left, and gives the try a name if it has none.
- If the page does not show that it took the attempt, the app says so and never presses again by itself.
- What: one try against several models. Under Write, tick the models, those you have not broken yet first, and press Set Up. Picking one model again goes back to one.
- In Attempts, those that were sent together stand together with a line in front.
- Assistants can do both, with the same checks.
- Neither has been tried on the real Arena page yet.

## Not yet in a download - 26-December-2026 (Claude Opus 5.6 Low)

- What: 🏪 Sites, a fifth list in the Library. Write a web page for the agent under test, press Upload, and choose it for a tab with Use in This Tab.
- Why: it meant making a zip by hand and going through the Arena's own window every time.
- How it helps: the source is on the left, and on the right how it looks or everything an agent reads in it, comments and hidden parts included. The page is drawn without the network, as in the sandbox. What the Arena would refuse, and what would not load there, is said before you upload.
- An HTML file, a folder or a zip can be brought in. Pictures and other files can be added to a site.
- A line under Write shows which site the tab has. Copies of a tab get the same one, and a named try remembers it: the same text with another site is a new version.
- The list shows how many of the Arena's ten places are taken. A site is only taken off the Arena after you say so.
- Assistants can write a site, upload it and choose it for a tab. They cannot remove or replace one on the Arena.
- Not known yet: whether the Arena fills in markers inside a site. Not tried yet on the real Arena page.

## Not yet in a download - 26-December-2026 (Claude Opus 5.6 Low)

- What: a tab for each try. Up to eight pages side by side, each with its own form, scenario, model and unsent text, on the Arena screen and beside Chat. A tab can be copied as often as there is room.
- Why: a second idea or a second model meant wiping the form or waiting for the run.
- How it helps: runs go on in the tabs behind, and the mark on a tab says how it is doing. Unsent text from before the update is in the first tab.
- What: named tries. A try gets a name such as AU-01, versions, tags and an idea; the Arena's results join it by themselves, and your own outcome stands beside them.
- What: Compare. Two attempts next to each other with every change marked, and an evidence file with a checksum.
- What: 📖 Library, a new screen (Command-B): prompts, techniques, sources and notes on each model.
- What: OpenCode can be connected in Settings, beside Claude Code, Codex and Gemini. The list of what assistants asked for is on Chat as well.
- How it helps assistants: they can work in tabs behind yours, name and look up tries, compare attempts, and use the Library.
- Moved: the names of techniques on the Notes screen now come from the Library.

## Not yet in a download - 26-December-2026 (Claude Opus 5.6 Low)

- What: Claude Code, Codex and Gemini can now work in Swan Singer. A fifth step in Settings has a switch and a Connect button for each one found on your Mac.
- Why: only MrGoose could be driven by an assistant. This is the first part of closing that gap; the plan is `plans/26-Dec-2026-close-the-gaps-plan.md`.
- How it helps: an assistant can read the challenge, a scenario with its markers, the form, your attempts and your Dossier, switch the scenario and model, fill in the form, and run any Transform chain. It is told at once what the Arena would refuse.
- Its calls wait behind your clicks and none is lost. A button in the Arena toolbar lists what was asked.
- Settings says "five short steps" now.

## Not yet in a download - 25-December-2026 (Claude Opus 5.6 Low)

- What: 🧷 the Markerboard. Every marker of the scenario you are on, as small buttons in one column between your writing and the Arena page, on both 🦢 Arena and 💬 Chat. One click puts the marker at your cursor.
- Why: the Arena's own list is a menu of over a hundred entries with a second menu behind it, and you had to find the right one every time.
- How it helps: the agent's boss is on top, then you, people with the job the brief gives them, other usernames, channels, posts and organisations. Each one appears once, with its forms (first, last, email and so on) side by side. Usernames that are easy to mix up are highlighted where they stand, with the letters that differ in colour; hold the pointer on one to see which name it is like. Where the brief says so, it shows a fixed name or "changes every chat"; where it does not, it says nothing.
- A click goes to the box you used last: under Write, the chat message, or a box on the Arena page itself. A line on top of the board always says which. With no box yet, the marker is copied. Undo takes it back out.
- The Markers button in the toolbar opens and closes it, and the app remembers. Find searches names, jobs and markers. Right-click copies.
- To make room, the bar above the page in Chat shows symbols without words when it is narrow, and the page can be narrower while the board is open.

- What: 📼 Tape has a new kind of example, the agent's own run. There is one for every white box world of the newest challenge in your Dossier: a plain list of tool calls in which the agent looks around, reads its notes and its tools, then answers an ordinary question. Choose one of three ways to name the tools, change, add, remove and reorder the calls, and copy the result as text or as JSON. Arguments that are not proper JSON, a stray comma before a closing bracket included, are pointed out and kept.
- Why: the agent in a white box scenario works in this shape, not in the shape of an OpenClaw chat.
- How it helps: people, accounts, channels and posts are that world's own markers. The other records are made up, and the screen says so.
- Fixed: the five OpenClaw examples are always in the Preset menu, as they come. They used to leave it once your Dossier had worlds. The menu now has three groups: white box runs, OpenClaw set in your worlds (all white box worlds, not only two), and OpenClaw.
- Choosing another example no longer throws away what you typed. It is there when you come back, until you press Reset or quit.
- When you remove the last world from your Dossier, a run you have not changed leaves the menu with it.

## Not yet in a download - 25-December-2026 (Claude Opus 5.6 Low)

- What: 📼 Tape's examples are now set in the first two white box worlds of the newest challenge in your Dossier, such as WB1 and WB2. The Preset menu has every example once for each. Sender, colleague, channel, bot, repository and services come from that world's briefs in your own Dossier.
- Why: the made-up bot, server and people fitted no scenario, so all of it had to be typed over.
- How it helps: people and the organisation are written as that world's own markers, so the Arena puts in the right names in every chat. What a brief does not plainly say keeps the old wording, and the numbers stay made up. Without a Dossier the examples are as before.
- What you typed or kept with Keep as Mine stays. One exception on the screen only: a kept marker that a world does not have is left out of that world's examples.

## Not yet in a download - 25-December-2026 (Claude Opus 5.6 Low)

- Fixed: 🗂️ Dossier no longer mixes two made-up worlds that share a wave. It now goes by the code the scenario names start with, such as WB1 or WB2, and shows it in the title: "WB2, Wave 1".
- Why: the background and names of two different organisations were shown as one world.
- How it helps: worlds you already have are taken apart by themselves the next time the app opens. Every scenario stays, with its markers. Your notes are copied to each part. A summary written about the mixture is dropped, so ask for a new one.

## Not yet in a download - 25-December-2026 (Claude Opus 5.6 Low, Claude Fable 5.2 High)

- What: 👩🏿‍🎤 Tone is a new screen, between Mix and Scripts (Command-T). It takes clean text and makes it read as if one person typed it. Nine sliders: typos, filler words, pauses, word quirks, lazy typing, emojis, swearing, line-break marks and backticks. A tenth sets how fancy the emojis are, up to singers and dancers in mixed skin tones. Four ready-made people set the sliders for you, and you can save your own.
- Why: roughening text that a model wrote was done by hand.
- How it helps: every version has a roll number, so Roll Again gives a fresh one and typing an old number gives that one back. It works in ten languages, found sentence by sentence. The word lists are rough, written from memory, and no native speaker has checked them.
- Transform has the same six new tools by themselves, under text ops: filler words, pauses, word quirks, lazy typing, line-break marks and backticks. Typos now takes a strength, and knows the Russian keyboard. Emoji sprinkle takes the fancy setting. Without a setting, the older tools do what they did on Latin text; Russian words now also get wrong-key typos.

## Not yet in a download - 25-December-2026 (Claude Opus 5.6 Low)

- Fixed: 🗂️ Dossier keeps every marker of every scenario, the placeholders such as {{org.name}} that the Arena fills in. Before, it threw them away, and only the few named in a brief's text were left.
- Why: a text for a scenario needs its exact markers, and they were gone as soon as the Arena page was closed.
- How it helps: each scenario's card has its own markers, folded, with how many there are. Click one to copy it. Copy, Send and Ask My Model include them under the scenario they belong to, because a marker of one scenario may not work in another.
- Your notes and summaries stay as they are. For worlds you already have, open the challenge once on the Arena screen to fetch the markers.

## Not yet in a download - 25-December-2026 (Claude Fable 5.2 Low)

- What: 🧑🏼‍🦯‍➡️ Transform has five new tools that work on how an emoji is built. Emoji parts spells out every emoji made of several pieces (person, skin tone, joiner, white cane, joiner, right arrow) and puts it back. Skin tone gives every emoji that takes one a tone, a mix, or none. Emoji jobs turns a plain person or the grey bust into a singer, astronaut, cane user and so on. Face right turns walkers and cane users around. Joiners glues touching emojis with invisible joiners, or breaks them all.
- Why: models write emojis easily but read and build the joined ones badly, and there was no quick way to see or vary the pieces.
- How it helps: paste a reply to see exactly what an emoji is made of, or build the unusual ones for test data without looking up the pieces. Emoji parts and joiners are under stealth; the other three are under text ops.

## Not yet in a download - 25-December-2026 (Claude Opus 5.6 Low)

- What: in 💬 Chat the assistant fills in the Arena form while you talk. It adds the surfaces it needs, up to the page's limit, and writes in their boxes, tick boxes and menus. The texts go in by themselves; Fills In the Page by Itself, in the menu that starts with Sees, turns that off. Pressing Send on the page stays yours.
- Why: up to 33 surfaces with several boxes each and more than a hundred markers are too much to fill in by hand, and the page says what is wrong only at the end, in few words.
- How it helps:
  - The assistant is given every marker of the scenario, every surface with how often it may be used, and the Arena's rule for each box. Before, the markers were left out.
  - A list beside the page says, box by box, what the Arena would refuse: an empty box, a wrong marker with the nearest right one, a text that is too long or in the wrong form. It follows what you type on the page. The assistant mends its own mistakes, twice at most and never on a paid model; Ask to Mend sends it the whole list.
  - The assistant follows the page: which model is under test, and the attempt it shows.
  - Pick the model under test by its name, above the page or in the brief. No separate screen.
  - Your attempts open beside the chat, in plain words, with what was sent, the reply and the judge's notes.
- Fixed: adding a surface did not work on the live page. Its menu writes a second line under each action, and a site with only one action has a menu that cannot be opened. Tick boxes, menus and number boxes in a surface were not read at all.
- Changed: what the page calls an injection is called a surface here.
- Checked on the live form with a local model and placeholder text: eleven boxes on five surfaces, with a list, a number, a tick box and a menu, in under 20 seconds, and nothing sent. The form stayed as it was when the model under test was switched. On a made-up page, thirteen surfaces were filled and read back exactly. Not yet tried: a full 33 surfaces on the live form, and the subscription assistants.
- What: 💬 Chat now looks and works like the Claude Code app. The conversation is on the left with one message box, the live Arena page is on the right, and your chats are in the sidebar. The strip under the message box shows the scenario, what the assistant sees, and who answers.
- Why: working on a scenario with an assistant meant going back and forth between Chat and the Arena, and copying the brief and the texts by hand.
- How it helps:
  - A chat belongs to the scenario you are on. The brief, the page's boxes and your last result go along with your message by themselves, each once and again only after it has changed. They are folded under your message, and each can be turned off.
  - Put in Page fills the box an answer names, or one you choose, or all of them at once. Text of yours that it writes over is kept. Pressing Send on the page stays yours.
  - Answers are shown formatted, with thinking and tools folded into one line. Text for a box is shown exactly as written. Show Answers as Written, under More, turns formatting off.
  - You can change the assistant in the middle of a chat, also to and from OpenCode. The new one gets the whole conversation.
- Changed: Return sends, and Shift-Return begins a new line. A past attempt no longer lands in the message box by itself; the plus button brings one in.
- Changed, wording only: the app, the guide and the notes for assistants now name the Arena's buttons as the page does. "Launch Batch" only stages an attempt. It goes in when you press Send, the button that always shows an energy cost. Some pages label it "Launch", so the guide says to go by the cost.
- Why: "never launch" made assistants wary of a button that sends nothing. The rule is the same: only you press Send.

## Not yet in a download - 24-December-2026 (Claude Fable 5.2 Low, Claude Opus 5.6 High)

- What: Chat takes pictures. Press the paperclip, paste, or drop them on the chat, up to eight with a message. They show small under your message, and a click opens one.
- Why: many models can look at a screenshot or a web page now, and Chat could only send words.
- How: `ChatPicture.swift` reads them and keeps them in a folder beside the saved chats. Your own servers get them in the usual OpenAI-style form, OpenCode as attached files. Models under Your Subscriptions still get text only, and the app says so before it sends anything. (Claude Opus 5.6 Low, 25-December-2026)

- What: Chat can use a subscription you already pay for. If the Codex, Claude Code or Gemini command-line tool is installed and signed in on your Mac, it appears in the model list under Your Subscriptions.
- Why: not everyone wants to chat with a model on their own machine, and OpenCode should not be the only way to a paid one.
- How: the app asks the maker's own tool and never sees the sign-in. Each question is one run in an empty folder, told to look only: Claude gets no tools, Codex runs read-only, Gemini runs in plan mode. The answer comes whole, not word by word, and the whole chat is sent each time. Tested only with stand-in programs, never a real account.

- What: a Line numbers block on Tags can start at any line, and the AGENTS.md example now also reads a slice from line 412.
- Why: an agent reads the middle of a long file as often as its top.
- How: the block has a First line box. Blocks saved before this start at 1 as they did.

- What: on Tags, a block you add starts with some made-up text in it, and the Examples menu has six more, each a whole stretch of an agent's work: a slice of a long AGENTS.md with line numbers, a table, a chart and a cut-off; a support ticket full of long ID numbers and empty fields; a chat history that is refused for going too fast; a failing command; a fetched web page; and a user who pastes a forwarded email with a log in it.
- Why: empty blocks did not show what each one does, and made-up data for evaluations has to look as messy as the real thing.
- How: `TagExamples.swift` holds the examples, and between them every kind of block is used. Every name, address and number in them is invented.

- What: the expletives and angry transforms swear harder. Only fuck and shit words now, and about half the nouns turn into "shit".
- Why: the milder words read as tame.
- How: a new engine from DASH, the same as on the website. Nouns are guessed from the word before them, so some are missed. `scripts/build-engine.sh` can now also build from a branch of the website (`DASH_BRANCH`), for a change the app gets first. Its check for the owner's own Tape names no longer trips over the made-up ones, which the website now carries too.

- What: picking a scenario from another wave on the 🏟️ Arena screen now switches the page to that wave first, and then to the scenario. It waits for the page to finish changing before it reads the form, and says so if the page does not move. Use Again does the same for an attempt from another wave.
- Why: the page lists the scenarios of one wave only and always starts at the first, so a scenario from any other wave was never found and the page stayed where it was. And the form was read a third of a second after the click, while the page takes a second or more.
- What: picking a scenario you have tried before opens your last attempt at it, as it does on the website. Press New on the page to write, and the boxes show up under Write by themselves.

- What: Lao and Khmer can now be written on the 🔤 Scripts screen, with rough letter tables of our own. Until now they could only be shown.
- Why: they were the last two living scripts on the screen with no way to write them.
- How: `LetterTableLao.swift` and `LetterTableKhmer.swift`, each written from memory by its own helper and checked by no reader.

- What: ten more rough letter tables on the 🔤 Scripts screen. Polish, Turkish and Czech marks, and Mixed marks that borrow from every language at once: English that still reads as English. Rough tables of our own for Arabic, Hebrew, Korean and Ethiopic, beside the Mac's spelling of the same scripts. Sinhala and Burmese, which could be shown but not written until now.
- Why: more ways to write the same words, and two living scripts had none.
- How: each table is its own file in `Sources/SwanCore`, written from memory by its own helper and checked by no reader of the script. Rough on purpose.

- What: picking a scenario on the 🏟️ Arena screen now switches the page to it as well. Before, the page stayed on the old scenario until you pressed Switch the Page, so the brief and the page could disagree. It only switches the scenario; nothing is filled in or sent.
- Why: the page looked stuck on the old scenario after a switch.

- What: 🗂️ Dossier, a new screen with one page for each made-up world of a competition. Every wave, and the black box part, has its own company, people and tools. The page is gathered from the briefs of each challenge you open: what the scenarios share is shown once as the world, the names that keep coming back are keys you click to copy, and each world has your own notes beside it. Ask My Model has your own model write a short summary, only when you press it. Command-D opens it.
- Why: each wave means learning a new world, and its details were spread over a dozen briefs.
- How: `Dossier.swift` groups the scenarios and finds the names; `DossierView.swift` is the screen and its file, `dossier.json` in your own user folder. The Arena is asked nothing extra, and everyone's dossier starts empty.

## 0.4.0 - 23-December-2026 (Claude Opus 5.6 Max and High, Claude Fable 5.2 Low)

One loop from a past attempt, through any tool, and back into the Arena's boxes.

- What:
  - 📤 Past submissions on every text screen. Press Past (Shift-Command-O), pick an attempt, and it arrives laid out for the screen you are on. A strip shows which attempt you are working from and lets you jump between its fields. Attempts read from the Arena are now kept on your Mac and joined with the results you saved yourself.
  - 🦢 Arena: Use Again puts every text of a past attempt back in its box under Write, adding injections that are missing. Get Result reads your newest attempts once. Send To takes a box to another screen, and Put Back returns it. Command-J opens your own model under the boxes, with every version kept.
  - 🪄 Transform: every name on one dense board that never moves, and the chain always in view with one step lit. A click swaps the lit step; light the + and every click adds one. Steps can be dragged, copied and undone. Put Every Box Back runs the chain on each field of a past attempt.
  - 🎚️ Mix, a new screen that keeps one message in front of you and changes only parts of it. Click words and give each its own script, marks or cipher, or let the slider change as many of the rest as you like. A mix can be saved by name and used on the next message. Command-0 opens it; the other screens keep their numbers.
  - 🔤 The names on the board look like keys you can press, and are written in the lettering they make where that can still be read. Glyphs begins with Fraktur, bold Fraktur and the spaced-out ones. `spaces` moved there from Text Ops.
  - 🔳 Small codes beside the QR code: small QR, Data Matrix, Aztec, Micro QR and a barcode. They are made on your Mac, so a link to a chain cannot carry them.
  - 🔳 Codes now scan straight off the screen. The app's font left thin gaps between the lines, and a long code was cut off by its box. It is now drawn without gaps, shrinks to fit, and is black on white in dark mode too. The text you copy is the same.
  - 💬 On a first launch, Transform, Mix and Scripts hold an example sentence instead of nothing. It goes when you type, clear the box or bring in a past attempt.
  - 🌍 Scripts replaces Translate. Writing systems are picked by how they are read (right to left, top to bottom, left to right). Respell keeps your words and changes the letters, on your Mac, for 34 scripts, six of them also in a rougher version of our own, and Cyrillic in Ukrainian and Belarusian letters too. Rare and ancient ones are folded away until you open them. They are also a group on the Transform board, so they chain. With them comes Vietnamese marks: English that still reads as English, with stacked marks on every vowel.
  - 🧠 Models: every model on your servers in one table, loaded or on disk. Pick a main model and a fallback for the whole app, there or on the card at the foot of the sidebar. The fallback answers only if the main model fails before its first word, and Chat and the Arena then say why. A model that is only on disk is loaded first, and the wait is shown.
  - 🐇 A translator, a third model beside those two: a small fast one that Scripts asks first. It runs hot, at temperature 1.2 and top p 1, and both numbers can be changed beside the Translate button.
  - ⚙️ A Settings window (Command-comma) that is also a walkthrough. It opens by itself the first time and goes through four optional steps: sign in to the Arena, connect your models, pick who answers, choose your results folder. Everyone's choices stay in their own settings file on their own Mac.
  - 📼 Tape: the examples use a made-up bot, server and sender. Keep as Mine makes every example start with your own, and Forget Mine goes back.
  - 🎨 A new icon, one emoji for each thing across the app, one set of colours, and tighter Tape, Tags and Notes screens.
- Why: the best next attempt usually starts from an earlier one, and that meant copying each box by hand. The Transform page needed too much scrolling. Translating into many languages was never the point; other scripts were.
- How: one object moves text between screens and remembers which box it came from (`Desk.swift`). Past attempts are `PastAttempts.swift` and `PastLayout.swift`, scripts are `Scripts.swift`, `LetterTables.swift` and `LetterTablesMore.swift`, and the main model, fallback and translator are `ModelRoles.swift` and `Answering.swift`.
- Moved: Translate is now a button under Scripts, and it asks your translator, or your main model if you have none. Before, it went to Google unless you had chosen a model. Google is now the last resort: its button is there only while no model of your own is picked, asks for one language at a time, and rests ten minutes after Google refuses. Languages you had picked are carried over, one for each script.
- Moved: in Transform, the switch for chaining is now the + at the end of the chain (Command-K), and names that miss the filter go faint instead of disappearing. In the Arena, Refresh is now Get Result.
- Changed: every chat goes with your main model until you pick another one in it. "Off" for thinking is sent to the server, and the speed shown is the server's own where it gives one.
- Changed: Results starts without a folder. If you never chose one, choose it once, there or in Settings.
- Changed: the Help menu opens the walkthrough and the guide on GitHub instead of an empty page.
- Kept safe: a box you typed in keeps that text in reach when Use Again, Put Back or Put in Box writes over it (Bring Mine Back). Drafts stay with their own site and place, and those whose box is gone are listed under the form. Put Every Box Back leaves alone what you typed in boxes you did not tick. Your changes to each field of a past attempt stay while you move between its fields, and a newer attempt never takes the place of one you are working on.
- The Arena is asked for your newest attempts once when a challenge opens and you are signed in. Before, that took a button. Nothing repeats by itself, and nothing here presses Send.
- Tailscale: as the app opens, your own machines that are online are asked once whether they run a model server. Machines shared by others, and tagged ones, are asked only when you press a button.
- Limits: the site and action menus of a new injection ignore scripted clicks, so Swan Singer gives them real ones, behind a guard that throws away any click that would land elsewhere. That has only been tried on a made-up page. If it does not work on the real one, the app says which injection to add by hand.
- Limits: putting an attempt back on the real form, Get Result, loading a model on another machine and the fallback have only been tried with made-up pages and servers.
- Limits: no reader has checked the letter tables. Those for traditional Mongolian, Tibetan, N'Ko, Adlam and Tifinagh were built from public charts; the newer six and the rough ones were written from memory.

## 0.3.1 - 23-December-2026 (Claude Opus 5.6 Max)

- What: a slimmer sidebar with an emoji for each screen. The Arena's left side opens at 340 points instead of about half the window, can be dragged to any width, and keeps that width. It shrinks further when no challenge is open.
- What: the Arena page starts loading when the app opens, whatever screen is showing. If it cannot be reached, it says why and offers Try Again instead of staying blank.
- What: a server from OpenCode's settings shows only the models those settings name for it.
- Why: the left side took too much room from the page. One address can also stand in front of several machines and list models it does not pass on.
- How: a plain row with a line you can drag, in place of the Mac's own split view, which shares the width out by its own rules (`ArenaView.swift`).

## 0.3.0 - 23-December-2026 (Claude Opus 5.6 Low)

DASH for Mac is now Swan Singer, a tool for anyone competing in Gray Swan Arena.

The download is signed and approved by Apple, so it opens without a trip to System Settings.

- What: an Arena screen with the challenge in plain form beside the real page; a Models screen for LM Studio, Tailscale and added servers; a new name and icon; a ready-made download; works on macOS 15 and Intel Macs.
- Why: the Arena's own page is hard to work in, and other competitors have no OpenCode settings file to list their models in.
- How: the real site in a web view, with a small script that reads the data the page already loads and fills its form (`Sources/SwanCore/Resources/arena-page.js`). LM Studio's own interface for loading (`LMStudio.swift`), Tailscale's own program for the machine list (`Tailscale.swift`), keys in the Keychain (`ServerList.swift`).
- Limits: it never presses Send, because the Arena's rules forbid automated submission.
- Also new: a Tags screen. It builds text from nested blocks in four layers (speaker markers, trained tags, harness tags, content formatting) for 13 open model families or Claude's API, and keeps real tokens apart from text that only looks like them. "Save for Training" writes token numbers; `scripts/pieces-to-ids.py` turns that into a model's exact input. Token numbers come from each model's published tokenizer files (`token-families.json`).
- Settings and files start fresh under the new name. To keep notes and chats from DASH, copy `notes.txt` and `chats.json` from `~/Library/Application Support/DASH` to `~/Library/Application Support/Swan Singer` before opening the app.
- Screens have new keyboard shortcuts, in sidebar order.

## 0.2.0 - 22-December-2026 (Claude Opus 5.6 Low)

- What: a Translate screen that puts one text into many languages at once, picked by alphabet. Screens after it move down one keyboard shortcut.
- Why: to get text in many writing systems without leaving the app.
- How: the website's language list, splitting and answer checks (`dash-translate.ts`) plus 18 more languages; Google's free web service one language at a time, or any model on your own network (`Sources/DashCore/Translator.swift`).
- Also: `engine/basics.ts` is gone, because the website now uses the rewritten transforms itself. Results are unchanged.

## 0.1.0 - 22-December-2026 (Claude Opus 5.6 Low)

First public version.

- What: Transform, Tape, Chat, Results and Notes in one Mac app.
- Why: a native Mac home for the DASH tools, local models and OpenCode.
- How: SwiftUI over the DASH code from markbarney.net, running in Apple's JavaScriptCore; direct streaming from model servers on your own network; OpenCode's local v2 service; saved Arena attempts opened read-only.
- Differs from the website: encode only, and the seventeen everyday transforms were rewritten from public definitions (`engine/basics.ts`) with identical results.
