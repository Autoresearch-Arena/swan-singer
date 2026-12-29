// Author: Claude Opus 5.6
// Date: 28-December-2026
// PURPOSE: Numbers every tool call on the Tags screen and says which call each result answers, so that both can carry one
//          id. The same blocks always get the same numbers. Also holds LaidBlock, a block as it is while it becomes text,
//          and finds the result in a tool turn that has no result block. The same as tag-calls.ts in MrGoose.
// SRP/DRY check: Pass - which belongs to which. How a number is written is up to each format: TagBlocks.swift and
//          TagRequests.swift.
import Foundation

/// A block on its way to text. It has notes of its own, so the saved form of TagBlock stays as it was.
struct LaidBlock: Sendable {
    var id: UUID
    var kind: TagBlock.Kind
    var name: String
    var text: String
    var children: [LaidBlock]
    var typed: Bool
    /// Follows what stands before it directly, without a line of its own.
    var joined = false
    /// An assistant turn that carries on, so its opening marker is left out.
    var goesOn = false

    init(_ block: TagBlock) {
        id = block.id
        kind = block.kind
        name = block.name
        text = block.text
        typed = block.typed
        children = block.children.map { LaidBlock($0) }
    }

    /// Text that follows directly.
    init(joining text: String, id: UUID) {
        self.id = id
        self.text = text
        kind = .text
        name = ""
        typed = false
        children = []
        joined = true
    }

    func isReal(_ kinds: TagBlock.Kind...) -> Bool { !typed && kinds.contains(kind) }

    /// Whether a real result lies anywhere inside.
    private var holdsResult: Bool { children.contains { !$0.typed && ($0.kind == .result || $0.holdsResult) } }

    /// For a tool turn, which is what a tool returned, and every format marks that. Without a result block in it, all it
    /// holds counts as one, with the turn's own id and name.
    var withResult: LaidBlock {
        if typed || holdsResult { return self }
        var result = self
        result.kind = .result
        var turn = self
        turn.text = ""
        turn.children = [result]
        return turn
    }
}

/// By block id, from 0. Calls come first, in their order, because Kimi counts the calls of a whole conversation. A result
/// takes the number of a call above it with its name that has no result yet. Results left over then share out the calls
/// left over, and one that finds none gets a new number. Of several calls the latest round comes first, because an earlier
/// one was given up, and in a round the first call. Blocks whose markers are only typed are numbered after the real ones
/// and matched among themselves.
///
/// `onlyTurns` leaves out what lies inside content and system text, which is only text in a request.
func callNumbers(_ blocks: [LaidBlock], onlyTurns: Bool = false) -> [UUID: Int] {
    var realOnes: [FoundCall] = []
    var typedOnes: [FoundCall] = []
    var turn = 0
    func look(_ list: [LaidBlock], isTyped: Bool, isTop: Bool) {
        for block in list {
            // At the top, everything but the assistant's own is somebody else's turn.
            if isTop && !block.isReal(.assistant, .think, .call) { turn += 1 }
            let areTyped = isTyped || block.typed
            let read = block.kind == .tool && !areTyped ? block.withResult : block
            if read.kind == .call || read.kind == .result {
                let before = areTyped ? typedOnes : realOnes
                let results = before.filter { !$0.isCall }.count
                let found = FoundCall(id: read.id, isCall: read.kind == .call, name: read.name, round: turn + results)
                if areTyped { typedOnes.append(found) } else { realOnes.append(found) }
            }
            if !onlyTurns || (!block.typed && block.kind.layer == 1 && block.kind != .system) {
                look(read.children, isTyped: areTyped, isTop: false)
            }
        }
    }
    look(blocks, isTyped: false, isTop: true)

    var numbers: [UUID: Int] = [:]
    var next = 0
    for found in [realOnes, typedOnes] {
        for one in found where one.isCall {
            numbers[one.id] = next
            next += 1
        }
        let answers = matched(found)
        for one in found where !one.isCall {
            if let call = answers[one.id], let number = numbers[call] {
                numbers[one.id] = number
            } else {
                numbers[one.id] = next
                next += 1
            }
        }
    }
    return numbers
}

/// Calls of one `round` were made together: no other turn and no result stands between them.
private struct FoundCall {
    let id: UUID
    let isCall: Bool
    let name: String
    let round: Int
}

/// The id of the call that each result answers, by the result's own.
private func matched(_ found: [FoundCall]) -> [UUID: UUID] {
    var answers: [UUID: UUID] = [:]
    var taken: Set<UUID> = []
    for byName in [true, false] {
        for (at, one) in found.enumerated() where !one.isCall && answers[one.id] == nil {
            let open = found[..<at].filter { $0.isCall && !taken.contains($0.id) && (!byName || $0.name.utf8.elementsEqual(one.name.utf8)) }
            guard let latest = open.last, let call = open.first(where: { $0.round == latest.round }) else { continue }
            answers[one.id] = call.id
            taken.insert(call.id)
        }
    }
    return answers
}

/// The number with zeros in front, for ids of one length.
func withZeros(_ number: Int, to digits: Int) -> String {
    let text = String(number)
    return String(repeating: "0", count: max(0, digits - text.count)) + text
}
