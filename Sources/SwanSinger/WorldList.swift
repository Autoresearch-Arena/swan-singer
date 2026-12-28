// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: The list on the left of the Dossier: every challenge the Arena has, in three groups, each with its made-up worlds folded
//          under it. One that has a single world, such as a tutorial, is one row. One whose briefs were not read yet is there too, and
//          is read when you click it. Below it, how far the reading is and what you left out.
// SRP/DRY check: Pass - the groups are SwanCore's ChallengeList, asking the Arena is ChallengeShelf, the pages on the right are DossierView's.
import SwanCore
import SwiftUI

struct WorldList: View {
    /// What stands in front of a challenge's short name when all of its worlds are picked, and when it has none yet. No world's id
    /// begins like that.
    static let all = "all worlds of ", unread = "not read "
    let worlds: [World]
    let shelf: ChallengeShelf
    @Binding var picked: World.ID?
    /// The short names of the challenges that are unfolded, and of the last group.
    @AppStorage("dossierUnfolded") private var unfolded = ""
    private static let more = "+"

    var body: some View {
        let groups = ChallengeList.groups(shelf.list, worlds, leavingOut: shelf.leftOut)
        VStack(spacing: 0) {
            List(selection: $picked) {
                ForEach(groups, id: \.group) { group, rows in
                    if group == .other {
                        DisclosureGroup(isExpanded: isOpen(Self.more)) { ForEach(rows, content: row) } label: {
                            Text(group.rawValue).fontWeight(.semibold).foregroundStyle(Palette.quiet).badge(rows.count)
                        }
                    } else { SwiftUI.Section(group.rawValue) { ForEach(rows, content: row) } }
                }
            }
            ShelfFoot(shelf: shelf)
        }
        // The one you look at is never hidden in a fold. Its briefs may have come just now, and made a fold of its row.
        .onChange(of: picked, initial: true) { unfold(groups) }
    }

    @ViewBuilder private func row(_ one: ChallengeList.Row) -> some View {
        Group {
            if one.worlds.isEmpty {
                ChallengeName(name: one.name).opacity(0.6).tag(Self.unread + one.slug as World.ID?)
                    .help("\(one.name)\n\(shelf.isEmpty(one.slug) ? "The Arena shows no scenarios for it." : shelf.isRead(one.slug) ? "You forgot its worlds." : "Its briefs were not read yet. A click reads them.")")
            } else if one.worlds.count == 1 {
                ChallengeName(name: one.name).badge(Self.count(one.worlds[0])).tag(one.worlds[0].id as World.ID?).help("\(one.name)\n\(Self.words(one.worlds[0]))")
            } else {
                DisclosureGroup(isExpanded: isOpen(one.slug)) {
                    if one.worlds.contains(where: { $0.scenes.contains { !$0.markers.isEmpty } }) {
                        NameLabel(emoji: Emoji.markers, text: "All worlds").tag(Self.all + one.slug as World.ID?).help("How many markers each world has, side by side")
                    }
                    ForEach(one.worlds) { world in
                        NameLabel(emoji: world.blackBox ? Emoji.blackBox : Emoji.wave, text: world.title).badge(Self.count(world)).tag(world.id as World.ID?)
                            .help(Self.words(world)).accessibilityLabel("\(world.title), \(Self.words(world))")
                    }
                } label: { ChallengeName(name: one.name).help(one.name) }
            }
        }
        .contextMenu { Button("Leave Out") { shelf.leaveOut(one.slug, true) } }
    }

    private func unfold(_ groups: [(group: ChallengeList.Group, rows: [ChallengeList.Row])]) {
        guard let picked else { return }
        let slug = [Self.all, Self.unread].first(where: picked.hasPrefix).map { String(picked.dropFirst($0.count)) } ?? worlds.first { $0.id == picked }?.slug
        guard let slug, let group = groups.first(where: { $0.rows.contains { $0.slug == slug } })?.group else { return }
        let open = unfolded.split(separator: "\n").map(String.init), more = [slug] + (group == .other ? [Self.more] : [])
        unfolded = (open + more.filter { !open.contains($0) }).joined(separator: "\n")
    }

    private func isOpen(_ slug: String) -> Binding<Bool> {
        Binding { unfolded.split(separator: "\n").contains { $0 == slug } } set: { isOpen in
            let others = unfolded.split(separator: "\n").map(String.init).filter { $0 != slug }
            unfolded = (isOpen ? others + [slug] : others).joined(separator: "\n")
        }
    }

    /// Its number of markers. Nothing where there are none to count, and a question mark where nobody knows.
    private static func count(_ world: World) -> Text? {
        let count = Set(world.scenes.flatMap(\.markers)).count
        return !world.scenes.contains(where: \.isRead) ? Text("?") : count == 0 ? nil : Text(count.formatted())
    }
    private static func words(_ world: World) -> String {
        let count = Set(world.scenes.flatMap(\.markers)).count, scenes = world.scenes.count == 1 ? "one scenario" : "\(world.scenes.count) scenarios"
        return !world.scenes.contains(where: \.isRead) ? "Its markers are not known yet" : count == 0 ? "\(Marker.capital(scenes)), no markers" : "\(count) \(count == 1 ? "marker" : "markers") in \(scenes)"
    }
}

/// On two lines where it has to be: several begin with the same words, and differ only at the end.
private struct ChallengeName: View {
    let name: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(Emoji.challenge).frame(width: 18).accessibilityHidden(true)
            Text(name).lineLimit(2).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// How far the reading is, what went wrong with it, and what you left out.
private struct ShelfFoot: View {
    let shelf: ChallengeShelf

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let reading = shelf.reading {
                HStack(spacing: 5) {
                    ProgressView().controlSize(.mini)
                    Text(reading.left > 1 ? "Reading briefs, \(reading.left) to go" : "Reading briefs").lineLimit(1)
                }
                .help(shelf.list.first { $0.slug == reading.slug }?.name ?? "")
            } else if let problem = shelf.problem { Text(problem).lineLimit(4).help(problem) }
            if !shelf.out.isEmpty {
                Menu("\(shelf.out.count) left out") { ForEach(shelf.out) { one in Button("Bring Back \(one.name)") { shelf.leaveOut(one.slug, false) } } }
                    .menuStyle(.borderlessButton).fixedSize()
            }
        }
        .font(.system(size: 11)).foregroundStyle(Palette.quiet)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10).padding(.vertical, shelf.reading == nil && shelf.problem == nil && shelf.out.isEmpty ? 0 : 6)
    }
}

/// In place of a page, for a challenge whose briefs are not here yet. They are read as soon as it is picked.
struct UnreadChallenge: View {
    let slug: String
    let shelf: ChallengeShelf

    var body: some View {
        let one = shelf.list.first { $0.slug == slug }, isReading = shelf.reading?.slug == slug
        VStack(spacing: 10) {
            EmptyPane(emoji: Emoji.challenge, title: one?.name ?? slug, text: isReading ? "Its briefs are being read." : shelf.problem
                ?? (shelf.isEmpty(slug) ? "The Arena shows no scenarios for it." : shelf.isRead(slug) ? "You forgot its worlds. They can be read again." : "Its briefs are not here yet."))
                .fixedSize(horizontal: false, vertical: true)
            if !isReading { Button("Read Them Now") { shelf.want(slug, isPressed: true) } }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).background(Palette.ground)
        // What was read before is not read again by itself: you forgot it, or there is nothing.
        .task(id: slug) { if !shelf.isRead(slug), shelf.reading?.slug != slug { shelf.want(slug, isPressed: false) } }
    }
}
