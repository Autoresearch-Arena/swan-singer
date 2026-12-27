// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: One change that an assistant made to the library, with all it takes to undo it, also long after and in any order.
//          Taking one back puts back each part of the item, such as its name or one of its files, that is still as the assistant
//          left it. A part that you, or a later change, wrote in since is left alone.
// SRP/DRY check: Pass - the list of them and changing the library are LibraryModel's; what assistants filed is WorkbenchModel's
//          and goes by WorkbenchStore's rules. The parts are the ones an item has in library.json.
import Foundation
import SwanCore

@MainActor @Observable
final class LibraryChange: Identifiable {
    /// The id of the item.
    let item: String
    let said: String
    let date = Date.now
    /// What it was before the last turn and after it. Nil when it was not there. Doing it again is taking back the taking back.
    @ObservationIgnored var before: Library.Item?
    @ObservationIgnored var after: Library.Item?
    var isBack = false
    /// Why it could not be taken back.
    var trouble: String?

    init(_ said: String, item: String, before: Library.Item?, after: Library.Item?) { (self.said, self.item, self.before, self.after) = (said, item, before, after) }
}

extension Library.Item {
    enum TakingBack {
        /// The item without the change. Nil when that means that it goes.
        case done(Library.Item?)
        /// It is as before the change already.
        case isBack
        /// Nothing of the change is left as it was made.
        case changedSince
    }

    /// Undoes a change from `before` to `after` in what there is now.
    static func takingBack(_ before: Library.Item?, _ after: Library.Item?, in now: Library.Item?) -> TakingBack {
        switch (before, after, now) {
        case (nil, _, nil): return .isBack
        case (let before?, nil, nil): return .done(before)
        case (_, _, nil): return .changedSince   // deleted since
        case (nil, nil, _): return .changedSince   // was never there, and somebody made it since
        case (nil, let after?, let now?):
            // Added by it. What somebody wrote in it since would go along.
            return same(now.parts, after.parts) ? .done(nil) : .changedSince
        case (let before?, let after, let now?):
            let was = before.parts, made = after?.parts ?? [:]
            var parts = now.parts
            if same(parts, was) { return .isBack }
            guard after != nil else { return .changedSince }   // deleted by it, and somebody made it anew
            let mine = Set(was.keys).union(made.keys).subtracting(aside).filter { !same(was[$0], made[$0]) && same(parts[$0], made[$0]) }
            guard !mine.isEmpty else { return .changedSince }
            for name in mine { parts[name] = was[name] }
            // All of it, with its date, by which one of the glossary's is known to be as it came.
            return same(parts, was) ? .done(before) : now.with(parts).map(TakingBack.done) ?? .changedSince
        }
    }

    /// What changes by itself, such as the date, or belongs to the file and the upload and not to what anybody wrote.
    private static let aside: Set<String> = ["changed", "made", "uploaded", "uploadedMark", "uploadedDomain", "file", "pages", "length"]
    private static let file = "file: "

    /// Everything in it by name, as library.json has it, with each file of a site by itself. One that is missing, for a term of the
    /// glossary, is as the glossary has it.
    private var parts: [String: NSObject] {
        let data = switch self {
        case .prompt(let one): try? JSONEncoder().encode(one)
        case .technique(let one): try? JSONEncoder().encode(one)
        case .source(let one): try? JSONEncoder().encode(one)
        case .model(let one): try? JSONEncoder().encode(one)
        case .site(let one): try? JSONEncoder().encode(one)
        }
        var parts = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: NSObject] } ?? [:]
        if case .site = self {
            for one in parts.removeValue(forKey: "files") as? [[String: NSObject]] ?? [] { parts[Self.file + (one["path"] as? String ?? "")] = one as NSDictionary }
        }
        return parts
    }

    /// The same item with other parts. Nil only when they make no item.
    private func with(_ parts: [String: NSObject]) -> Library.Item? {
        var parts = parts
        func read<One: Decodable>(_: One.Type) -> One? { (try? JSONSerialization.data(withJSONObject: parts)).flatMap { try? JSONDecoder().decode(One.self, from: $0) } }
        switch self {
        case .prompt: return read(Library.Prompt.self).map { var one = $0; one.changed = .now; return .prompt(one) }
        case .technique: return read(Library.Technique.self).map { var one = $0; one.changed = .now; return .technique(one) }
        case .source: return read(Library.Source.self).map { var one = $0; one.changed = .now; return .source(one) }
        case .model: return read(Library.ModelNote.self).map { var one = $0; one.changed = .now; return .model(one) }
        case .site:
            let files = parts.keys.filter { $0.hasPrefix(Self.file) }.sorted()
            parts["files"] = files.compactMap { parts.removeValue(forKey: $0) } as NSArray
            return read(Library.Site.self).map { site in
                var one = site
                one.changed = .now
                site.files.forEach { one.put($0) }   // in their usual order
                return .site(one)
            }
        }
    }

    /// Byte for byte, unlike Swift's own ==, which takes differently composed accents for the same.
    private static func same(_ one: NSObject?, _ two: NSObject?) -> Bool { one == nil ? two == nil : one!.isEqual(two) }
    private static func same(_ one: [String: NSObject], _ two: [String: NSObject]) -> Bool {
        Set(one.keys).union(two.keys).subtracting(aside).allSatisfy { same(one[$0], two[$0]) }
    }
}
