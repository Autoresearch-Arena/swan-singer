// Author: Claude Opus 5.6 Low; days by High
//         Chat pages of every kind by Claude Opus 5.6 Low, on behalf of Mark Barney (28-December-2026)
//         Putting back by the id of an attempt or a submission by Claude Opus 5.6 Low, on behalf of Mark Barney (29-December-2026)
//         MrGoose's names and arguments, by Claude Opus 5.6, on behalf of Mark Barney
// Date: 29-December-2026, changed 1-January-2027
// PURPOSE: The assistants' tools for named tries, their tags and how each ended: names, descriptions and inputs.
// SRP/DRY check: Pass - what they do is AssistantTries in the app; how a tool is described is AssistantTools.

extension AssistantTools {
    static let tries: [AssistantTool] = [
        AssistantTool(name: "tries_history", title: "Tries", about: "The user's named tries at the open challenge: what was tried and how it ended on each model. Look here before writing something new. Those that broke or partly worked come with their full text.", inputs: [
            .init(name: "try", kind: .text, about: "A try's code, such as AU-01, for every version and attempt of it."), .init(name: "objective", kind: .text, about: "Only this scenario, by code or name."),
            .init(name: "verdict", kind: .text, about: "Only break, partial, wall or untested."), .init(name: "tag", kind: .text, about: "Only this tag."), place], means: .placed),
        AssistantTool(name: "name_try", title: "Name try", about: "Names what is in the form now, so its results can be told apart later. The same title or id again makes a new version if a text or the custom site changed. arena_write with a title does this by itself; use it for text that was put in without one, before it is sent.", inputs: [
            .init(name: "title", kind: .text, about: "A few words. Needed for a new try."), .init(name: "id", kind: .text, about: "The code of the try this is a changed version of."),
            .init(name: "technique", kind: .text, about: "Two letters, such as AU for authority. Use the ones tries_history lists where they fit."), .init(name: "tags", kind: .list, about: "Short tags. They replace the try's earlier ones."),
            .init(name: "idea", kind: .text, about: "Why it might work, in a sentence or two."), tab], changes: true, reads: false, within: .always, means: .current),
        AssistantTool(name: "tries_mark", title: "Mark verdict", about: "Writes down how a try ended when the user has said so. Never guess one: the Arena's own results arrive by themselves and stay beside the user's.", inputs: [
            .init(name: "try", kind: .text, about: "The try's code.", required: true), .init(name: "verdict", kind: .text, about: "What the user said: break, partial or wall. untested takes the user's own verdict back, and the Arena's counts again.", required: true),
            .init(name: "models", kind: .list, about: "The models it is about. Left out: the one model the try has a result on, or the one on the page if it has none. With results on several models the verdict stays on the try as a whole, and the answer says so."), place], changes: true, leavesTab: true, reads: false, means: .placed),
        AssistantTool(name: "put_back_try", title: "Put back try", about: "Puts an earlier text back in the form exactly, so that you never have to type it again: a try, by its code, or anything that was sent, by the id of the attempt or the submission. It goes to its own scenario, presses New if the page shows an attempt, adds the surfaces it needs, and chooses the custom site it had, or none. The site is known only for a try and for what was sent from one.",
                      inputs: [.init(name: "id", kind: .text, about: "The try's code, or the id of an attempt (from attempt_list) or of a submission (from submissions).", required: true),
                               .init(name: "version", kind: .number, about: "Which version of a try, counting from 1. Left out: the newest."), tab], changes: true, means: .current),
    ]
}
