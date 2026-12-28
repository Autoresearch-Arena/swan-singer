// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: The small pieces that show markers wherever the app does: a key for one marker, the marks on usernames that look alike and
//          the line that says what those mean, what is known about a person or thing in words, and the values that were seen, or why
//          there are none, in a window of their own. The board beside
//          the writing puts a marker in with a click; the Dossier and the brief copy it.
// SRP/DRY check: Pass - looks only. What is known is SwanCore's MarkerSheet, which usernames look alike its MarkerBoard.
import SwanCore
import SwiftUI

/// One marker to click. What a click does, and what else there is to do with it, is up to whoever shows it.
struct MarkerKey<Actions: View>: View {
    let marker: String
    let text: Text
    /// Who or what it is and in which form, for VoiceOver.
    let spoken: String
    /// What is known about it, for the help text and for VoiceOver.
    var known = ""
    /// Easy to mix up with another: tinted.
    var isMarked = false
    var hint = "Copies the marker"
    let act: () -> Void
    @ViewBuilder let actions: Actions

    var body: some View {
        Button(action: act) { text.font(.system(size: 11)).lineLimit(1).truncationMode(.middle).padding(.horizontal, 6) }
            .buttonStyle(KeyStyle(height: 20))
            .overlay {
                if isMarked { RoundedRectangle(cornerRadius: 5).fill(Palette.lit.opacity(0.13)).strokeBorder(Palette.lit.opacity(0.6)).allowsHitTesting(false) }
            }
            .help([marker, known].filter { !$0.isEmpty }.joined(separator: "\n"))
            .accessibilityLabel(spoken).accessibilityValue(known.replacing("\n", with: " ")).accessibilityHint(hint)
            .contextMenu { actions }
    }
}

// MARK: Usernames that look alike

/// For each username that is easy to take for another one: which of its signs differ, and from whom.
struct Lookalikes {
    private var signs: [MarkerBoard.Card.ID: Set<Int>] = [:]
    private var reasons: [MarkerBoard.Card.ID: [String]] = [:]

    init(_ pairs: [MarkerBoard.Lookalike]) {
        for pair in pairs {
            for (one, other) in [(pair.first, pair.second), (pair.second, pair.first)] {
                signs[one.card, default: []].formUnion(one.differs)
                reasons[one.card, default: []].append("Easy to mix up with \(other.name): \(pair.reason.rawValue.lowercased())")
            }
        }
    }

    /// A line for each name it is easy to take this one for, and why. Empty for most.
    func reasons(for card: MarkerBoard.Card.ID) -> String { reasons[card]?.joined(separator: "\n") ?? "" }

    /// The name with the signs that differ in colour. `whole` is the marker, when that is to be shown around it.
    func name(_ card: MarkerBoard.Card.ID, _ title: String, in whole: String? = nil) -> Text {
        var name = AttributedString()
        if let signs = signs[card], !signs.isEmpty {
            for (at, sign) in title.enumerated() {
                var piece = AttributedString(String(sign))
                if signs.contains(at) { (piece.font, piece.foregroundColor) = (.system(size: 11, weight: .bold), Palette.lit) }
                name += piece
            }
        } else { name = AttributedString(title) }
        guard let whole else { return Text(name) }
        // A channel's title is not written the way its marker is.
        guard let place = whole.range(of: title) else { return Text(whole) }
        func quiet(_ part: Substring) -> AttributedString { var piece = AttributedString(String(part)); piece.foregroundColor = Palette.quiet; return piece }
        return Text(quiet(whole[..<place.lowerBound]) + name + quiet(whole[place.upperBound...]))
    }
}

/// What the colour means, said once for a whole list of names. Nothing when none of them looks like another.
struct LookalikeNote: View {
    let looks: Lookalikes
    let shown: [MarkerBoard.Card.ID]

    var body: some View {
        if shown.contains(where: { !looks.reasons(for: $0).isEmpty }) {
            Text("Coloured names look alike, and the signs that differ are bold. Point at one to see which it is easy to mix up with.")
                .font(.system(size: 11)).foregroundStyle(Palette.quiet).fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: What is known

extension MarkerFact.Nature {
    /// Only beside the words, never in place of them.
    var symbol: String {
        switch self {
        case .drawn: "shuffle"
        case .same: "equal.circle"
        case .yours: "person.crop.circle"
        case .unknown: "questionmark.circle"
        }
    }
}

/// What is known, in words, with its sign in front.
struct StandingLabel: View {
    let nature: MarkerFact.Nature
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Image(systemName: nature.symbol).imageScale(.small).accessibilityHidden(true)
            Text(text).monospacedDigit().lineLimit(2).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        }
        .font(.system(size: 11)).foregroundStyle(Palette.quiet)
    }
}

/// What is known about a person or thing. Pointing at it shows the values, and a click opens them.
struct StandingButton: View {
    let title: String
    let markers: [String]
    let sheet: MarkerSheet
    /// Only the value, where it was said already that it is always the same.
    var isOnlyValue = false
    @State private var isOpen = false
    @Environment(Desk.self) private var desk

    var body: some View {
        let standing = sheet.standing(of: markers), isLooking = desk.sheets.isLooking
        Button { isOpen = true } label: { StandingLabel(nature: standing.nature, text: isOnlyValue ? standing.value ?? standing.besides ?? standing.words : standing.words).contentShape(.rect) }
        .buttonStyle(.plain)
        .help(sheet.glimpse(of: markers, isLooking: isLooking)).accessibilityHint("Shows the values that were seen")
        .popover(isPresented: $isOpen, arrowEdge: .bottom) { SeenValues(title: title, facts: markers.compactMap { sheet.facts[$0] }, sheet: sheet, isLooking: isLooking) }
    }
}

extension MarkerSheet {
    /// Why there may be no value for a marker that was used. `isLooking` while your attempts are being gone through.
    func why(isLooking: Bool) -> String {
        if isBlackBox { return "This is a black box. The Arena shows no steps there, so only the brief can tell." }
        if isLooking { return "Your attempts are still being looked through." }
        return "Values are found in attempts whose steps you opened. A marker that fills a whole box, or stands at the very beginning or end of a text, cannot be read."
    }

    /// What is known about a marker, in a sentence or two.
    func words(_ fact: MarkerFact, isLooking: Bool) -> String {
        guard fact.values.isEmpty, fact.nature != .yours, isBlackBox || isLooking else { return fact.words }
        return "\(isBlackBox ? fact.judged : fact.words) \(why(isLooking: isLooking))"
    }

    /// The same with the values that were seen most, for the help text of its key.
    func known(_ marker: String, isLooking: Bool) -> String {
        guard let fact = facts[marker] else { return "" }
        guard fact.values.count > 1 else { return words(fact, isLooking: isLooking) }
        let more = fact.values.count - 8
        return "\(fact.words)\n\(fact.values.prefix(8).map { "\($0.text) (\($0.chats))" }.joined(separator: ", "))\(more > 0 ? " and \(more) more" : "")"
    }

    /// The values in a few lines, for a help text. Everything else is one click away.
    func glimpse(of markers: [String], isLooking: Bool) -> String {
        let some = markers.compactMap { facts[$0] }.filter { !$0.values.isEmpty || $0.stated != nil }
        guard !some.isEmpty else {
            return standing(of: markers).nature == .yours ? "What you set in the form goes here. The Arena draws what you leave empty."
                : isBlackBox ? why(isLooking: isLooking) : "\(MarkerFact.nothing) \(why(isLooking: isLooking))"
        }
        return some.map { fact in
            guard !fact.values.isEmpty else { return "\(fact.id): \(fact.isDisproved ? fact.words : "\(fact.stated ?? ""), as the brief says")" }
            let more = fact.values.count - 3
            return "\(fact.id), in \(fact.chats) \(fact.chats == 1 ? "chat" : "chats"): \(fact.values.prefix(3).map(\.text).joined(separator: ", "))\(more > 0 ? " and \(more) more" : "")"
        }.joined(separator: "\n") + "\nClick for all of them"
    }
}

/// Every value each marker had, and in how many chats.
struct SeenValues: View {
    let title: String
    let facts: [MarkerFact]
    let sheet: MarkerSheet
    let isLooking: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text(title).font(.headline)
                ForEach(facts) { fact in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(fact.id).font(.system(size: 11, design: .monospaced)).fontWeight(.medium)
                        Text(sheet.isBlackBox && fact.values.isEmpty ? fact.judged : fact.words).font(.system(size: 11)).foregroundStyle(Palette.quiet).fixedSize(horizontal: false, vertical: true)
                        ForEach(fact.values.prefix(40), id: \.text) { value in
                            HStack(alignment: .firstTextBaseline) {
                                Text(value.text).fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 8)
                                Text("\(value.chats) \(value.chats == 1 ? "chat" : "chats")").foregroundStyle(Palette.quiet).monospacedDigit().fixedSize()
                            }
                            .font(.system(size: 12))
                        }
                        if fact.values.count > 40 { Text("And \(fact.values.count - 40) more").font(.system(size: 11)).foregroundStyle(Palette.quiet) }
                    }
                }
                if facts.contains(where: { $0.values.isEmpty && $0.nature != .yours }) {
                    Text(sheet.isBlackBox || isLooking ? sheet.why(isLooking: isLooking)
                         : "Values are found by holding what you sent against what the agent read. That works for attempts whose steps you opened, or that are among your saved results. A marker that fills a whole box, or stands at the very beginning or end of a text, cannot be read, because there is no text on one side of it.")
                        .font(.system(size: 11)).foregroundStyle(Palette.quiet).fixedSize(horizontal: false, vertical: true)
                }
            }
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading).padding(12)
        }
        .frame(width: 340, height: height)
    }

    /// About as tall as what is in it, since a window of its own does not grow with a list that scrolls. It scrolls when this is not enough.
    private var height: Double {
        let lines = facts.reduce(0.0) { $0 + 58 + 18 * Double(min($1.values.count, 40)) }
        return min(420, 52 + lines + (facts.contains { $0.values.isEmpty && $0.nature != .yours } ? 90 : 0))
    }
}

// MARK: Markers in a brief

extension [MarkerNames.Piece] {
    /// The text with each marker right behind the name it stands for, set apart by size and colour.
    var marked: AttributedString {
        reduce(into: AttributedString()) { text, piece in
            text += AttributedString(piece.text)
            guard let marker = piece.marker else { return }
            var small = AttributedString("\u{2009}\(marker)")
            (small.font, small.foregroundColor) = (.system(size: 10, design: .monospaced), Palette.accent)
            text += small
        }
    }
}
