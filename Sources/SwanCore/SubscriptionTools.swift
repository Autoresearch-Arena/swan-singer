// Author: Claude Fable 5.2 Low, later Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: Chat through a subscription you already pay for, by asking the maker's own command-line tool (Codex,
//          Claude Code or Gemini) that is installed and signed in on this Mac. The app never sees or stores the
//          sign-in. Each question is one run of the tool, in an empty folder, with the tool told to look only:
//          Claude gets no tools at all, Codex runs read-only, Gemini runs in its plan mode. The whole chat so far
//          is sent each time, because a run remembers nothing. The librarian asks through it too, with less thinking and
//          without your connected tools, and for Claude also without your own instructions. A question that the app left
//          behind when it was quit is taken away at the next start.
// SRP/DRY check: Pass - starting a program is Command.swift; servers on your own machines are LocalModels.swift;
//          OpenCode is OpenCodeClient.swift.
import Foundation
import Synchronization

public struct SubscriptionTool: Sendable, Hashable {
    public enum Kind: String, Sendable, CaseIterable {
        case codex, claude, gemini

        /// The name in the model list.
        public var title: String {
            switch self {
            case .codex: "Codex"
            case .claude: "Claude Code"
            case .gemini: "Gemini"
            }
        }
        /// Whose subscription it uses.
        var maker: String {
            switch self {
            case .codex: "your ChatGPT sign-in"
            case .claude: "your Claude sign-in"
            case .gemini: "your Google sign-in"
            }
        }
        /// Who gets the text.
        var company: String {
            switch self {
            case .codex: "OpenAI"
            case .claude: "Anthropic"
            case .gemini: "Google"
            }
        }
    }

    public let kind: Kind
    public let program: URL

    /// Where these tools are usually installed. An app started from the Dock does not get the Terminal's own list.
    public static var usualFolders: [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return ["/opt/homebrew/bin", "/usr/local/bin"].map { URL(filePath: $0) }
            + [".local/bin", ".npm-global/bin", ".bun/bin", ".volta/bin"].map { home.appending(path: $0) }
    }

    /// What a tool gets as its list of folders. They are scripts that look for their own helpers, which an app from the Dock would not find.
    static var path: String { (usualFolders.map(\.path) + [ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin"]).joined(separator: ":") }

    /// The tools found on this Mac. Looking does not start any of them.
    public static func installed(in folders: [URL] = usualFolders) -> [SubscriptionTool] {
        Kind.allCases.compactMap { kind in
            folders.map { $0.appending(path: kind.rawValue) }.first { FileManager.default.isExecutableFile(atPath: $0.path) }
                .map { SubscriptionTool(kind: kind, program: $0) }
        }
    }

    /// One entry in the model list. The tool picks its own model, the one your subscription is set to.
    public var choice: ModelChoice {
        ModelChoice(route: .tool(kind.rawValue), model: "default", name: "\(kind.title), your subscription",
                    source: "Through \(kind.maker)", costsMoney: false)
    }

    public static func tool(for choice: ModelChoice, in folders: [URL] = usualFolders) throws -> SubscriptionTool {
        guard case .tool(let name) = choice.route, let kind = Kind(rawValue: name) else { throw EngineError(message: "That is not a subscription tool.") }
        guard let found = installed(in: folders).first(where: { $0.kind == kind }) else {
            throw EngineError(message: "\(kind.title)'s command-line tool is no longer installed on this Mac.", cause: .unreached)
        }
        return found
    }

    /// The whole chat as one text, because each run starts from nothing. A single question goes as it is. Pictures are
    /// only named, unless this text is for someone who gets them as well, and then a single question needs no names.
    public static func prompt(from messages: [ChatMessage], besidePictures: Bool = false) -> String {
        let said = messages.filter { !$0.isBlank }
        func words(_ message: ChatMessage) -> String {
            ([message.sent].filter { !$0.isEmpty } + (message.pictures ?? []).map(\.standIn)).joined(separator: "\n\n")
        }
        if said.count == 1, said[0].role == .user { return besidePictures ? said[0].sent : words(said[0]) }
        let story = said.map { "\($0.role == .user ? "User" : "Assistant"):\n\(words($0))" }.joined(separator: "\n\n")
        return "This is a conversation so far. Write the assistant's next reply to the last user message, and nothing else.\n\n\(story)"
    }

    /// What the tool is started with, and whether the prompt goes in as text to read rather than as an argument.
    /// `answer` is a file Codex writes its last message to; the other two print it.
    func start(prompt: String, folder: URL, answer: URL) -> (arguments: [String], reads: Bool) {
        switch kind {
        case .codex:
            (["exec", "--sandbox", "read-only", "--skip-git-repo-check", "--ephemeral", "--color", "never",
              "--cd", folder.path, "--output-last-message", answer.path, "-"], true)
        case .claude:
            (["--print", "--tools", "", "--strict-mcp-config", "--no-session-persistence", "--output-format", "text",
              "--system-prompt", "You are a helpful assistant in a plain chat. You have no tools here."], true)
        case .gemini:
            (["--approval-mode", "plan", "--skip-trust", "--output-format", "text", "--prompt", prompt], false)
        }
    }

    /// What is added for a question that brings everything it needs: little thinking, and nothing of your own that would change
    /// the answer or be misused by a text, such as hooks, extensions and connected tools. Where a tool takes it as a setting,
    /// that is used and not an option, because a version that does not know a setting passes over it, and an unknown option
    /// stops it. The one for Codex has no such setting, so `takes` asks for it first. It leaves out all of Codex's own settings
    /// but the sign-in, so Codex answers with its standard model and not with the one you set there.
    /// Two things stay as they are: your standing instructions for Codex and Gemini, of which only Claude can be asked without,
    /// and how much Gemini thinks.
    var bare: (arguments: [String], environment: [String: String]) {
        switch kind {
        case .codex:
            ([Self.withoutSettings] + ["model_reasoning_effort=\"low\"", "web_search=\"disabled\"", "features.shell_tool=false", "features.unified_exec=false", "features.apps=false"]
                .flatMap { ["-c", $0] }, [:])
        case .claude:
            (["--settings", #"{"disableAllHooks":true}"#],
             ["CLAUDE_CODE_EFFORT_LEVEL": "low", "CLAUDE_CODE_DISABLE_CLAUDE_MDS": "1", "CLAUDE_CODE_DISABLE_AUTO_MEMORY": "1"])
        case .gemini: (["--extensions", "none", "--allowed-mcp-server-names", "none"], [:])
        }
    }

    /// Leaves the tool servers in Codex's settings out, among them this app, when it was added there.
    static let withoutSettings = "--ignore-user-config"

    /// What each version of a program was found to take, so that it is asked once.
    private static let taken = Mutex<[String: Bool]>([:])

    /// Whether the program knows an option after these first words. Its own help says so, which asks no model. When it says
    /// nothing at all, that is not remembered, and counts as a no.
    private func takes(_ option: String, after words: [String]) async -> Bool {
        let changed = (try? FileManager.default.attributesOfItem(atPath: program.resolvingSymlinksInPath().path))?[.modificationDate] as? Date
        let key = "\(program.path) \(changed?.timeIntervalSinceReferenceDate ?? 0) \(option)"
        if let known = Self.taken.withLock({ $0[key] }) { return known }
        guard let help = try? await Command.run(program, words + ["--help"], seconds: 30, apart: true, more: ["PATH": Self.path, "NO_COLOR": "1"]), help.succeeded else { return false }
        let isTaken = help.text.contains(option)
        Self.taken.withLock { $0[key] = isTaken }
        return isTaken
    }

    private static let folderName = "swan-singer-chat-"

    /// Takes away the folders of questions that nobody waits for any more, because the app was quit or crashed. No question takes
    /// half an hour, so one that is an hour old is not another copy of the app at work.
    static func sweep(_ place: URL = FileManager.default.temporaryDirectory) {
        let files = FileManager.default
        for folder in (try? files.contentsOfDirectory(at: place, includingPropertiesForKeys: [.creationDateKey])) ?? [] where folder.lastPathComponent.hasPrefix(folderName) {
            guard let made = try? folder.resourceValues(forKeys: [.creationDateKey]).creationDate, made < .now - 3600 else { continue }
            try? files.removeItem(at: folder)
        }
    }

    /// One answer. Stops the tool if the task is cancelled. `bare` leaves out what is yours, see above.
    public func ask(_ messages: [ChatMessage], minutes: Double = 10, bare isBare: Bool = false) async throws -> String {
        if isBare, kind == .codex, await !takes(Self.withoutSettings, after: ["exec"]) {
            throw EngineError(message: "This version of Codex cannot leave out the tool servers in its settings, and the texts to file are written to misuse tools. Update Codex, or pick another librarian.", cause: .unreached)
        }
        let files = FileManager.default
        let folder = files.temporaryDirectory.appending(path: "\(Self.folderName)\(UUID().uuidString)")
        try files.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        defer { try? files.removeItem(at: folder) }
        let work = folder.appending(path: "empty")
        try files.createDirectory(at: work, withIntermediateDirectories: true)
        let answer = folder.appending(path: "answer.txt")
        let prompt = Self.prompt(from: messages)
        let start = start(prompt: prompt, folder: work, answer: answer), extra = isBare ? bare : (arguments: [], environment: [:])
        // Codex's own come after its first word, "exec", and before the dash that ends its list.
        let arguments = kind == .codex ? Array(start.arguments.prefix(1)) + extra.arguments + start.arguments.dropFirst() : extra.arguments + start.arguments
        let result = try await Command.run(program, arguments, seconds: minutes * 60, input: start.reads ? Data(prompt.utf8) : nil,
                                           folder: work, own: folder, apart: true, more: ["PATH": Self.path, "NO_COLOR": "1"].merging(extra.environment) { $1 })
        let written = (try? String(contentsOf: answer, encoding: .utf8)) ?? ""
        let text = (written.isEmpty ? result.text : written).trimmingCharacters(in: .whitespacesAndNewlines)
        guard result.succeeded, !text.isEmpty else {
            let said = String(decoding: result.errors, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            let reason = said.isEmpty ? result.text.trimmingCharacters(in: .whitespacesAndNewlines) : said
            throw EngineError(message: "\(kind.title) did not answer. \(reason.isEmpty ? "It said nothing. Open it in Terminal once to check that you are signed in." : String(reason.suffix(600)))",
                              cause: result.succeeded ? .empty : nil)
        }
        return text
    }
}
