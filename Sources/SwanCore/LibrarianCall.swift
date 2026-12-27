// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: One question to the librarian and one whole answer, whichever kind of model has the job: a server of your own,
//          Claude Code, Codex or Gemini, or a model through OpenCode. Little or no thinking, a low temperature where the
//          server takes one, no tools and no files. Also says in words where a model's questions go and what they cost.
//          Only the model it is given is asked. When that one fails, the error says how, and nobody else gets the text.
// SRP/DRY check: Pass - the asking itself is Answering, SubscriptionTools and OpenCodeRun, which Chat uses too; who the
//          librarian is, is the app's ModelRoles; what is asked is not decided here.
import Foundation

/// Why the librarian gave no answer.
public struct LibrarianProblem: LocalizedError, Sendable, Equatable {
    public enum Kind: Sendable {
        /// Nobody has been picked yet.
        case notPicked
        /// Nobody was there. The next question would fail the same way.
        case unreached
        /// It was there, and refused, failed or was cut off before the end.
        case stopped
        /// It finished without a word of answer.
        case empty
    }
    public let kind: Kind
    public let errorDescription: String?

    public static let notPicked = LibrarianProblem(kind: .notPicked, errorDescription: "Pick a librarian first, in Settings or on the Models screen. It can be any model you have.")

    init(kind: Kind, errorDescription: String) { (self.kind, self.errorDescription) = (kind, errorDescription) }

    init(_ kind: Kind, _ model: ModelChoice, _ reason: String = "") {
        let what = switch kind {
        case .notPicked, .unreached: "The librarian (\(model.name)) could not be reached."
        case .stopped: "The librarian (\(model.name)) stopped before it had answered."
        case .empty: "The librarian (\(model.name)) gave an empty answer."
        }
        self.init(kind: kind, errorDescription: reason.isEmpty ? what : "\(what) \(reason)")
    }
}

public struct LibrarianCall: Sendable {
    /// Low, because the same submission should be filed the same way twice.
    static let sampling = Sampling(temperature: 0.2)

    private let local: LocalModels
    private let openCode: OpenCodeClient
    private let folders: [URL]
    private let limit: Duration

    /// Twenty minutes: a large model may have to be loaded first, and that alone can take ten.
    public init() { self.init(local: LocalModels()) }
    /// For tests, which bring servers and programs of their own.
    init(local: LocalModels, openCode: OpenCodeClient = OpenCodeClient(), folders: [URL] = SubscriptionTool.usualFolders, limit: Duration = .seconds(20 * 60)) {
        (self.local, self.openCode, self.folders, self.limit) = (local, openCode, folders, limit)
    }

    /// The whole answer. Throws a LibrarianProblem, or CancellationError when the task that asked was cancelled.
    public func ask(_ model: ModelChoice, _ messages: [ChatMessage]) async throws -> String {
        struct TooLong: Error {}
        let text: String
        do {
            text = try await withThrowingTaskGroup(of: String.self) { group in
                group.addTask { try await whole(from: model, messages) }
                group.addTask { try await Task.sleep(for: limit); throw TooLong() }
                // The group waits for the other one, so a session or a program is gone before anything is reported.
                defer { group.cancelAll() }
                return try await group.next() ?? ""
            }
        } catch {
            if Task.isCancelled || error is CancellationError { throw CancellationError() }
            if error is TooLong { throw LibrarianProblem(.stopped, model, "It took longer than \(limit.formatted(.units(allowed: [.minutes, .seconds], width: .wide))).") }
            switch (error as? EngineError)?.cause {
            case .unreached: throw LibrarianProblem(.unreached, model, error.localizedDescription)
            case .empty: throw LibrarianProblem(.empty, model)
            case nil: throw LibrarianProblem(.stopped, model, error.localizedDescription)
            }
        }
        guard !text.allSatisfy(\.isWhitespace) else { throw LibrarianProblem(.empty, model) }
        return text
    }

    private func whole(from model: ModelChoice, _ messages: [ChatMessage]) async throws -> String {
        switch model.route {
        case .local:
            var text = ""
            // A line of one, so there is nobody to step in.
            for try await part in local.answer(from: [model], to: messages, thinking: .off, least: true, sampling: Self.sampling) {
                if case .piece(let more, _) = part { text += more }
            }
            try Task.checkCancellation()   // a stopped stream just ends, without an error of its own
            return text
        case .tool:
            // Its own limit is only a net below the one above.
            return try await SubscriptionTool.tool(for: model, in: folders).ask(messages, minutes: 30, bare: true)
        case .openCode: return try await openCode.ask(messages, of: model)
        }
    }
}

extension ModelChoice {
    /// Ollama lists the models it runs in its own cloud between those on disk. Only the name tells them apart.
    private var inOllamasCloud: Bool { model.hasSuffix(":cloud") || model.hasSuffix("-cloud") }

    /// True when what it is asked stays on machines of your own.
    public var staysHome: Bool {
        switch route {
        case .local: !inOllamasCloud
        case .tool: false
        case .openCode: atHome == true && !inOllamasCloud
        }
    }

    /// Where the text goes, for the screen.
    public var whereItGoes: String {
        switch route {
        case .local: staysHome ? "Stays on your own machines" : "Goes to Ollama's cloud, through your own server"
        case .tool(let name):
            SubscriptionTool.Kind(rawValue: name).map { "Goes to \($0.company), with \($0.maker)" } ?? "Goes to the maker of \(name)"
        case .openCode:
            staysHome ? "Stays on your own machines, through OpenCode"
                : atHome == true ? "Goes to Ollama's cloud, through OpenCode and your own server" : "Goes to \(source), through OpenCode"
        }
    }

    /// What a question costs, for the screen. Nil where there is nothing to say, as on your own machines.
    public var whatItCosts: String? {
        if costsMoney { return "Each question costs money" }
        return switch route {
        case .local: nil
        case .tool: "Counts towards your subscription"
        case .openCode: staysHome ? nil : "OpenCode lists no price for it"
        }
    }
}
