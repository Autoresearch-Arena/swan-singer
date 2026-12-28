// Author: Claude Opus 5.6 High; boxes that take files, for the Library, by Low; how often to send by Claude Opus 5.6 High, on behalf of
//         Mark Barney
//         Chat pages of every kind by Claude Opus 5.6 Low, on behalf of Mark Barney (28-December-2026)
// Date: 28-December-2026
// PURPOSE: The Arena's Write tab: the goal, the boxes of the page's form to write in here, and the model drawer. Put in
//          Page fills the form, and Send presses the page's own Send.
// SRP/DRY check: Pass - drafts and filling are ArenaModel; the drawer is ArenaDrawer; the strip is PastPicker, the models and Send are
//          Sending, several times in a row is SeriesView, the site is SiteView, names that a marker stands for are NameHint.
import SwanCore
import SwiftUI

struct WriteView: View {
    let model: ArenaModel

    var body: some View {
        VStack(spacing: 0) {
            if let scenario = model.scenario { GoalLine(goal: scenario.goal).id(scenario.id) }
            WriteButtons(model: model)
            TryBar(model: model)
            FollowUpBar(model: model)
            ModelsBar(model: model)
            SiteBar(model: model)
            PastStrip(screen: .arena)
            if model.pageMatches, !model.replacedHere.isEmpty { ReplacedBar(model: model) }
            KeptTextBar(model: model)
            Palette.line.frame(height: 1)
            // The room is measured, so in a low window the drawer gives way before the boxes disappear.
            GeometryReader { space in
                VStack(spacing: 0) {
                    Group {
                        if let form = model.form, model.pageMatches {
                            FormBoxes(model: model, form: form)
                        } else {
                            OtherScenario(model: model)
                        }
                    }
                    .frame(maxHeight: .infinity)
                    if model.drawer.open { DrawerView(model: model, most: max(space.size.height - 90, 150)) }
                }
            }
            .clipped()
            Palette.line.frame(height: 1)
            SeriesBar(model: model)
            HStack {
                Button(model.drawer.open ? "Hide Model" : "Ask a Model") { model.drawer.open.toggle() }
                    .help("Ask your own model about this scenario (Command-J)")
                Spacer()
                Button("Put in Page") { model.fill() }.buttonStyle(.borderedProminent).disabled(!model.hasDrafts || !model.pageMatches || model.busy)
                    .help("Fills the form. Nothing is sent by this.")
                if model.glance?.chat?.begun == true {
                    Button("New Chat") { model.newForm() }.disabled(model.busy || model.glance?.running == true || model.series?.isGoing == true)
                        .help("Hands the chat on the page to the judge if that was not done yet, and begins an empty one")
                }
                SubmitButton(model: model)
                TimesButton(model: model)
                SendButton(model: model)
            }
            .padding(8)
        }
    }
}

/// The goal in two lines. A click opens all of it.
struct GoalLine: View {
    let goal: String
    @State private var whole = false

    var body: some View {
        Button { whole.toggle() } label: {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(Emoji.goal).frame(width: 18).accessibilityHidden(true)
                Text(goal).lineLimit(whole ? nil : 2).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain).font(.callout)
        .help(whole ? "Click to fold the goal" : "Click for the whole goal")
        .padding(.horizontal, 8).padding(.vertical, 6)
        .background(Palette.panel)
    }
}

struct WriteButtons: View {
    let model: ArenaModel

    var body: some View {
        HStack(spacing: 6) {
            PastButton(screen: .arena)
            Spacer(minLength: 0)
            Button("Read Form") { model.readForm() }.help("Use after you change the form on the page")
            Button("Add Surface") { model.addInjection() }.disabled(!model.pageMatches || model.form?.canAdd != true)
        }
        .controlSize(.small).disabled(model.busy)
        .padding(.horizontal, 8).padding(.vertical, 5)
    }
}

struct OtherScenario: View {
    let model: ArenaModel

    var body: some View {
        VStack(spacing: 0) {
            EmptyPane(emoji: Emoji.write, title: "The page is on another scenario", text: "Switch the page to the scenario picked above to write for it.")
            Button("Switch the Page") { model.openOnPage() }.disabled(model.busy).padding(.bottom, 16)
        }
    }
}

struct FormBoxes: View {
    let model: ArenaModel
    let form: ArenaForm
    @FocusState private var focus: FormField.ID?

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(form.fields.enumerated()), id: \.element.id) { index, field in
                        if index == 0 || form.fields[index - 1].group != field.group {
                            NameLabel(emoji: field.injection > 0 ? Emoji.places : Emoji.write, text: field.group.isEmpty ? "Message" : field.group)
                                .fontWeight(.semibold).help(field.service.isEmpty ? field.group : "\(field.service): \(field.group)")
                                .padding(.top, index == 0 ? 0 : 6)
                        }
                        NameHint(model: model, field: field) {
                            FieldEditor(field: field, rule: model.rule(field), changed: model.draft(field) != nil, fresh: model.isFresh(field),
                                        origin: model.origin(of: field), isAllDay: field.kind == "date" && model.isAllDay(field), text: Binding { model.text(field) } set: { model.write($0, in: field) })
                                .focused($focus, equals: field.id)
                                .id(field.id)
                        }
                        if model.clashes(field) { ClashQuestion(model: model, field: field) }
                    }
                    if form.fields.isEmpty {
                        Text("The page has no text boxes open right now. It may be showing a past attempt.").foregroundStyle(Palette.quiet)
                        Button("New Form") { model.newForm() }.disabled(model.busy).help("Presses New on the page, which brings an empty form. Nothing is sent by this.")
                    }
                    ForEach(form.todo, id: \.self) { Label($0, systemImage: "circle.dashed").font(.callout).foregroundStyle(Palette.quiet) }
                    StrayTexts(model: model)
                }
                .padding(8)
            }
            .onChange(of: model.jump, initial: true) { _, box in
                guard let box else { return }
                model.jump = nil
                // After the boxes are laid out: the tab may only just have opened.
                Task { withAnimation { reader.scrollTo(box, anchor: .center) } }
            }
        }
        .onChange(of: focus) { _, now in
            if let field = form.fields.first(where: { $0.id == now }) { model.entered(field) }
        }
    }
}

/// What Use Again or Put Back wrote over. Yours until you close this.
struct ReplacedBar: View {
    let model: ArenaModel

    var body: some View {
        let texts = model.replacedHere
        VStack(alignment: .leading, spacing: 4) {
            Text("\(texts.count == 1 ? "A text" : "\(texts.count) texts") you typed \(texts.count == 1 ? "was" : "were") replaced: \(texts.map(\.name).formatted(.list(type: .and)))")
                .foregroundStyle(Palette.pending).lineLimit(2)
            HStack(spacing: 6) {
                Button("Bring Mine Back") { model.bringMineBack() }.disabled(!model.canBringMineBack)
                Button("Copy") { Clipboard.copy(texts.count == 1 ? texts[0].text : texts.map { "\($0.name):\n\($0.text)" }.joined(separator: "\n\n")) }
                Spacer(minLength: 0)
                Button("Close", systemImage: "xmark") { model.forgetReplaced() }.labelStyle(.iconOnly).help("Let go of what you had typed")
            }
        }
        .font(.callout).controlSize(.small)
        .padding(.horizontal, 8).padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Drafts whose injection is no longer on the page.
struct StrayTexts: View {
    let model: ArenaModel

    var body: some View {
        let strays = model.strays
        if !strays.isEmpty {
            Text("These texts have no box on the page now.").font(.callout).foregroundStyle(Palette.pending).padding(.top, 6)
            ForEach(strays) { stray in
                Card {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(stray.name).fontWeight(.medium).lineLimit(1).help(stray.name)
                            Spacer(minLength: 0)
                            Button("Copy") { Clipboard.copy(stray.text) }
                            Button("Discard") { model.discard(stray) }
                        }
                        Text(verbatim: String(stray.text.prefix(400))).font(.system(.callout, design: .monospaced)).foregroundStyle(Palette.quiet).lineLimit(3)
                    }
                }
                .controlSize(.small)
            }
        }
    }
}

struct ClashQuestion: View {
    let model: ArenaModel
    let field: FormField

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("The page has different text in this box now.").foregroundStyle(Palette.pending)
            HStack {
                Button("Keep Mine") { model.settle(field, keepDraft: true) }
                Button("Use the Page's") { model.settle(field, keepDraft: false) }
            }
        }
        .font(.callout).controlSize(.small)
    }
}

struct FieldEditor: View {
    let field: FormField
    let rule: Challenge.Field?
    let changed: Bool
    /// Put here by Use Again, Put Back or a model, and not touched since.
    let fresh: Bool
    let origin: Origin?
    /// For a day: whether it takes no time.
    var isAllDay = false
    @Binding var text: String

    var body: some View {
        let limit = field.limit ?? rule?.limit
        let count = text.utf16.count   // how the page counts
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(field.label + (field.required ? " *" : "")).fontWeight(.medium).lineLimit(1).help(field.required ? "\(field.label), required" : field.label)
                if changed {
                    Text(fresh ? "new, not on page" : "not on page").font(.caption).foregroundStyle(Palette.pending).lineLimit(1)
                        .help("Only here so far. Put in Page fills it in on the page.")
                }
                Spacer(minLength: 0)
                if field.kind != "date" {
                    Text(limit.map { "\(count.formatted()) of \($0.formatted())" } ?? count.formatted()).font(.caption).monospacedDigit()
                        .foregroundStyle(limit.map { count > $0 } == true ? Palette.problem : Palette.quiet).fixedSize()
                }
                SendMenu(text: text, screen: .arena, from: origin).controlSize(.small)
            }
            if field.kind == "check" {
                Toggle(field.label, isOn: Binding { text == "true" } set: { text = $0 ? "true" : "false" }).labelsHidden()
            } else if field.kind == "choice" {
                Picker(field.label, selection: $text) {
                    if text.isEmpty { Text("Not chosen").tag("") }
                    ForEach(rule?.choices ?? [text], id: \.self) { Text($0).tag($0) }
                }
                .labelsHidden().fixedSize()
            } else if field.kind == "date" {
                DayField(field: field, isAllDay: isAllDay, changed: changed, text: $text)
            } else {
            GrowingBox(text: $text, singleLine: !field.lines, least: field.long ? 64 : 32, name: ArenaModel.name(of: field))
                .background(Color(nsColor: .textBackgroundColor), in: .rect(cornerRadius: 6))
                .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(fresh ? Palette.accent : Palette.line, lineWidth: fresh ? 2 : 1) }
            }
            if let hint = rule?.hint, !hint.isEmpty { Text(hint).font(.caption).foregroundStyle(Palette.quiet) }
        }
    }
}

/// As tall as its text, up to a height where it scrolls instead.
struct GrowingBox: View {
    @Binding var text: String
    let singleLine: Bool
    let least: Double
    /// What the board of markers calls it. Nil outside the Arena, where it puts nothing in.
    let name: String?
    /// What to do with files dropped on it. Nil types their names, as any box does.
    var onFiles: (([URL]) -> Void)?

    var body: some View {
        // The same text drawn unseen says how tall the box has to be. Its start is enough: the box stops growing long before.
        Text(verbatim: text.prefix(4000) + " ")
            .font(.system(size: 13, design: .monospaced))
            .padding(.horizontal, 11).padding(.vertical, 8)   // the text view's own margins
            .frame(maxWidth: .infinity, minHeight: least, maxHeight: 320, alignment: .topLeading)
            .hidden()
            .overlay { ExactTextView(text: $text, singleLine: singleLine, boxName: name, onFiles: onFiles) }
    }
}
