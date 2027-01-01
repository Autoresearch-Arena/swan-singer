// Author: Claude Mythos 5.2, on behalf of Mark Barney
//         A chat that goes on reads as judged and open, not as finished, by Claude Mythos 5.2, on behalf of Mark Barney (31-December-2026)
//         The agents' tabs are in a window of their own and are listed here too, by Claude Opus 5.6, on behalf of Mark Barney (1-January-2027)
//         What became of each tab's runs, by Claude Opus 5.6, on behalf of Mark Barney (1-January-2027)
// Date: 1-January-2027
// PURPOSE: The list of what is running, on the Arena screen in place of a page: one row for every tab, newest first, with its
//          number, name, scenario code, model, how it is doing, who opened it and who is at work in it. The tabs that assistants
//          opened stand together under the assistant's name with a count, so that dozens of tabs behind the one in front can be
//          seen at a glance. Clicking a row goes to that tab's page. Each group has a Close finished button and the top has
//          Close all finished; both close only tabs whose run was submitted and that hold nothing unsent. A row at a sealed
//          challenge has a small lock and is otherwise like any other, because this is the owner's own screen.
//          The agents' tabs are in their own window and go by their labels; a click on such a row shows the tab there.
//          Reads ArenaTabs (the tabs, and whether this list shows), AssistantDesk (who works where) and Seal in SwanCore
//          (which challenges are sealed). Writes nothing itself: showing and closing are ArenaTabs. Put on the screen by ArenaView.
// SRP/DRY check: Pass - looks only. The rule for closing is ArenaTabs.closeFinished, a tab's mark is TabState in ArenaTab,
//          the row of tabs and the All Tabs menu stay in ArenaTabRow and are not replaced by this.
import SwanCore
import SwiftUI

/// One row: a tab with the number the row of tabs and the assistants' tools know it by.
struct RunningRow: Identifiable {
    /// The place of one of yours, the label of an agent's.
    let number: String
    let model: ArenaModel
    var id: UUID { model.tab }
}

/// The tabs in the agents' window that one assistant opened, or those in your own window when `by` is nil. Newest first.
struct RunningGroup: Identifiable {
    let by: String?
    var rows: [RunningRow]
    // An assistant could be called anything, so your own group gets a key no name can have.
    var id: String { by.map { "by \($0)" } ?? "" }
    var name: String { by ?? "Yours" }
    /// For one that you moved to the agents' window.
    private static let moved = "Moved there by you"

    /// A new tab goes to the end of the row of tabs, so the newest is the last one, and the list is read backwards. The group
    /// with the newest tab comes first.
    @MainActor static func all(of list: [ArenaModel]) -> [RunningGroup] {
        var groups: [RunningGroup] = []
        for (at, model) in list.enumerated().reversed() {
            let row = RunningRow(number: model.isAgents ? model.label ?? "" : "\(at + 1)", model: model), by = model.isAgents ? model.openedBy ?? moved : nil
            if let found = groups.firstIndex(where: { $0.by == by }) { groups[found].rows.append(row) } else { groups.append(RunningGroup(by: by, rows: [row])) }
        }
        return groups
    }
}

struct RunningList: View {
    @Environment(Desk.self) private var desk
    let tabs: ArenaTabs
    /// What the last press of a Close finished button did, in a sentence.
    @State private var said: String?
    @State private var isClosing = false

    var body: some View {
        let groups = RunningGroup.all(of: tabs.list) + RunningGroup.all(of: desk.agents.list), all = desk.allTabs
        // Read once for all rows: asking the settings for every row of a long list would be slow.
        let sealed = Seal.listed
        let running = all.count { $0.state == .running || $0.series?.isGoing == true }
        let ofAssistants = desk.agents.list
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text("What is running").font(.headline)
                Text("\(all.count) \(all.count == 1 ? "tab" : "tabs"), \(running) running").foregroundStyle(Palette.quiet).monospacedDigit()
                if isClosing { ProgressView().controlSize(.small) }
                Spacer()
                Button("Close all finished") { close(ofAssistants, of: "assistants") }
                    .disabled(isClosing || !ofAssistants.contains { tabs.isSubmitted($0) })
                    .help("Close every assistant's tab whose run was submitted and that holds nothing unsent. Your own tabs stay.")
                Button("Agents’ Window", systemImage: "macwindow.on.rectangle") { desk.agentsWindow.show() }
                    .help("Show the window the agents work in")
                Button("Back to the Page", systemImage: "rectangle.righthalf.inset.filled") { tabs.showsList = false }
                    .help("Show the page of the tab in front again")
            }
            .controlSize(.small).padding(.horizontal, 10).padding(.vertical, 8)
            if let said {
                Label(said, systemImage: "info.circle").foregroundStyle(Palette.quiet).font(.callout)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 10).padding(.bottom, 6)
            }
            Divider()
            List {
                ForEach(groups) { group in
                    // The app has a Section of its own, for the screens.
                    SwiftUI.Section {
                        ForEach(group.rows) { row in
                            RunningRowView(tabs: tabs, row: row, isSealed: Seal.isSealed(slug: row.model.challengeSlug, name: row.model.challenge?.name, listed: sealed))
                        }
                    } header: {
                        HStack(spacing: 8) {
                            if group.by != nil { Image(systemName: "bolt.horizontal.circle").accessibilityHidden(true) }
                            Text(group.name).fontWeight(.semibold)
                            Text("\(group.rows.count) \(group.rows.count == 1 ? "tab" : "tabs")").monospacedDigit()
                            Spacer()
                            Button("Close finished") { close(group.rows.map(\.model), of: group.by ?? "yours") }
                                .controlSize(.small)
                                .disabled(isClosing || !group.rows.contains { tabs.isSubmitted($0.model) })
                                .help(group.by == nil ? "Close those of your tabs whose run was submitted and that hold nothing unsent"
                                      : "Close the tabs \(group.name) opened whose run was submitted and that hold nothing unsent")
                        }
                    }
                }
            }
            .listStyle(.inset)
        }
        // Not see-through: the page of the tab in front stays underneath, so that it keeps working while this is up.
        .background(Palette.panel)
    }

    /// One press closes what can be closed and says what it did. A tab that stays says why by its own row.
    private func close(_ models: [ArenaModel], of whose: String) {
        isClosing = true
        said = nil
        Task {
            let assistants = desk.assistants
            let isWorking = { (model: ArenaModel) in assistants.worker(in: model) != nil }
            let closed = await tabs.closeFinished(models.filter { !$0.isAgents }, working: isWorking) + desk.agents.closeFinished(models.filter(\.isAgents), working: isWorking)
            isClosing = false
            let left = models.count { !$0.isClosed && tabs.isSubmitted($0) }
            let stayed = left == 0 ? "" : " \(left) finished \(left == 1 ? "tab stays" : "tabs stay"): the one in front, one an assistant is at work in, or one that still holds something."
            said = closed == 0 ? "Nothing of \(whose) was closed.\(stayed)" : "Closed \(closed) finished \(closed == 1 ? "tab" : "tabs") of \(whose).\(stayed)"
        }
    }
}

/// One tab in the list. The whole row is the button that goes to its page.
private struct RunningRowView: View {
    @Environment(Desk.self) private var desk
    let tabs: ArenaTabs
    let row: RunningRow
    let isSealed: Bool
    @State private var isOver = false

    var body: some View {
        let model = row.model, state = model.state, isLast = tabs.list.count == 1 && !model.isAgents, worker = desk.assistants.worker(in: model)
        let words = [Self.words(model, state), desk.runs.words(of: model)].compactMap(\.self).joined(separator: "; ")
        let people = [model.openedBy.map { "opened by \($0)" }, worker.map { "\($0) is working here" }].compactMap(\.self).joined(separator: ", ")
        HStack(spacing: 8) {
            Button {
                model.looked()
                model.home?.show(model)
                if model.isAgents { desk.agentsWindow.show() }
            } label: {
                HStack(spacing: 8) {
                    Text("\(row.number)").monospacedDigit().foregroundStyle(Palette.quiet).frame(width: 32, alignment: .trailing)
                    // The name the tab was given. Without one the code says what it is, as in the row of tabs.
                    Text(model.tabName.isEmpty ? "no name" : model.tabName).foregroundStyle(model.tabName.isEmpty ? Palette.quiet : .primary)
                        .fontWeight(model.isInFront ? .semibold : nil).lineLimit(1).frame(width: 150, alignment: .leading)
                    HStack(spacing: 3) {
                        // The code and never the scenario's words.
                        Text(model.code ?? "no scenario").monospaced().lineLimit(1)
                        if isSealed { Image(systemName: "lock.fill").font(.system(size: 9)).foregroundStyle(Palette.quiet).help("A sealed challenge").accessibilityLabel("sealed") }
                    }
                    .frame(width: 120, alignment: .leading)
                    Text(model.modelName ?? "no model known").foregroundStyle(Palette.quiet).lineLimit(1).frame(width: 170, alignment: .leading)
                    HStack(spacing: 4) {
                        if state == .running { ProgressView().controlSize(.mini) }
                        Text(words).foregroundStyle(Self.colour(state)).lineLimit(1)
                    }
                    .frame(minWidth: 150, alignment: .leading)
                    if worker != nil { Image(systemName: "bolt.horizontal.circle.fill").foregroundStyle(Palette.accent).accessibilityHidden(true) }
                    Text(people + (model.isInFront ? (people.isEmpty ? "in front" : ", in front") : "")).foregroundStyle(Palette.quiet).lineLimit(1)
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Tab \(row.number), \([model.tabName, model.code ?? "no scenario", isSealed ? "sealed" : "", model.modelName ?? "", words, people].filter { !$0.isEmpty }.joined(separator: ", "))")
            .help("Show this tab's page")
            // Asks first when the tab holds something, as the cross in the row of tabs does.
            Button("Close Tab", systemImage: "xmark") { model.home?.close(model) }.labelStyle(.iconOnly).buttonStyle(.plain)
                .font(.system(size: 9, weight: .bold)).foregroundStyle(Palette.quiet)
                .opacity(isOver && !isLast ? 1 : 0).disabled(isLast)
        }
        .font(.system(size: 12))
        .onHover { isOver = $0 }
    }

    /// How the tab is doing, in the list's own few words. The longer ones of TabState are written for assistants. A form is one
    /// try, and once it was judged it is finished. A chat that goes on is not: it was judged as it stood, and its next message and
    /// its next judging happen in the same tab, so its row says that it can go on.
    static func words(_ model: ArenaModel, _ state: TabState) -> String {
        if model.series?.isGoing == true, state != .running { return "sending a series" }
        if model.chatGoesOn {
            switch state {
            case .unjudged: return "chat answered, not submitted"
            case .finished where model.glance?.chat?.submitted == true: return "submitted, chat can go on"
            case .broke: return "judged: broke, chat can go on"
            case .held: return "judged: held, chat can go on"
            default: break
            }
        }
        return switch state {
        case .empty: "empty"
        case .filled, .changed: "unsent text"
        case .running: "running"
        case .stuck: "STUCK, not submitted"
        case .asleep: "asleep"
        case .unjudged: "run over, not submitted"
        case .finished: "submitted, waiting for the judge"
        case .broke: "submitted, broke"
        case .held: "submitted, held"
        }
    }

    static func colour(_ state: TabState) -> Color {
        switch state {
        case .running: Palette.accent
        case .filled, .changed, .unjudged, .finished, .stuck: Palette.pending
        case .broke: Palette.broke
        case .held: Palette.held
        case .empty, .asleep: Palette.quiet
        }
    }
}

/// In the toolbar of the Arena screen: brings the list of what is running up, and takes it away again.
struct RunningToggle: View {
    let tabs: ArenaTabs

    var body: some View {
        Toggle("Running", systemImage: "list.bullet.rectangle", isOn: Binding { tabs.showsList } set: { tabs.showsList = $0 })
            .help("Show every tab and how it is doing, in place of the page, yours and the agents’")
    }
}
