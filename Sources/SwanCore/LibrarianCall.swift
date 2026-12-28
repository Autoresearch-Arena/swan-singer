// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: One question to the librarian and one whole answer, whichever kind of model has the job: a server of your own,
//          Claude Code, Codex or Gemini, or a model through OpenCode. Little or no thinking, a low temperature where the
//          server takes one, no tools and no files. Also says in words where a model's questions go and what they cost.
//          Only the model it is given is asked. When that one fails, the error says how, and nobody else gets the text. A
//          question that is longer than what the model is loaded for is told from one that failed in another way.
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
        /// The company's own safeguards stopped the text, so this model will not read it.
        case refused
        /// The question was longer than what the model is loaded for. A server may have cut it without a word.
        case tooLong
        /// What it costs or where it runs is not what it was when it was picked. Nothing was sent.
        case changed
    }
    public let kind: Kind
    public let errorDescription: String?
    /// The model as it is now, when that has changed.
    public private(set) var now: ModelChoice?

    /// What to note down for the submissions it was asked about, so that they are not the first ones again the next time. Nil when
    /// the texts were never sent, and nothing is known about them.
    public var answer: Asked.Answer? {
        switch kind {
        case .notPicked, .unreached, .changed: nil
        case .stopped: .failed
        case .empty: .empty
        case .refused: .refused
        case .tooLong: .tooLong
        }
    }
    /// True when the next question would end the same way, whatever it is about.
    public var isForAll: Bool { answer == nil }

    public static let notPicked = LibrarianProblem(kind: .notPicked, errorDescription: "Pick a librarian first, in Settings or on the Models screen. It can be any model you have.")

    init(kind: Kind, errorDescription: String) { (self.kind, self.errorDescription) = (kind, errorDescription) }

    init(_ kind: Kind, _ model: ModelChoice, _ reason: String = "") {
        let what = switch kind {
        case .notPicked, .unreached: "The librarian (\(model.name)) could not be reached."
        case .stopped: "The librarian (\(model.name)) stopped before it had answered."
        case .empty: "The librarian (\(model.name)) gave an empty answer."
        case .refused: "The librarian (\(model.name)) was not allowed to read it."
        case .tooLong: "The question did not fit into the librarian (\(model.name)). It needs a context of \(LibrarianQuestion.context.formatted()) tokens, which you set where the model is loaded."
        case .changed: "The librarian (\(model.name)) is not what it was when you picked it, so nothing was sent to it."
        }
        self.init(kind: kind, errorDescription: reason.isEmpty ? what : "\(what) \(reason)")
    }

    /// When a model that was free, or ran at home, is not and does not any more. Nil when all is as it was, or better.
    init?(_ picked: ModelChoice, isNow now: ModelChoice) {
        let changes = [now.costsMoney && !picked.costsMoney ? "Each question costs money now." : nil, picked.staysHome && !now.staysHome ? "\(now.whereItGoes)." : nil].compactMap(\.self)
        guard !changes.isEmpty else { return nil }
        self.init(.changed, picked, changes.joined(separator: " ") + " Ask again if that is fine.")
        self.now = now
    }

    /// Whether a server says that a question was too long for the model. Each says it in its own way.
    static func isTooLong(_ said: String) -> Bool {
        let said = said.lowercased()
        return ["context length", "context_length", "context size", "context window", "maximum context", "n_ctx", "prompt is too long", "input is too long", "prompt too long", "too many tokens", "too many input tokens",
                "maximum number of tokens"].contains { said.contains($0) }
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
            if let problem = error as? LibrarianProblem { throw problem }
            if error is TooLong { throw LibrarianProblem(.stopped, model, "It took longer than \(limit.formatted(.units(allowed: [.minutes, .seconds], width: .wide))).") }
            switch (error as? EngineError)?.cause {
            case .unreached: throw LibrarianProblem(.unreached, model, error.localizedDescription)
            case .empty: throw LibrarianProblem(.empty, model)
            case nil:
                let said = error.localizedDescription
                throw LibrarianProblem(LibrarianProblem.isTooLong(said) ? .tooLong : LibrarianQuestion.isBlocked(said) ? .refused : .stopped, model, said)
            }
        }
        guard !text.allSatisfy(\.isWhitespace) else { throw LibrarianProblem(.empty, model) }
        return text
    }

    private func whole(from model: ModelChoice, _ messages: [ChatMessage]) async throws -> String {
        switch model.route {
        case .local:
            let needed = messages.reduce(200) { $0 + LibrarianQuestion.tokens(in: $1.text) }   // with a little for the answer
            func look() async throws -> Bool {
                guard let room = await local.context(of: model) else { return false }
                guard needed <= room else { throw LibrarianProblem(.tooLong, model, "It is loaded for \(room.formatted()), and this question takes about \(needed.formatted()).") }
                return true
            }
            let isKnown = try await look()
            var text = ""
            // A line of one, so there is nobody to step in. The limit above ends it, and not the wait for a word.
            for try await part in local.answer(from: [model], to: messages, thinking: .off, least: true, sampling: Self.sampling, wait: limit / .seconds(1) + 60) {
                if case .piece(let more, _) = part { text += more }
            }
            try Task.checkCancellation()   // a stopped stream just ends, without an error of its own
            // A model that was only on disk is loaded now. Ollama cuts a long question at the front and says nothing, and then the
            // answer is to a question without its instructions.
            if !isKnown { _ = try await look() }
            return text
        case .tool:
            // Its own limit is only a net below the one above.
            return try await SubscriptionTool.tool(for: model, in: folders).ask(messages, minutes: 30, bare: true)
        case .openCode: return try await openCode.ask(messages, of: model)
        }
    }
}

extension LibrarianCall {
    /// For when the app quits: stops the programs that are answering at once, with the files their questions are in. What runs
    /// elsewhere is left for `tidyUp`, because quitting does not wait.
    public static func quit() { Command.stopAll() }

    /// For the next start: takes away what a question left behind when the app was quit in the middle of it, or crashed.
    public static func tidyUp() async {
        SubscriptionTool.sweep()
        await OpenCodeClient().sweep()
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

    /// What goes along with every question and cannot be left out from here: what you wrote for that tool as standing instructions.
    /// Nil where there is no such thing, or where the app leaves it out.
    public var whatGoesAlong: String? {
        switch route {
        case .local, .tool(SubscriptionTool.Kind.claude.rawValue): nil
        case .tool(let name): "Your own standing instructions for \(SubscriptionTool.Kind(rawValue: name)?.title ?? name) go along with each question"
        case .openCode:
            "Your own standing instructions for OpenCode go along with each question" + (staysHome ? ", so picking the server itself is better, if it is in the list" : "")
        }
    }

    /// What a model on your own machine has to be loaded with, or a question does not fit into it. Nil for one that runs elsewhere.
    public var whatItNeeds: String? { staysHome ? "Load it with a context of at least \(LibrarianQuestion.context.formatted()) tokens" : nil }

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
