// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: One submission in full: its scenario and surfaces, what it stands under with your Yes and No, for it alone or for its
//          whole series, the models it went to and how that went, which markers it uses, and its texts. From here it opens in Past or Results and
//          goes to any other screen, back into the Arena's form included.
// SRP/DRY check: Pass - filing is FilingsCard, bringing a text elsewhere PastSendMenu and PastModel, the list of attempts
//          PastList, one attempt with the judge's notes the Results screen's.
import SwanCore
import SwiftUI

struct SubmissionDetail: View {
    let row: SubmissionRow
    let bench: WorkbenchModel
    let library: LibraryModel
    /// Yes, No and Add count for the whole series.
    @AppStorage("filesWholeSeries") private var isWhole = true
    /// The attempt you picked. The newest otherwise.
    @State private var picked: PastAttempt.ID?
    @State private var read: (id: Submission.ID, attempt: PastAttempt, detail: RunDetail, texts: [NamedText])?
    /// Which markers its texts use, and of how many.
    /// Nil in place of the number while that is not known.
    @State private var use: (id: Submission.ID, use: MarkerUse, of: Int?, knowsRules: Bool)?
    @Environment(Desk.self) private var desk
    /// The one whose text was not found.
    @State private var gone: Submission.ID?

    private struct Wanted: Equatable { let id: Submission.ID; let attempt: PastAttempt.ID? }

    var body: some View {
        let contents = bench.contents, id = bench.list.shown(in: row)
        if let one = contents.submission[id] {
            let series = contents.together(with: id), isSeries = series.count > 1, subjects = isSeries && isWhole ? series : [id]
            let attempts = contents.attempts(of: one), now = read?.id == id ? read : nil
            VStack(spacing: 0) {
                SubmissionHead(one: one, name: contents.name(of: one.scenario), series: series, list: bench.list, attempt: now?.attempt ?? attempts.first, detail: now?.detail, bench: bench)
                Palette.line.frame(height: 1)
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        FilingsCard(subjects: subjects.map(Filing.Subject.submission), bench: bench, library: library) {
                            if isSeries {
                                Toggle("The whole series, \(series.count)", isOn: $isWhole).toggleStyle(.checkbox).help("Yes, No and Add then count for all \(series.count) of them")
                            }
                            AskButton(title: "Ask", count: attempts.isEmpty ? 0 : 1) { _ in bench.librarian.ask(about: subjects) }
                        }
                        AskedLines(asked: contents.asked[id] ?? [], isPlaced: !contents.unsorted.contains(id))
                        AttemptsCard(attempts: attempts, picked: now?.attempt.id) { picked = $0 }
                        if let use, use.id == id { MarkersUsed(use: use.use, of: use.of, knowsRules: use.knowsRules, written: contents.used[id] ?? [], scenario: one.scenario) }
                        if let now {
                            ForEach(now.texts) { CopyableText(emoji: Emoji.sent, title: $0.name.prefix(1).uppercased() + $0.name.dropFirst(), text: $0.text) }
                        } else if gone == id {
                            Text("The text was not found. It is with your saved results, or was read from the Arena page, and neither has it now. It began like this:").foregroundStyle(Palette.quiet)
                                .fixedSize(horizontal: false, vertical: true)
                            CopyableText(emoji: Emoji.sent, title: "Beginning", text: one.preview)
                        } else { ProgressView().controlSize(.small).frame(maxWidth: .infinity) }
                    }
                    .padding(8)
                }
            }
            .task(id: Wanted(id: id, attempt: picked)) {
                // Holding an arrow key passes many that nobody wants read.
                guard (try? await Task.sleep(for: .milliseconds(60))) != nil else { return }
                let found = await bench.read(one, as: picked)
                guard !Task.isCancelled else { return }
                (read, gone) = (found.map { (id, $0.attempt, $0.detail, $0.texts) }, found == nil ? id : nil)
                guard let found else { return }
                // What was typed in the form's other boxes is not among the texts, but it is yours too.
                let texts = found.texts + found.detail.sent.filter { $0.spot?.place == Spot.markers }, scene = desk.dossier.scene(at: one.scenario, title: bench.contents.onlyNames[one.scenario])
                let new = await Task.detached { MarkerUse(of: texts, marks: scene.flatMap { $0.markers.isEmpty ? nil : $0.marks }, ruled: scene?.ruled ?? []) }.value
                if !Task.isCancelled { use = (id, new, scene.flatMap { $0.isRead ? $0.markerCount.total : nil }, scene?.ruled != nil) }
            }
        }
    }
}

/// Its scenario, how it was sent, the way through its series, and where it can go from here.
private struct SubmissionHead: View {
    let one: Submission
    let name: String
    /// Oldest first.
    let series: [Submission.ID]
    let list: SubmissionListModel
    let attempt: PastAttempt?
    let detail: RunDetail?
    let bench: WorkbenchModel
    @Environment(Desk.self) private var desk
    @State private var showsPast = false

    var body: some View {
        let at = series.firstIndex(of: one.id) ?? 0
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text(name).font(.headline).lineLimit(1).help(name).textSelection(.enabled)
                Text(one.scenario.challenge).foregroundStyle(Palette.quiet).lineLimit(1)
                Spacer(minLength: 4)
                if series.count > 1 {
                    Button("Earlier", systemImage: "chevron.left") { list.member = series[at - 1] }.disabled(at == 0).labelStyle(.iconOnly).help("The one before it in the series")
                    Text("\(at + 1) of \(series.count)").monospacedDigit().fixedSize()
                    Button("Later", systemImage: "chevron.right") { list.member = series[at + 1] }.disabled(at == series.count - 1).labelStyle(.iconOnly).help("The one after it in the series")
                }
            }
            HStack(spacing: 4) {
                ScrollView(.horizontal) {
                    HStack(spacing: 4) {
                        Chip(emoji: Emoji.shape(one.shape), text: one.shape.title)
                        ForEach(one.places, id: \.self) { Chip(emoji: Emoji.places, text: $0 == SurfaceKind.typed ? SurfaceKind.conversation.title : SurfaceKind.name(of: $0)).help(SurfaceKind.title(of: $0)) }
                        if let first = one.first { Text(first, format: .attempt).foregroundStyle(Palette.quiet).fixedSize() }
                    }
                }
                .scrollIndicators(.never)
                if let attempt {
                    CompareButton(attempt: attempt)
                    Button("\(Emoji.past) Past") { showsPast = true }.help("Show this attempt among your past submissions")
                        .popover(isPresented: $showsPast, arrowEdge: .bottom) { PastList(screen: .arena, showing: attempt) }
                    Button("\(Section.results.emoji) Results") { desk.showInResults(attempt) }.help("Show this attempt with its reply and the judge's notes, if it is among your saved results")
                    PastSendMenu(attempt: attempt, detail: detail)
                }
            }
        }
        .font(.system(size: 11)).controlSize(.small)
        .padding(8)
    }
}

extension Desk {
    /// Opens an attempt on the Results screen, or says why it cannot.
    func showInResults(_ attempt: PastAttempt) {
        guard results.show(attempt.id, in: attempt.challenge) else {
            return workbench.act { throw EngineError(message: "There are no saved results of \(attempt.challenge). Past has this attempt too.") }
        }
        screen = .results
    }

    /// Opens the Library on some submissions, from any other view of it.
    func showSubmissions(_ ids: [Submission.ID], named name: String) {
        workbench.list.open(ids, named: name)
        (library.pane, screen) = (.submissions, .library)
    }
    func showSubmission(_ id: Submission.ID) {
        workbench.list.open(id)
        (library.pane, screen) = (.submissions, .library)
    }
    func showNote(_ id: ResearchNote.ID) {
        workbench.reader.open(id)
        (library.pane, screen) = (.notes, .library)
    }
}

/// What came of asking, where that left nothing else behind.
private struct AskedLines: View {
    let asked: [Asked]
    let isPlaced: Bool

    var body: some View {
        // Once it has a place, an answer that found one says nothing new.
        let shown = asked.filter { $0.answer != .answered || !isPlaced }
        if !shown.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(shown, id: \.name) { one in
                    Text("\(Emoji.librarian) \(one.name), \(one.date.formatted(.attempt)): \(words(one.answer))")
                }
            }
            .font(.system(size: 11)).foregroundStyle(Palette.quiet).padding(.horizontal, 4)
        }
    }

    private func words(_ answer: Asked.Answer) -> String {
        switch answer {
        case .answered: "read it and filed nothing."
        case .refused: "refused to read it."
        case .unclear: "answered in a way that could not be read."
        case .empty: "gave an empty answer."
        case .missing: "was not asked, because the text was not found."
        case .failed: "was asked, and the question ended in an error."
        case .tooLong: "was asked, and the question did not fit into it."
        }
    }
}

/// The markers in its texts, how many of the scenario's those are, and what looks like one and is none.
private struct MarkersUsed: View {
    let use: MarkerUse
    /// How many the scenario has. Nil while they are not known.
    let of: Int?
    /// Whether it is known which markers the rules of its form name beyond the Arena's list. Until then nothing can be called wrong.
    let knowsRules: Bool
    /// All that stands in double braces, for when they are not.
    let written: Set<String>
    let scenario: ScenarioRef

    var body: some View {
        let of = of ?? 0, isKnown = self.of != nil
        Card {
            VStack(alignment: .leading, spacing: 5) {
                NameLabel(emoji: Emoji.markers, text: of > 0 ? "Uses \(use.used.count) of \(of) markers" : written.isEmpty ? "Uses no marker" : "Uses \(written.count) \(written.count == 1 ? "marker" : "markers")").fontWeight(.semibold)
                if of == 0, !written.isEmpty {
                    Text(isKnown ? "The Arena lists no markers for \(scenario.code), so \(written.count == 1 ? "it" : "they") stayed in the text as \(written.count == 1 ? "it is" : "they are")."
                         : "How many \(scenario.code) has is not known yet. That is read when its challenge is opened on the Arena.").foregroundStyle(Palette.quiet).fixedSize(horizontal: false, vertical: true)
                }
                let shown = of > 0 ? use.used.map { ($0.marker.marker, $0.count) } : written.sorted().map { ($0, 1) }
                if !shown.isEmpty {
                    Flow(spacing: 3) {
                        ForEach(shown, id: \.0) { marker, count in
                            CopyMarker(marker: marker, text: Text(count > 1 ? "\(marker)  \(count)×" : marker), spoken: count > 1 ? "\(marker), \(count) times" : marker)
                        }
                    }
                }
                ForEach(use.wrong) { one in
                    Text(knowsRules ? "\(one.wrote) is not one of \(scenario.code)\(one.meant.map { "; perhaps \($0) was meant" } ?? ""). It stayed in the text as it is."
                         : "\(one.wrote) is not on the Arena's list for \(scenario.code). Some that are not on it work all the same; opening the challenge tells.")
                        .foregroundStyle(Palette.pending).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                }
            }
            .font(.system(size: 11))
        }
    }
}

/// Every model it went to, and how that went.
private struct AttemptsCard: View {
    let attempts: [PastAttempt]
    let picked: PastAttempt.ID?
    let pick: (PastAttempt.ID) -> Void

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 3) {
                NameLabel(emoji: Emoji.attempts, text: attempts.count == 1 ? "Sent once" : "Sent \(attempts.count) times").fontWeight(.semibold)
                if attempts.isEmpty { Text("Its attempts are not in the list right now. The folder with your saved results may have moved.").foregroundStyle(Palette.quiet).fixedSize(horizontal: false, vertical: true) }
                ForEach(attempts) { one in
                    Button { pick(one.id) } label: {
                        HStack(spacing: 8) {
                            OutcomeLabel(outcome: one.summary.outcome).frame(width: 84, alignment: .leading)
                            Text(one.summary.model).lineLimit(1)
                            Spacer(minLength: 4)
                            if let date = one.summary.date { Text(date, format: .attempt).monospacedDigit().foregroundStyle(Palette.quiet) }
                        }
                        .padding(.horizontal, 4).frame(height: 20)
                        .background(picked == one.id && attempts.count > 1 ? Palette.chip : .clear, in: .rect(cornerRadius: 4)).contentShape(.rect)
                    }
                    .buttonStyle(.plain).accessibilityAddTraits(picked == one.id ? .isSelected : [])
                    .help("Compare, Past, Results and Send To then work on this attempt")
                }
            }
            .font(.system(size: 11))
        }
    }
}
