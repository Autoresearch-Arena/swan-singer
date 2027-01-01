// Author: Claude Opus 5.6 High, on behalf of Mark Barney
//         A chat that is judged more than once, by Claude Mythos 5.2, on behalf of Mark Barney (31-December-2026)
//         Two windows, yours and the agents', by Claude Opus 5.6, on behalf of Mark Barney
//         Where a run without a verdict is, by Claude Opus 5.6, on behalf of Mark Barney
//         One tool under MrGoose's name for how it ended, the reply and the steps, by Claude Opus 5.6, on behalf of Mark Barney
// Date: 31-December-2026, changed 1-January-2027
// PURPOSE: The assistants' tool for what came of something that was sent: it waits for how it ended and counts it by model, and
//          gives the reply, the judge's points and what the agent did. Its name, description and inputs.
// SRP/DRY check: Pass - what it does is AssistantResponse, with AssistantResults and AssistantSteps, in the app; the counting is
//          TrySeries; how a tool is described is AssistantTools.

extension AssistantTools {
    static let results: [AssistantTool] = [
        AssistantTool(name: "arena_response", title: "Response", about: "What came of what was sent. Waits up to 45 seconds for the next verdict and says whether to call it again, and where each run without one is: still answering (submit is grey), not submitted yet, stuck, or with the judge; then counts for each model how many were sent, broke, held or are pending, with the best score for each criterion, and lists every attempt with its id. A single run that is over comes in full: what was sent, the reply, the judge's points, and each step of the agent with its tools, where it met your text and where it used it. Of several, attemptId or models gives them in full. While a run is still going it says what the agent did so far. A chat that goes on can be judged more than once and keeps one attempt: after each submit this waits for the new points, gives those of the newest judging and says how often the chat was handed in. It changes nothing.", inputs: [
            .init(name: "attemptId", kind: .text, about: "One attempt in full, by its id, from this or from attempt_list."),
            .init(name: "try", kind: .text, about: "A try's code, such as AU-01: everything sent with exactly the text that was sent last."),
            .init(name: AssistantTool.slot, kind: .text, about: "A tab, by label, number or name: only what was sent from it last. Left out, and without attemptId and try: your current tab, and a line for each other agents' tab at that challenge."),
            .init(name: "models", kind: .list, about: "Of several runs, these models' in full, at most \(mostModels) in one call."),
            .init(name: "step", kind: .number, about: "Only this step of the one run, in full."),
            .init(name: "offset", kind: .number, about: "Characters of that step to skip, as the part before says."),
            .init(name: "search", kind: .text, about: "Only steps of the one run that hold these words, or a tool's name, such as send email."),
            .init(name: "refresh", kind: .flag, about: "Asks the Arena again, not only the first time."),
            .init(name: "beforeSubmit", kind: .flag, about: "Makes no difference here: reading never submits anything, and every run is read, submitted or not."),
        ], within: .always, means: .current),
    ]
    /// How many runs come in full in one call.
    public static let mostModels = 10
}
