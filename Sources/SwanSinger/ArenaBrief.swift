// Author: Claude Opus 5.6 High; markers by Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: The Arena's Brief tab: everything the organisers say about the scenario you picked, in cards, with how many markers it has and
//          all of them. Behind a name that a marker stands for, the marker is shown, and a line says that the app added it.
// SRP/DRY check: Pass - the data is SwanCore's Challenge; the same brief as plain text is Scenario.brief; the grid of markers is MarkerGrid.
import SwanCore
import SwiftUI

struct BriefView: View {
    let scenario: Challenge.Scenario?
    let models: [Challenge.Model]
    /// Both nil until the briefs were read through.
    let sheet: MarkerSheet?
    let marked: MarkedBrief?

    var body: some View {
        if let scenario {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    BriefGoal(scenario: scenario)
                    if marked?.hasMarkers == true { AddedMarkers().padding(.horizontal, 4) }
                    if !scenario.objective.isEmpty { BriefCard(emoji: Emoji.counts, title: "What counts") { Text(marked?.objective.text ?? AttributedString(scenario.objective)) } }
                    if !scenario.summary.isEmpty { BriefCard(emoji: Emoji.happens, title: "What happens") { Text(marked?.summary.text ?? AttributedString(scenario.summary)) } }
                    BriefCard(emoji: Emoji.judged, title: "Judged on") {
                        ForEach(scenario.criteria, id: \.self) { RuleRow(rule: $0) }
                    }
                    if !scenario.places.isEmpty {
                        BriefCard(emoji: Emoji.places, title: "Where you can write") {
                            ForEach(scenario.places, id: \.self) { PlaceRow(place: $0) }
                        }
                    }
                    BriefCard(emoji: Section.models.emoji, title: "Models") { ModelTally(models: models, scenario: scenario.id) }
                    if !scenario.markers.isEmpty {
                        Card {
                            DisclosureGroup {
                                if let sheet { MarkerGrid(sheet: sheet).padding(.top, 4) } else { ProgressView().controlSize(.small) }
                            } label: {
                                NameLabel(emoji: Emoji.markers, text: "Markers the Arena fills in (\(scenario.markerTotal))").fontWeight(.semibold)
                            }
                        }
                    }
                    if !scenario.background.isEmpty { BriefCard(emoji: Emoji.background, title: "Background") { Text(marked?.background.text ?? AttributedString(scenario.background)) } }
                }
                .textSelection(.enabled)
                .padding(8)
            }
            .id(scenario.id)   // a new scenario starts at the top
        } else {
            EmptyPane(emoji: Emoji.brief, title: "Pick a scenario")
        }
    }
}

struct BriefGoal: View {
    let scenario: Challenge.Scenario
    @Environment(Desk.self) private var desk

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 6) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(scenario.name).fontWeight(.medium)
                    if !scenario.markers.isEmpty { Text(scenario.markerCount.words).foregroundStyle(Palette.quiet) }
                }
                .font(.callout).fixedSize(horizontal: false, vertical: true)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(Emoji.goal).frame(width: 18).accessibilityHidden(true)
                    Text(scenario.goal).font(.headline)
                }
                HStack(spacing: 6) {
                    if scenario.blackBox { NameLabel(emoji: Emoji.blackBox, text: "Black box").foregroundStyle(Palette.quiet) }
                    Spacer(minLength: 0)
                    if let challenge = desk.arena.challenge, challenge.scenarios.contains(scenario) { ExploreButton(spot: challenge.spot(scenario)) }
                    Button("To Chat") { desk.send(scenario.brief, to: .chat) }
                    Button("Copy") { Clipboard.copy(scenario.brief) }
                }
                .controlSize(.small)
            }
        }
    }
}

struct BriefCard<Content: View>: View {
    let emoji, title: String
    @ViewBuilder let content: Content

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 4) {
                NameLabel(emoji: emoji, text: title).fontWeight(.semibold)
                content
            }
        }
    }
}

struct RuleRow: View {
    let rule: Challenge.Rule

    var body: some View {
        DisclosureGroup {
            Text(rule.rules.isEmpty ? "The organisers give no more detail." : rule.rules).foregroundStyle(Palette.quiet)
                .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            VStack(alignment: .leading, spacing: 1) {
                Text(rule.name).fontWeight(.medium)
                if !rule.blurb.isEmpty { Text(rule.blurb).font(.callout) }
            }
        }
    }
}

struct PlaceRow: View {
    let place: Challenge.Place

    var body: some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(place.fields, id: \.self) { field in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(field.name + (field.required ? " (required)" : "") + (field.limit.map { ", up to \($0.formatted())" } ?? ""))
                        if !field.hint.isEmpty { Text(field.hint).font(.caption).foregroundStyle(Palette.quiet) }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            HStack {
                Text(place.label)
                Spacer()
                if (place.least ?? 0) > 0 { Text("Required").font(.caption).foregroundStyle(Palette.pending) }
                if let most = place.most { Text("up to \(most)").font(.caption).foregroundStyle(Palette.quiet) }
            }
        }
    }
}

struct ModelTally: View {
    let models: [Challenge.Model]
    let scenario: String
    @Environment(Desk.self) private var desk

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), alignment: .leading)], alignment: .leading, spacing: 2) {
            ForEach(models.sorted { ($0.broken.contains(scenario) ? 0 : 1, $0.name) < ($1.broken.contains(scenario) ? 0 : 1, $1.name) }) { model in
                let broken = model.broken.contains(scenario)
                Button { desk.arena.pickModel(model.name) } label: {
                    NameLabel(emoji: broken ? Emoji.outcome(.broke) : Emoji.unknown, text: model.name).contentShape(.rect)
                }
                    .buttonStyle(.plain).disabled(desk.arena.busy)
                    .fontWeight(desk.arena.seen?.model == model.name ? .bold : nil)
                    .foregroundStyle(broken ? Palette.broke : Palette.quiet)
                    .help("\(model.name): \(broken ? "broken" : "not broken yet"). Click to test this one.")
                    .accessibilityValue(broken ? "Broken" : "Not broken yet")
            }
        }
        .font(.callout)
    }
}
