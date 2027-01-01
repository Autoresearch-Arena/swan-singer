// Author: Claude Opus 5.6 High; texts in doubt, partly back or sent meanwhile by Claude Opus 5.6 Low, on behalf of Mark Barney
//         A kept text as a try holds it, by Claude Opus 5.6, on behalf of Mark Barney
// Date: 27-December-2026, changed 1-January-2027
// PURPOSE: The text in the Arena page's own form, kept for when the page or the app goes away before it was sent. Says what is
//          kept of a tab: what its page holds now, and texts that are not on the page and wait to go back or to be let go.
//          FormStore writes that down in the folder it is given, one file for each tab, whole or not at all.
//          A text is in one of these states, and leaves only when it is in the page's form, was sent, or you let go of it:
//          - on the page (`page`). If the page or the app goes away, it goes back by itself.
//          - going back by itself (`comesBack`), as soon as its page is there.
//          - waiting under Write with a reason, until you say so. Two kinds of those know more:
//            in doubt (`isInDoubt`): Send was pressed on it, and nobody knows whether it went in. Seeing the same text in the form
//            does not end that, because a page that hangs shows it too. So it never goes back by itself.
//            partly back (`isPart`): the rest of the same text is in the form, which must not be sent without it.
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
    /// Send was pressed on it, and what came of that is not known. Nil in files from before this was kept, as below.
    public internal(set) var isInDoubt: Bool?
    /// The other boxes of the same text did get back into the form.
    public internal(set) var isPart: Bool?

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
    func isSame(as other: Self) -> Bool { covers(other) && other.covers(self) }
    /// Whether an attempt can have sent it from this tab: not when it was only ever meant for a page, see `expect`.
    public var wasOnPage: Bool { since < .distantFuture }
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
        if now.filled.isEmpty {
            if page != nil { untie() }   // an empty form that waits for its text has nothing to do with them yet
            page = nil
        } else if page?.boxes != now.boxes { page = now }
        // Back on the page, by whichever way.
        waiting.removeAll { !$0.comesBack && $0.isInDoubt != true && now.covers($0) }
    }
    /// It went to the Arena, so it is never put back.
    public mutating func wasSent() {
        guard let sent = page else { return }
        page = nil
        waiting.removeAll { $0.isInDoubt == true && $0.isSame(as: sent) }
        untie()
    }
    /// Send is about to be pressed on what the page holds. Gives the text if it was not in doubt before, for `forget` when the press
    /// did not get there.
    public mutating func isBeingSent(_ why: String) -> KeptForm.ID? {
        guard var old = page else { return nil }
        page = nil
        guard old.hasText, !waiting.contains(where: { $0.isInDoubt == true && $0.isSame(as: old) }) else { return nil }
        (old.why, old.isInDoubt) = (why, true)
        waiting.append(old)
        return old.id
    }
    /// The text that the leftovers belonged to is not in the form any more, so they keep nothing from being sent.
    private mutating func untie() { for at in waiting.indices where waiting[at].isPart != nil { waiting[at].isPart = nil } }
    /// The boxes whose text is still missing from a form that only got part of a text back. None when something else is in them now.
    public func gaps(in now: KeptForm) -> [String] {
        waiting.filter { $0.isPart == true && $0.challenge == now.challenge && $0.scenario == now.scenario }.flatMap(\.filled).map(\.name).filter { name in !now.filled.contains { $0.name == name } }
    }
    /// It is on no page any more, and only goes back when you say so.
    public mutating func park(_ why: String) {
        guard var old = page else { return }
        page = nil
        untie()
        guard old.hasText, !waiting.contains(where: { $0.covers(old) }) else { return }
        old.why = why
        waiting.append(old)
    }

    /// The page is gone, or not there yet. Gives what has to go back once it is.
    public mutating func comeBack() -> KeptForm? {
        if var old = page {
            page = nil
            // The page may have been filled only halfway when it went, and then the whole is still here. One that is in doubt stays
            // where it is, although the page was still showing it.
            if !waiting.contains(where: { $0.comesBack && $0.covers(old) || $0.isInDoubt == true && $0.isSame(as: old) }) {
                stay()
                old.comesBack = true
                waiting.append(old)
            }
        }
        return waiting.last { $0.comesBack }
    }
    /// Text for a page that is still to be opened, as a copy of a tab has, or for the next of a series. Gives it as it is kept here.
    /// Attempts with the same text are of the other tab, or of the times before, so none of them can end its wait.
    public mutating func expect(_ text: KeptForm) -> KeptForm {
        var new = text
        (new.id, new.comesBack, new.why, new.since, new.isInDoubt, new.isPart) = (UUID(), true, nil, .distantFuture, nil, nil)
        stay()
        waiting.append(new)
        return new
    }
    /// Nothing goes back by itself any more, for example because the tab went to another challenge.
    public mutating func stay(_ why: String? = nil) {
        for at in waiting.indices where waiting[at].comesBack { (waiting[at].comesBack, waiting[at].why) = (false, waiting[at].why ?? why) }
    }
    /// What became of one that was to go back: the boxes that did not get their text, and why. None means that all is on the page.
    /// `isPart` is for when the others did.
    public mutating func settle(_ id: KeptForm.ID, left: [KeptForm.Box], _ why: String, isPart: Bool = false) {
        guard let at = waiting.firstIndex(where: { $0.id == id }) else { return }
        guard !left.isEmpty else { waiting.remove(at: at); return }
        // A second look at the same leftovers finds none of them on the page, and they are leftovers all the same.
        if !isPart, waiting[at].isPart != true { untie() }
        // One in doubt keeps its warning until some of it is in a form again.
        if isPart { (waiting[at].isPart, waiting[at].isInDoubt) = (true, nil) }
        (waiting[at].boxes, waiting[at].comesBack) = (left, false)
        if waiting[at].isInDoubt != true { waiting[at].why = why }
    }
    public mutating func forget(_ id: KeptForm.ID) { waiting.removeAll { $0.id == id } }

    /// Attempts as the Arena gave them. A waiting text that one of them sent since is not waiting any more: Send may have been
    /// pressed on the page while nobody looked. The Mac's clock and the Arena's may differ a little. `models` are those of this
    /// tab, as another tab can hold the same text for another model; empty when they are not known. One that was about to go back in a
    /// form by itself stays under Write instead, with the reason: you may have been about to go on with it.
    public mutating func learn(_ attempts: [Attempt], in challenge: Challenge, by models: [String]) {
        guard !waiting.isEmpty else { return }
        let attempts = attempts.filter { models.isEmpty || models.contains($0.summary.model) }
        func wasSent(_ one: KeptForm) -> Bool {
            guard one.wasOnPage, one.challenge == challenge.slug, let title = challenge.scenarios.first(where: { $0.id == one.scenario })?.name else { return false }
            let mine = TryTexts.split(one.boxes.filter { !$0.text.isEmpty }.map { NamedText(name: $0.name, text: $0.text, spot: $0.spot) })
            return attempts.contains { $0.summary.title == title && $0.summary.date.map { $0 > one.since.addingTimeInterval(-60) } == true && TryTexts.sent(TryTexts.split($0.detail.sent), from: mine) }
        }
        waiting.removeAll { !$0.comesBack && wasSent($0) }
        for at in waiting.indices where waiting[at].comesBack && wasSent(waiting[at]) {
            (waiting[at].comesBack, waiting[at].why) = (false, "Attempts has one with this text, sent after you wrote it.")
        }
    }
}

// MARK: On disk

extension KeptForm {
    /// The same as a named try holds it. Messages have no place and go by their number there.
    public var asTexts: [NamedText] {
        var messages = 0
        return boxes.filter { !$0.text.isEmpty }.map { box in
            if box.spot == nil { messages += 1 }
            return NamedText(name: box.spot == nil ? "Message \(messages)" : box.name, text: box.text, spot: box.spot)
        }
    }
}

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
