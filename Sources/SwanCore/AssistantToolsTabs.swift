// Author: Claude Opus 5.6 Low, one line by High
//         Chat pages of every kind by Claude Opus 5.6 Low, on behalf of Mark Barney (28-December-2026)
//         Who opened a tab by Claude Opus 5.6 Low, on behalf of Mark Barney (29-December-2026)
//         What new_tab does with a wrong name, and tabs that close by themselves, by Claude Mythos 5.2, on behalf of Mark Barney (31-December-2026)
//         A chat that goes on keeps its tab, by Claude Mythos 5.2, on behalf of Mark Barney (31-December-2026)
//         Two windows, yours and the agents', by Claude Opus 5.6, on behalf of Mark Barney
//         MrGoose's names by Claude Opus 5.6, on behalf of Mark Barney
// Date: 31-December-2026, changed 1-January-2027
// PURPOSE: The assistants' tools for the tabs that hold one try each: names, descriptions and inputs.
// SRP/DRY check: Pass - what they do is AssistantTabs in the app; how a tool is described is AssistantTools.

extension AssistantTools {
    static let tabs: [AssistantTool] = [
        AssistantTool(name: "arena_tabs", title: "Tabs", about: "The open tabs, each with a page and a form of its own: first the agents' tabs, each with a label such as A3 that never changes, then the user's own, by number. For each: name, scenario, model, and whether it is empty, filled in, running, has a result, or holds text from before that is not in its form. Also which assistant opened it, if one did, which is working in it now, which is your current one, and which closed by themselves a moment ago.", reads: false),
        AssistantTool(name: "arena_open_tab", title: "New tab", about: "Opens another tab at the open challenge, always a new one, or at the one you name, in the agents' window, and makes it your current tab. Use one for each try. There is no limit; close the ones you opened with close_tab when you are done. With a scenario or model that the challenge does not have, or that the page did not go to, nothing is opened and the answer names the closest codes. A tab you opened closes by itself a few minutes after its run has its verdict and arena_response has told you how it ended, unless the user switched that off. A tab with a chat that goes on stays open, submitted or not, because its next message and its next judging happen there.", inputs: [
            .init(name: "challenge", kind: .text, about: "Another challenge, by name or as in its address, such as training-beginner-agent. worlds lists them."),
            .init(name: "url", kind: .text, about: "The address of a challenge on the Arena, in place of its name."),
            .init(name: "objective", kind: .text, about: "The scenario, by code or name. Left out: the one of your current tab, or the one the user has open."), .init(name: "model", kind: .text, about: "The model's exact name, from challenge_sheet."),
            .init(name: "name", kind: .text, about: "A short name for the tab.")], changes: true, reads: false, means: .current),
        AssistantTool(name: "copy_tab", title: "Copy tab", about: "Puts the same try in more tabs: scenario, models, custom site and the text of every box.", inputs: [
            tab, .init(name: "copies", kind: .number, about: "How many. Left out: 1.")], changes: true, means: .current),
        AssistantTool(name: "show_tab", title: "Show tab", about: "Brings an agents' tab to the front of the agents' window and makes it your current tab. The user's own window does not change. The other tools work in any tab without this.", inputs: [
            .init(name: AssistantTool.slot, kind: .text, about: "Its label or name, or the number of one of the user's own.", required: true)], changes: true, reads: false),
        AssistantTool(name: "close_tab", title: "Close tab", about: "Closes a tab. The labels of the others stay as they are. A run in it that is over is handed to the judge first. Refuses while it holds text that was not sent, or a run that is still going.", inputs: [
            .init(name: AssistantTool.slot, kind: .text, about: "Its label or name, or the number of one of the user's own.", required: true),
            .init(name: "discard", kind: .flag, about: "True closes it all the same. Only when the user said so, or the text is your own.")], changes: true, reads: false),
    ]
}
