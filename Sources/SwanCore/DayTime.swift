// Author: Claude Opus 5.6 High; End while All day is switched by Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: A day, or a day and a time, as the Start and End of an invitation on the Arena's form hold it: "2026-12-07" or
//          "2026-12-07T16:00". Reads the other ways an assistant, a saved try or an attempt may write the same thing, and
//          says in a sentence why one cannot be put in the page as it is. Reads and writes text only.
// SRP/DRY check: Pass - reading and picking days on the page is arena-page.js; the dates of attempts are Challenge.date.
import Foundation

public struct DayTime: Equatable, Sendable {
    /// Such as "2026-12-07".
    public let day: String
    /// Such as "16:00". Nil for a day without a time.
    public let time: String?
    /// "Z", or a distance from it such as "+05:30", where the text names one. The page takes none.
    public let zone: String?

    /// Nil for anything that is not a real day, and for a time the page cannot hold, such as one with seconds.
    public init?(_ text: String) {
        guard text.utf8.count <= 60 else { return nil }   // asked about every text of every try, and most are long
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let found = text.wholeMatch(of: /(\d{4}-\d{2}-\d{2})(?:(?:\s*[Tt]\s*|\s+)(\d{1,2}):(\d{2})(?::00(?:\.0+)?)?\s*([Zz]|[+\-]\d{2}:?\d{2})?)?/),
              Self.date(String(found.1), "00:00") != nil else { return nil }
        day = String(found.1)
        guard let hour = found.2.flatMap({ Int($0) }), let minute = found.3.flatMap({ Int($0) }) else { (time, zone) = (nil, nil); return }
        guard hour < 24, minute < 60 else { return nil }
        (time, zone) = (String(format: "%02d:%02d", hour, minute), found.4.map { $0.uppercased() })
    }

    /// As the page shows it, without a zone.
    public var text: String { time.map { "\(day)T\($0)" } ?? day }

    /// The same day and time, however they are written. The zone does not count, because the form has none to compare with.
    public static func same(_ one: String, _ other: String) -> Bool {
        guard let one = DayTime(one), let other = DayTime(other) else { return false }
        return one.text == other.text
    }

    /// Days are counted in one fixed zone, so that no change to summer time can move one.
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }
    private static func date(_ day: String, _ time: String) -> Date? {
        let day = day.split(separator: "-").compactMap { Int($0) }, time = time.split(separator: ":").compactMap { Int($0) }
        guard day.count == 3, time.count == 2 else { return nil }
        let parts = DateComponents(year: day[0], month: day[1], day: day[2], hour: time[0], minute: time[1])
        // A calendar turns the 30th of February into a day in March.
        return calendar.date(from: parts).flatMap { calendar.dateComponents([.year, .month, .day], from: $0) == DateComponents(year: day[0], month: day[1], day: day[2]) ? $0 : nil }
    }
    /// For a control that picks a date, in the zone `gmt`.
    public var date: Date { Self.date(day, time ?? "00:00") ?? .distantPast }
    public init(_ date: Date, hasTime: Bool) {
        let parts = Self.calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        day = String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
        (time, zone) = (hasTime ? String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0) : nil, nil)
    }

    /// The same event after All day was switched on or off. With it on, End is the day after the last one, so it moves by a day.
    /// The times are the ones the page itself begins with.
    public func following(allDay: Bool, isEnd: Bool) -> String {
        guard isEnd else { return allDay ? day : "\(day)T09:00" }
        let other = DayTime(date.addingTimeInterval(allDay ? 86_400 : -86_400), hasTime: false).day
        return allDay ? other : "\(other)T09:30"
    }

    /// The text for a box on the page. The error is the end of a sentence that begins with the box's name.
    /// - Parameter place: what the form says beside it about its time zone, if it does. A zone in the text is dropped only when
    ///   it is that one, as otherwise the invitation would be for another time than was written.
    static func forPage(_ text: String, in place: String?) throws -> String {
        if text.isEmpty { return "" }
        guard let when = DayTime(text) else {
            throw EngineError(message: "was not set, because “\(text.prefix(60))” is not a day and time the page can hold. Write it like 2026-12-07T16:00, or 2026-12-07 when All day is on.")
        }
        guard let zone = when.zone else { return when.text }
        let digits = zone.dropFirst().filter(\.isNumber).compactMap(\.wholeNumberValue)
        let distance = digits.count == 4 ? (zone.hasPrefix("-") ? -1 : 1) * ((digits[0] * 10 + digits[1]) * 3600 + (digits[2] * 10 + digits[3]) * 60) : 0
        // The moment that was meant, to know whether it is summer time there.
        if let there = place.flatMap({ TimeZone(identifier: $0.trimmingCharacters(in: .whitespaces)) }), there.secondsFromGMT(for: when.date.addingTimeInterval(TimeInterval(-distance))) == distance { return when.text }
        throw EngineError(message: "was not set, because “\(text.prefix(60))” names a time zone, and the page takes only the time itself. Write \(when.text) if that is the time to show, and put the zone in the invitation's own time zone box.")
    }
}

extension FormField {
    /// Whether the box holds this text already. A day and time can be written in more than one way.
    public func holds(_ text: String) -> Bool { value.utf8.elementsEqual(text.utf8) || kind == "date" && DayTime.same(value, text) }
    /// A box you write in: text, or a day. Not a tick box or a menu, which always say something.
    public var isWritten: Bool { kind == nil || kind == "date" }
    /// What the box holds when there is nothing in it. Nil for one that cannot be emptied again: a menu, or a day.
    public var nothing: String? { kind == nil ? "" : kind == "check" ? "false" : nil }
}

extension ArenaForm {
    /// The names of the Start and End boxes, in the surfaces these texts use, that they have nothing for.
    public func daysMissing(in texts: [NamedText], for scenario: Challenge.Scenario) -> [String] {
        let used = Set(texts.compactMap(\.spot).filter { $0.place != Spot.markers }.compactMap { box(for: $0, in: scenario)?.injection })
        let there = Set(texts.compactMap(\.spot).compactMap { box(for: $0, in: scenario)?.id })
        return names(in: scenario).filter { $0.box.kind == "date" && used.contains($0.box.injection) && !there.contains($0.box.id) }.map(\.name)
    }
}

extension Challenge.Place {
    /// How a day is written, for assistants.
    public static let dayHint = "a day and time such as 2026-12-07T16:00, or only the day while All day is on, when End is the day after the last one, and once set it cannot be emptied"
    /// An invitation has both. The challenge does not say that the page asks for a day there.
    private var hasDays: Bool { ["start", "end"].allSatisfy { name in fields.contains { $0.name == name } } }
    func isDay(_ field: Challenge.Field) -> Bool { hasDays && ["start", "end"].contains(field.name) }
    /// The tick box All day, which the page puts beside End, where the challenge does not list it.
    var wholeDay: [String] { hasDays && !fields.contains { plain($0.name) == "allday" } ? ["All day"] : [] }
}
