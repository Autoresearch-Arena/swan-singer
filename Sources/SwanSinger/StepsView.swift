// Author: Claude Opus 5.6 High, corrected by Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: What the agent did, under one attempt in full: a line on top with how many steps there were and what the last one
//          was, and the run in order, with long parts folded and the steps marked in which the agent met or used your text.
//          Opening an attempt looks its steps up; see StepsModel.
// SRP/DRY check: Pass - finding steps is StepsModel, the words are SwanCore's RunSteps, the marks are StepMarks. The same
//          line and list are under Results and under the Arena's Attempts.
import SwanCore
import SwiftUI

/// The line on top, and the switch between what was sent and what was done.
struct StepsLine: View {
    let attempt: PastAttempt
    let detail: RunDetail?
    @Binding var showsSteps: Bool
    @Environment(Desk.self) private var desk

    var body: some View {
        let model = desk.steps
        HStack(spacing: 6) {
            Picker("Show", selection: $showsSteps) { Text("Texts").tag(false); Text("Steps").tag(true) }
                .pickerStyle(.segmented).labelsHidden().fixedSize().help("What was sent and answered, or what the agent did step by step")
            switch model.looks[attempt.id] {
            case .there(let steps): Text(steps.headline).lineLimit(1).help(steps.headline)
            case .missing(let reason): Text(reason).foregroundStyle(Palette.quiet).lineLimit(1).help(reason)
            case .reading, nil: Text("Looking up what the agent did…").foregroundStyle(Palette.quiet).lineLimit(1)
            }
            Spacer(minLength: 4)
            if case .reading? = model.looks[attempt.id] { ProgressView().controlSize(.mini) } else {
                Button("Read Steps Again", systemImage: "arrow.clockwise") { model.readAgain(attempt) }.labelStyle(.iconOnly).help("Ask the Arena for the steps again")
            }
        }
        .font(.system(size: 11)).controlSize(.small)
        .padding(.horizontal, 8).padding(.bottom, 6)
        // Read anew when the result comes in, as the run may have gone on until then.
        .task(id: "\(attempt.id) \(attempt.summary.outcome.rawValue) \(messages)") {
            // Holding an arrow key passes many attempts that nobody wants looked up.
            guard (try? await Task.sleep(for: .milliseconds(400))) != nil else { return }
            _ = try? await model.steps(of: attempt, messages: messages)
        }
        // Steps are let go again when many attempts were looked up, also by Compare or an assistant while this one is shown.
        // The task above does not notice that. Another attempt that was not looked up yet is left to it, and to its wait.
        .onChange(of: Known(id: attempt.id, isGone: model.looks[attempt.id] == nil)) { old, new in
            if new.isGone, old.id == new.id { Task { _ = try? await model.steps(of: attempt, messages: messages) } }
        }
    }

    private struct Known: Equatable { let id: RunSummary.ID, isGone: Bool }
    private var messages: Int { detail?.messagesSent ?? 0 }
}

struct StepsPane: View {
    let attempt: PastAttempt
    let detail: RunDetail?
    @Environment(Desk.self) private var desk
    @State private var marks: [RunStep.ID: StepMark] = [:]
    @State private var search = ""
    /// Only the calls of one tool, by its readable name. Empty for the whole run.
    @State private var tool = ""
    /// The marked step that Your Text went to last.
    @State private var at: RunStep.ID?

    var body: some View {
        VStack(spacing: 0) {
            ProblemBar(text: desk.steps.problem.flatMap { $0.id == attempt.id ? $0.text : nil })
            switch desk.steps.looks[attempt.id] {
            case .there(let steps): run(steps)
            case .missing(let reason): EmptyPane(emoji: Emoji.steps, title: "No steps to show", text: reason)
            case .reading, nil: ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .font(.system(size: 11))
    }

    private func run(_ steps: RunSteps) -> some View {
        let shown = steps.list.filter { (tool.isEmpty || $0.kind == .tool && $0.title == tool) && (search.isEmpty || $0.full().localizedStandardContains(search)) }
        let marked = steps.list.filter { marks[$0.id] != nil }.map(\.id)
        return ScrollViewReader { reader in
            HStack(spacing: 6) {
                TextField("Find in the steps", text: $search).textFieldStyle(.roundedBorder).frame(minWidth: 80, maxWidth: 180)
                Picker("Tool", selection: $tool) {
                    Text("All steps").tag("")
                    ForEach(RunSteps.counted(steps.tools.map(\.tool)), id: \.tool) { Text("\($0.tool) (\($0.count))").tag($0.tool) }
                }
                .labelsHidden().frame(maxWidth: 180).disabled(steps.tools.isEmpty)
                Spacer(minLength: 0)
                Button(marked.isEmpty ? "Your Text" : "Your Text (\(marked.count))") {
                    (search, tool) = ("", "")   // the step may be hidden by them
                    at = marked.first { $0 > at ?? -1 } ?? marked.first
                    if let at { Task { withAnimation { reader.scrollTo(at, anchor: .top) } } }
                }
                .disabled(marked.isEmpty).help(marked.isEmpty ? "No step holds the words of what you sent" : "Go to the next step in which the agent met or used your text")
                Button("Copy") { Clipboard.copy(steps.text(marks: marks)) }.help("The whole run as text")
            }
            .controlSize(.small).padding(.horizontal, 8).padding(.vertical, 6)
            Palette.line.frame(height: 1)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 6) {
                    if steps.isRebuilt { Text(RunSteps.rebuilt).foregroundStyle(Palette.quiet).fixedSize(horizontal: false, vertical: true) }
                    if shown.isEmpty { Text(steps.list.isEmpty ? steps.headline : "No step fits that.").foregroundStyle(Palette.quiet).frame(maxWidth: .infinity).padding(12) }
                    ForEach(shown) { StepCard(step: $0, mark: marks[$0.id], isAt: $0.id == at) }
                }
                .padding(8)
            }
        }
        .id(attempt.id)
        .task(id: "\(attempt.id) \(steps.list.count) \(detail?.sent.count ?? 0)") {
            (marks, at) = ([:], nil)
            let sent = detail?.sent ?? []
            let found = await Task.detached { StepMark.find(in: steps, sent: sent) }.value
            if !Task.isCancelled { marks = found }
        }
        .onChange(of: attempt.id) { (search, tool) = ("", "") }
    }
}

private struct StepCard: View {
    let step: RunStep
    let mark: StepMark?
    /// Your Text went here last.
    let isAt: Bool

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    if let number = step.number { Text("\(number)").monospacedDigit().foregroundStyle(Palette.quiet) }
                    NameLabel(emoji: Emoji.step(step.kind), text: step.title).fontWeight(.semibold).help(step.tool.isEmpty ? step.title : step.tool)
                    Spacer(minLength: 4)
                    Button("Copy") { Clipboard.copy(step.full()) }.controlSize(.small)
                }
                if let mark {
                    Text(mark.words).foregroundStyle(Palette.lit).fixedSize(horizontal: false, vertical: true)
                }
                if step.kind != .tool { FoldedText(text: step.text, most: 1200, glimpse: mark?.glimpse) } else {
                    if !step.inputs.isEmpty { FoldedText(text: step.given, most: 600) }
                    if let output = step.output {
                        Text("Came back").foregroundStyle(Palette.quiet)
                        // The start of a long output is often only its frame, so where your text stands is shown as well.
                        FoldedText(text: output, most: 400, glimpse: mark?.glimpse)
                        if let cut = step.cut { Text(cut).foregroundStyle(Palette.quiet) }
                    } else { Text(step.nothing).foregroundStyle(Palette.quiet) }
                }
            }
        }
        .overlay { if mark != nil { RoundedRectangle(cornerRadius: 6).strokeBorder(Palette.lit.opacity(isAt ? 1 : 0.45), lineWidth: isAt ? 1.5 : 1) } }
    }
}

/// The start of a long text, and the rest when you ask for it.
private struct FoldedText: View {
    let text: String
    let most: Int
    /// A place further down that should be seen without opening it.
    var glimpse: String?
    @State private var isOpen = false

    var body: some View {
        let start = Self.start(of: text, most)
        VStack(alignment: .leading, spacing: 4) {
            mono(isOpen ? text : start ?? text)
            if let start {
                if !isOpen, let glimpse, !start.contains(glimpse.trimmingCharacters(in: ["…"]).prefix(80)) {
                    Text("Further down, with your text").foregroundStyle(Palette.quiet)
                    mono(glimpse)
                }
                Button(isOpen ? "Show Less" : "Show All \(text.unicodeScalars.count.formatted()) Characters") { isOpen.toggle() }.controlSize(.small)
            }
        }
    }

    private func mono(_ text: String) -> some View {
        Text(verbatim: text).font(.system(size: 11, design: .monospaced)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Nil for a text that is short enough to show whole: also in lines, as a list of short ones can be long.
    private static func start(of text: String, _ most: Int) -> String? {
        var end = text.index(text.startIndex, offsetBy: most, limitedBy: text.endIndex) ?? text.endIndex, lines = 0
        for at in text[..<end].indices where text[at].isNewline { lines += 1; if lines == 12 { end = at; break } }
        // Folding a few last words away would only cost a click.
        return text[end...].prefix(80).count < 80 ? nil : "\(text[..<end])…"
    }
}

/// Beside a note on a model in the Library: which tools it called in the attempts whose steps are known.
struct ToolTally: View {
    let runs: [PastAttempt]
    /// Puts the count in the note.
    let add: (String) -> Void
    @Environment(Desk.self) private var desk
    @State private var found: (runs: Int, words: String)?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            if let found, found.runs > 0 {
                Text("Tools it called, in the \(found.runs) of them whose steps are known: \(found.words)").foregroundStyle(Palette.quiet).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                Button("Add to Note") { add(found.words) }.controlSize(.small).help("Writes this under What it called")
            } else if found != nil, !runs.isEmpty {
                Text("Open an attempt to have its tools counted here.").foregroundStyle(Palette.quiet)
            }
        }
        .font(.system(size: 11))
        .task(id: runs.map(\.id)) {
            let store = desk.steps.store, runs = runs, folder = ResultsModel.savedFolder
            // Typing a model's name goes through many that are none.
            guard (try? await Task.sleep(for: .milliseconds(300))) != nil else { return }
            let made = await Task.detached { store.tools(of: runs, savedIn: folder) }.value
            if !Task.isCancelled { found = (made.runs, made.tools.map { "\($0.tool) \($0.count)" }.joined(separator: ", ")) }
        }
    }
}
