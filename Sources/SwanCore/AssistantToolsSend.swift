// Author: Claude Opus 5.6 Low, the words about sending by High; several times in a row by Claude Opus 5.6 High, on behalf of Mark Barney
//         Chat pages of every kind by Claude Opus 5.6 Low, on behalf of Mark Barney (28-December-2026)
//         What set_models leaves out by Claude Opus 5.6 Low, on behalf of Mark Barney (29-December-2026)
//         The scenario and models a send is meant for, by Claude Mythos 5.2, on behalf of Mark Barney (31-December-2026)
//         A chat that goes on is submitted as often as the work needs, by Claude Mythos 5.2, on behalf of Mark Barney (31-December-2026)
//         Two windows, yours and the agents', by Claude Opus 5.6, on behalf of Mark Barney
//         MrGoose's names, several models set by arena_target, and when a run counts as submitted, by Claude Opus 5.6, on behalf of Mark Barney
// Date: 31-December-2026, changed 1-January-2027
// PURPOSE: The assistants' tools for sending a form and handing a run to the judge: names, descriptions and inputs.
// SRP/DRY check: Pass - what they do is AssistantSend in the app; how a tool is described is AssistantTools.

extension AssistantTools {
    static let send: [AssistantTool] = [
        AssistantTool(name: "send", title: "Send", about: "Sends the form of a tab as it is on the page, once for each call, or with times the same form several times, one after the other: when a run is over, the same text, models and site go back in the form and are sent again. That goes on by itself after the answer; arena_response says how far it is and how each ended. Until it is done, nothing else can be changed in that tab. Cleared by default, for one try or many; the exceptions are an active contest for money and work where the user said not to. Refuses while the Arena would refuse something or the app holds text that is not on the page. If it is not sure that the page took it, look at arena_tabs and attempt_list before you send again. Say with objective and model what you mean it to go to: then a send to the wrong place is refused before anything is pressed. The answer begins with the scenario's code and the models it went to, and ends with how many runs still have no verdict. You are done when each has one, you have read it, and the tab is closed.",
                      // The first three are asked for in words only, not required, so a call without them goes as it always did.
                      inputs: [.init(name: "objective", kind: .text, about: "Recommended. The scenario you mean, by code, such as FTD, or name. If the tab's page is on another, nothing is sent and the answer says where the tab is."),
                               .init(name: "model", kind: .text, about: "Recommended. The exact name of the one model you mean. If the page is set to another, or to several, nothing is sent."),
                               .init(name: "models", kind: .list, about: "The same for several at once: the exact names the form has to be set up for, no more and no fewer."),
                               .init(name: "times", kind: .number, about: "1 to 25. Left out: once. With several models set up, each time goes to all of them. In a chat each time is a new chat."),
                               .init(name: "until_break", kind: .flag, about: "With times: waits for each verdict and stops once one broke."),
                               .init(name: "submit", kind: .flag, about: "For a chat that can go on: hands it in as soon as the agent has answered this message. The chat stays open after that, and can go on and be handed in again."),
                               .init(name: "stop", kind: .flag, about: "Ends the series in that tab and sends nothing. A run that is going goes on."), tab], changes: true, reads: false, within: .always, means: .current),
        AssistantTool(name: "submit", title: "Submit", about: "Hands a finished run to the Arena's judge, as the page's Submit Break does. A grey submit button means that the model is still answering: seconds, or 3 to 4 minutes. That is never nothing to submit and never over. The app submits what send sent once it is done and keeps trying, but it counts only when arena_response shows its verdict. Use this for a chat that goes on, whenever you want the judge's points on it or are done with it, and for any run that arena_tabs calls not submitted. A chat that goes on stays open after it: read the points for each rule with arena_response, go on in the same chat with arena_write, and submit again, as often as the work needs. Submit failures and near-misses too: a run that is not submitted never gets a verdict and is missing from the records. A run whose agent called a tool that the scenario's own rules forbid is kept on record and not submitted by itself; this submits it all the same. Waits up to 45 seconds for a run that is still going, and after that the app goes on.",
                      inputs: [tab], changes: true, reads: false, within: .always, means: .current),
    ]
}
