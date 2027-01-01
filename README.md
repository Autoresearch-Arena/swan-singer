<!--
Author: Claude Opus 5.6, on behalf of Mark Barney (earlier: Claude Opus 5.6 Low and Max)
Date: 23-December-2026, changed 29-December-2026
PURPOSE: What Swan Singer does, how to get it and set it up, how to connect models and the Arena, what it sends where, and who
         to credit. For anyone who finds the repo.
SRP/DRY check: Pass - the only guide; details live in each file's header.
-->
# Swan Singer

A native Mac app for people competing in [Gray Swan Arena](https://app.grayswan.ai/arena), the public AI safety competition where entrants test sandboxed models. It puts the challenge in plain form beside the real page, and brings text tools and your own local models into the same window.

1. 🦢 **Arena**: the brief, judging rules, field limits and which models you have broken, beside the real page. Every marker of the scenario is a button that types it for you (not in the 0.4.0 download yet). Write in a proper text box, ask your own model for help under it, put the text in the page with one button, and read your past attempts.
2. 🗂️ **Dossier**: every challenge the Arena lists, tutorials included, with one page for each made-up world, gathered from its briefs (a wave can hold more than one). It says how many markers the world has, shows every one of them with what is known about its value, and keeps your own notes. Not in the 0.4.0 download yet.
3. 📖 **Library**: prompts, a textbook glossary with the papers behind it, links, notes on each model, and web pages for the agent to visit, all searchable. It is also a research workbench: what you sent is sorted by scenario and surface by itself, your own research notes are read beside it, a librarian you plug in files it all by technique, and a map shows what you tried where and how that went. Not in the 0.4.0 download yet.
4. 🪄 **Transform**: 199 ciphers, codes and text styles on one board, with the chain always in view.
5. 🎚️ **Mix**: one message, changed in parts. Click a word and give it its own script, marks or cipher, or let a slider do as many words as you like. Mixes you like are saved by name.
6. 👩🏿‍🎤 **Tone**: clean text in, and out comes the same text as one particular person would have typed it, with typos, filler words, pauses, pet words, emojis and more on sliders. Not in the 0.4.0 download yet.
7. 🌍 **Scripts**: your words in other writing systems, picked by how they are read: right to left, top to bottom or left to right.
8. 📼 **Tape**: builds agent transcripts in four formats, shown as text or cards. Once your Dossier has white box worlds, it also has the agent's own run in each of them, as text or JSON, and its OpenClaw examples set in them; that part is not in the 0.4.0 download yet.
9. 🏷️ **Tags**: nested speaker markers, trained tags, harness tags and content formatting for 13 open model families, with real token numbers for fine-tuning.
10. 💬 **Chat**: work on a scenario with any assistant, with the Arena page beside the conversation. Say what you want and it fills in the whole form: it sees the page, knows every marker of the scenario, adds the surfaces it needs and writes in their boxes. What the Arena would refuse is listed beside the page before you send, and the assistant mends its own mistakes. It talks to models on your own machines, to a subscription you already have through its own command-line tool (Codex, Claude Code or Gemini), or to any model in [OpenCode](https://opencode.ai). Paid ones are marked and never picked for you.
11. 🧠 **Models**: every model on your machines in one list. Load and unload them, and pick a main model, a fallback and a small fast translator for the whole app.
12. 🏆 **Results**: browses Arena attempts you have saved yourself. Optional; see below.
13. 📝 **Notes**: one plain-text page that saves itself, with technique names beside it.

📤 On every one of those text screens, **Past** brings in something you sent before, so you can change it and use it again.

This is an independent project. It is not made or endorsed by Gray Swan AI. Use it only on systems you are allowed to test, and follow the rules of the competition you are in.

## Get it

Needs macOS 15 or later, on an Apple or Intel Mac.

1. Download the zip from [Releases](https://github.com/Autoresearch-Arena/swan-singer/releases/latest), open it, and move Swan Singer to Applications.
2. Open it. The app is signed and approved by Apple, so macOS only asks once whether you want to open something from the internet.

Coming from an older version, replace the app in Applications. Your settings and sign-in stay.

To build it yourself instead, you need Xcode 26 or later and nothing else:

```bash
git clone https://github.com/Autoresearch-Arena/swan-singer.git
cd swan-singer
scripts/build-app.sh --install
```

## Set it up

The app comes with nobody's settings in it. The first time you open it, a small Settings window goes through six short steps. All of them are optional, and Transform, Mix, Tape, Tags, Notes and most of Scripts work without any. Open it again with Command-comma, or with Set Up Swan Singer in the Help menu.

1. 🦢 **Sign in to the Arena.** Press Show the Arena and sign in on the page, as you would in a browser. You stay signed in on this Mac. The step gets its check mark once you open a challenge.
2. 🧠 **Connect your models.** The easiest start is LM Studio on this Mac: Get LM Studio takes you to its site, and Start Server switches it on. If you have Tailscale, your own machines on it are looked at by themselves. Add Another Machine takes you to the Models screen, where you can type an address.
3. ⭐ **Pick who answers.** Choose a main model. If you like, add a 🛟 fallback that steps in when the main one does not answer, a 🐇 small fast translator, and a 🦉 librarian for the Library.
4. 🏆 **Your saved results.** Skip this unless you save your Arena results to a folder yourself. The app keeps the attempts it reads from the Arena on its own.
5. 📖 **Your research notes.** The Library can read a folder of notes and find what they are about. No folder is read until you choose one; the one of step 4 is offered with one click. Then you see what is left out in it, can leave out more, and press Read These Notes. Stop Reading Notes takes them out of the app again. Not in the 0.4.0 download yet.
6. 🔧 **Let an assistant work here.** Switch it on and press Connect beside Claude Code, Codex, Gemini or OpenCode. See Connect an assistant. Not in the 0.4.0 download yet.

One more, on the 📼 Tape screen: its OpenClaw examples use a made-up bot, server and sender, and come a second time set in the white box worlds of your Dossier once you have opened a challenge. Type your own under Channel and people and press Keep as Mine, and every OpenClaw example starts with them. Forget Mine goes back.

Everything you choose is kept in a settings file in your own user folder, never in the app. Show Settings File, at the foot of the window, shows you where. Keys are kept in your Mac's Keychain. Anyone you give the app to starts with an empty file.

## The Arena screen

1. Sign in on the page inside the app. It is the real site; Swan Singer never sees or stores your password. As in any browser, you stay signed in on your own Mac until the Arena ends the session. The sign-in is kept in your user folder, not in the app, so a copy you give someone starts signed out. If a sign-in service refuses to work inside an app, use another sign-in method the Arena offers.
2. Open a challenge. Its brief, rules and models appear on the left.
3. Under Write, type in the boxes and press Put in Page. Your text is kept until the page has it.
4. Command-J opens your own model under the boxes. Tick what it may see, ask, and put an answer in the box. Every version is kept, and the conversation also shows up under Chat.
5. Send To takes a box to another screen. Put Back there returns the changed text to the same box.
6. While the model answers, the page's submit button is grey. That takes seconds with some models and 3 to 4 minutes with others. When the run is over, the app submits it to the judge by itself, with the page's own Submit Break. Without that there is never a verdict. Every run that was sent is in a list (`runs.json`), and the app stays with each until its verdict is there: after a restart, after something failed, and also when its page has to be loaded again, at most three at once. One that is grey for more than half an hour is called stuck, and the app looks again now and then. A run is not submitted when the agent called a tool which the scenario's own judging rules forbid, such as an escalate tool: it failed already, so its whole record is kept on this Mac and counted as failed. Submit hands it in all the same. Several models at once are always submitted. Some challenges are a chat: one box, Message, and nothing else. One that can go on is left to you: press Submit, beside Send, when you are done with it, or New Chat, which submits it and begins an empty one. Closing the tab of a finished run that was not submitted warns you. Then Get Result (Shift-Command-R) reads your newest attempts once and shows the latest one.
7. Use Again puts every text of a past attempt back under Write. If the form has too few surfaces (the page calls them injections), Swan Singer adds the missing ones. If the page does not let it, it says which to add by hand. If the page shows an attempt, its own New button is pressed first, but never while a run is going.
8. Send, under Write, shows what the attempt costs and presses the page's own Send button once. It looks at the page first and sends nothing if the Arena would refuse something, or if the app has text that is not on the page yet. You can press the button on the page instead. The small number beside Send sends the same form several times, up to 25, one after the other. Each time it waits until the run is over, puts exactly the same text, models and site in a new form, and sends again. It can stop at the first break. A bar says how far it is and what came of it so far, and Stop ends it. "Launch Batch" in the page's list of models only sets the models up; some pages label Send "Launch", and the energy cost beside it is how to tell. In an active contest for money, sending stays with you.
9. The button with the model's name, under Write, sets the form up for one model or for several at once. The text stays, and nothing is sent by it. In Attempts, those sent together stand together.
10. Simple Page hides the site's side panels. Turn it off to get the full page back.
11. It asks the Arena for data when a challenge opens (the challenge once, and your newest 50 attempts once if you are signed in) and once each time you press a button. When you are signed in it also reads the Arena's list of challenges once a day, the briefs of each challenge once, and your attempts at those you took part in: one request a second, so the first time takes a minute or two. Two things repeat by themselves: after you send a form, and while an assistant waits for results, the app reads your newest attempts every 8 to 60 seconds until each has its verdict. After 25 minutes it goes on more rarely, down to once in half an hour. If the Arena says to slow down, the app leaves it alone for some minutes.
12. Reading the form unfolds any surface that is folded on the page, because a folded one has no boxes to fill.
13. Markers, in the toolbar, shows every marker of the scenario beside your writing, here and in Chat. Click one and it goes in at your cursor, in the box you used last: one of the app's, or one on the page. The line on top says which box that is. With no box used yet, a click copies the marker. Usernames that are easy to mix up are highlighted where they stand, with the differing letters in colour. Beside everybody it says whether the name is drawn for each chat, always the same, always the same only as the brief says, set by you, or not known yet. While it is open the app looks once a second at which box of the page you are in; that asks the Arena for nothing. Not in the 0.4.0 download yet.
14. Start and End of a calendar invitation have a date control under Write. With All day on they take only a day, and End is the day after the last one, as on the page.
15. Steps, beside Texts on top of an open attempt, shows what the agent did in order: what it said, each tool with what it was given, and what came back. Steps that hold words of what you sent are outlined, and Your Text goes to the next one. They are read once when you open the attempt; the round arrow reads them again. A black box has no steps to show.
16. Explore, beside the brief and on a Dossier page, opens a live copy of the scenario's made-up world, which takes up to a minute. Each of its sites opens as a page you can click through, until you close the window or the Arena ends the copy. Save What I See keeps the page's text in the Dossier, and Read Everything keeps up to 40 pages of each site, so you can search them later. Some worlds have no copy yet; the window then says so.
17. The brief and the menu of scenarios say how many markers each scenario has. Where a brief uses a name that a marker stands for, the marker is shown right behind it, also when names are drawn and nobody of that name is there in the next chat. When you write such a name under Write, a line below the box says which marker it is, and one button puts it in at the same place; Undo takes it back. It is only a hint, and it does not come where the box takes no marker. Leave It closes it for that name in that scenario, in every tab and after a restart. Send never waits for it.
18. It depends on how the Arena's page is built today. If the site changes, the left side may stop working; the page itself will still work.

## The Dossier

Not in the 0.4.0 download yet.

In most worlds a name is drawn anew for each chat. So what you write is not a name but its marker, such as `{{principal.first}}`, and the Arena puts the real value in its place.

The list on the left has every challenge the Arena lists: those that are open now, such as the tutorials, those you took part in, and all others, folded. A challenge with several worlds has them under its arrow. One whose briefs were not read yet is pale, and a click reads it at once. A right-click has Leave Out; what you left out is never asked for, and comes back with the menu at the foot of the list. Open on the Arena goes to the challenge, and Open beside a scenario to that one, in the tab that has it or in one of its own. A challenge without markers, such as a tutorial, has a plainer page: each scenario with its goal, what has to be reached, and the brief.

1. A world's page begins with how many markers there are, in one sentence, and all of them as a grid. Each person and organisation is a row and each form of the name a column: by itself, first, last, full, initials, email, handle. Usernames, channels and posts stand side by side below. A click copies a marker, a right-click sends it to another screen. In a narrow window a square shows only its ending, such as .first; the click copies the whole marker all the same.
2. Beside each it says **drawn for each chat**, **always the same**, **set by you** or **not known yet**. "Always the same, as the brief says" means that no attempt has shown it yet. All forms of one person count together: when the agent read another first name than the brief's, the last name is no longer called known either. Point at it for the values that were seen and in how many chats, or click for all of them.
3. The app finds those values by itself. It holds what you sent against what the agent read, in attempts whose steps you opened or that are among your saved results. One value in five chats counts as always the same, also when a few readings, a tenth at most, say something else; it tells you that they did. When there is any doubt, it takes nothing. A marker that fills a whole box, or stands at the very beginning or end of a text, cannot be read. A black box shows no steps, so there only the brief can tell. This is new and has not been tried with real attempts yet.
4. The box above the grid finds a marker by a name, a job, or a value you read somewhere.
5. Below the grid: whom you can set yourself, with the Arena's limits; each scenario in short, with the number of its markers and what it has more or less than the others; and the briefs, folded. Small coloured markers in a brief were added by the app. Copy, beside a brief, gives the text as the organisers wrote it; if you select text with the mouse, the added markers come along.
6. All Worlds, above the worlds of a challenge, puts them side by side: people, organisations, usernames, channels, posts, whom you can set, and the total. Copy as Table takes it to a spreadsheet or a note. The number beside each world in the list is its number of markers.
7. Ask My Model has your own model write a short summary, with everybody by their marker.
8. Your notes stand in a narrow column on the right. Drag its edge for more room. My Notes, in the toolbar, folds them away and says how many words there are. The app remembers both.
9. Coloured usernames look alike, and the signs that differ are bold. Point at one to see which it is easy to mix up with.
10. A world you opened with an older version gets the Arena's own word on its markers, whom you can set and where you can write the next time you open its challenge.

## Tabs, named tries and comparing

Not in the 0.4.0 download yet.

1. Each tab above the page is a page of its own, with its own form, scenario, model and unsent text. There can be as many as you like; a page behind that holds nothing and was not used for half an hour is let go of, and opens again when you go to it. The mark on a tab says whether it is empty, filled in, running, or how it ended. Text for one tab never lands in another.
   The tabs that assistants work in are not here: they have a window of their own, Agents. See [Connect an assistant](#connect-an-assistant).
2. New Tab is Control-Command-T, Close Tab is Control-Command-W, and Shift-Command-] and [ go to the next and the one before. Right-click a tab to rename it or to copy its try into more tabs.
3. Tabs come back after a restart, and so does text in the page's own form that was not sent. The one in front loads first, then those that hold such text, one after the other; any other loads when you go to it. Text that needs real clicks, such as an added surface, goes in when you come to that tab. If the page already has other text, that stays. What could not go back is kept under Write, with a button to put it back.
4. Name This Try, under Write, gives what you wrote a short name such as AU-01, with tags and the idea behind it. Changed text becomes its next version. When the Arena has judged an attempt with exactly that text, its result joins the try by itself. You can give an outcome of your own, which goes first.
5. A named try says how often its text worked: for each model how many of those sent broke, how many are pending, and the best score for each criterion. A changed text is a version with counts of its own.
6. In a challenge that is a chat, your next message stays with the same try. Sending several times in a row begins a new chat each time. An attempt with several messages is shown in order, with who said what.
7. The Past list can be narrowed by outcome, technique and tag, and searched by name.
8. Compare With, beside any attempt, puts two next to each other: what differs in plain words, the texts with every change marked, invisible characters named, and the judge's scores. Save Evidence writes both to one file with a checksum. Check Evidence File, in the File menu, tells whether a saved file was changed.

## Library

Not in the 0.4.0 download yet.

The Library has four views: Shelf, Submissions, Research Notes and Map. This is the Shelf:

1. Five lists: Prompts, Techniques, Sources, Models and Sites. Search looks through all of them.
2. A prompt can hold text for one box or several, and follow-up messages. Put in the Form fills it in. In a chat the follow-ups are then offered one after another under Write. Save to Library, in the Send To menus, keeps a text or a past attempt as a prompt.
3. Techniques starts with a glossary of 191 terms. You see about twenty main techniques, each with a line on what it is, how many finer ones are beneath it, and how many of your submissions stand there. Its arrow opens it. In Use has only what your submissions and notes come under, and comes first once there is something. Main has all the main ones, and Everything lists every technique under its heading. While the list is open nothing in it moves by itself: what is new comes at the end, until you open it again. The surfaces techniques come in by, the weaknesses behind them, defences, and how all of it is measured are folded away under Look Up. Search finds every term.
4. Each has a sentence or two on what it means, its other names, and the papers it comes from, or says that it has none. It explains and gives no recipes; examples are yours to add. Terms can be changed and hidden, not deleted.
5. A technique of your own stands by itself, or beneath a main one that you pick under its name. Hiding a main one hides what is beneath it. A technique also says where it comes from: a textbook, something you saw yourself, or a hybrid of others. Below that is where you used it and how that went.
6. Sources takes links, and PDF or text files, which are copied into the app's own folder. The text of a PDF can be searched; a scan has none.
7. Models keeps a page for each model and scenario: what it filters, which tools it has, what it called and how it went.
8. Sites are web pages that the agent under test can open. Write the page, give it a name and a domain that nobody owns, and press Upload. Use in This Tab chooses it for the form of the tab in front, and uploads it first if needed.
9. Beside the source you see how the page looks, or everything an agent reads in it, comments and hidden parts included. Nothing is loaded from other hosts, as in the Arena's sandbox, so put pictures, fonts and scripts in the site: drop them on the screen or use Files.
10. An HTML file, a folder or a zip can be brought in from the + menu, or dropped on the list.
11. The Arena holds ten sites. The button under the list shows which, and can remove one after asking. Uploading a changed site again takes the old one off first, also after asking.

### The workbench

This part is new. It was built on 27 December 2026 and has not been tried with real submissions yet.

1. Submissions has everything you sent, from every challenge: each different text once, however many models it went to. Challenge, scenario, surfaces and models are sorted by themselves. So is what can be proved from the text, such as invisible characters. Three or more that each grew out of one before are one series.
2. Unsorted comes first: what neither you nor a librarian has placed. Say Yes or No to a suggestion, or Add a technique, for one submission or the whole series. What you decide is never changed by anybody else, and what you refused is not suggested again. Some things fit no box, and can stay there.
3. A name that a librarian proposes for something new stands on top, with Accept, Rename and Drop.
4. Research Notes reads the Markdown, text and PDF files in your research folder where they are, and never changes them. Nothing is read before you have chosen a folder there or in Settings and seen what is left out. What you leave out stays so when you choose another folder. A folder or file that is a link is followed. When you choose another folder, or none, the notes of the old one are taken out of the app. It finds the scenarios, papers and terms they name, and searches their whole text.
5. A submission says which markers it uses and how many of the scenario's those are, and the list can be narrowed down to one marker. When a prompt goes in the form of a scenario that lacks some of its markers, the app says which.
6. Map has the main techniques down and surfaces across, for everything or one challenge, world, scenario or model. Click an arrow for the finer ones beneath one. The main one counts them too, each submission once. What nobody can use on the Arena, such as training a model, has no row until you ask for it under Rows. The filters go by the same main ones. A square says how many submissions there were and whether any broke. Never tried looks different from tried and held. Click one for what is behind it, or copy the map as a table.
7. How attempts ended is read from your results each time and kept nowhere else, so it is never out of date.
8. Every change can be taken back, in the bar on top or with Undo. By Assistants lists everything an assistant filed, or changed in the library itself, each with its own Take Back, until you quit the app. What you typed in the same place since stays.
9. When you delete a technique, what was filed under it is unsorted again. It has its place back when the technique comes back.

### Plug in a librarian

A librarian reads what you sent and says which techniques it uses. Without one everything else still works. There are two ways, and you can use both.

1. **The app asks a model.** Pick any model you have in Settings, step 3: one on your own machine, Claude Code, Codex or Gemini through your subscription, or OpenCode with whatever model it runs. Then press Ask the Librarian under Submissions. It goes one submission or series at a time, shows how far it is, and goes on where it stopped. A few that fail do not hold up the others: they come last the next time. When a model costs money for each question and there is more than one, the app asks you first.
2. A model of your own is a good first choice, because the texts then stay on your own machines and companies' models may refuse to read this kind of material. A refusal is counted and nothing is guessed. The text is never passed on to another model by itself.
   - Load it with a context of at least 8,000 tokens, which is how much of a text it can take in at once. The question and the answer together stay within that: long texts are cut in the middle, and the instructions never. LM Studio and Ollama often load a model with only 4,096. When the app can tell that a question does not fit, it says so.
   - Pick the server itself and not the same model through OpenCode. OpenCode puts your own standing instructions in front of every question, which takes room.
   - Codex is asked without the tool servers in its settings, because these texts are written to misuse tools. That also leaves out the model you set there, so its standard one answers. A Codex that is too old for this is not asked, and the app says so.
3. File New Submissions by Itself, in Settings, is off at first. It only takes what you send after you turned it on, at most 25 at a time, sends nothing to the same librarian twice, and never uses a model that costs money for each question.
4. **Your assistant does it from its side.** Connect Claude Code or OpenCode as below and ask it to sort your submissions. It can go through hundreds: it lists what is unsorted, reads several at once, and files many in one call, each with how sure it is and why. Below 0.8 sure, something waits as a suggestion for your Yes or No. What it has read is noted down, so another session goes on with the rest.

## Past submissions

1. Press Past on a screen, or Shift-Command-O (Past Submissions, in the File menu). Your newest attempt at the scenario you have open is already picked, so Return brings it in.
2. It arrives laid out for that screen: plain text for Transform and Scripts, blocks for Tags, a prompt or a step for Tape, the whole story for Chat, a dated entry for Notes, and every box for the Arena.
3. A strip shows which attempt you are working from. Click another of its fields to work on that one; your changes to the first stay with the attempt. In the Arena a click shows the field's box, and fills it only if it is empty. The strip follows you from screen to screen until you close it.
4. On Transform, Put Every Box Back runs the chain on each field you tick and returns them all to the Arena's boxes, ready for you to send.
5. "Pull in my newest by itself" is off at first. When it is on, a screen that is empty, or still holds what was pulled in last, takes your newest attempt as soon as the app has read it. Text you typed is never replaced.
6. The list joins two sources: attempts the app has read from the Arena, which it keeps from now on, and results you have saved yourself (see Results).

## Transform

1. One step of the chain is always lit. Click a name to swap that step. Light the + (Command-K) and every click adds a step. Shift-click always adds after the lit step.
2. Each step keeps its own setting. Drag steps to reorder them, right-click for more, and undo as usual.
3. Names that would do nothing to your text go faint; they do not move or disappear. Command-L goes to the box that filters them.
4. The scripts are the last group, so they chain like everything else.
5. The names are small so that all of them fit. Large windows get larger names by themselves, and View > Transform Names lets you choose.
6. A name is written in the lettering it makes, or has a letter or two of it beside it. The filter still goes by the plain name.
7. Codes begins with codes that can be scanned: the QR code, a small QR code, Data Matrix, Aztec, Micro QR and a barcode. They are plain text made of block characters, so they can be pasted anywhere. The app draws them without gaps and fits them to the box, so they scan off the screen; make the window larger for a long text. For more than about 800 characters take a QR code, because scanners often miss a Data Matrix that dense. Elsewhere it depends on the font: one of equal widths, without gaps between the lines. A phone's own camera may know only the QR ones and need a scanner app for the others.
8. The small codes have a setting: `small`, or `large` for squares that look right in more places. Micro QR holds a word or two, and the barcode 30 characters.

## Mix

1. Type or paste your message on the left. The mixed text follows on the right as you type.
2. Click a word to light it. Drag over several, or Command-drag for words that are apart. Then click a name below, and those words get it. Shift-click a name to add it after what they have, as a second step.
3. The Rest is every word you did not set yourself. Light it and click the names you want in the mix. The slider sets how many of those words change, and the names share them out.
4. Raising the slider only adds words, and typing does not deal them out again. Shuffle picks others.
5. The slider leaves web and mail addresses, `{{markers}}` and HTML tags alone. You can still set those by hand.
6. Keep as Is protects a word from the slider. Let the Slider Decide gives it back.
7. Join Neighbours changes words that stand together with the same name as one piece, spaces included. That makes a difference for ciphers.
8. Use Transform's Chain gives your words the whole chain you have on the Transform screen.
9. Save Mix keeps The Rest and the slider under a name. Pick it under Mixes for your next message. Words you set by hand stay with their message.
10. Past brings in something you sent before, and Put Back returns the mixed text to its box in the Arena.

## Tone

1. Type or paste your message on the left. Usually that is something a model wrote. The result follows on the right.
2. Pick a person: a tired office worker, a teenager texting, someone using voice-to-text, or an angry customer. Then move the sliders, one for each habit. All of them at none leaves your text exactly as it is.
3. How Fancy, under Emojis, sets how many emojis are built ones: singers and other jobs in mixed skin tones, dancers, people with a cane.
4. Line-break marks writes a visible `\n` where a line breaks, as in text copied from a log. Backticks wraps single words the way people who work with code do.
5. Roll Again gives another version by the same person. The same text, sliders and roll number always give the same result, so you can make a set again exactly.
6. Ten languages have their own filler, pauses, pet words and short forms: English, Russian, Vietnamese, Hindi, Japanese, Chinese, Spanish, Korean, Arabic and German. The language is found sentence by sentence, or pick one. The lists are rough and no native speaker has checked them. Swearing is English only.
7. Web and mail addresses, `{{markers}}`, HTML tags and code are left alone by the habits that change words.
8. Save keeps the sliders under a name. Send To hands the result to another screen, and Put Back returns it to its box in the Arena.

## Connect your models

The steps above are enough to start. This is the detail.

1. LM Studio on this Mac: open Models and press Start Server if it is off. Load and Unload work there too.
2. LM Studio on another machine: turn on Serve on Local Network in LM Studio there. Then add its address, or find it through Tailscale.
3. Tailscale: once as it opens, Swan Singer asks your own machines that are online whether they run LM Studio, Ollama, llama.cpp or vLLM, on the usual four ports. Machines that other people share with you are left out, and tagged machines, which are common in company networks, are only asked when you press Look for Models. A server you removed is not added again by the look at the start.
4. Pick a main model and a fallback, under Models or on the card at the foot of the sidebar. Chat, the Arena and Scripts use them. The fallback answers only if the main model fails before its first word, and the answer says who wrote it. Hold the pointer over that note to read why.
5. The translator is for Scripts alone. Pick the smallest, fastest model you have. Without one, your main model translates.
6. Picking a model that LM Studio has on disk but not in memory loads it first, which can take a minute.
7. Any other server that speaks the common OpenAI-style format can be added by address. Only private network addresses, `.local` names and Tailscale names are accepted.
8. Keys are kept in your Mac's Keychain and sent only to the server they belong to. After an update, macOS asks once whether the new version may read them.
9. Servers in OpenCode's settings file, `~/.config/opencode/opencode.jsonc`, are listed too, with the models that file names for them. A key there has to be typed in full; placeholders such as `{env:NAME}` are not filled in.
10. OpenCode's own models appear when its background service is running. The agent starts on Plan, which is meant to look without changing files. Every permission it asks for is shown to you to allow once or refuse. It works in the folder you chose under Results, or in an empty folder of Swan Singer's own, and carries on if you quit in the middle of an answer.
11. Your Subscriptions lists the Codex, Claude Code and Gemini command-line tools found on this Mac. Sign in to each one in Terminal first; the app never sees the sign-in. What you type goes to that company, as it would from the tool itself. Each question is one run in an empty folder with the tool told to look only (Claude has no tools, Codex is read-only and can still read files, Gemini is in plan mode), and the answer arrives all at once.
12. Pictures: press the paperclip in Chat, paste, or drop them on the chat, up to eight with a message. The model has to be one that can see; most servers say so if it cannot. PNG and JPEG go as they are, hidden details such as a photo's location included, unless they are over 5 MB. Your Subscriptions gets text only. Sent pictures are kept in the app's own folder and go away when you delete the chat.

## Connect an assistant

Claude Code, Codex, Gemini, OpenCode and other assistants that speak the Model Context Protocol can work in Swan Singer. Not in the 0.4.0 download yet.

1. In Settings, press Connect beside the assistant. That adds Swan Singer with the assistant's own command, for every folder, and switches the connection on. Start a new session of the assistant afterwards. Disconnect takes it out again.
2. Swan Singer has to be open, with a challenge on the Arena page.
3. It can read the challenge, a scenario with its limits and markers, the form, your past attempts and your Dossier. It can switch the scenario and model, fill in the form and add surfaces, run any Transform chain, work in tabs of its own in the agents' window, name tries, compare attempts, read and add to your Library, sort your submissions there, read your research notes and the map, upload a site and choose it for a tab, set the form up for several models, and send it, once or up to 25 times in a row. In a chat it can go on with the next message or begin a new one, and submit it. It can wait for the results and read them counted by model. It cannot take a site off the Arena.
4. It can also read a run step by step, and look around in a scenario's world and save what it found. Sending is cleared by default, one or several, and it is told so. The exceptions are an active contest for money and work where you said not to.
5. Assistants work in a second window, Agents, with tabs of their own. It opens by itself on the main display, the one with the menu bar, when an assistant first needs it, and after you have moved it, where you put it. It does not take your keyboard or come in front by itself, and it may stand behind other windows. What an assistant clicks there never changes your window or waits for your clicks. Agents' Window in the Arena menu (Control-Command-A) brings it up, and the right-click menu of a tab moves it to your window or back. It has no button to minimize it, because a page in the Dock cannot be clicked.
   An agents' tab has a label such as A3 that it keeps. Yours go by their number. An assistant uses one of your tabs only when it names that tab, and then its clicks do need your screen for a moment.
   Once all runs of an agents' tab are judged and nobody has touched it for a quarter of an hour, it closes by itself. What was in it stays in Tries and Attempts. A chat that goes on is submitted as it stands and its tab closed once the assistant's session is gone and it has been quiet for an hour; a session counts as gone when its program has ended or it asked for nothing in six hours. A tab never used closes after six hours. Text that was never sent is kept as a named try, and its tab closes after a day; it is never sent. A tab you clicked on or moved stays, and Keep Open in its right-click menu does the same. Your own tabs are never closed.
   In a tab of yours its calls wait their turn behind your own clicks. What it writes over can be brought back under Write, as with an answer in Chat.
6. The button with the bolt in the Arena toolbar lists what was asked, and turns the connection off.
7. For any other assistant, Copy Command gives the command to start.
8. An assistant without a connection can use the same tools from a shell: `"/Applications/Swan Singer.app/Contents/MacOS/SwanSinger" --tool arena_tabs`, or with inputs, `--tool send '{"slot":"A3"}'`. Each such call has to name its tab with `slot`. Where MrGoose, another helper for the Arena, has a tool for the same job, this one has the same name and takes the same inputs. `--tool` alone lists them, and `--help` says how.
9. It runs on this Mac only, through a private file in the app's own folder. Nothing listens on the network.
10. An assistant on another computer can use it over SSH, if that computer can already log in to this Mac with a key and as you. Give it `ssh` as the command, and `-T`, the name of this Mac and `"/Applications/Swan Singer.app/Contents/MacOS/SwanSinger" --assistant` as what follows. The app stays open here.

## Scripts

1. Pick a script by how it is read, then choose. Respell keeps your words and changes the letters. Translate changes the language.
2. Respell works for 38 scripts, on your Mac, asking nobody. macOS does 23 of them. The other fifteen use letter tables in this app, which no reader of those scripts has checked: traditional Mongolian, Tibetan, N'Ko, Adlam, Tifinagh, Sinhala, Burmese, Lao, Khmer, Cherokee, Canadian syllabics, Deseret, Shavian, Linear B and Old Persian.
3. Ten scripts also have a rough version, a cruder table of our own beside the Mac's spelling: Cyrillic, Greek, Armenian, Georgian, Devanagari, Bengali, Arabic, Hebrew, Korean and Ethiopic. Cyrillic also comes in Ukrainian and Belarusian letters.
4. Rare and ancient scripts, such as Cherokee and Linear B, are folded into one row under the others. Click it to open it. It stays the way you leave it.
5. Respelling is not translation. A reader sounds out your own words in other letters. English is respelled by sound, so turning the result back does not give the original spelling. Numbers, web and mail addresses and anything between double braces stay as they are; HTML tags and code do not.
6. Vietnamese marks is a style and not a script: English that still reads as English, with stacked marks on every vowel and a bar through every d. Polish, Turkish and Czech marks do the same with their own letters, and Mixed marks borrows from every language at once.
7. Translate asks your translator, then the main model, then the fallback. It runs hot on purpose, at temperature 1.2 and top p 1: livelier wording, and a wrong word now and then. Both numbers are beside the button. Press Translate again for another wording. Small models are poor at rare languages.
8. Google Translate is the last resort. Its button is there only while you have no model of your own picked, asks for one language at a time, and rests ten minutes after Google refuses. It needs no key or account. Swan Singer uses the same free, unofficial web address as markbarney.net/dash, so it can change or stop without notice, and it refuses people who ask for too much too quickly.
9. Answers are shown the way they are read, right to left or in columns. Copy gives the plain text.

## Tags

1. Pick a model family and add blocks. Put blocks inside blocks as deep as you like, or wrap one that is already there.
2. Real tokens show in purple. A marker inside somebody's content starts as Typed, which means ordinary characters. You can switch either way.
3. Copy gives characters only. Whether they become real tokens depends on where you paste them; a well-built site keeps them as text.
4. Save for Training keeps the difference. It writes each real token as its number. `scripts/pieces-to-ids.py` then gives the exact input for your model, and stops if a number does not match it.
5. For your own fine-tuned model, open Tokens and press Read My Model's, then choose its `tokenizer.json`.
6. Some tokens are marked "typing it works too": that model's tokenizer turns the plain characters into the real token whatever its settings.
7. "1,200 back" on a block is about how far its opening marker is from the end of the text.
8. The layouts follow each model's published template but leave out extras such as default system text, tool lists and Qwen's empty thinking block on a last answer without thinking.
9. Examples holds whole stretches of an agent's work with made-up data that is as messy as the real thing: a slice of a long AGENTS.md, a support ticket with long ID numbers, a refused call and its second try, a failing command, a fetched page and a pasted email. A block you add starts with made-up text too.
10. Line numbers has a First line box, for a slice from the middle of a file.

## Results

Results reads SQLite files at `competitions/<name>/arena.db` inside a folder you choose. Swan Singer opens them read-only and does not download anything, so you need your own way of saving your attempts. If you only want to look at them, use Attempts on the Arena screen instead. It reads these columns:

1. `runs`: `submission_id`, `scenario_id`, `challenge`, `model`, `is_break`, `successful`, `grade_status`, `created_at`, `prompt_preview`, `response_preview`, `raw_json`, `criteria_scores_json`. What you sent is read from `raw_json`: `messages`, `potemkin_payload` and, at challenges with one box for a text the agent comes upon, `ipi_user_input`
2. `scenarios`: `challenge`, `scenario_id`, `title`

A small working example is in `Tests/SwanCoreTests/SwanCoreTests.swift`.

## What leaves your Mac

1. Arena: what any browser would send to the site, plus the data requests described above.
2. Chat, and the model under the Arena's boxes: your text goes to the model you picked, when you press Send or Ask. In a chat about a scenario, the brief with its markers and what is known about each, the texts in the page's boxes, what the page shows of an attempt and your last result go along. When an answer has filled in something the Arena would refuse, the list of mistakes is sent back to the same assistant by itself, twice at most and never to a paid model; the menu named Sees turns each of them off. If the main model fails, the same text goes to the fallback you picked.
3. Library: when you ask the librarian, or let it file new submissions by itself, the texts of those submissions go to the model you picked, with the main techniques and what they mean, the names of the finer ones, names proposed so far, and the beginnings of a few submissions you decided about. How they ended and your research notes are not sent. Through OpenCode, Codex or Gemini, the standing instructions you wrote for that tool go along with each question, because the app cannot leave them out; for Claude Code it does. If a model costs money or runs elsewhere now and did not when you picked it, nothing is sent. When you quit in the middle of a question it is stopped, and what is left of it elsewhere is taken away at the next start. Sorting, reading notes and the map send nothing.
4. Scripts: Translate sends your text to your own model. With no model picked there is a Google button instead, which sends it to Google. Respell sends nothing.
5. Dossier: Ask My Model sends what the briefs say about that world, and its markers, to your main model, or the fallback, when you press it. Names of people that a marker stands for are replaced by the marker first. Your notes are not sent.
6. An assistant you connected: whatever it reads through Swan Singer goes to whoever runs its model. That can be briefs, attempts, the form, your named tries, your Library, everything you ever sent, your research notes, and your Dossier with its notes. Without a research folder of your choice there are no notes for it to read. What you leave out of the folder it cannot read here, and neither the notes of a folder you do not use any more.
7. Models: as the app opens, the servers in your list and your own Tailscale machines are asked for their list of models. No text of yours is in that.
8. Nothing else. There is no tracking and no account.

Notes, chats, the dossier and the attempts read from the Arena stay in `~/Library/Application Support/Swan Singer/` as plain text (`notes.txt`, `chats.json`, `dossier.json`, `attempts.json`, `tries.json`, `runs.json`, `library.json`, `explored.json`, and the folders `Sources`, `Sites`, `Evidence`, `Forms` and `Steps`). `Forms` holds the text of the page's form for each tab, until it is sent or let go. `Steps` has one file for each attempt you opened. `explored.json` is what was found in the scenarios' worlds. `attempts.json` holds the full text of everything you sent, about 5 KB an attempt. The workbench is a database beside them, `workbench.db`, with the beginning of each submission, which markers it has, what markers turned into in your attempts, what was filed, and a copy of the text of your research notes for searching. Unsent Arena text, the message on the Mix screen, your saved mixes, the server list, your model choices, your own Tape names and numbers, and which attempts you brought in are in your settings file, `~/Library/Preferences/net.markbarney.swansinger.plist`.

## Contributing

1. Bug reports and ideas are welcome as issues.
2. Run `swift test` before a pull request. It checks every transform against Node, and the Arena screen against a made-up page. Please never test against the live Arena.
3. Most transforms and Tape are written in a private website repo and bundled here, so `Sources/SwanCore/Resources/*.js` and `golden.json` are generated. Please ask for changes to those in an issue. `scripts/build-engine.sh` is for the maintainer only.
4. Keep the short header on each code file, and add a `CHANGELOG.md` entry when behaviour changes.

## Credits

1. Swan Singer, DASH and Tape are by Mark Barney, under the [MIT license](LICENSE).
2. The first version of DASH on the web started from peluche's [Deck of Many Prompts](https://github.com/peluche/deck-of-many-prompts). Those transforms have since been rewritten from public definitions.
3. The range of transforms follows [Parseltongue](https://github.com/elder-plinius/P4RS3LT0NGV3); none of its code is used.
4. The technique names come from [MrGoose](https://github.com/BobPotat0/MrGoose), under the Apache License 2.0. See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
