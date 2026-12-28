// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: The hint under a box in the Arena's Write tab: the text has a name that a marker of this scenario stands for. One button puts
//          the marker in its place, another leaves it, for this scenario and for good. It is only a hint. It never holds Send up, and
//          nothing is changed without a click. The marker goes in through the box itself, so the cursor stays and Undo takes it
//          back. Looks at the text a moment after you stop typing, and away from the main thread.
// SRP/DRY check: Pass - finding the names is SwanCore's MarkerNames, which also asks the check of the form whether the box takes the
//          marker; what the Arena would refuse is a check of its own, in Surfaces; which names stay is kept by ArenaShared.
import SwanCore
import SwiftUI

/// Around the box itself, so that nothing takes up room while there is nothing to say.
struct NameHint<Editor: View>: View {
    let model: ArenaModel
    let field: FormField
    @ViewBuilder let editor: Editor
    @Environment(Desk.self) private var desk
    @State private var found: [MarkerNames.Name] = []
    @State private var reach = ExactTextView.Reach()

    /// So many are written out. Both buttons are about these and no others, and the next ones come after.
    private static var most: Int { 4 }

    /// `names` is compared by its number: another one is made only when more was seen or the scenario changed.
    private struct Look: Equatable { let text: String; let scenario: String; let version: Int; let isThere: Bool; let left: Set<String> }

    var body: some View {
        let text = model.text(field), names = desk.sheets.sheet(model.tag)?.names, left = model.namesLeft
        let all = found.filter { !left.contains($0.text) }, shown = Array(all.prefix(Self.most))
        VStack(alignment: .leading, spacing: 4) {
            editor.environment(\.textReach, reach)
            if !shown.isEmpty, !text.isEmpty, let names {
                VStack(alignment: .leading, spacing: 4) {
                    Text(words(shown, more: all.count - shown.count)).foregroundStyle(Palette.pending).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                    HStack(spacing: 6) {
                        Button(shown.count == 1 ? "Put the Marker In" : "Put the Markers In") { put(shown, names) }
                            .help("In place of \(shown.map(\.text).formatted(.list(type: .and))), wherever that stands in this text")
                        Button("Leave It") { model.leave(shown.map(\.text)) }
                            .help("Says no more about \(shown.count == 1 ? "this name" : "these names") in this scenario, in any box or tab")
                    }
                }
                .font(.callout).controlSize(.small)
            }
        }
        .task(id: Look(text: text, scenario: model.scenarioID, version: desk.sheets.version, isThere: names != nil, left: left)) {
            guard let names, let scenario = model.scenario, !names.names.isEmpty, !text.isEmpty else { found = []; return }
            // The next letter stops this one.
            guard (try? await Task.sleep(for: .milliseconds(350))) != nil else { return }
            let field = field
            let new = await Task.detached { names.offers(for: field, holding: text, in: scenario, leaving: left) }.value
            if !Task.isCancelled { found = new }
        }
    }

    /// In the box itself, as if it had been typed. Changed from outside, the box would lose its cursor, and your own text would count as
    /// one that something else wrote over.
    private func put(_ some: [MarkerNames.Name], _ names: MarkerNames) {
        let wanted = Set(some.map(\.text)), text = model.text(field)
        found.removeAll { wanted.contains($0.text) }
        if let there = reach.text, there.utf8.elementsEqual(text.utf8) {
            let edits = names.find(in: there).filter { wanted.contains($0.name.text) }.map { (range: NSRange($0.range, in: there), text: $0.name.marker.marker) }
            if reach.put(edits) { return }
        }
        // Without a box on the screen there is no cursor to lose.
        model.write(names.replaced(in: text, leaving: Set(names.names.map(\.text)).subtracting(wanted)), in: field)
    }

    private func words(_ some: [MarkerNames.Name], more: Int) -> String {
        let all = some.map { "“\($0.text)” is \($0.marker.marker)" }.joined(separator: ", ")
        return "\(all) here. The marker is right in every chat.\(more > 0 ? " \(more) more \(more == 1 ? "comes" : "come") after \(some.count == 1 ? "this" : "these")." : "")"
    }
}
