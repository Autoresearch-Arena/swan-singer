// Author: Claude Opus 5.6 High, on behalf of Mark Barney
//         A chat that is judged more than once, by Claude Mythos 5.2, on behalf of Mark Barney (31-December-2026)
//         Two windows, yours and the agents', by Claude Opus 5.6, on behalf of Mark Barney
// Date: 31-December-2026, changed 1-January-2027
// PURPOSE: The assistants' tool that waits for how something sent ended, and counts it by model: its name, description and inputs.
// SRP/DRY check: Pass - what it does is AssistantResults in the app; the counting is TrySeries; how a tool is described is
//          AssistantTools.

extension AssistantTools {
    static let results: [AssistantTool] = [
        AssistantTool(name: "results", title: "Results", about: "How what was sent ended, counted: for each model how many were sent, broke, held or are pending, and the best score for each criterion, then every attempt with its id. Waits up to 45 seconds for the next verdict and says whether to call it again. A chat that goes on can be judged more than once and keeps one attempt: after each submit this waits for the new points, gives those of the newest judging and says how often the chat was handed in. steps with an id has what the agent did.", inputs: [
            .init(name: "id", kind: .text, about: "A try's code, such as AU-01: everything sent with exactly the text that was sent last."),
            .init(name: "tab", kind: .text, about: "A tab, by label, number or name: only what was sent from it last. Left out, and without id: your current tab.")]),
    ]
}
