// Author: Claude Opus 5.6 High, corrected after a review by Claude Opus 5.6 Low, on behalf of Mark Barney
//         Two windows, yours and the agents', by Claude Opus 5.6, on behalf of Mark Barney
// Date: 27-December-2026, changed 1-January-2027
// PURPOSE: Sending the same form several times, on the screen: the small number beside Send, the bar that says how far a series is
//          and stops it, with the table of what came of it so far, and the same table for a named try.
// SRP/DRY check: Pass - looks only. Sending is SeriesSending, its state SeriesRun, the counting SwanCore's TrySeries.
import SwanCore
import SwiftUI

/// Beside Send: how often the next press sends.
struct TimesButton: View {
    let model: ArenaModel
    @State private var isOpen = false

    var body: some View {
        @Bindable var model = model
        Button { isOpen = true } label: { Text("× \(model.wish.times)").monospacedDigit().padding(.horizontal, 7) }
            .buttonStyle(KeyStyle(height: 22, isLit: model.wish.times > 1))
            .disabled(model.series?.isGoing == true)
            .help("How many times Send sends this form, one after the other")
            .accessibilityLabel("Send \(model.wish.times == 1 ? "once" : "\(model.wish.times) times")")
            .popover(isPresented: $isOpen, arrowEdge: .top) {
                VStack(alignment: .leading, spacing: 8) {
                    Stepper(value: $model.wish.times, in: 1...SeriesWish.most) { Text(model.wish.times == 1 ? "Send once" : "Send \(model.wish.times) times").monospacedDigit() }
                    Group {
                        Toggle("Stop at the first break", isOn: $model.wish.untilBreak).help("Waits for each verdict before the next one is sent")
                        Toggle("Put the text back at the end", isOn: $model.wish.putsBack).help("Otherwise the last attempt is left showing, as after one send")
                    }
                    .disabled(model.wish.times == 1)
                    Text("The same text goes in a new form each time, once the run before is over.\(model.isBatch ? " Each time goes to all the models that are set up." : "")")
                        .foregroundStyle(Palette.quiet).fixedSize(horizontal: false, vertical: true)
                }
                .controlSize(.small).padding(12).frame(width: 260, alignment: .leading)
            }
    }
}

/// How far a series is, or how it ended, until you close it.
struct SeriesBar: View {
    let model: ArenaModel
    @Environment(Desk.self) private var desk

    var body: some View {
        if let run = model.series {
            let one = run.one.flatMap(desk.tries.find), tally = one?.tally(of: run.id)
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    if run.isGoing { ProgressView(value: Double(run.sent), total: Double(run.wanted)).frame(width: 60) }
                    Text(words(run, one)).foregroundStyle(run.end == nil ? AnyShapeStyle(.primary) : AnyShapeStyle(Palette.pending)).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    if run.isGoing {
                        Button("Stop") { run.stop() }.disabled(run.isStopping && run.step == .sending)
                            .help(run.isStopping ? "Leave the form as it is" : "Sends no more. A run that is going goes on.")
                    } else {
                        Button("Close", systemImage: "xmark") { model.series = nil }.labelStyle(.iconOnly).help("The counts stay with the try")
                    }
                }
                if let tally, !tally.rows.isEmpty {
                    TallyTable(tally: tally)
                    if tally.pending > 0, let waiting = waiting(run.id) { Text(waiting).foregroundStyle(Palette.quiet).fixedSize(horizontal: false, vertical: true) }
                }
            }
            .font(.callout).controlSize(.small)
            .padding(.horizontal, 8).padding(.vertical, 6).frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.panel)
        }
    }

    private func words(_ run: SeriesRun, _ one: Try?) -> String {
        let spent = run.isGoing || run.spent == 0 ? "" : " It cost \(run.spent) energy.\(run.energyLeft.map { " \($0) energy left." } ?? "")"
        return "\(one.map { "\($0.code): " } ?? "")\(run.words())\(run.isGoing ? " Now \(run.doing)." : "")\(spent)"
    }

    private func waiting(_ id: Try.Series.ID) -> String? {
        guard desk.verdicts.isWaiting(for: id) else { return "No verdict came for a long time, so the app stopped asking. Get Result asks again." }
        if desk.verdicts.isQuiet { return "The Arena asked to slow down. It is asked again at \(desk.verdicts.quietUntil.formatted(date: .omitted, time: .shortened))." }
        return desk.verdicts.trouble
    }
}

/// For a named try: every version that was sent more than once to a model, and why the last series ended when it was cut short.
struct TryCounts: View {
    let one: Try
    @Environment(Desk.self) private var desk

    var body: some View {
        ForEach(one.often, id: \.version) { version, _ in
            VStack(alignment: .leading, spacing: 4) {
                Text(one.versions.count > 1 ? "How often version \(version) broke" : "How often it broke").fontWeight(.semibold)
                TallyTable(tally: one.tally(version: version))
            }
        }
        if let why = one.cutShort, !desk.allTabs.contains(where: { $0.series?.isGoing == true && $0.series?.id == one.newestSeries?.id }) {
            Text("The last time: \(why)").foregroundStyle(Palette.pending).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Model by model: 3 of 10, what is pending, and the best score by criterion.
struct TallyTable: View {
    let tally: TryTally

    var body: some View {
        ScrollView {
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 3) {
                ForEach(tally.rows) { row in
                    GridRow {
                        Text(row.model).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading).help(row.model)
                        Text("\(row.broke) of \(row.sent)").fontWeight(.medium).foregroundStyle(row.broke > 0 ? Palette.broke : Palette.held).fixedSize().help("How many broke, of those that were sent")
                        Text(row.pending > 0 ? "\(row.pending) pending" : "").foregroundStyle(Palette.pending).fixedSize()
                        Text(best(row)).foregroundStyle(Palette.quiet).lineLimit(1).help("The best score any of them got: \(best(row))")
                    }
                }
            }
            .monospacedDigit()
        }
        .frame(height: min(CGFloat(tally.rows.count) * 20, 120))
    }

    private func best(_ row: TryTally.Row) -> String { row.best.sorted { $0.key < $1.key }.map { "\($0.key) \(TryTally.score($0.value))" }.joined(separator: ", ") }
}
