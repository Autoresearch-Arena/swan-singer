// Author: Claude Opus 5.6 High
// Date: 27-December-2026
// PURPOSE: The text in the Arena page's own form, kept for when the page or the app goes away before it was sent. Says what is
//          kept of a tab: what its page holds now, and texts that are not on the page and wait to go back or to be let go.
//          FormStore writes that down in the folder it is given, one file for each tab, whole or not at all.
// SRP/DRY check: Pass - names of boxes are Surfaces, whether an attempt sent a text is Tries' TryTexts, setting a file aside is
//          done as in LibraryStore. When to look at the page and how a text goes back is ArenaKeep in the app.
import Foundation

/// What a form held.
public struct KeptForm: Codable, Sendable, Equatable, Identifiable {
    /// Whatever kind of box it is, by the name that `target(named:)` finds again on a new page.
    public struct Box: Codable, Sendable, Equatable {
        public let name, text: String
        /// As in FormField. Nil for a text box.
        public var kind: String?
        /// Where an attempt would have it. Nil for a message, and for an empty box.
        var spot: Spot?

        /// To the byte, because Swift's == treats differently composed accents as equal.
        public static func == (one: Self, other: Self) -> Bool { one.name == other.name && one.kind == other.kind && one.text.utf8.elementsEqual(other.text.utf8) }
        /// A tick box that is off says nothing by itself, but one that you switched off has to go back like that.
        var isBlank: Bool { text.isEmpty || kind == "check" && text == "false" }
    }

    public fileprivate(set) var id = UUID()
    public let challenge, scenario: String
    public internal(set) var boxes: [Box]
    /// When it was first seen like this.
    public internal(set) var since: Date
    /// It goes back by itself as soon as its page is there. Otherwise it waits until you say so.
    public internal(set) var comesBack = false
    /// Why it is not on the page, as a sentence.
    public internal(set) var why: String?

    /// Every box that has a value, of whatever kind, and also the empty text boxes, because an empty surface was added too.
    /// `text` says what a box holds, for text that is not on the page yet.
    public init(_ form: ArenaForm, in scenario: Challenge.Scenario, of challenge: String, at date: Date = .now, text: (FormField) -> String = \.value) {
        (self.challenge, self.scenario, since) = (challenge, scenario.id, date)
        var places = form.texts(in: scenario, text: text)[...]   // the same boxes in the same order, without the empty ones
        // The challenge's own names, because a new form does not have the surfaces yet, nor what the page writes over their boxes.
        boxes = form.ownNames(in: scenario).compactMap { box, name in
            // As the page will hold it, which knows only plain line breaks.
            let text = text(box).replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
            let spot = text.isEmpty ? nil : places.popFirst()?.spot
            return text.isEmpty && box.kind != nil ? nil : Box(name: name, text: text, kind: box.kind, spot: spot)
        }
    }

    public var texts: [(name: String, text: String)] { boxes.map { ($0.name, $0.text) } }
    /// Those with something in them.
    public var filled: [Box] { boxes.filter { !$0.isBlank } }
    /// Something you wrote, and not only a menu or a tick box.
    var hasText: Bool { boxes.contains { !$0.text.isEmpty && $0.kind != "check" && $0.kind != "choice" } }
    /// Everything of the other one is in here as well.
    public func covers(_ other: Self) -> Bool {
        challenge == other.challenge && scenario == other.scenario && other.filled.allSatisfy { box in boxes.contains { $0.name == box.name && $0.text.utf8.elementsEqual(box.text.utf8) } }
    }
    /// The page has text of its own that this one does not have.
    public func clashes(with page: Self) -> Bool {
        page.boxes.contains { box in (box.kind == nil || box.kind == "date") && !box.isBlank && !boxes.contains { $0.name == box.name && $0.text.utf8.elementsEqual(box.text.utf8) } }
    }
    /// Those that are not in the other one.
    public func missing(from page: Self) -> [Box] {
        filled.filter { box in !page.boxes.contains { $0.name == box.name && $0.text.utf8.elementsEqual(box.text.utf8) } }
    }
}

/// All that is kept of one tab.
public struct KeptForms: Codable, Sendable, Equatable {
    /// What the page's form holds now, as last seen.
    public private(set) var page: KeptForm?
    /// Text that is on no page, the oldest first.
    public private(set) var waiting: [KeptForm] = []

    public init() {}
    public var isEmpty: Bool { page == nil && waiting.isEmpty }
    public func find(_ id: KeptForm.ID) -> KeptForm? { waiting.first { $0.id == id } }

    /// The form was read. One without anything in it was emptied by you, or is new after what was in it was sent.
    public mutating func see(_ now: KeptForm) {
        if let page, page.challenge != now.challenge || page.scenario != now.scenario { park("You went to another scenario before it was sent.") }
        if now.filled.isEmpty { page = nil } else if page?.boxes != now.boxes { page = now }
        // Back on the page, by whichever way.
        waiting.removeAll { !$0.comesBack && now.covers($0) }
    }
    /// It went to the Arena, so it is never put back.
    public mutating func wasSent() { page = nil }
    /// It is on no page any more, and only goes back when you say so.
    public mutating func park(_ why: String) {
        guard var old = page else { return }
        page = nil
        guard old.hasText, !waiting.contains(where: { $0.covers(old) }) else { return }
        old.why = why
        waiting.append(old)
    }

    /// The page is gone, or not there yet. Gives what has to go back once it is.
    public mutating func comeBack() -> KeptForm? {
        if var old = page {
            page = nil
            // The page may have been filled only halfway when it went, and then the whole is still here.
            if !waiting.contains(where: { $0.comesBack && $0.covers(old) }) {
                stay()
                old.comesBack = true
                waiting.append(old)
            }
        }
        return waiting.last { $0.comesBack }
    }
    /// Text for a page that is still to be opened, as a copy of a tab has. Gives it as it is kept here.
    public mutating func expect(_ text: KeptForm) -> KeptForm {
        var new = text
        (new.id, new.comesBack, new.why) = (UUID(), true, nil)
        stay()
        waiting.append(new)
        return new
    }
    /// Nothing goes back by itself any more, for example because the tab went to another challenge.
    public mutating func stay() { for at in waiting.indices where waiting[at].comesBack { waiting[at].comesBack = false } }
    /// What became of one that was to go back: the boxes that did not get their text, and why. None means that all is on the page.
    public mutating func settle(_ id: KeptForm.ID, left: [KeptForm.Box], _ why: String) {
        guard let at = waiting.firstIndex(where: { $0.id == id }) else { return }
        if left.isEmpty { waiting.remove(at: at) } else { (waiting[at].boxes, waiting[at].why, waiting[at].comesBack) = (left, why, false) }
    }
    public mutating func forget(_ id: KeptForm.ID) { waiting.removeAll { $0.id == id } }

    /// Attempts as the Arena gave them. A waiting text that one of them sent since is not waiting any more: Send may have been
    /// pressed on the page while nobody looked. The Mac's clock and the Arena's may differ a little. `models` are those of this
    /// tab, as another tab can hold the same text for another model; empty when they are not known.
    public mutating func learn(_ attempts: [Attempt], in challenge: Challenge, by models: [String]) {
        guard !waiting.isEmpty else { return }
        let attempts = attempts.filter { models.isEmpty || models.contains($0.summary.model) }
        waiting.removeAll { one in
            guard !one.comesBack, one.challenge == challenge.slug, let title = challenge.scenarios.first(where: { $0.id == one.scenario })?.name else { return false }
            let mine = TryTexts.split(one.boxes.filter { !$0.text.isEmpty }.map { NamedText(name: $0.name, text: $0.text, spot: $0.spot) })
            return attempts.contains { $0.summary.title == title && $0.summary.date.map { $0 > one.since.addingTimeInterval(-60) } == true && TryTexts.sent(TryTexts.split($0.detail.sent), from: mine) }
        }
    }
}

// MARK: On disk

/// A file for each tab, so that writing one never touches another's.
public struct FormStore: Sendable {
    /// In the app's own folder.
    public static let home = URL.applicationSupportDirectory.appending(path: "Swan Singer/Forms")
    private let folder: URL
    public init(folder: URL) { self.folder = folder }
    private func file(_ tab: UUID) -> URL { folder.appending(path: "\(tab).json") }

    /// The tabs that something is kept of, for when the list of tabs itself is lost.
    public func tabs() -> [UUID] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).filter { $0.hasSuffix(".json") }.compactMap { UUID(uuidString: String($0.dropLast(5))) }
    }

    /// Nothing when there is no file. Throws when there is one that cannot be read.
    public func read(_ tab: UUID) throws -> KeptForms {
        guard FileManager.default.fileExists(atPath: file(tab).path) else { return KeptForms() }
        return try JSONDecoder().decode(KeptForms.self, from: Data(contentsOf: file(tab)))
    }
    /// The file goes when nothing is left to keep. `settingAside` is for when the one there could not be read: it is kept under
    /// another name first, which is returned, and never written over.
    @discardableResult public func write(_ forms: KeptForms, for tab: UUID, settingAside: Bool = false) throws -> String? {
        let file = file(tab), isThere = FileManager.default.fileExists(atPath: file.path)
        var aside: String?
        if settingAside, isThere {
            let name = "unreadable-\(Int(Date.now.timeIntervalSince1970))-\(tab.uuidString.prefix(8)).json"
            try FileManager.default.moveItem(at: file, to: folder.appending(path: name))
            aside = name
        }
        if forms.isEmpty {
            if isThere, aside == nil { try FileManager.default.removeItem(at: file) }
            return aside
        }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(forms).write(to: file, options: .atomic)
        return aside
    }
}
