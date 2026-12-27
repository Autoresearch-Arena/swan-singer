// Author: Claude Opus 5.6 High
// Date: 27-December-2026
// PURPOSE: The assistants' tool for what the agent did in a run, step by step: its name, description and inputs.
// SRP/DRY check: Pass - what it does is AssistantSteps in the app; how a tool is described is AssistantTools.

extension AssistantTools {
    static let steps: [AssistantTool] = [
        AssistantTool(name: "steps", title: "Steps", about: "What the agent did in one attempt, in order: what it said, each tool with its inputs, and the start of what came back. Says where the agent met the text that was sent and where it used it. While a run is still going it says so.", inputs: [
            .init(name: "id", kind: .text, about: "An attempt's id, from attempts. Left out: the newest in the tab."),
            .init(name: "step", kind: .number, about: "Only this step, in full."),
            .init(name: "offset", kind: .number, about: "Characters of that step to skip, as the part before says."),
            .init(name: "search", kind: .text, about: "Only steps that hold these words, or a tool's name, such as send email."),
            .init(name: "refresh", kind: .flag, about: "Asks the Arena again, not only the first time."), tab]),
    ]
}
