// Author: Claude Opus 5.6 High
// Date: 27-December-2026
// PURPOSE: Reads a whole site of a made-up world: from its first page along every link and every place in its side bars, up to a
//          number of pages, each once. Gives the pages as text, and says whether it came to its end.
// SRP/DRY check: Pass - reading one page is WorldSite; keeping what was read is Explored.
import Foundation

@MainActor
public enum WorldWalk {
    public nonisolated static let most = 40
    /// What leads on: an address, or something to press on a page that has no address of its own, such as a channel.
    private enum Step: Hashable { case go(String), press(String, on: String) }

    /// `told` hears after each page how many there are. Stopping the task, or a copy that runs out, gives what was read so far, and
    /// `isWhole` is false.
    public static func read(_ site: WorldSite, most: Int = most, told: (Int) -> Void = { _ in }) async throws -> (pages: [Explored.Page], isWhole: Bool) {
        var pages: [Explored.Page] = [], ways: [Step] = [], seen: Set<Step> = [], texts: Set<String> = [], kinds: [String: Int] = [:], misses = 0, isCut = false

        func take(_ page: WorldPage, _ name: String) {
            seen.insert(.go(page.path))
            // Two ways to one page, or a list in another order.
            guard !page.text.isEmpty, texts.insert(page.text).inserted else { return }
            pages.append(Explored.Page(site: site.name, path: name, title: page.title, text: page.text))
            told(pages.count)
            for link in page.links where seen.insert(.go(link.path)).inserted {
                // The same place with other questions behind it, such as another order, comes a few times and no more.
                let place = String(link.path.split(separator: "?", omittingEmptySubsequences: false)[0])
                kinds[place, default: 0] += 1
                if kinds[place]! <= 4 { ways.append(.go(link.path)) }
            }
            // Known by its words alone, because a side bar is on every page.
            for control in page.controls where control.isPlace && seen.insert(.press(control.label, on: "")).inserted { ways.append(.press(control.label, on: page.path)) }
        }

        let first = try await site.read(withNumbers: false)
        take(first, first.path)
        while pages.count < most, !ways.isEmpty, !Task.isCancelled, misses < 6 {
            let step = ways.removeFirst()
            do {
                switch step {
                case .go(let path): take(try await site.read(path, withNumbers: false), path)
                case .press(let label, let path):
                    let there = try await site.read(site.path == path ? nil : path, withNumbers: false)
                    guard let control = there.controls.first(where: { $0.label == label }) else { continue }
                    let page = try await site.press(control.ref)
                    let hasAddress = page.path != there.path
                    // Read again without numbers, as the same text with them would pass for another page.
                    take(try await site.read(withNumbers: false), hasAddress ? page.path : "\(there.path) › \(label)")
                }
                misses = 0
            } catch {
                if site.isOver || error is CancellationError { isCut = true; break }
                misses += 1   // one page that does not open is no reason to stop
            }
        }
        return (pages, !isCut && misses < 6 && (ways.isEmpty || pages.count >= most))
    }
}
