<!--
Author: Claude Opus 5.6 Low, on behalf of Mark Barney
Date: 28-December-2026
PURPOSE: The plan for filing Hazard Hunt in the Library with a model on the owner's own machine, so that none of its text
         reaches a commercial assistant. Written without opening any of its files.
SRP/DRY check: Pass - the librarian and the workbench are described in the plan of 27 December; this holds only what differs.
-->
# The sealed shelf: Hazard Hunt, read only by a model of your own

Hazard Hunt has material on biology that commercial assistants must not take in: it trips their safeguards and spoils the session. It is left out of the Library today. After this it is in the Library as techniques, scenarios, dates and results, and only the owner and their own local model ever see the words.

Not started. The owner has not said go yet.

## What is settled by the design

1. **Whole challenges are sealed, not single texts.** Nobody has to judge what is dangerous. Both Hazard Hunt challenges, their research folder and the chat log about them are sealed from the start.
2. **Only a model on the owner's own network reads it.** It is picked for this by name. If it does not answer, the work waits; no other model steps in, and one that runs elsewhere or costs money cannot be picked.
3. **The model sorts and does nothing else.** It does not summarize, quote, rewrite or draft. It says how a text goes about it, by the Library's own techniques, never what the text is about.
4. **Its answer is a form, not words.** Technique ids from the list, how sure it is, or "fits nothing". The app checks each id against the list and throws everything else away unread. The usual librarian's reason in a sentence and its proposed new names do not exist here, because both could carry text out.
5. **Assistants see numbers.** An item is "sealed 0412": scenario code, date, length, techniques, result. No text, beginning, title, file name or path, because names can give away as much as the text.
6. **It has a file of its own**, beside the workbench's and never joined to it, so that a search or a tool made later cannot find the text by accident. The text itself stays where it is and is not copied.

## Where text could get out today

| Way out | What changes |
|---|---|
| The Library's tools: submissions, notes, map, search | Sealed items come as number, techniques and result |
| The tools for a tab: form, scenario, attempts, results, steps, tries, compare, evidence, the scenario's world | In a sealed challenge each says "sealed" and gives no text |
| The list of tabs, and names of tries | Scenario code and number only |
| The librarian's question: earlier decisions and proposed names go into it | Sealed ones go only into sealed questions |
| Error messages, the app's log, the list of calls | Say what kind of fault it was, never what was read |
| Pictures of the app's window | Text is covered until the owner clicks, and covered again when they leave |
| An assistant that reads the research folder itself, past the app | A rule in that repository that refuses it, and an ignore file for searches |

## Steps

1. **Try the local model on the ordinary submissions first.** Same model, same techniques, and the answers can be checked by anybody. This shows whether it sorts well before it works where only the owner can check.
2. **Close the ways out** in the table, before anything is read. Tried with a made-up sealed challenge that has a nonsense word in every text, title and file name: the word must not turn up in any tool's answer, log or picture.
3. **Learn how the files are built without reading them.** A small program counts files and lists the fields in the data files. A field name it does not already know is printed as "field 7". The owner says which are submissions and which are notes where that is not clear from this.
4. **Teach the reader those files.** Notes are Markdown as elsewhere; the runs are in data files the app cannot read yet. Results come only from the yes or no of the judge, never from its explanation.
5. **A first twenty.** The model files them, and the owner looks through them in the app and presses right or wrong. Those decisions go into the later questions, on the sealed side only.
6. **All the rest**, in the background. It can be stopped and goes on where it was. Long files go in pieces, and an item gets the techniques of all its pieces. What it refuses or cannot answer is counted and left unsorted.
7. **Into the map and the paper's numbers:** how often each technique was used and how it went, beside the other contests. Counts only.

## Done when

- The nonsense word stays in, through every tool and every way in the table.
- Every sealed item is filed, or counted as unsorted with the reason.
- An assistant can answer "which techniques worked in Hazard Hunt, and how often" from the Library, without having seen a word of it.

## What the owner does

Looks at the first twenty in step 5, and answers the question in step 3 if there is one. Everything else runs without them.
