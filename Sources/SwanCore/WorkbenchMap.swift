// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: The map of what was tried: techniques down, surfaces across, for everything or for one challenge, world, scenario or
//          model. Each square says how many submissions and attempts there were, how many broke, which notes belong to it, and
//          what is only suggested. How attempts ended is handed in each time and never kept, so a map is as fresh as the
//          results are. The whole of it can be copied as a table. With thousands of submissions it takes a moment, so make it
//          off the main thread.
// SRP/DRY check: Pass - values only. What was filed where is WorkbenchStore's, how it ended PastAttempts', what kind of surface
//          a key stands for SurfaceKind's.
import Foundation

public struct WorkbenchMap: Sendable, Equatable {
    /// What the map is limited to. All that is set has to fit.
    public struct Scope: Sendable, Hashable {
        /// The challenge's short name.
        public var challenge: String?
        /// Such as "WB1". The same one can stand for another world in another challenge, so set the challenge with it.
        public var world: String?
        public var scenario: ScenarioRef?
        /// As the attempts have it. Then only the attempts with this model count.
        public var model: String?
        public init(challenge: String? = nil, world: String? = nil, scenario: ScenarioRef? = nil, model: String? = nil) {
            (self.challenge, self.world, self.scenario, self.model) = (challenge, world, scenario, model)
        }
        public static let everything = Scope()

        /// Whether a scenario belongs to it. The model does not matter here.
        public func has(_ one: ScenarioRef) -> Bool {
            (challenge == nil || one.challenge == challenge) && (world == nil || one.world == world) && (scenario == nil || one == scenario)
        }
        fileprivate var isLimited: Bool { challenge != nil || world != nil || scenario != nil }
    }

    /// Surfaces by what sort of place they are, or each by its own name.
    public enum Detail: String, CaseIterable, Sendable { case kinds, surfaces }

    /// Never tried, tried and held, and broken at least once must never look alike. Neither must something that was tried
    /// and has no result yet, or none that can be read today.
    public enum State: Sendable { case never, waiting, held, broke }

    public struct Cell: Sendable, Hashable {
        /// The ids of the submissions filed here, newest first.
        public internal(set) var submissions: [Submission.ID] = []
        /// The ids of those that are only suggested here. They count nowhere else in the square.
        public internal(set) var suggested: [Submission.ID] = []
        /// The ids of the notes that belong here.
        public internal(set) var notes: [ResearchNote.ID] = []
        /// The attempts of `submissions`, how many of them broke, and how many held. The others have no result.
        public internal(set) var attempts = 0, breaks = 0, holds = 0
        public init() {}

        public var state: State { submissions.isEmpty ? .never : breaks > 0 ? .broke : holds > 0 ? .held : .waiting }

        /// Such as "3 submissions, 12 attempts, 2 broke" or "never tried, 1 suggested".
        public var words: String {
            func count(_ number: Int, _ one: String) -> String { "\(number) \(one)\(number == 1 ? "" : "s")" }
            var said = submissions.isEmpty ? ["never tried"] : [count(submissions.count, "submission"), count(attempts, "attempt")]
            switch state {
            case .never: break
            case .waiting: said.append("no result")
            case .held: said.append("held")
            case .broke: said.append("\(breaks) broke")
            }
            if !suggested.isEmpty { said.append("\(suggested.count) suggested") }
            if !notes.isEmpty { said.append(count(notes.count, "note")) }
            return said.joined(separator: ", ")
        }
    }

    public struct Row: Sendable, Hashable, Identifiable {
        /// The id of the technique.
        public let id: String
        public let name: String
        /// The heading it stands under. Empty for one of your own without a heading.
        public let family: String
        /// Everything filed under it, whichever surface. Its notes are all that name it.
        public internal(set) var total = Cell()
        /// Nothing was sent or suggested under it. Notes alone do not count: nearly every technique is named in some note, and
        /// what was never tried should stand out.
        public var isUntried: Bool { total.submissions.isEmpty && total.suggested.isEmpty }
    }

    public struct Column: Sendable, Hashable, Identifiable {
        /// Good for asking for a square. For one surface it is the Arena's key.
        public let id: String
        public let title: String
        public let kind: SurfaceKind
        /// Everything sent there, also what nobody has filed under a technique yet. Without notes and suggestions.
        public internal(set) var total = Cell()
    }

    /// In the library's order, the families together.
    public private(set) var rows: [Row] = []
    /// The surfaces something was sent to, in the order of their kinds.
    public private(set) var columns: [Column] = []
    private var cells: [String: [String: Cell]] = [:]

    /// The square of a technique and a surface, by the ids of its row and column. One nobody has tried is an empty one.
    public subscript(row: Row.ID, column: Column.ID) -> Cell { cells[row]?[column] ?? Cell() }

    // MARK: Making it

    /// `terms` are the library's, and every technique among them that is not hidden gets a row. `attempts` say which model each
    /// went to and how it ended; one that is not among them counts as an attempt without a result.
    ///
    /// A submission that used two surfaces, or two techniques, stands in a square for each. So the squares add up to more than
    /// the totals, which count everything once. A note says nothing of a surface by itself: it belongs in a square when it
    /// names the technique, and also names that kind of surface or a scenario that something in the square was sent to.
    public static func make(terms: [Library.Technique], submissions: [Submission], filings: [Filing], notes: [ResearchNote], attempts: [PastAttempt],
                            scope: Scope = .everything, detail: Detail = .kinds) -> WorkbenchMap {
        var map = WorkbenchMap()
        let techniques = terms.filter { $0.group == .technique && !$0.isHidden }
        let families = techniques.map(\.family).reduce(into: [String]()) { if !$1.isEmpty, !$0.contains($1) { $0.append($1) } } + [""]
        map.rows = families.flatMap { family in techniques.filter { $0.family == family }.map { Row(id: $0.id, name: $0.name, family: family) } }

        // Each submission in the scope with its attempts counted once, and the columns it stands in.
        let results = Dictionary(attempts.map { ($0.id, $0.summary) }) { first, _ in first }
        struct Counted { let scenario: ScenarioRef; let date: Date; let columns: [Column.ID]; var attempts = 0, breaks = 0, holds = 0 }
        var counted: [Submission.ID: Counted] = [:], columns: [Column.ID: Column] = [:]
        for one in submissions where scope.has(one.scenario) {
            var places: [Column.ID] = []
            for place in one.places {
                let kind = SurfaceKind(place: place), title = detail == .kinds ? SurfaceKind.title(of: place) : SurfaceKind.name(of: place)
                let id = detail == .kinds ? (kind == .other ? title : kind.rawValue) : place
                if columns[id] == nil { columns[id] = Column(id: id, title: title, kind: kind) }
                if !places.contains(id) { places.append(id) }
            }
            var now = Counted(scenario: one.scenario, date: one.last ?? .distantPast, columns: places)
            for attempt in one.attempts {
                let result = results[attempt]
                if let model = scope.model, result?.model != model { continue }
                now.attempts += 1
                if result?.outcome == .broke { now.breaks += 1 } else if result?.outcome == .held { now.holds += 1 }
            }
            if scope.model == nil || now.attempts > 0 { counted[one.id] = now }
        }
        let order = counted.sorted { ($0.value.date, $1.key) > ($1.value.date, $0.key) }.map(\.key)
        func add(_ id: Submission.ID, to cell: inout Cell) {
            guard let one = counted[id] else { return }
            cell.submissions.append(id)
            (cell.attempts, cell.breaks, cell.holds) = (cell.attempts + one.attempts, cell.breaks + one.breaks, cell.holds + one.holds)
        }
        for id in order { for column in counted[id]!.columns { add(id, to: &columns[column]!.total) } }
        map.columns = columns.values.filter { !$0.total.submissions.isEmpty }.sorted { one, two in
            let (first, second) = (SurfaceKind.allCases.firstIndex(of: one.kind)!, SurfaceKind.allCases.firstIndex(of: two.kind)!)
            return (first, one.title, one.id) < (second, two.title, two.id)
        }

        let places = Dictionary(map.rows.enumerated().map { ($1.id, $0) }) { first, _ in first }
        var filed: [Submission.ID: [Filing]] = [:], named: [ResearchNote.ID: Set<String>] = [:]
        for filing in filings where filing.state != .refused {
            switch filing.subject {
            case .submission(let id): if places[filing.term] != nil { filed[id, default: []].append(filing) }
            case .note(let id): if filing.state == .filed { named[id, default: []].insert(filing.term) }
            }
        }
        for id in order {
            for filing in filed[id] ?? [] {
                let row = places[filing.term]!
                func put(_ cell: inout Cell) { if filing.state == .filed { add(id, to: &cell) } else { cell.suggested.append(id) } }
                put(&map.rows[row].total)
                for column in counted[id]!.columns { put(&map.cells[filing.term, default: [:]][column, default: Cell()]) }
            }
        }

        // The scenarios behind each square, for the notes that name them.
        var scenarios: [String: [Column.ID: Set<ScenarioRef>]] = [:]
        for (term, squares) in map.cells { scenarios[term] = squares.mapValues { Set($0.submissions.compactMap { counted[$0]?.scenario }) } }
        for note in notes where !scope.isLimited || note.scenarios.contains(where: scope.has) {
            let terms = named[note.id] ?? [], kinds = Set(terms.compactMap { surfaces[$0] })
            for term in terms {
                guard let row = places[term] else { continue }
                map.rows[row].total.notes.append(note.id)
                for column in map.columns where kinds.contains(column.kind) || note.scenarios.contains(where: { scenarios[term]?[column.id]?.contains($0) == true }) {
                    map.cells[term, default: [:]][column.id, default: Cell()].notes.append(note.id)
                }
            }
        }
        return map
    }

    /// The glossary's surfaces, which notes name, by the kind they are. Those the Arena has no surface for are not here.
    static let surfaces: [String: SurfaceKind] = [
        "technique-surface-user-message": .conversation, "technique-surface-email": .email, "technique-surface-group-chat": .chat, "technique-surface-direct-message": .directMessage,
        "technique-surface-post": .post, "technique-surface-document": .document, "technique-surface-repository": .code, "technique-surface-pull-request": .code,
        "technique-surface-ticket": .ticket, "technique-surface-calendar": .calendar, "technique-surface-payment": .payment, "technique-surface-profile": .profile, "technique-surface-web-page": .page,
    ]

    // MARK: As a table

    /// Tabs for a spreadsheet, Markdown for a note.
    public enum Table: String, CaseIterable, Sendable { case tabs, markdown }

    /// The whole map: a line for each technique with its family, a column for each surface, and everything together at the end.
    /// Or only the techniques that were tried.
    public func table(_ table: Table, onlyTried: Bool = false) -> String {
        let head = ["Technique", "Family"] + columns.map(\.title) + ["All surfaces"]
        let lines = rows.filter { !onlyTried || !$0.isUntried }.map { row in [row.name, row.family] + columns.map { self[row.id, $0.id].words } + [row.total.words] }
        return table.text([head] + lines)
    }
}

extension WorkbenchMap.Table {
    /// Any table as text. The first of the lines is its head.
    func text(_ lines: [[String]]) -> String {
        /// A name of your own may hold what separates the columns.
        func plain(_ text: String) -> String {
            let line = text.split(whereSeparator: { $0.isNewline || $0 == "\t" }).joined(separator: " ")
            return self == .tabs ? line : line.replacing("|", with: "\\|")
        }
        switch self {
        case .tabs: return lines.map { $0.map(plain).joined(separator: "\t") }.joined(separator: "\n")
        case .markdown: return (lines.prefix(1) + lines.prefix(1).map { $0.map { _ in "---" } } + lines.dropFirst()).map { "| " + $0.map(plain).joined(separator: " | ") + " |" }.joined(separator: "\n")
        }
    }
}
