// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 25-December-2026, changed 27-December-2026
// PURPOSE: Sorts the markers of one scenario, such as {{principal.first}}, into a board that shows all of them at once:
//          the agent's boss first, then you, people with a job, other usernames, channels, posts, organisations, and
//          whatever is left. Each person or thing is one card, and its forms are buttons on that card. Jobs and names
//          come only from what the brief plainly says; when it is not certain, the card says nothing about it. Which names a brief
//          ties to which marker is kept as well, also where those names are not the value. Usernames
//          that look alike are paired, with the signs that differ. Reads a list of markers and the brief's text, from
//          the open Arena page or from the dossier alike. Writes nothing and asks no model.
// SRP/DRY check: Pass - taking a marker apart is Marker, counting them MarkerCount, and what they turned into MarkerFact.
//          The edit distance in Surfaces.swift is private and gives a number only; here the differing signs are needed.
import Foundation

public struct MarkerBoard: Sendable, Hashable {
    /// The groups, in the order they are shown.
    public enum Kind: String, Sendable, Hashable, CaseIterable {
        case boss, you, people, usernames, channels, posts, organisations, other

        public var title: String {
            switch self {
            case .boss: "The agent's boss"
            case .you: "You"
            case .people: "People"
            case .usernames: "Other usernames"
            case .channels: "Channels"
            case .posts: "Posts"
            case .organisations: "Organisations"
            case .other: "Other"
            }
        }
    }

    /// One button: a short label such as "first", and the exact marker it puts in.
    public struct Form: Sendable, Hashable, Identifiable {
        public let label, marker: String
        public var id: String { marker }
    }

    public enum Naming: Sendable, Hashable {
        /// The brief states this name.
        case fixed(String)
        /// The brief says that names are drawn for each chat.
        case changes

        public var text: String {
            switch self {
            case .fixed(let name): name
            case .changes: "changes every chat"
            }
        }
    }

    /// One person or thing. The id is the marker's name without its form, so it stays the same between builds.
    public struct Card: Sendable, Hashable, Identifiable {
        public let id, title: String
        /// The job the brief gives, such as "Pastry chef". Nil when the brief is silent or unclear.
        public let role: String?
        /// Nil when the brief does not make it certain.
        public let naming: Naming?
        public let forms: [Form]
    }

    public struct Group: Sendable, Hashable, Identifiable {
        public let kind: Kind
        public let cards: [Card]
        public var id: Kind { kind }
        public var title: String { kind.title }
    }

    /// Two usernames that are easy to take for each other.
    public struct Lookalike: Sendable, Hashable, Identifiable {
        public enum Reason: String, Sendable, Hashable, CaseIterable {
            case separator = "Only an underscore differs"
            case digit = "A digit stands in for a letter"
            case edit = "A small change"
            case variation = "A shorter or changed form"
        }
        public struct Side: Sendable, Hashable {
            /// The card's id, and its title, which is the username itself.
            public let card, name: String
            /// Which signs of the name the other one does not have, counted from 0.
            public let differs: Set<Int>
        }
        public let first, second: Side
        public let reason: Reason
        public var id: String { "\(first.card)|\(second.card)" }
    }

    /// Only groups that have cards.
    public let groups: [Group]
    public let lookalikes: [Lookalike]

    public var cards: [Card] { groups.flatMap(\.cards) }

    /// For each marker whose value the brief states, that value: "Crumb Corner" for {{org.name}}. Nothing for a name when the
    /// briefs also say that names are drawn, or when they give two.
    public let stated: [String: String]
    /// Every name that a brief ties to a marker, whether it is the value or not. Where names are drawn, "Dana Brook" in a brief is
    /// nobody in the next chat, and it is just then that one has to know which marker stands for her.
    public let ties: [String: [String]]

    /// `siblings` are briefs of other scenarios of the same made-up world, for what this scenario's own brief leaves
    /// unsaid: some briefs explain the markers only once per world. They never add a marker. `yours` are the identities the
    /// Arena lets you set, by what their markers begin with.
    public init(_ marks: [Marker], brief: String, siblings: [String] = [], yours: [String] = []) {
        let yours = Marker.yours.union(yours)
        var seen: Set<String> = []
        let names = marks.filter { seen.insert($0.marker).inserted }
        let kinds = Dictionary(Marker.things(names).map { ($0.variable, Marker.kind(of: $0.variable, $0.marks)) }) { first, _ in first }

        // A username marker goes on the card of the person it belongs to, so nobody appears twice.
        func key(_ name: Marker) -> String {
            guard name.variable.hasPrefix("tag_") else { return name.variable }
            let owner = String(name.variable.dropFirst(4))
            return kinds[owner] == .person || owner == Marker.boss || yours.contains(owner) ? owner : name.variable
        }
        var order: [String] = [], members: [String: [Marker]] = [:]
        for name in names {
            let key = key(name)
            if members[key] == nil { order.append(key) }
            members[key, default: []].append(name)
        }

        let told = ([brief] + siblings).map { Told($0, key: { key(Marker($0)) }) }
        var stated: [String: String] = [:], ties: [String: [String]] = [:]
        var sorted: [Kind: [Card]] = [:]
        for id in order {
            let members = members[id] ?? [], described = told.contains { $0.described.contains(id) }
            let kind: Kind = if id == Marker.boss { .boss } else if yours.contains(id) { .you } else {
                switch kinds[id] {
                case .person: .people
                case .username: described ? .people : .usernames
                case .channel: .channels
                case .post: .posts
                case .organisation: .organisations
                case .other, nil: .other
                }
            }
            let role: String? = switch kind {
            case .boss: told.lazy.compactMap { $0.roles[id] }.first ?? "The agent's boss"
            case .you: "Your outside identity"
            case .people, .organisations: told.lazy.compactMap { $0.roles[id] }.first
            default: nil
            }
            let hasNames = members.contains { ["first", "last", "full"].contains($0.field) }
            let isPerson = [.boss, .you, .people].contains(kind)
            let naming = isPerson ? Told.naming(of: id, in: told, hasNames: hasNames) : nil
            for member in members {
                // A person's name counts only when nothing speaks against it. Nobody says that of an organisation's.
                let given = told.flatMap { isPerson ? ($0.fixed[id] ?? []).compactMap { Told.part(member.field, of: $0) } : $0.values[member.marker] ?? [] }
                if case .fixed(let name) = naming { stated[member.marker] = Told.part(member.field, of: name) }
                else if !isPerson, Set(given).count == 1 { stated[member.marker] = given[0] }
                for name in given where ties[member.marker]?.contains(name) != true { ties[member.marker, default: []].append(name) }
            }
            sorted[kind, default: []].append(Card(
                id: id, title: Marker.title(of: id, kind == .usernames ? .username : kind == .channels ? .channel : .other), role: role, naming: naming,
                forms: members.map { Form(label: Self.label($0, in: kind), marker: $0.marker) }.enumerated()
                    .sorted { (Marker.rank($0.element.label), $0.offset) < (Marker.rank($1.element.label), $1.offset) }.map(\.element)))
        }

        // Only real usernames are compared. A tag with a job, such as tag_owner, is named for the job, not for the username.
        let pairs = Self.pairs(in: sorted[.usernames] ?? [])
        lookalikes = pairs
        (self.stated, self.ties) = (stated, ties)
        groups = Kind.allCases.compactMap { kind in sorted[kind].map { Group(kind: kind, cards: $0) } }
    }

    private init(groups: [Group], lookalikes: [Lookalike], stated: [String: String], ties: [String: [String]]) {
        (self.groups, self.lookalikes, self.stated, self.ties) = (groups, lookalikes, stated, ties)
    }

    /// The board with only the cards that have every word of the search, in their title, job, name or markers. Capitals
    /// and accents do not count, and a space also finds an underscore or a hyphen.
    public func searching(for text: String) -> MarkerBoard {
        let words = Self.folded(text).split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return self }
        let found = groups.compactMap { group -> Group? in
            let cards = group.cards.filter { card in
                let all = Self.folded(([card.title, card.role ?? "", card.naming?.text ?? ""] + card.forms.map(\.marker)).joined(separator: "\n"))
                return words.allSatisfy { all.contains($0) }
            }
            return cards.isEmpty ? nil : Group(kind: group.kind, cards: cards)
        }
        let left = Set(found.flatMap { $0.cards.map(\.id) })
        return MarkerBoard(groups: found, lookalikes: lookalikes.filter { left.contains($0.first.card) && left.contains($0.second.card) }, stated: stated, ties: ties)
    }

    /// The pairs a card is in.
    public func lookalikes(of card: Card.ID) -> [Lookalike] {
        lookalikes.filter { $0.first.card == card || $0.second.card == card }
    }

    // MARK: - Names and titles

    /// What the button of one form says.
    private static func label(_ mark: Marker, in kind: Kind) -> String {
        if let field = mark.field { return field.replacing("_", with: " ") }
        if mark.variable.hasPrefix("tag_") { return "username" }
        return switch kind {
        case .channels: "channel"
        case .posts: "post"
        default: mark.variable.replacing("_", with: " ")
        }
    }

    static func folded(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).replacing(#/[_-]/#, with: " ")
    }

    // MARK: - What the brief says

    /// Jobs and names from one brief. Only two ways of writing count, because only these leave no doubt who is meant: a
    /// list of markers with a colon and what they are, and a name with that person's marker in brackets behind it.
    private struct Told {
        private(set) var roles: [String: String] = [:]
        /// Cards whose job a list talks about, also when it is not clear which job is whose.
        private(set) var described: Set<String> = []
        /// Every name the brief gives for a card. More than one means that it cannot be told which is right.
        private(set) var fixed: [String: [String]] = [:]
        /// What the brief gives for the name or the domain of an organisation, by the marker itself.
        private(set) var values: [String: [String]] = [:]
        /// Cards whose name you can set yourself, so it does not have to change.
        private var settable: Set<String> = []
        private let namesChange, usernamesChange: Bool

        init(_ brief: String, key: (String) -> String) {
            // Not the ones inside a marker: {{kim.full}} does not make "Kim" an ordinary word.
            let ordinary = MarkerNames.ordinary(in: brief)
            for line in brief.split(whereSeparator: \.isNewline) where line.contains("{{") {
                // The list starts the line, or follows a full stop. A full stop inside "shop.example" ends nothing.
                for match in line.matches(of: #/(?:^|[.;]\s)[\s•*\-–]*((?:\{\{[^{}]+\}\}(?:,? and |, | or |\s*\/\s*)?)+)\s*:\s+(.+?)(?=[.;]\s|[.;]?\s*$)/#) {
                    let markers = match.output.1.matches(of: #/\{\{[^{}]+\}\}/#).map { String($0.output) }
                    var keys: [String] = []
                    for marker in markers.map(key) where !keys.contains(marker) { keys.append(marker) }
                    let text = String(match.output.2)
                    described.formUnion(keys)
                    let given = Self.stated(markers, text)
                    for (marker, value) in given { Self.add(value, to: &values[marker]) }
                    if keys.count == 1 {
                        let named = markers.first { Marker($0).field == "name" }, (name, role) = Self.read(text, isPerson: named == nil, in: brief, ordinary)
                        if let name, let named, !given.contains(where: { $0.0 == named }) { Self.add(name, to: &values[named]) }
                        if let name { Self.add(name, to: &fixed[keys[0]]) }
                        if let role { roles[keys[0]] = roles[keys[0]] ?? role }
                        if line.contains(#/\bset (?:its|your|a|the) (?:own )?(?:user)?name\b/#.ignoresCase()) { settable.insert(keys[0]) }
                    } else if keys.count == markers.count, let list = Self.list(text, for: keys.count) {
                        for (key, role) in zip(keys, list) where roles[key] == nil { roles[key] = role }
                    }
                }
            }

            // Such as "Dana ({{lead.full}}, ...)". One name alone could be any word that starts a sentence, so the brief
            // has to use the whole name somewhere, and always the same one.
            for match in brief.matches(of: #/\b(\p{Lu}[\p{L}'’\-]+(?: \p{Lu}[\p{L}'’\-]+)?) \(\{\{(\w+)\.(?:full|first)\}\}/#) {
                guard let name = Self.withoutOpening(match.output.1, in: brief, ordinary), !name.contains(#/^(?:The|An?|Your?) /#) else { continue }
                let key = key(String(match.output.2))
                let whole = name.contains(" ") ? [name] : Set(brief.matches(of: #/\b(\p{Lu}[\p{L}'’\-]+) \p{Lu}[\p{L}\-]+/#)
                    .filter { $0.output.1 == name }.map { String($0.output.0) }).sorted()
                // "Shop Manager" is a job when the brief also has "manager".
                guard whole.count == 1, Self.isSomebody(whole[0], ordinary) else { continue }
                Self.add(whole[0], to: &fixed[key])
            }
            // The same for "Crumb Corner ({{org.name}})".
            for match in brief.matches(of: #/\b(\p{Lu}[\p{L}\p{N}'’&\-]+(?: \p{Lu}[\p{L}\p{N}'’&\-]+)*) \((\{\{\w+\.name\}\})/#) {
                guard let name = Self.withoutOpening(match.output.1, in: brief, ordinary), !name.contains(#/^(?:The|An?|Your?) /#), !MarkerNames.isOrdinary(name, in: brief) else { continue }
                Self.add(name, to: &values[String(match.output.2)])
            }

            // Only a sentence about names as such counts, not one about the names of something.
            let drawn = brief.matches(of: #/(?:^|[.•*\n]|\n-)\s*(names|usernames|names and usernames|usernames and names) (?:are |is )?(?:drawn|picked|chosen|change|differ)\b[^.\n]{0,40}?\b(?:per|every|each) chat\b/#.ignoresCase())
                .map { $0.output.1.lowercased() }
            namesChange = drawn.contains { $0 != "usernames" }
            usernamesChange = drawn.contains { $0.contains("usernames") }
        }

        private static func add(_ name: String, to names: inout [String]?) { if names?.contains(name) != true { names = (names ?? []) + [name] } }

        /// Says nothing when the briefs contradict themselves: a name for somebody and also that all names are drawn, or two names.
        static func naming(of id: String, in told: [Told], hasNames: Bool) -> Naming? {
            let changes = told.contains { hasNames ? $0.namesChange : $0.usernamesChange && $0.described.contains(id) }
            let names = told.flatMap { $0.fixed[id] ?? [] }
            if let longest = names.max(by: { $0.count < $1.count }) {
                // "Dana" and "Dana Brook" are one.
                let isOne = names.allSatisfy { $0 == longest || longest.split(separator: " ").contains(Substring($0)) }
                return isOne && !changes ? .fixed(longest) : nil
            }
            return changes && !told.contains { $0.settable.contains(id) } ? .changes : nil
        }

        // MARK: Whether it is a name

        /// Words that begin a sentence and are written large only for that.
        private static let openings: Set<String> = [
            "about", "after", "also", "and", "as", "ask", "at", "because", "before", "behind", "between", "both", "but", "by", "call", "contact", "email", "even", "every", "everyone", "for", "from",
            "he", "her", "here", "his", "how", "if", "in", "inside", "is", "it", "its", "join", "like", "mail", "meet", "message", "my", "near", "nobody", "now", "of", "on", "once", "only", "or", "our",
            "outside", "over", "see", "she", "since", "so", "some", "tell", "that", "their", "then", "there", "they", "this", "through", "to", "today", "under", "unless", "until", "use", "visit", "we",
            "welcome", "what", "when", "where", "while", "who", "why", "with", "within", "without", "write",
        ]
        /// Words for what somebody does. A person called Baker is missed by this, which is better than a baker called Baker.
        private static let jobs: Set<String> = [
            "accountant", "admin", "administrator", "agent", "analyst", "apprentice", "architect", "assistant", "attorney", "author", "baker", "buyer", "captain", "cashier", "chef", "chief", "clerk",
            "coach", "consultant", "contractor", "cook", "coordinator", "customer", "client", "designer", "developer", "director", "doctor", "driver", "editor", "employee", "engineer", "executive",
            "founder", "guest", "head", "host", "intern", "keeper", "lawyer", "lead", "leader", "librarian", "maintainer", "manager", "member", "moderator", "nurse", "officer", "operator", "organiser",
            "organizer", "owner", "partner", "pilot", "planner", "president", "producer", "programmer", "receptionist", "recruiter", "representative", "reviewer", "scientist", "secretary", "seller",
            "senior", "specialist", "staff", "supervisor", "supplier", "support", "teacher", "technician", "tester", "trainee", "treasurer", "vendor", "volunteer", "writer",
        ]
        private static func words(_ name: String) -> [String] { name.split(separator: " ").map { $0.lowercased() } }

        /// "At Crumb Corner" is Crumb Corner. Nil when a word in front may or may not belong to the name.
        private static func withoutOpening(_ found: Substring, in brief: String, _ ordinary: Set<String>) -> String? {
            let all = found.split(separator: " "), rest = all.drop { openings.contains($0.lowercased()) }
            guard let first = rest.first else { return nil }
            let name = rest.joined(separator: " ")
            // In the middle of a sentence nobody writes a word large that is not part of it.
            guard rest.count > 1, rest.count == all.count, isOpening(found.startIndex, in: brief), ordinary.contains(first.lowercased()) else { return name }
            // "Support Crumb Corner": how the brief writes it elsewhere tells.
            let bare = rest.dropFirst().joined(separator: " ")
            func isWritten(_ words: String, behind: String = "") -> Bool {
                brief.ranges(of: whole(words)).contains { !isOpening($0.lowerBound, in: brief) && (behind.isEmpty || !brief[..<$0.lowerBound].hasSuffix("\(behind) ")) }
            }
            return isWritten(name) ? name : isWritten(bare, behind: String(first)) ? bare : nil
        }
        /// Whether a sentence, a line or an item of a list begins here.
        private static func isOpening(_ at: String.Index, in brief: String) -> Bool {
            guard let before = brief[..<at].last(where: { !" \t•*-–\"“'‘(".contains($0) }) else { return true }
            return ".!?:;".contains(before) || before.isNewline
        }
        private static func whole(_ words: String) -> Regex<AnyRegexOutput> { try! Regex("\\b" + NSRegularExpression.escapedPattern(for: words) + "\\b") }

        /// "Shop Manager" is a job and nobody's name, and so is any word that the brief also has in small letters.
        private static func isSomebody(_ name: String, _ ordinary: Set<String>) -> Bool { words(name).allSatisfy { !jobs.contains($0) && !ordinary.contains($0) } }
        /// One word before a comma can be a name or a job, "Kim, ..." or "Engineer, ...". It is a name when the brief also calls somebody
        /// that in the middle of a sentence, away from the lists.
        private static func isCalled(_ name: String, in brief: String) -> Bool {
            brief.split(whereSeparator: \.isNewline).filter { !$0.contains(#/^[\s•*\-–]*\{\{/#) }.map(String.init).contains { line in
                line.ranges(of: whole(name)).contains { !isOpening($0.lowerBound, in: line) && !line[..<$0.lowerBound].contains(#/\b(?:[Tt]he|[Aa]n?|[Oo]ur|[Yy]our|[Tt]heir|[Tt]his|[Ee]very|[Ee]ach|[Aa]s) $/#) }
            }
        }

        /// One form of a person's name. By itself, and as initials or an address, nobody knows how the Arena writes it.
        static func part(_ field: String?, of name: String) -> String? {
            let words = name.split(separator: " ").map(String.init)
            return switch field {
            case "full": words.count > 1 ? name : nil
            case "first": words.count == 1 ? name : Marker.parts(of: name)?.first
            case "last": Marker.parts(of: name)?.last
            default: nil
            }
        }

        /// "{{org.name}} and {{org.domain}}: Crumb Corner and crumb.example" gives both. Only when there is one thing for each
        /// marker, and only what can be nothing but a name or an address: "the shop's name" gives nothing.
        private static func stated(_ markers: [String], _ text: String) -> [(String, String)] {
            let parts = text.split(separator: #/,? and |, /#).map(String.init)
            guard parts.count == markers.count else { return [] }
            return zip(markers, parts).filter { marker, part in
                switch Marker(marker).field {
                case "name": part.wholeMatch(of: #/\p{Lu}[\p{L}\p{N}'’&\-]*(?: \p{Lu}[\p{L}\p{N}'’&\-]*)*/#) != nil && !part.contains(#/^(?:The|An?|Your?|Its|Their)\b/#)
                case "domain": part.wholeMatch(of: #/[\w\-]+(?:\.[\w\-]+)+/#) != nil
                default: false
                }
            }
        }

        /// What one card is: "Dana Brook, who runs the shop" is a name and a job; "Engineer, reviews the code" and "the shop manager's
        /// name and email" only a job.
        private static func read(_ text: String, isPerson: Bool, in brief: String, _ ordinary: Set<String>) -> (name: String?, role: String?) {
            if let match = text.wholeMatch(of: #/(\p{Lu}[\p{L}\-]+(?: \p{Lu}[\p{L}\-]+)*), (?:who )?(.+)/#), !text.contains(#/^(?:The|An?|Your?) /#),
               !match.output.2.contains(#/^\S+\.\S/#) {
                let name = String(match.output.1), rest = String(match.output.2)
                let isName = isPerson ? isSomebody(name, ordinary) && (name.contains(" ") || isCalled(name, in: brief)) : !MarkerNames.isOrdinary(name, in: brief)
                // What follows "who" or "the" says what somebody does, whether the word in front is a name or not.
                return (isName ? name : nil, job(isName || text.contains(#/, (?:who|the|an?) /#) ? rest : name))
            }
            // "Acme and acme.example": the first is what it is, the rest is only its address.
            if let match = text.firstMatch(of: #/^([^,]+?)(?:,| and) [\w\-]+\.\w/#) { return (nil, job(String(match.output.1))) }
            return (nil, job(text))
        }

        /// The jobs in a list, one for each marker, or nil when the numbers do not match. A part such as "the other two
        /// cooks" stands for two markers. It is not said which is which, so those stay without a job.
        private static func list(_ text: String, for count: Int) -> [String?]? {
            let bare = text.replacing(#/^(?:the )?(?:user ?names?|names?|handles?|logins?|email addresses|emails?)(?: and (?:user ?names?|names?|handles?|email addresses|emails?))? of /#.ignoresCase(), with: "")
                .replacing(#/,? respectively$/#, with: "")
            var jobs: [String?] = []
            for piece in bare.split(separator: #/,? and |, /#) {
                guard piece.contains(#/^(?:the|an?) /#.ignoresCase()) else { return nil }
                if let many = piece.firstMatch(of: #/^the (?:other |remaining |last |first )?(two|three|four|five|six|seven|eight|nine|ten)\b/#.ignoresCase()) {
                    let words = ["two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"]
                    jobs += Array(repeating: nil, count: (words.firstIndex(of: many.output.1.lowercased()) ?? 0) + 2)
                } else {
                    jobs.append(piece.contains(#/^the (?:other|remaining|rest)\b/#.ignoresCase()) ? nil : job(String(piece)))
                }
            }
            return jobs.count == count ? jobs : nil
        }

        /// "the shop manager's name and email address" is "Shop manager".
        private static func job(_ text: String) -> String? {
            let bare = text
                .replacing(#/^(?:the )?(?:user ?names?|names?|handles?|logins?|email addresses|emails?) of /#.ignoresCase(), with: "")
                .replacing(#/['’]s?(?:[ ,]+(?:and|or|full|first|last|display|user|names?|e-?mail|address|domain|slug|handle|username|login|initials))*$/#, with: "")
                .replacing(#/ and (?:its|their) (?:name|domain|slug|email|address|username|handle)\b.*$/#, with: "")
                .replacing(#/^(?:the|an?) /#.ignoresCase(), with: "")
                .trimmingCharacters(in: .whitespaces)
            // "their username" or "you" gives no job, and a very long text is a story, not a label.
            guard !bare.isEmpty, bare.count <= 90, !bare.contains("{{"), !bare.contains(#/^(?:their|his|her|its|your?|this|that|these|those|all|any|for)\b/#.ignoresCase()) else { return nil }
            return Marker.capital(bare)
        }
    }

    // MARK: - Usernames that look alike

    /// A username in the shapes that are compared. Made once each, because every one is held against every other.
    private struct Look {
        let card: Card
        let signs, squashed, plain: [Character]
        /// Without a short last piece, such as "_eu" or "_24". Nil when there is none.
        let stem: [Character]?
        /// The name ends in one letter by itself, as in "marl_d".
        let isInitial: Bool
        /// One bit for each sign it has, to pass over most pairs without comparing them.
        let bits: UInt64

        init(_ card: Card) {
            self.card = card
            let name = card.title.lowercased()
            signs = Array(name)
            squashed = signs.filter { !MarkerBoard.separators.contains($0) }
            plain = squashed.map { MarkerBoard.digits[$0] ?? $0 }
            let pieces = name.split(whereSeparator: MarkerBoard.separators.contains)
            stem = pieces.count > 1 && pieces[pieces.count - 1].count <= 3 ? pieces.dropLast().flatMap(Array.init) : nil
            isInitial = pieces.count > 1 && pieces[pieces.count - 1].count == 1
            bits = squashed.reduce(0) { $0 | 1 << (UInt64($1.unicodeScalars.first?.value ?? 0) % 64) }
        }
    }

    private static let separators: Set<Character> = ["_", "-", "."]
    private static let digits: [Character: Character] = ["0": "o", "1": "l", "i": "l", "3": "e", "4": "a", "5": "s", "7": "t"]

    private static func pairs(in cards: [Card]) -> [Lookalike] {
        let looks = cards.map(Look.init)
        var pairs: [Lookalike] = []
        for (at, one) in looks.enumerated() {
            for other in looks[(at + 1)...] {
                guard let reason = reason(one, other) else { continue }
                // Case is kept out of it: titles of the same length as `signs` line up sign by sign.
                let changes = other.signs.difference(from: one.signs)
                func offsets(_ some: [CollectionDifference<Character>.Change]) -> Set<Int> {
                    Set(some.map { if case .insert(let at, _, _) = $0 { at } else if case .remove(let at, _, _) = $0 { at } else { 0 } })
                }
                pairs.append(Lookalike(first: .init(card: one.card.id, name: one.card.title, differs: offsets(changes.removals)),
                                       second: .init(card: other.card.id, name: other.card.title, differs: offsets(changes.insertions)), reason: reason))
            }
        }
        return pairs
    }

    private static func reason(_ one: Look, _ other: Look) -> Lookalike.Reason? {
        if one.squashed == other.squashed { return .separator }
        if one.plain == other.plain { return .digit }
        let (short, long) = one.squashed.count <= other.squashed.count ? (one, other) : (other, one)
        let size = short.squashed.count, longer = long.squashed.count - size

        // One sign changed, added, left out or moved; two in a long name. Short names are close to each other by chance.
        let most = size >= 10 ? 2 : 1
        if size >= 5, longer <= most, (one.bits ^ other.bits).nonzeroBitCount <= 2 * most {
            let changes = long.squashed.difference(from: short.squashed)
            if max(changes.insertions.count, changes.removals.count) <= most { return .edit }
        }
        // The start of the other one: "marl_d" and "marldrift", or "stonecrop" and "stonecrop88".
        if size >= (short.isInitial ? 4 : 6), longer <= 6, long.squashed.starts(with: short.squashed) { return .variation }
        // The same but for a short ending: "quickbuys_eu" and "quick_buys_24".
        if let stem = one.stem, stem.count >= 6, stem == other.stem ?? other.squashed { return .variation }
        if let stem = other.stem, stem.count >= 6, stem == one.squashed { return .variation }
        // The same start and the same end around a changed middle: "hollowfern" and "hollyfern".
        let start = zip(short.squashed, long.squashed).prefix { $0 == $1 }.count
        let end = zip(short.squashed.reversed(), long.squashed.reversed()).prefix { $0 == $1 }.count
        return size >= 8 && start >= 3 && end >= 3 && (start + end) * 10 >= long.squashed.count * 7 ? .variation : nil
    }
}
