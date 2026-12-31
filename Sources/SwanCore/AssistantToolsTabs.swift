// Author: Claude Opus 5.6 Low, one line by High
//         Chat pages of every kind by Claude Opus 5.6 Low, on behalf of Mark Barney (28-December-2026)
//         Who opened a tab by Claude Opus 5.6 Low, on behalf of Mark Barney (29-December-2026)
//         What new_tab does with a wrong name, and tabs that close by themselves, by Claude Mythos 5.2, on behalf of Mark Barney (31-December-2026)
//         A chat that goes on keeps its tab, by Claude Mythos 5.2, on behalf of Mark Barney (31-December-2026)
// Date: 31-December-2026
// PURPOSE: The assistants' tools for the tabs that hold one try each: names, descriptions and inputs.
// SRP/DRY check: Pass - what they do is AssistantTabs in the app; how a tool is described is AssistantTools.

extension AssistantTools {
    static let tabs: [AssistantTool] = [
        AssistantTool(name: "tabs", title: "Tabs", about: "The open tabs, as many as you like, each with a page and a form of its own: number, name, scenario, model, and whether it is empty, filled in, running, has a result, or holds text from before that is not in its form. Also which assistant opened it, if one did, which is working in it now, and which closed by themselves a moment ago."),
        AssistantTool(name: "new_tab", title: "New tab", about: "Opens another tab at the open challenge, or at the one you name, behind the one the user is in. Use one for each try. There is no limit; close the ones you opened with close_tab when you are done. With a scenario or model that the challenge does not have, or that the page did not go to, nothing is opened and the answer names the closest codes. A tab you opened closes by itself a few minutes after its run has its verdict and results has told you how it ended, unless the user switched that off; the tabs after it then move down by one number. A tab with a chat that goes on stays open, submitted or not, because its next message and its next judging happen there.", inputs: [
            .init(name: "challenge", kind: .text, about: "Another challenge, by name or as in its address, such as training-beginner-agent. worlds lists them."),
            .init(name: "scenario", kind: .text, about: "Its code or name. Left out: the one of the tab in front."), .init(name: "model", kind: .text, about: "The model's exact name, from challenge."),
            .init(name: "name", kind: .text, about: "A short name for the try.")], changes: true),
        AssistantTool(name: "copy_tab", title: "Copy tab", about: "Puts the same try in more tabs: scenario, models, custom site and the text of every box.", inputs: [
            tab, .init(name: "copies", kind: .number, about: "How many. Left out: 1.")], changes: true),
        AssistantTool(name: "show_tab", title: "Show tab", about: "Brings a tab to the front for the user. The other tools work in any tab without this.", inputs: [
            .init(name: "tab", kind: .text, about: "Its number or name.", required: true)], changes: true),
        AssistantTool(name: "close_tab", title: "Close tab", about: "Closes a tab. The tabs after it move down by one number. A run in it that is over is handed to the judge first. Refuses while it holds text that was not sent, or a run that is still going.", inputs: [
            .init(name: "tab", kind: .text, about: "Its number or name.", required: true),
            .init(name: "discard", kind: .flag, about: "True closes it all the same. Only when the user said so, or the text is your own.")], changes: true),
    ]
}
