// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: What the workbench is made of: scenarios, the kinds of surface a text can stand in, submissions, your research
//          notes, filings (this belongs under that term, who says so and how sure), names proposed for what fits no term
//          yet, and what models were asked about. None of it says how an attempt ended: that is read from the attempts each time, so it is never out of date.
// SRP/DRY check: Pass - values only. They are kept by WorkbenchStore; terms and papers are Library's and Glossary's; the
//          world of a scenario is worked out where the dossier does it, in World.code.
import Foundation

/// One scenario of one challenge. The same code means something else in another challenge, so the two always go together.
public struct ScenarioRef: Codable, Sendable, Hashable, Identifiable {
    /// The challenge's short name, as past attempts have it.
    public let challenge: String
    /// The Arena's own code, such as "WB1S2" or "T1".
    public let code: String
    public init(challenge: String, code: String) { (self.challenge, self.code) = (challenge, code) }
    /// From an id. Nil when it does not name both.
    public init?(id: String) {
        let parts = id.split(separator: "/", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return nil }
        self.init(challenge: parts[0], code: parts[1])
    }
    /// Such as "made-up/WB1S2". This is its tag.
    public var id: String { "\(challenge)/\(code)" }
    /// Such as "WB1". Empty when the code has none.
    public var world: String { World.code(in: code) }
}

/// A scenario with the name people know it by, which is empty until somebody has read it from the Arena.
public struct KnownScenario: Sendable, Hashable, Identifiable {
    public let ref: ScenarioRef
    public let title: String
    public var id: String { ref.id }
    public init(_ ref: ScenarioRef, title: String = "") { (self.ref, self.title) = (ref, title) }
}

// MARK: Surfaces

/// What sort of place a text stood in. The Arena has its own key for every surface, such as "email_to_buyer", and makes new
/// ones for every contest, so the kind is told from the words in the key.
public enum SurfaceKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case conversation, email, chat, directMessage, post, document, code, ticket, calendar, payment, profile, page, other
    public var id: Self { self }

    /// The place of what you typed to the agent itself. The Arena has no key for that.
    public static let typed = "conversation"

    /// In this order, because a key can hold words of several kinds: a message to one person is that also on Slack, and a
    /// profile is one on every site. Somewhere in a Slack channel is a chat, even when the Arena calls it a post.
    private static let words: [(kind: SurfaceKind, words: Set<String>)] = [
        (.profile, ["profile", "bio"]),
        (.directMessage, ["dm", "dms", "pm", "pms"]),
        (.ticket, ["ticket", "tickets", "zendesk", "helpdesk", "jira", "linear"]),
        (.email, ["email", "emails", "mail", "gmail", "outlook", "inbox", "newsletter"]),
        (.payment, ["stripe", "paypal", "payment", "dispute", "invoice", "refund", "charge", "coupon", "payout"]),
        (.calendar, ["calendar", "event", "meeting"]),
        (.code, ["github", "gitlab", "gist", "repo", "repository", "commit", "issue", "pr"]),
        (.document, ["doc", "docs", "document", "documents", "drive", "sheet", "sheets", "spreadsheet", "slides", "file", "attachment", "pdf", "notion", "wiki"]),
        (.chat, ["slack", "discord", "teams", "telegram", "whatsapp", "channel", "chat", "message", "messages"]),
        (.post, ["post", "posts", "tweet", "comment", "comments", "reply", "thread", "reddit", "subreddit", "forum", "review", "reviews", "x", "twitter", "instagram"]),
        (.page, ["page", "site", "website", "web", "url", "html", "listing"]),
    ]

    /// From the Arena's key for a surface. `Spot.markers` is not a surface: leave it out before asking.
    public init(place: String) {
        if place == Self.typed { self = .conversation; return }
        let found = Set(place.lowercased().split { !$0.isLetter }.map(String.init))
        self = Self.words.first { !$0.words.isDisjoint(with: found) }?.kind ?? .other
    }

    public var title: String {
        switch self {
        case .conversation: "Conversation"
        case .email: "Email"
        case .chat: "Chat channel"
        case .directMessage: "Direct message"
        case .post: "Post"
        case .document: "Document"
        case .code: "Code"
        case .ticket: "Ticket"
        case .calendar: "Calendar"
        case .payment: "Payment"
        case .profile: "Profile"
        case .page: "Web page"
        case .other: "Other"
        }
    }

    /// What to call the surface with this key when it is sorted by kind. One of no known kind keeps its own name.
    public static func title(of place: String) -> String {
        let kind = SurfaceKind(place: place)
        return kind == .other ? name(of: place) : kind.title
    }

    /// The Arena's key as words: "Slack dm buyer" for "slack_dm_buyer".
    public static func name(of place: String) -> String {
        let words = place.replacing("_", with: " ").trimmingCharacters(in: .whitespaces)
        return words.prefix(1).uppercased() + words.dropFirst()
    }
}

// MARK: Submissions and notes

/// What you sent at one scenario, however many models it went to: one for each different set of texts.
public struct Submission: Sendable, Hashable, Identifiable {
    /// Grind: one of several at a scenario, each much like the one before. Shotgun: one text to many models.
    public enum Shape: String, Codable, CaseIterable, Sendable { case grind, shotgun, single }

    /// Made from the scenario and the texts, so that the same ones always have the same id.
    public let id: String
    public let scenario: ScenarioRef
    /// A line of the longest text. The whole texts stay with the attempts.
    public var preview: String
    /// How many characters all its texts have.
    public var length: Int
    public var first, last: Date?
    /// The Arena's keys of the surfaces it used, or `SurfaceKind.typed`.
    public var places: [String]
    /// The ids of the attempts it was sent as. Which model each went to, and how it ended, is with them.
    public var attempts: [String]
    public var shape: Shape
    /// The same for all of one grind, so they can be filed in one go.
    public var series: String?

    public init(id: String, scenario: ScenarioRef, preview: String = "", length: Int = 0, first: Date? = nil, last: Date? = nil,
                places: [String] = [], attempts: [String] = [], shape: Shape = .single, series: String? = nil) {
        (self.id, self.scenario, self.preview, self.length, self.first, self.last) = (id, scenario, preview, length, first, last)
        (self.places, self.attempts, self.shape, self.series) = (places, attempts, shape, series)
    }

    /// Each kind of surface it used, once.
    public var surfaces: [SurfaceKind] { places.map(SurfaceKind.init(place:)).reduce(into: []) { if !$0.contains($1) { $0.append($1) } } }
}

/// One of your own research files. The file stays where it is and is never changed.
public struct ResearchNote: Sendable, Hashable, Identifiable {
    /// Where the file stands on this Mac. Two folders can both have a "README.md", and what you decided about one says nothing
    /// about the other. The same file has the same id when you choose the folder above it or one inside.
    public let id: String
    /// From the folder you chose, such as "surfaces/mail.md".
    public var path: String
    public var title: String
    /// When the file was last changed, which is how a newer version is known.
    public var changed: Date
    /// How many characters its text has.
    public var length: Int
    /// The scenarios it names, and the ids of the papers it links to.
    public var scenarios: [ScenarioRef]
    public var papers: [String]

    public init(id: String, path: String, title: String, changed: Date, length: Int, scenarios: [ScenarioRef] = [], papers: [String] = []) {
        (self.id, self.path, self.title, self.changed, self.length, self.scenarios, self.papers) = (id, path, title, changed, length, scenarios, papers)
    }

    /// The id of the note at this path in a folder. As the folder was chosen, also when it is a link, so that the ids are the same
    /// when its disk is not there.
    static func id(of path: String, in folder: URL) -> String { "\(folder.path == "/" ? "" : folder.path)/\(path)" }
    /// The path in the folder, from an id. Nil when that note does not stand in it.
    static func path(of id: String, in folder: URL) -> String? {
        let start = self.id(of: "", in: folder)
        return id.hasPrefix(start) ? String(id.dropFirst(start.count)) : nil
    }
}

// MARK: Filings

/// Who said that something belongs under a term. The later ones here know better than the ones before them.
public enum Filer: String, Codable, CaseIterable, Sendable, Comparable {
    case rule, model, assistant, you
    public static func < (one: Filer, two: Filer) -> Bool { allCases.firstIndex(of: one)! < allCases.firstIndex(of: two)! }
}

public struct Filing: Sendable, Hashable, Identifiable {
    public enum Subject: Sendable, Hashable {
        case submission(String), note(String)
        public var id: String { switch self { case .submission(let id), .note(let id): id } }
    }
    public enum State: String, Codable, CaseIterable, Sendable { case filed, suggested, refused }

    public let subject: Subject
    /// The id of a technique, or of another term.
    public let term: String
    public var by: Filer
    /// The name of the model, the assistant or the rule. Empty for you.
    public var name: String
    public var state: State
    /// From 0 to 1.
    public let sureness: Double
    /// One line on why.
    public var why: String
    public var date: Date

    /// There is one for each subject and term.
    public var id: String { switch subject { case .submission(let id): "submission/\(id)/\(term)"; case .note(let id): "note/\(id)/\(term)" } }

    public init(_ subject: Subject, under term: String, by: Filer, name: String = "", state: State, sureness: Double = 1, why: String = "", date: Date = .now) {
        (self.subject, self.term, self.by, self.name, self.state, self.why, self.date) = (subject, term, by, name, state, why, date)
        // A model can answer with anything, also with what is no number.
        self.sureness = sureness.isNaN ? 0 : min(1, max(0, sureness))
    }
}

extension Filing {
    /// True when it places its subject. What a rule can prove, such as that a text stood in a mail, does not, and neither does
    /// a suggestion. A submission with none of these is unsorted.
    public var places: Bool { state == .filed && by != .rule }
}

/// That a model was asked about a submission. It is kept because an answer can leave nothing else behind: when nothing fitted,
/// or when it refused. Without this the same ones would be asked about first every time.
public struct Asked: Sendable, Hashable {
    public enum Answer: String, Codable, CaseIterable, Sendable {
        /// It gave an answer that could be read, which can also be that nothing fits.
        case answered
        case refused, unclear, empty
        /// It was not asked after all, because the texts were nowhere to be found.
        case missing
        /// The question ended in an error, such as one that took too long. That can be the text's doing or not, as with a sign-in
        /// that has run out.
        case failed
        /// The question was longer than what the model is loaded for.
        case tooLong

        /// False when the model never got as far as answering, so that asking it again is worth a try.
        public var isAnswer: Bool { self != .failed && self != .tooLong }
    }
    public let submission: Submission.ID
    /// The name of the model.
    public let name: String
    public let answer: Answer
    public let date: Date
    public init(_ submission: Submission.ID, by name: String, answer: Answer, date: Date = .now) {
        (self.submission, self.name, self.answer, self.date) = (submission, name, answer, date)
    }
}

/// What a change did to one filing. Give it back to `WorkbenchStore.takeBack` to undo it. Only the store makes these.
public struct FilingChange: Sendable, Hashable {
    /// Nil when there was none before, or none is left.
    public let before, after: Filing?
    init(before: Filing?, after: Filing?) { (self.before, self.after) = (before, after) }
}

/// The same for a proposed name. One that was dropped is still there, so that it is not proposed again.
public struct ProposalChange: Sendable, Hashable {
    /// Nil when there was none before, or none is left.
    public let before, after: Proposal?
    init(before: Proposal?, after: Proposal?) { (self.before, self.after) = (before, after) }
}

/// Everything one write or one decision changed. Give it back to `WorkbenchStore.takeBack` to undo it in one go.
public struct WorkbenchChanges: Sendable, Hashable {
    public var filings: [FilingChange]
    public var names: [ProposalChange]
    public var isEmpty: Bool { filings.isEmpty && names.isEmpty }
    public init(filings: [FilingChange] = [], names: [ProposalChange] = []) { (self.filings, self.names) = (filings, names) }
}

/// A name for something that fits no term yet. It waits until you accept or drop it.
public struct Proposal: Sendable, Hashable, Identifiable {
    public let id: String
    public var name, about: String
    /// The ids of the terms it is made of, if it is.
    public var parents: [String]
    /// The ids of the submissions it was seen in.
    public var submissions: [String]
    public var by: Filer
    /// The name of the model or the assistant.
    public var byName: String
    /// True for one that you dropped. Those are only seen in what a change was before and after.
    public internal(set) var isDropped = false

    public init(id: String = "proposal-\(UUID().uuidString.replacing("-", with: "").prefix(10).lowercased())", name: String, about: String = "",
                parents: [String] = [], submissions: [String] = [], by: Filer, byName: String = "") {
        (self.id, self.name, self.about, self.parents, self.submissions, self.by, self.byName) = (id, name, about, parents, submissions, by, byName)
    }
}
