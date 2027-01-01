// Author: Claude Opus 5.6 (Low, later Max and High, then Low); Tone, the assistants' connection, the Library, its workbench and the Compare window wired in by Claude Opus 5.6 Low, the last look before a quit by High, on behalf of Mark Barney
//         Two windows, yours and the agents', by Claude Opus 5.6, on behalf of Mark Barney
// Date: 27-December-2026, changed 1-January-2027
// PURPOSE: App entry: one window with every screen in the sidebar, the Compare and Settings windows, and the menu commands.
// SRP/DRY check: Pass - wiring only; each screen lives in its own file, and what they share is Desk.
import AppKit
import SwanCore
import SwiftUI

enum Section: String, CaseIterable, Identifiable {
    case arena = "Arena", dossier = "Dossier", library = "Library", transform = "Transform", mix = "Mix", tone = "Tone", scripts = "Scripts", tape = "Tape", tags = "Tags", chat = "Chat", models = "Models", results = "Results", notes = "Notes"
    var id: Self { self }
    /// Emoji name things, such as screens. The Mac's own symbols stay on buttons that do something.
    var emoji: String {
        switch self {
        case .arena: "🦢"
        case .dossier: "🗂️"
        case .library: "📖"
        case .transform: "🪄"
        case .mix: "🎚️"
        case .tone: "👩🏿‍🎤"
        case .scripts: "🌍"
        case .tape: "📼"
        case .tags: "🏷️"
        case .chat: "💬"
        case .models: "🧠"
        case .results: "🏆"
        case .notes: "📝"
        }
    }
    /// Command-1 to Command-9 in sidebar order. Mix, Dossier, Tone and Library came later and have Command-0,
    /// Command-D, Command-T and Command-B, so the others keep their number.
    var shortcut: KeyEquivalent {
        if self == .dossier { return "d" }
        if self == .tone { return "t" }
        if self == .library { return "b" }
        let numbered = Self.allCases.filter { ![.mix, .dossier, .tone, .library].contains($0) }
        return numbered.firstIndex(of: self).map { KeyEquivalent(Character("\($0 + 1)")) } ?? "0"
    }
}

@main
enum Start {
    @MainActor static func main() {
        // An assistant such as Claude Code starts the program this way: no window, only its questions to the open app.
        if CommandLine.arguments.contains("--assistant") {
            AssistantHelper.run(version: AssistantDesk.version)
            return
        }
        // The same tools from a shell, one at a time.
        if let at = CommandLine.arguments.firstIndex(of: "--tool") { exit(AssistantHelper.once(Array(CommandLine.arguments.dropFirst(at + 1)))) }
        // scripts/picture.sh asks for a picture of one screen instead of the app.
        if let at = CommandLine.arguments.firstIndex(of: "--picture") {
            Picture.take(Array(CommandLine.arguments.dropFirst(at + 1).prefix(5)))
            return
        }
        // Anything else typed after the name is a question from a shell. It gets words and never a window: an app opened that way
        // stands beside the real one, writes in the same files, and leaves whoever asked waiting until it is closed.
        let words = CommandLine.arguments.dropFirst()
        if let asked = words.first(where: { $0.hasPrefix("--") || ["-h", "help"].contains($0) }) {
            if !["--help", "-h", "help"].contains(asked) { FileHandle.standardError.write(Data("Swan Singer does not know \(asked).\n\n".utf8)) }
            print(AssistantHelper.help)
            exit(["--help", "-h", "help"].contains(asked) ? 0 : 1)
        }
        // Started by its path from a shell while it is open already: the open one comes to the front, and there is no second.
        let mine = ProcessInfo.processInfo.processIdentifier
        if let id = Bundle.main.bundleIdentifier,
           let open = NSRunningApplication.runningApplications(withBundleIdentifier: id).first(where: { $0.processIdentifier != mine && $0.activationPolicy == .regular && !$0.isTerminated }) {
            print("Swan Singer is open already.")
            open.activate()
            return
        }
        LongNames.moveOnce()   // before anything reads what was kept
        SwanSingerApp.main()
    }
}

struct SwanSingerApp: App {
    @State private var desk = Desk(forms: FormStore.home)
    @NSApplicationDelegateAdaptor private var quitting: Quitting
    @Environment(\.scenePhase) private var phase
    static let mainWindow = "main"

    var body: some Scene {
        Window("Swan Singer", id: Self.mainWindow) {
            MainWindow(desk: desk)
                .frame(minWidth: 960, minHeight: 560)
                .task {
                    quitting.before = { [desk] in
                        // Side by side, as there are two seconds for all of it.
                        async let look: Void = desk.tabs.lastLook()
                        async let agents: Void = desk.agents.lastLook()
                        async let worlds: Void = desk.explore.endAll()
                        async let librarian: Void = desk.workbench.librarian.quit()
                        _ = await (look, agents, worlds, librarian)
                    }
                }
                // Catches words typed in the half second before Quit. A program that is still answering would go on without the app,
                // with the whole question in its files.
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in desk.save(); LibrarianCall.quit() }
        }
        .defaultSize(width: 1320, height: 820)
        .onChange(of: phase) { _, now in if now != .active { desk.notes.save() } }
        .commands {
            CommandGroup(before: .sidebar) {
                ForEach(Section.allCases) { item in
                    Button(item.rawValue) { desk.screen = item }.keyboardShortcut(item.shortcut)
                }
                Divider()
            }
            PastCommands(desk: desk)
            CompareCommands()
            ArenaCommands(desk: desk)
            TransformCommands(desk: desk)
            CommandGroup(replacing: .help) {
                SettingsLink { Text("Set Up Swan Singer…") }
                Link("Swan Singer Guide", destination: URL(string: "https://github.com/Autoresearch-Arena/swan-singer#readme")!)
            }
        }
        // Opened by picking two attempts, never by itself when the app starts.
        Window("Compare", id: CompareView.window) { CompareView(model: desk.compare).environment(desk).tint(Palette.control).frame(minWidth: 420, minHeight: 320) }
            .defaultSize(width: 1000, height: 720)
            .defaultLaunchBehavior(.suppressed)
            .restorationBehavior(.disabled)
            .commandsRemoved()
        Settings { SetupView(desk: desk) }
    }
}

/// Starts the app, and shows a new person the Settings window once.
private struct MainWindow: View {
    let desk: Desk
    @Environment(\.openSettings) private var openSettings
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        RootView(desk: desk).task {
            desk.start()
            Task(priority: .utility) { await LibrarianCall.tidyUp() }   // what a question left behind when the app crashed or was quit too fast
            if !desk.setupShown, desk.roles.nonePicked { openSettings() }
        }
        .onChange(of: desk.compare.asked) { openWindow(id: CompareView.window) }
    }
}

struct RootView: View {
    @Bindable var desk: Desk

    var body: some View {
        NavigationSplitView {
            List(selection: $desk.selection) {
                ForEach(Section.allCases) { item in
                    Label { Text(item.rawValue) } icon: { Text(item.emoji).accessibilityHidden(true) }.tag(SidebarItem.screen(item))
                }
                ChatRows(chat: desk.chat)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { ModelCard() }
            .navigationSplitViewColumnWidth(min: 124, ideal: 140, max: 220)
        } detail: {
            Group {
                switch desk.screen {
                case .arena: ArenaView(model: desk.arena)
                case .dossier: DossierView(model: desk.dossier)
                case .library: LibraryView(model: desk.library)
                case .transform: TransformView(model: desk.transform)
                case .mix: MixView(model: desk.mix)
                case .tone: ToneView(model: desk.tone)
                case .scripts: ScriptsView(model: desk.scripts)
                case .tape: TapeView(model: desk.tape)
                case .tags: TagsView(model: desk.tags)
                case .chat: ChatView(model: desk.chat)
                case .models: ModelsView(model: desk.models)
                case .results: ResultsView(model: desk.results)
                case .notes: NotesView(model: desk.notes)
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) { StuckBar(desk: desk) }
        }
        .tint(Palette.control)
        .environment(desk)
        .background(WindowReader { desk.markers.watch($0) })
        // Every challenge the Arena page reads adds its worlds to the dossier and its scenarios to the workbench, whichever
        // screen is showing. The workbench may be read only after the challenge.
        .onChange(of: desk.arena.challenge?.scenarios, initial: true) { if let challenge = desk.arena.challenge { desk.dossier.learn(challenge); desk.workbench.learn(challenge) } }
        .onChange(of: desk.workbench.hasRead) { if let challenge = desk.arena.challenge { desk.workbench.learn(challenge) } }
    }
}

enum Clipboard {
    @MainActor static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}
