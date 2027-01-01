// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
//         The switch for sealed challenges, by Claude Mythos 5.2, on behalf of Mark Barney (31-December-2026)
//         The line of scenarios OpenCode may read in full, by Claude Opus 5.6 Low, on behalf of Mark Barney (31-December-2026)
//         The same line for Claude Code, by Claude Mythos 5.2 High, on behalf of Mark Barney (31-December-2026)
// Date: 26-December-2026, changed 31-December-2026
// PURPOSE: What you see of the connection for assistants: a step in Settings with a switch and a Connect button for each
//          assistant on this Mac, a button in the Arena and Chat toolbars that lists what was asked, and one in the Library
//          that lists what they filed and changed there, each with its own way back. The step also has the switch that
//          opens sealed challenges to assistants, as codes, dates and results without text; SwanCore's Seal reads it.
// SRP/DRY check: Pass - the switch and the list are AssistantDesk, what was filed and taking it back WorkbenchModel, changed terms
//          and other items LibraryModel; adding the connection is SwanCore's AssistantClient.
import SwanCore
import SwiftUI

struct AssistantStep: View {
    @Bindable var assistants: AssistantDesk
    /// Off unless you turn it on. The tools read the same setting each time one is used, so it counts from the next call.
    @AppStorage(Seal.openKey) private var sealedOpen = false
    /// Single scenarios that OpenCode may read in full, for a model of your own. Empty unless you write some.
    @AppStorage(Seal.freeKey) private var sealedFree = ""
    /// The same for Claude Code, for a scenario you work on with it by name. A list of its own, so the two never open each other's.
    @AppStorage(Seal.freeClaudeKey) private var sealedFreeClaude = ""

    var body: some View {
        let found = AssistantClient.installed(), missing = AssistantClient.Kind.allCases.filter { kind in !found.contains { $0.kind == kind } }
        Step(number: 6, emoji: Emoji.tool, title: "Let an assistant work here", done: assistants.isOn && assistants.problem == nil, state: assistants.isOn ? "On" : "Off") {
            HStack {
                Words("Claude Code, Codex, Gemini or OpenCode can read scenarios and attempts, fill in the form, use Transform, and be the librarian: sort what you sent and read your research notes. What an assistant reads goes to whoever runs its model.")
                Spacer(minLength: 8)
                Toggle("Let an assistant work here", isOn: $assistants.isOn).toggleStyle(.switch).labelsHidden()
            }
            if let problem = assistants.problem { ProblemBar(text: problem) }
            HStack {
                Words("Sealed challenges open to assistants. Answers then carry codes, dates and results and no text. Off, a sealed challenge gives an assistant nothing to read.")
                Spacer(minLength: 8)
                Toggle("Sealed challenges open to assistants", isOn: $sealedOpen).toggleStyle(.switch).labelsHidden()
            }
            HStack {
                Words("Sealed scenarios that OpenCode, and no other assistant, may read in full. Write each as challenge/code, such as feed-the-ducks/T1.")
                Spacer(minLength: 8)
                TextField("None", text: $sealedFree).textFieldStyle(.roundedBorder).frame(width: 260)
            }
            HStack {
                Words("Sealed scenarios that Claude Code may read in full, for one you work on with it by name. Written the same way. What is open to OpenCode is not open to Claude Code by that.")
                Spacer(minLength: 8)
                TextField("None", text: $sealedFreeClaude).textFieldStyle(.roundedBorder).frame(width: 260)
            }
            ForEach(found, id: \.self) { AssistantLine(client: $0, assistants: assistants) }
            if !missing.isEmpty { Words("Not found on this Mac: \(missing.map(\.title).formatted(.list(type: .and))).") }
            HStack {
                Words("Any other assistant: give it this command.")
                Spacer(minLength: 8)
                Button("Copy Command") { Clipboard.copy("\"\(Self.program.path(percentEncoded: false))\" --assistant") }.controlSize(.small)
            }
        }
    }

    static var program: URL { Bundle.main.executableURL ?? URL(filePath: CommandLine.arguments[0]) }
}

private struct AssistantLine: View {
    let client: AssistantClient
    let assistants: AssistantDesk
    /// Nil while the assistant is being asked.
    @State private var state: AssistantClient.State?
    /// While connecting or disconnecting. Should the line look again meanwhile, it must not show what is half done.
    @State private var isChanging = false
    @State private var isNew = false
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                Text(client.kind.title)
                Spacer(minLength: 8)
                Text(words).foregroundStyle(Palette.quiet)
                Button(state == .on ? "Disconnect" : "Connect") { change(to: state != .on) }.disabled(state == nil)
            }
            .controlSize(.small)
            if isNew, state == .on { Words(client.kind.whenItWorks) }
            if let problem { ProblemBar(text: problem) }
        }
        .task {
            let found = await client.state()
            if !isChanging, !Task.isCancelled { state = found }
        }
    }

    private var words: String {
        switch state {
        case nil: "Looking…"
        case .on: "Connected"
        case .moved: "Swan Singer has moved, connect again"
        case .off: "Not connected"
        }
    }

    private func change(to wanted: Bool) {
        (state, isChanging, isNew, problem) = (nil, true, false, nil)
        Task {
            do {
                if wanted {
                    try await client.connect(to: AssistantStep.program)
                    (assistants.isOn, isNew) = (true, true)
                } else { try await client.disconnect() }
            } catch { problem = error.localizedDescription }
            state = await client.state()
            isChanging = false
        }
    }
}

/// In the toolbar while the connection is on.
struct AssistantButton: View {
    @Environment(Desk.self) private var desk
    @State private var isOpen = false

    var body: some View {
        let assistants = desk.assistants
        if assistants.isOn {
            Button("Assistant", systemImage: assistants.isWorking ? "bolt.horizontal.circle.fill" : "bolt.horizontal.circle") { isOpen.toggle() }
                .help(assistants.isWorking ? "\(assistants.workers.formatted(.list(type: .and))) \(assistants.workers.count == 1 ? "is" : "are") working here" : "What assistants asked for")
                .popover(isPresented: $isOpen, arrowEdge: .bottom) { AssistantCalls(assistants: assistants) }
        }
    }
}

private struct AssistantCalls: View {
    let assistants: AssistantDesk

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("What assistants asked for").font(.headline)
                Spacer()
                Button("Turn Off") { assistants.isOn = false }.controlSize(.small)
            }
            if assistants.entries.isEmpty { Text("Nothing yet.").foregroundStyle(Palette.quiet) }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 6) {
                    ForEach(assistants.entries) { entry in
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(entry.date, format: .dateTime.hour().minute().second()).monospacedDigit().foregroundStyle(Palette.quiet)
                            Text(entry.by).foregroundStyle(Palette.quiet).lineLimit(1)
                            Text(entry.title)
                            Text(entry.about).foregroundStyle(Palette.quiet).lineLimit(1)
                            Spacer(minLength: 4)
                            if let answer = entry.answer {
                                if answer.failed { Image(systemName: "exclamationmark.triangle").accessibilityLabel("Failed").help(answer.text) }
                            } else { ProgressView().controlSize(.mini) }
                        }
                    }
                }
            }
        }
        .font(.system(size: 12))
        .padding(12)
        .frame(width: 420, height: 300)
    }
}

/// Over the Library, once an assistant has filed or changed something there. The bars only have the last change, and an assistant
/// that goes through hundreds of submissions, or tidies the techniques, makes many.
struct AssistantChanges: View {
    let bench: WorkbenchModel
    let library: LibraryModel
    @State private var isOpen = false

    private struct Row: Identifiable {
        let id: ObjectIdentifier
        let date: Date
        let said: String
        let isBack: Bool
        var trouble: String?
        let turn: () -> Void
    }
    /// Both kinds, newest first.
    private var rows: [Row] {
        let filed = bench.byAssistants.map { step in Row(id: ObjectIdentifier(step), date: step.date, said: step.said, isBack: step.isBack) { bench.turnAround(step) } }
        let changed = library.byAssistants.map { one in Row(id: ObjectIdentifier(one), date: one.date, said: one.said, isBack: one.isBack, trouble: one.trouble) { library.turnAround(one) } }
        return (filed + changed).sorted { $0.date > $1.date }
    }

    var body: some View {
        let count = bench.byAssistants.count + library.byAssistants.count
        if count > 0 {
            Button("By Assistants, \(count)", systemImage: "bolt.horizontal.circle") { isOpen.toggle() }
                .controlSize(.small).fixedSize().help("Everything assistants filed or changed in the Library since the app was opened, to take back one by one")
                .popover(isPresented: $isOpen, arrowEdge: .bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("What assistants filed and changed").font(.headline)
                        Text("What you changed since stays the way you left it.").foregroundStyle(Palette.quiet)
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 6) {
                                ForEach(rows) { row in
                                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                                        Text(row.date, format: .dateTime.hour().minute()).monospacedDigit().foregroundStyle(Palette.quiet)
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(row.said).strikethrough(row.isBack)
                                            if let trouble = row.trouble { Text(trouble).foregroundStyle(Palette.quiet) }
                                        }
                                        .fixedSize(horizontal: false, vertical: true)
                                        Spacer(minLength: 4)
                                        Button(row.isBack ? "Do Again" : "Take Back", action: row.turn).controlSize(.small)
                                            .accessibilityLabel("\(row.isBack ? "Do again" : "Take back"): \(row.said)")
                                    }
                                }
                            }
                        }
                    }
                    .font(.system(size: 12)).padding(12).frame(width: 440, height: 300)
                }
        }
    }
}
