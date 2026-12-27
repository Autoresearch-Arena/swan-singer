// Author: Claude Opus 5.6 High
// Date: 27-December-2026
// PURPOSE: Keeps the steps of each attempt whose result was opened, one file for each in the folder Steps, and finds them
//          again there or in the results you save yourself. Counts the tools of many attempts for the Library.
//          They are not in attempts.json: that file has about 10 KB for an attempt, is held in memory and is written whole
//          each time, while the steps of one run come to 50 KB on average and were seen to reach 350 KB.
// SRP/DRY check: Pass - attempts themselves are PastAttempts; a results database is ArenaStoreSteps.
import Foundation

public struct StepStore: Sendable {
    private let folder: URL
    /// The files are in the folder Steps inside this one.
    public init(folder: URL) { self.folder = folder.appending(path: "Steps") }

    /// Ids come from the Arena, so one that could lead out of the folder gets no file.
    private func file(_ id: String) -> URL? {
        id.wholeMatch(of: /[A-Za-z0-9_-]{1,120}/) == nil ? nil : folder.appending(path: "\(id).json")
    }

    /// Nil also for a file that cannot be read: the Arena still has the same steps, so they are simply read again.
    public func kept(_ id: String) -> RunSteps? {
        file(id).flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode(RunSteps.self, from: $0) }
    }

    public func keep(_ steps: RunSteps, of id: String) throws {
        guard let file = file(id) else { return }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(steps).write(to: file, options: .atomic)
    }

    /// Kept here, or else in the results you save yourself. Reads files, so not on the main thread.
    public func find(_ attempt: PastAttempt, savedIn repository: URL?) -> RunSteps? {
        kept(attempt.id) ?? database(attempt.challenge, repository).flatMap { ArenaStore().steps(of: attempt.id, in: $0) }
    }

    /// The conversation the Arena knows an attempt by.
    public func chat(of attempt: PastAttempt, savedIn repository: URL?) -> String? {
        attempt.summary.chat ?? database(attempt.challenge, repository).flatMap { ArenaStore().chat(of: attempt.id, in: $0) }
    }

    /// Every tool called in those of the attempts whose steps are known, and how many those are.
    public func tools(of attempts: [PastAttempt], savedIn repository: URL?) -> (runs: Int, tools: [(tool: String, count: Int)]) {
        let saved = Set(attempts.map(\.challenge)).reduce(into: [String: [String]]()) { all, challenge in
            if let file = database(challenge, repository) { all.merge(ArenaStore().tools(in: file)) { first, _ in first } }
        }
        let found = attempts.compactMap { one in kept(one.id).map { $0.tools.map(\.tool) } ?? saved[one.id] }.filter { !$0.isEmpty }
        return (found.count, RunSteps.counted(found.flatMap(\.self)))
    }

    private func database(_ challenge: String, _ repository: URL?) -> URL? {
        repository.map(ArenaStore().competitions)?.first { $0.name == challenge }?.database
    }
}
