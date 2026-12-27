// Author: Claude Opus 5.6 High
// Date: 27-December-2026
// PURPOSE: The control under Write for the Start or End of an invitation: a day, and its time unless All day is on. It writes
//          the text that the page's box holds, such as 2026-12-07T16:00. A text it cannot show stays a text, with a hint.
// SRP/DRY check: Pass - reading and writing such a text is SwanCore's DayTime; the other kinds of box are ArenaWrite.
import SwanCore
import SwiftUI

struct DayField: View {
    let field: FormField
    let isAllDay: Bool
    /// There is a text of yours here that is not on the page yet.
    let changed: Bool
    @Binding var text: String

    var body: some View {
        let when = DayTime(text)
        VStack(alignment: .leading, spacing: 3) {
            if text.isEmpty {
                Button("Pick a Day") {
                    // Tomorrow where you are, although days are counted in one fixed zone.
                    let day = DayTime(Date.now.addingTimeInterval(TimeInterval(TimeZone.current.secondsFromGMT() + 86_400)), hasTime: false).day
                    text = isAllDay ? day : "\(day)T09:00"
                }
            } else if let when, when.zone == nil {
                HStack(spacing: 6) {
                    DatePicker(field.label, selection: Binding { when.date } set: { text = DayTime($0, hasTime: !isAllDay).text },
                               displayedComponents: isAllDay ? .date : [.date, .hourAndMinute])
                        .labelsHidden().fixedSize()
                        // As the page writes it, whatever this Mac's own zone does with summer time.
                        .environment(\.timeZone, .gmt).environment(\.calendar, Self.calendar)
                    // The page has no way back to an empty box, but what is only here can be let go of.
                    if changed { Button("Undo", systemImage: "arrow.uturn.backward") { text = field.value }.labelStyle(.iconOnly).help("Back to what the page has") }
                }
            } else {
                GrowingBox(text: $text, singleLine: true, least: 32, name: nil)
                    .background(Color(nsColor: .textBackgroundColor), in: .rect(cornerRadius: 6))
                    .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(Palette.line) }
                Text("Write it like 2026-12-07T16:00\(isAllDay ? ", or 2026-12-07 for All day" : ""), without a time zone.").font(.caption).foregroundStyle(Palette.pending)
            }
            if isAllDay, field.key.hasSuffix("-end") { Text("With All day on, this is the day after the last one.").font(.caption).foregroundStyle(Palette.quiet) }
        }
        // Your own text follows All day. What only the page holds is left to the page, which changes it by itself.
        .onChange(of: isAllDay) { _, now in
            guard changed, let when = DayTime(text), when.zone == nil, (when.time == nil) != now else { return }
            text = now ? when.day : "\(when.day)T09:00"
        }
    }

    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()
}
