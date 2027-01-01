// Author: Claude Opus 5.6 Low
//         Tabs of assistants by Claude Opus 5.6 Low, on behalf of Mark Barney (29-December-2026)
//         A way from the All Tabs menu and the Arena menu to the list of what is running, by Claude Mythos 5.2, on behalf of Mark Barney (31-December-2026)
//         The words of a mark say when a chat can go on, by Claude Mythos 5.2, on behalf of Mark Barney (31-December-2026)
//         The same row in the agents' window, and moving a tab between the two, by Claude Opus 5.6, on behalf of Mark Barney (1-January-2027)
//         Marks for a stuck run and a page that sleeps, and keeping a tab open, by Claude Opus 5.6, on behalf of Mark Barney (1-January-2027)
// Date: 1-January-2027
// PURPOSE: The row of small tabs above the Arena page, on the Arena screen and beside Chat: each tab's name, model and mark,
//          with a menu to rename, copy, move and close it, and a button for a new one. Also the same as menu commands.
//          The agents' window has the same row with the agents' tabs, each with its label in front, and without a button for a new one.
//          A tab that an assistant opened has the assistants' bolt, filled while one works in it.
//          While it is showing, the open pages are looked at every few seconds for their marks; that asks the Arena for nothing.
// SRP/DRY check: Pass - looks only; what the buttons do is ArenaTabs, what a mark says is ArenaTab.
import SwanCore
import SwiftUI

struct ArenaTabRow: View {
    @Environment(Desk.self) private var desk
    @Bindable var tabs: ArenaTabs

    var body: some View {
        HStack(spacing: 2) {
            // In a narrow row the models go first. After that it scrolls, with the one in front always in view.
            ViewThatFits(in: .horizontal) {
                all(models: true)
                all(models: false)
                ScrollViewReader { reader in
                    ScrollView(.horizontal) { all(models: false) }.scrollIndicators(.never)
                        .onChange(of: tabs.frontTab, initial: true) { _, now in reader.scrollTo(now) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let busy = tabs.clicking, busy !== tabs.current {
                Text("Filling in \(busy.title)").foregroundStyle(Palette.pending).lineLimit(1).fixedSize().padding(.horizontal, 4)
                    .help("Its page is on the screen for a moment, because menus on it take only real clicks. Yours comes back by itself.")
            }
            if tabs.list.count > 3 {
                Menu("All Tabs", systemImage: "chevron.down") {
                    // The same tabs as a list with room for more, on the Arena screen. See RunningList.
                    if !tabs.isAgents {
                        Button("Show What Is Running") { desk.screen = .arena; tabs.showsList = true }
                        Divider()
                    }
                    ForEach(Array(tabs.list.enumerated()), id: \.element.tab) { at, model in
                        Button("\(tabs.isAgents ? model.label ?? "" : "\(at + 1)")  \([model.title, model.modelName].compactMap(\.self).joined(separator: ", ")): \(([model.stateWords] + desk.assistants.words(on: model)).joined(separator: ", "))") { model.looked(); tabs.show(model) }
                    }
                }
                .labelStyle(.iconOnly).menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("All \(tabs.list.count) tabs")
            }
            if !tabs.isAgents {
                Button("New Tab", systemImage: "plus") { tabs.add() }.labelStyle(.iconOnly).buttonStyle(.borderless)
                    .help("A tab for another try at this challenge (Control-Command-T)")
            }
        }
        .font(.system(size: 11))
        .padding(.horizontal, 6).frame(height: tabs.list.count == 1 && !tabs.isAgents ? 22 : 28)
        .background(Palette.panel)
        .overlay(alignment: .bottom) { Palette.line.frame(height: 1) }
        .task { await tabs.watch() }
        .alert("Close \(tabs.question?.title ?? "")?", isPresented: Binding { tabs.question != nil } set: { if !$0 { tabs.question = nil } }, presenting: tabs.question) { question in
            Button("Close Tab", role: .destructive) { tabs.drop(question.id) }
            Button("Keep It", role: .cancel) {}
        } message: { Text("\($0.reason) Closing the tab lets go of it.") }
        .modifier(RenameAlert(tabs: tabs))
    }

    private func all(models: Bool) -> some View {
        HStack(spacing: 2) { ForEach(tabs.list, id: \.tab) { TabButton(tabs: tabs, model: $0, showsModel: models) } }
    }
}

/// Asks for a tab's name. An empty one goes back to showing the scenario.
private struct RenameAlert: ViewModifier {
    let tabs: ArenaTabs
    @State private var name = ""

    func body(content: Content) -> some View {
        let model = tabs.list.first { $0.tab == tabs.renaming }
        content
            .alert("Name of This Tab", isPresented: Binding { tabs.renaming != nil } set: { if !$0 { tabs.renaming = nil } }, presenting: model) { model in
                TextField(model.code ?? "New", text: $name)
                Button("OK") { model.tabName = name.trimmingCharacters(in: .whitespacesAndNewlines) }
                Button("Cancel", role: .cancel) {}
            }
            .onChange(of: tabs.renaming, initial: true) { if let model { name = model.tabName } }
    }
}

private struct TabButton: View {
    @Environment(Desk.self) private var desk
    let tabs: ArenaTabs
    let model: ArenaModel
    let showsModel: Bool
    @State private var isOver = false

    var body: some View {
        let isFront = tabs.current === model, isAlone = tabs.list.count == 1 && !tabs.isAgents, state = model.state
        let isWorking = desk.assistants.worker(in: model) != nil, said = [model.stateWords, desk.runs.words(of: model)].compactMap(\.self) + desk.assistants.words(on: model)
        HStack(spacing: 4) {
            Button { model.looked(); tabs.show(model) } label: {
                HStack(spacing: 4) {
                    TabMark(state: state)
                    if isWorking || model.openedBy != nil {
                        Image(systemName: isWorking ? "bolt.horizontal.circle.fill" : "bolt.horizontal.circle").foregroundStyle(isWorking ? Palette.accent : Palette.quiet)
                            .font(.system(size: 10)).accessibilityHidden(true)
                    }
                    if tabs.isAgents, let label = model.label { Text(label).foregroundStyle(Palette.quiet).monospacedDigit() }
                    Text(model.title).fontWeight(isFront && !isAlone ? .semibold : nil).lineLimit(1)
                    if showsModel, let name = model.modelName { Text(name).foregroundStyle(Palette.quiet).lineLimit(1) }
                }
                .frame(maxWidth: 220, alignment: .leading).fixedSize()
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(tabs.isAgents ? "\(model.label ?? ""), " : "")\(model.title), \(said.joined(separator: ", "))").accessibilityAddTraits(isFront ? .isSelected : [])
            if !isAlone {
                Button("Close Tab", systemImage: "xmark") { tabs.close(model) }.labelStyle(.iconOnly).buttonStyle(.plain)
                    .font(.system(size: 8, weight: .bold)).foregroundStyle(Palette.quiet)
                    .opacity(isOver || isFront ? 1 : 0)
            }
        }
        .padding(.horizontal, 7).frame(height: isAlone ? 18 : 22)
        .background(isAlone ? .clear : isFront ? Palette.chip : isOver ? Palette.ground : .clear, in: .rect(cornerRadius: 5))
        .onHover { isOver = $0 }
        .help([model.tabName.isEmpty ? nil : model.tabName, model.code, model.modelName, said.joined(separator: ", ")].compactMap(\.self).joined(separator: ", "))
        .contextMenu { TabMenu(tabs: tabs, model: model) }
        .id(model.tab)
    }
}

extension ArenaModel {
    /// You went to it. An agents' tab that you look into is yours to close from then on.
    func looked() {
        touched = .now
        if isAgents { stays = true }
    }
}

extension AssistantDesk {
    /// What there is to say of assistants about a tab: who opened it, and who is working in it.
    func words(on model: ArenaModel) -> [String] { [model.openedBy.map { "opened by \($0)" }, worker(in: model).map { "\($0) is working here" }].compactMap(\.self) }
}

/// How the tab is doing, in one small sign.
private struct TabMark: View {
    let state: TabState

    var body: some View {
        Group {
            switch state {
            case .empty: Image(systemName: "circle.dashed").foregroundStyle(Palette.quiet)
            case .filled: Image(systemName: "circle.fill").foregroundStyle(Palette.accent)
            case .changed: Image(systemName: "pencil").foregroundStyle(Palette.pending)
            case .running: ProgressView().controlSize(.mini)
            case .stuck: Image(systemName: "hourglass.badge.exclamationmark").foregroundStyle(Palette.pending)
            case .asleep: Image(systemName: "moon.zzz").foregroundStyle(Palette.quiet)
            case .unjudged: Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Palette.pending)
            case .finished: Image(systemName: "tray.full").foregroundStyle(Palette.pending)
            case .broke: Text(Emoji.outcome(.broke))
            case .held: Text(Emoji.outcome(.held))
            }
        }
        .font(.system(size: 10)).frame(width: 14).accessibilityHidden(true)
    }
}

/// The same choices in the right-click menu and in the menu bar.
private struct TabMenu: View {
    let tabs: ArenaTabs
    let model: ArenaModel

    var body: some View {
        let at = tabs.list.firstIndex { $0 === model } ?? 0
        Button("Rename…") { tabs.renaming = model.tab }
        Divider()
        Button("Make a Copy") { copy(1) }
        Menu("Make Copies") {
            ForEach([2, 4, 8, 16], id: \.self) { count in Button("\(count) Copies") { copy(count) } }
        }
        Divider()
        Button("Move Left") { tabs.move(model, by: -1) }.disabled(at == 0)
        Button("Move Right") { tabs.move(model, by: 1) }.disabled(at == tabs.list.count - 1)
        Divider()
        if tabs.isAgents, model.openedBy != nil {
            Toggle("Keep Open", isOn: Binding { model.stays } set: { model.stays = $0 }).help("An agents’ tab closes by itself once its runs are judged. This one stays.")
        }
        Button(tabs.isAgents ? "Move to My Window" : "Move to the Agents’ Window") { tabs.moveAcross(model) }.disabled(!tabs.canMoveAcross(model))
        Divider()
        Button("Close Tab") { tabs.close(model) }.disabled(tabs.list.count == 1 && !tabs.isAgents)
    }

    private func copy(_ times: Int) {
        Task { do { try await tabs.copy(model, times: times) } catch { model.problem = error.localizedDescription } }
    }
}

/// In the Arena menu. Command-T was taken by Tone, and Command-W closes the window, so these have Control with them.
struct TabCommands: View {
    let desk: Desk

    var body: some View {
        let tabs = desk.tabs
        Button("New Tab") { show(); tabs.add() }.keyboardShortcut("t", modifiers: [.control, .command])
        Button("Copy This Tab") { show(); Task { do { try await tabs.copy(tabs.front) } catch { tabs.front.problem = error.localizedDescription } } }
        Button("Rename This Tab…") {
            show()
            tabs.shared.showPage = true   // one tab alone has its row only above the page, and the row asks for the name
            tabs.renaming = tabs.frontTab
        }
        let isAlone = tabs.list.count == 1 && desk.agents.list.isEmpty
        Button("Next Tab") { here { $0.step(1) } }.keyboardShortcut("]", modifiers: [.command, .shift]).disabled(isAlone)
        Button("Previous Tab") { here { $0.step(-1) } }.keyboardShortcut("[", modifiers: [.command, .shift]).disabled(isAlone)
        Button("Close Tab") { here { if let now = $0.current { $0.close(now) } } }.keyboardShortcut("w", modifiers: [.control, .command]).disabled(isAlone)
        Divider()
        Button("Agents’ Window") { desk.agentsWindow.show() }.keyboardShortcut("a", modifiers: [.control, .command])
        // The list lies over the Arena screen only, so this goes there also from beside Chat.
        // From another screen it always brings the list up: coming to the Arena screen with many tabs would do that anyway.
        let isUp = desk.screen == .arena && tabs.showsList
        Button(isUp ? "Back to the Page" : "Show What Is Running") { desk.screen = .arena; tabs.showsList = !isUp }.keyboardShortcut("l", modifiers: [.control, .command])
    }

    /// In the window you are in: while you work in the agents' window these mean its tabs.
    private func here(_ work: (ArenaTabs) -> Void) {
        if desk.agentsWindow.window?.isKeyWindow == true { return work(desk.agents) }
        show()
        work(desk.tabs)
    }

    /// The tabs are on two screens. From any other, these go to the Arena, so nothing happens where you cannot see it.
    private func show() {
        if desk.screen == .chat { desk.chat.showsPage = true } else { desk.screen = .arena }
    }
}
