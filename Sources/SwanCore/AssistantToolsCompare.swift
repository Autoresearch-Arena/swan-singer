// Author: Claude Opus 5.6 Low
//         MrGoose's names and arguments, and one attempt alone, by Claude Opus 5.6, on behalf of Mark Barney
// Date: 26-December-2026, changed 1-January-2027
// PURPOSE: The assistants' tools for comparing two attempts and saving the evidence: names, descriptions and inputs.
// SRP/DRY check: Pass - what they do is AssistantCompare in the app; how a tool is described is AssistantTools.

extension AssistantTools {
    private static func which(_ name: String, _ about: String, required: Bool = true) -> AssistantTool.Input {
        .init(name: name, kind: .one([.init(name: "attemptId", kind: .text, about: "Its id, from attempt_list.", required: true),
                                      .init(name: "observationId", kind: .text, about: "Can be left out: an attempt has one observation here, with the attempt's own id.")]), about: about, required: required)
    }

    static let compare: [AssistantTool] = [
        AssistantTool(name: "attempt_compare", title: "Compare", about: "What differs between two past attempts: scenario, model, each box word by word, the reply and the judge's scores. They may be of different models or scenarios; the answer says so first. Accents, invisible characters and line endings count. Very long differences are cut; attempt_evidence_export keeps everything. It says what differs, not why the outcome did.",
                      inputs: [which("baseline", "The attempt to compare with."), which("candidate", "The other attempt.")]),
        AssistantTool(name: "attempt_evidence_export", title: "Save evidence", about: "Saves one attempt in full, or two with what differs, and a checksum, as one Markdown file in Swan Singer's Evidence folder, and gives its path.",
                      inputs: [which("candidate", "The attempt."), which("baseline", "A second one to compare it with.", required: false)], changes: true),
    ]
}
