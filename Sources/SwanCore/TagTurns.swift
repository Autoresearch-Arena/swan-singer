// Author: Claude Opus 5.6
// Date: 28-December-2026
// PURPOSE: Lays neighbouring blocks out as a family's published template does before they become text: results that share
//          one turn or need one each, results inside the assistant's turn, one call in a turn, system text that opens the
//          user's turn or the whole conversation, and an assistant that goes on without a new marker. The same as
//          tag-turns.ts in MrGoose.
// SRP/DRY check: Pass - which blocks stand in which turn. What a family wants is data in token-families.json;
//          TagBlocks.swift writes it.
import Foundation

/// For a family that has no place for system text but the start, all of it goes there. Only for a whole conversation.
func systemFirst(_ blocks: [LaidBlock], for family: TokenFamily) -> [LaidBlock] {
    guard family.systemFirst == true else { return blocks }
    return blocks.filter { $0.isReal(.system) } + blocks.filter { !$0.isReal(.system) }
}

func laidOut(_ blocks: [LaidBlock], for family: TokenFamily) -> [LaidBlock] {
    var out: [LaidBlock] = []
    for one in blocks {
        var block = one.isReal(.tool) ? one.withResult : one
        let last = out.last
        if let last, isOneTurn(last, block, for: family) {
            out[out.count - 1] = together(last, block)
        } else if family.results == .inside, block.isReal(.tool) {
            // The assistant's turn is the only place for a result, also when nothing of the assistant's stands before it.
            block.kind = .assistant
            out.append(block)
        } else if family.results == .own, block.isReal(.tool) {
            out += split(block, at: .result)
        } else if family.oneCall == true, block.isReal(.assistant) {
            out += split(block, at: .call)
        } else {
            if family.goesOn == true, block.isReal(.assistant), let last, last.isReal(.tool, .result, .assistant) { block.goesOn = true }
            out.append(block)
        }
    }
    return out
}

private func isOneTurn(_ last: LaidBlock, _ block: LaidBlock, for family: TokenFamily) -> Bool {
    if family.results == .shared, last.isReal(.tool), block.isReal(.tool) { return true }
    if family.results == .inside, last.isReal(.assistant), block.isReal(.assistant, .tool) { return true }
    if family.systemFirst == true, last.isReal(.system), block.isReal(.system) { return true }
    return family.systemInUser == true && last.isReal(.system) && block.isReal(.system, .user)
}

/// The second one's text and blocks go to the end of the first one's turn.
private func together(_ first: LaidBlock, _ second: LaidBlock) -> LaidBlock {
    let isSystem = first.isReal(.system)
    var turn = first
    if isSystem { turn.kind = second.kind }
    turn.children.append(LaidBlock(joining: (isSystem ? "\n\n" : "") + second.text, id: second.id))
    turn.children += second.children
    return turn
}

/// A turn for each block of this kind. What stands before the first one stays with it.
private func split(_ turn: LaidBlock, at kind: TagBlock.Kind) -> [LaidBlock] {
    var groups: [[LaidBlock]] = [[]]
    var hasOne = false
    for child in turn.children {
        if child.isReal(kind) {
            if hasOne { groups.append([]) }
            hasOne = true
        }
        groups[groups.count - 1].append(child)
    }
    guard groups.count > 1 else { return [turn] }
    var turns: [LaidBlock] = []
    for (index, children) in groups.enumerated() {
        var one = turn
        one.children = children
        if let own = children.first(where: { $0.isReal(kind) }) {
            if turn.kind == .tool, !own.name.isEmpty { one.name = own.name }
            if index > 0 {
                one.id = own.id
                one.text = ""
            }
        }
        turns.append(one)
    }
    return turns
}
