// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: The hint under a box in the Arena's Write tab: the text has a name that a marker of this scenario stands for. One button puts
//          the marker in its place, another leaves it. It is only a hint. It never holds Send up, and nothing is changed without a
//          click. Looks at the text a moment after you stop typing, and away from the main thread.
// SRP/DRY check: Pass - finding the names is SwanCore's MarkerNames; what the Arena would refuse is a check of its own, in Surfaces.
import SwanCore
import SwiftUI

/// Around the box itself, so that nothing takes up room while there is nothing to say.
struct NameHint<Editor: View>: View {
    let model: ArenaModel
    let field: FormField
    @ViewBuilder let editor: Editor
    @Environment(Desk.self) private var desk
    @State private var found: [MarkerNames.Name] = []

    /// `names` is compared by its number: another one is made only when more was seen or the scenario changed.
    private struct Look: Equatable { let text: String; let scenario: String; let version: Int; let isThere: Bool }

    var body: some View {
        let text = model.text(field), names = desk.sheets.sheet(model.tag)?.names, left = model.namesLeft(in: field), shown = found.filter { !left.contains($0.text) }
        VStack(alignment: .leading, spacing: 4) {
            editor
            if !shown.isEmpty, !text.isEmpty, let names {
                VStack(alignment: .leading, spacing: 4) {
                    Text(words(shown)).foregroundStyle(Palette.pending).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                    HStack(spacing: 6) {
                        Button(shown.count == 1 ? "Put the Marker In" : "Put the Markers In") {
                            model.replace(names.replaced(in: model.text(field), leaving: left), in: field)
                            found = []
                        }
                        .help("In place of \(shown.map(\.text).formatted(.list(type: .and))), wherever that stands in this text")
                        Button("Leave It") { model.leave(shown.map(\.text), in: field) }.help("Says no more about \(shown.count == 1 ? "this name" : "these names") in this text")
                    }
                }
                .font(.callout).controlSize(.small)
            }
        }
        .task(id: Look(text: text, scenario: model.scenarioID, version: desk.sheets.version, isThere: names != nil)) {
            guard field.kind == nil, let names, !names.names.isEmpty, !text.isEmpty else {
                found = []
                if text.isEmpty { model.leave([], in: field) }   // the next text is another one
                return
            }
            // The next letter stops this one.
            guard (try? await Task.sleep(for: .milliseconds(350))) != nil else { return }
            let new = await Task.detached { names.find(in: text).reduce(into: [MarkerNames.Name]()) { if !$0.contains($1.name) { $0.append($1.name) } } }.value
            if !Task.isCancelled { found = new }
        }
    }

    private func words(_ some: [MarkerNames.Name]) -> String {
        let first = some.prefix(4).map { "“\($0.text)” is \($0.marker.marker)" }.joined(separator: ", "), more = some.count - 4
        return "\(first)\(more > 0 ? ", and \(more) more" : "") here. The marker is right in every chat."
    }
}
