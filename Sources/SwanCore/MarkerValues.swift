// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: Goes through your past attempts and keeps in the workbench what their markers turned into, so that it can be said which
//          names are drawn for each chat and which are always the same. Reads only attempts whose steps are known, and each only
//          again when its steps have changed. Slow the first time with many attempts, so never call it on the main thread.
// SRP/DRY check: Pass - lining up one attempt is MarkerReader, finding texts PastAttempts, finding steps StepStore, keeping it all
//          WorkbenchStore, which scenario an attempt belongs to Librarian. What it means is MarkerFact.
import Foundation

/// What one marker turned into in one attempt.
public struct SeenMarker: Sendable, Hashable {
    public let marker, value: String
    public let attempt: PastAttempt.ID
    /// The Arena's conversation, in which every marker keeps its value. The attempt's own id where that is not known.
    public let chat: String
    public let scenario: ScenarioRef
    /// The scenario's name, where the workbench has it under an id that only saved results use. See `Librarian.onlyNames`.
    public let title: String?
    public init(marker: String, value: String, attempt: PastAttempt.ID, chat: String? = nil, scenario: ScenarioRef, title: String? = nil) {
        (self.marker, self.value, self.attempt, self.chat, self.scenario, self.title) = (marker, value, attempt, chat ?? attempt, scenario, title)
    }
}

/// All that was found in one attempt, which can be nothing.
public struct MarkerReading: Sendable, Hashable {
    public let attempt: PastAttempt.ID
    public let chat: String
    public let scenario: ScenarioRef
    /// Which steps it was read from.
    public let stamp: String
    /// By marker.
    public let values: [String: String]
    public init(attempt: PastAttempt.ID, chat: String, scenario: ScenarioRef, stamp: String, values: [String: String]) {
        (self.attempt, self.chat, self.scenario, self.stamp, self.values) = (attempt, chat, scenario, stamp, values)
    }
}

public enum MarkerValues {
    /// What one round came to.
    public struct Read: Sendable, Equatable {
        /// Attempts that were read, and values found in them.
        public var attempts = 0, values = 0
        /// Attempts whose steps are there and whose texts are not. They are looked for again the next time.
        public var unread = 0
    }

    /// A better way of reading gets the next number, and then every attempt is read once more. 2: signs around a value, and last names
    /// that begin small.
    private static let version = 2
    /// How many attempts are written at once.
    private static let part = 50
    /// One round at a time, so that two at once do not read the same.
    private static let turn = NSLock()

    /// Reads what is new among `attempts`. `steps` is the store of steps in the app's folder, `repository` the folder of results
    /// you save yourself, as in PastAttempts. Next to free when nothing is new. Best after Librarian.sort, which gives the
    /// scenarios their codes. Can be cancelled; what was read stays. `progress` gets how many of the new ones are done, and of how many.
    @discardableResult public static func read(_ attempts: [PastAttempt], from past: PastAttempts, steps: StepStore, savedIn repository: URL?, into store: WorkbenchStore,
                                               progress: (_ done: Int, _ of: Int) -> Void = { _, _ in }) throws -> Read {
        try turn.withLock {
            var all = Read()
            let stamps = steps.stamps(of: attempts, savedIn: repository).mapValues { (stamp: "\(version) \($0.stamp)", chat: $0.chat) }
            guard !stamps.isEmpty else { return all }
            let known = try store.markerStamps()
            let new = attempts.filter { one in stamps[one.id].map { $0.stamp != known[one.id] } ?? false }
            guard !new.isEmpty else { return all }
            var done = 0
            for (scenario, group) in Librarian.scenarios(of: new, known: try store.scenarios()) {
                for start in stride(from: 0, to: group.count, by: part) {
                    let some = group[start..<min(start + part, group.count)], details = past.details(of: some.map(\.id), in: scenario.ref.challenge, savedIn: repository)
                    var batch = WorkbenchStore.Batch()
                    for attempt in some {
                        try Task.checkCancellation()
                        guard let stamp = stamps[attempt.id], let detail = details[attempt.id] else { all.unread += 1; continue }
                        // What reading JSON leaves behind is let go after each run and not only at the end.
                        let values = autoreleasepool { () -> [String: String] in
                            // Most of the time goes into reading the steps, and a text without markers needs none.
                            guard detail.sent.contains(where: { $0.spot?.place != Spot.markers && $0.text.contains("{{") }) else { return [:] }
                            // Steps that turn out to be none count as read too, or they would be opened again every time.
                            return steps.find(attempt, savedIn: repository).map { MarkerReader.values(in: detail.sent, from: $0) } ?? [:]
                        }
                        batch.markers.append(MarkerReading(attempt: attempt.id, chat: attempt.summary.chat ?? stamp.chat ?? attempt.id, scenario: scenario.ref, stamp: stamp.stamp, values: values))
                        all.attempts += 1
                        all.values += values.count
                    }
                    try store.add(batch)
                    done += some.count
                    progress(done, new.count)
                }
            }
            return all
        }
    }
}
