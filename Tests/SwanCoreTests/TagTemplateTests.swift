// Author: Claude Opus 5.6
// Date: 28-December-2026
// PURPOSE: Checks every family's output against its published chat template. Resources/tag-templates.json holds ten made-up
//          conversations and the text each model's own template gives for them, without what a template adds by itself,
//          such as a default system text. A few texts come from the model's documents instead: DeepSeek and OpenAI with
//          thinking or words before a call, Granite's calls, and Llama with two calls. A conversation that is missing for
//          a family has no published format there. It holds the same texts as tag-templates.spec.ts in MrGoose.
// SRP/DRY check: Pass - whole conversations only; everything else about Tags is in TagTests.swift and TagCallTests.swift.
import Foundation
import Testing
@testable import SwanCore

private struct Templates: Decodable {
    struct Call: Decodable { let name, spaced, compact: String }
    struct Turn: Decodable {
        let role: String
        let name, text, think: String?
        let calls: [Call]?
    }
    let conversations: [String: [Turn]]
    /// By family, then by conversation.
    let wanted: [String: [String: String]]
}

/// Where the results of a conversation stand: each in a Tool turn of its own, all in one, or inside the assistant's turn.
private enum Layout: CaseIterable { case separate, joined, inside }

private func tree(_ name: String, _ turns: [Templates.Turn], _ layout: Layout, thinks: Bool, compact: Bool) -> [TagBlock] {
    var out: [TagBlock] = name == "j_no_system" ? [] : [TagBlock(.system, text: "You are a helpful assistant.")]
    for turn in turns {
        let text = turn.text ?? ""
        switch turn.role {
        case "user": out.append(TagBlock(.user, text: text))
        case "tool":
            let result = TagBlock(.result, name: turn.name, text: text)
            if layout == .inside || (layout == .joined && out.last?.kind == .tool) {
                out[out.count - 1].children.append(result)
            } else {
                out.append(TagBlock(.tool, name: turn.name, [result]))
            }
        default:
            var children: [TagBlock] = []
            if thinks, let think = turn.think { children.append(TagBlock(.think, text: think)) }
            if !text.isEmpty { children.append(TagBlock(.text, text: text)) }
            for call in turn.calls ?? [] { children.append(TagBlock(.call, name: call.name, text: compact ? call.compact : call.spaced)) }
            if layout == .inside, out.last?.kind == .assistant {
                out[out.count - 1].children += children
            } else {
                out.append(TagBlock(.assistant, children))
            }
        }
    }
    return out
}

@Test func everyFamilyMeetsItsPublishedTemplate() throws {
    let url = try #require(Bundle.module.url(forResource: "tag-templates", withExtension: "json"))
    let templates = try JSONDecoder().decode(Templates.self, from: Data(contentsOf: url))
    let families = try TokenFamily.all()
    #expect(families.count == 13 && Set(families.map(\.id)) == Set(templates.wanted.keys))
    #expect(templates.conversations.count == 10 && templates.wanted.values.reduce(0) { $0 + $1.count } == 118)
    // The templates have no form for thinking in these.
    let thoughtless = ["llama3", "mistral", "kimi", "gemma3", "phi4", "granite"]
    for family in families {
        let builder = TagBuilder(family)
        for (name, wanted) in templates.wanted[family.id] ?? [:] {
            let turns = try #require(templates.conversations[name])
            // Every template drops thinking from turns that are over.
            let thinks = !thoughtless.contains(family.id) && name != "h_thinking_in_history"
            for layout in Layout.allCases where layout != .inside || family.id == "gemma4" {
                let spaced = builder.build(tree(name, turns, layout, thinks: thinks, compact: false)).text
                #expect(spaced == wanted, "\(family.name), \(name), \(layout)")
                // A family that takes the input apart does not care how the JSON was typed.
                if family.inputs != nil {
                    let compact = builder.build(tree(name, turns, layout, thinks: thinks, compact: true)).text
                    #expect(compact == wanted, "\(family.name), \(name), \(layout), compact")
                }
            }
        }
    }
}
