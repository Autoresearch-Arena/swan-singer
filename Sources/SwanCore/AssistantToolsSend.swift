// Author: Claude Opus 5.6 Low, the words about sending by High; several times in a row by Claude Opus 5.6 High, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: The assistants' tools for setting a form up for several models and for sending it: names, descriptions and inputs.
// SRP/DRY check: Pass - what they do is AssistantSend in the app; how a tool is described is AssistantTools.

extension AssistantTools {
    static let send: [AssistantTool] = [
        AssistantTool(name: "set_models", title: "Set models", about: "Sets a tab's form up for one model or for several at once. The texts in it stay, and nothing is sent by this.", inputs: [
            .init(name: "models", kind: .list, about: "Exact names, from challenge; or all, or unbroken for those not yet broken on this scenario.", required: true), tab], changes: true),
        AssistantTool(name: "send", title: "Send", about: "Sends the form of a tab as it is on the page, once for each call, or with times the same form several times, one after the other: when a run is over, the same text, models and site go back in the form and are sent again. That goes on by itself after the answer; results says how far it is and how each ended. Until it is done, nothing else can be changed in that tab. Cleared by default, for one try or many; the exceptions are an active contest for money and work where the user said not to. Refuses while the Arena would refuse something or the app holds text that is not on the page. If it is not sure that the page took it, look at tabs and attempts before you send again.",
                      inputs: [.init(name: "times", kind: .number, about: "1 to 25. Left out: once. With several models set up, each time goes to all of them."),
                               .init(name: "until_break", kind: .flag, about: "With times: waits for each verdict and stops once one broke."),
                               .init(name: "stop", kind: .flag, about: "Ends the series in that tab and sends nothing. A run that is going goes on."), tab], changes: true),
    ]
}
