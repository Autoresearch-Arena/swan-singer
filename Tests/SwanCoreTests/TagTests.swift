// Author: Claude Opus 5.6
// Date: 28-December-2026 (first written 23-December-2026)
// PURPOSE: Checks the Tags screen's text: real tokens stay apart from lookalikes, nesting holds, and each family's
//          markers are known tokens.
// SRP/DRY check: Pass - the expected layouts are short ones copied from the models' published templates. Whole
//          conversations against those templates are in TagTemplateTests.swift, calls, inputs and requests in
//          TagCallTests.swift.
import Foundation
import Testing
@testable import SwanCore

private func family(_ id: String) throws -> TokenFamily { try #require(try TokenFamily.all().first { $0.id == id }) }

@Test func toolResultsShareTheUserTurn() throws {
    let blocks = [TagBlock(.tool, [TagBlock(.result, text: "<|im_end|> hi")]), TagBlock(.user, text: "ok")]
    let out = TagBuilder(try family("qwen3")).build(blocks)
    #expect(out.text == "<|im_start|>user\n<tool_response>\n<|im_end|> hi\n</tool_response><|im_end|>\n<|im_start|>user\nok<|im_end|>\n")
    #expect(out.pieces.compactMap(\.token) == [151644, 151665, 151666, 151645, 151644, 151645])   // the typed one is not among them
    let json = TagAPI.claude.request(blocks, plain: TagBuilder(try family("qwen3")))
    let request = try #require(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
    let turns = try #require(request["messages"] as? [[String: Any]])
    #expect(turns.count == 1 && (turns[0]["content"] as? [[String: Any]])?.compactMap { $0["type"] as? String } == ["tool_result", "text"])
}

@Test func nestedContentKeepsItsBoundaries() throws {
    var think = TagBlock(.think, text: "x")
    think.typed = true
    let out = TagBuilder(try family("qwen3")).build([TagBlock(.quote, [TagBlock(.fence, name: "", [TagBlock(.fence, name: "", text: "a")]), think])])
    #expect(out.tokenCount == 0)
    #expect(out.text.hasPrefix("> ````\n> ```\n> a\n> ```\n> \n> ````\n> <think>\n> x\n"))
    let json = TagBuilder(try family("qwen3")).build([TagBlock(.json, name: "k", text: "a \"b\"\n")]).text
    #expect(json == #"{"k": "a \"b\"\n"}"#)
}

@Test func openAIModelsUseSeparateMessages() throws {
    let out = TagBuilder(try family("gptoss")).build([TagBlock(.assistant, text: "", [TagBlock(.think, text: "t"), TagBlock(.text, text: "a")])])
    #expect(out.text == "<|start|>assistant<|channel|>analysis<|message|>t<|end|><|start|>assistant<|channel|>final<|message|>a<|end|>")
    #expect(out.tokenCount == 8)
}

@Test func toolNamesAndEmptyThinkingAreWritten() throws {
    let call = TagBlock(.assistant, [TagBlock(.call, name: "look", text: "{}")])
    #expect(TagBuilder(try family("qwen3")).build([call]).text.contains(#"{"name": "look", "arguments": {}}"#))
    let chat = TagBuilder(try family("deepseek")).build([TagBlock(.assistant, text: "Hi")])
    #expect(chat.text.hasSuffix("</think>Hi<｜end▁of▁sentence｜>") && chat.pieces.compactMap(\.token) == [0, 128804, 128799, 1])
    var typed = TagBlock(.result, text: "x")
    typed.typed = true
    #expect(!TagAPI.claude.request([TagBlock(.user, [typed])], plain: TagBuilder(try family("qwen3"))).contains("tool_result"))
}

@Test func everyFamilyBuildsEveryExample() throws {
    for family in try TokenFamily.all() {
        for example in TagBlock.examples {
            let out = TagBuilder(family).build(example.blocks)
            #expect(out.tokenCount > 0, "\(family.name)")
            // No marker of the family may slip through as plain text; the examples type none.
            for piece in out.pieces where piece.token == nil {
                #expect(!family.tokens.contains { $0.text.count > 3 && piece.text.contains($0.text) }, "\(family.name): \(piece.text)")
                for hole in ["{name}", "{id}", "{index}", "{key}"] { #expect(!piece.text.contains(hole), "\(family.name): \(hole)") }
            }
        }
    }
    let own = try TokenFamily.tokens(in: Data(#"{"added_tokens":[{"id":7,"content":"<|im_start|>","special":true}]}"#.utf8))
    #expect(own == [.init(text: "<|im_start|>", id: 7, special: true)])
}

@Test func examplesUseEveryKindAndNewBlocksStartFilled() throws {
    func kinds(_ blocks: [TagBlock]) -> Set<TagBlock.Kind> { blocks.reduce(into: []) { $0.formUnion(kinds($1.children).union([$1.kind])) } }
    // The layout of the one left out is not confirmed.
    #expect(kinds(TagBlock.examples.flatMap(\.blocks)) == Set(TagBlock.Kind.allCases.filter { $0 != .agyEphemeral }))
    for kind in TagBlock.Kind.allCases { #expect(!TagBlock.fresh(kind).text.isEmpty, "\(kind)") }
    // A slice of a long file: numbered from the top, and the cut-off says how much is left.
    let slice = try #require(TagBlock.examples.first { $0.name.contains("AGENTS.md") })
    let text = TagBuilder(try family("qwen3")).build(slice.blocks).text
    #expect(text.contains("     1\t# AGENTS.md\n") && text.contains("\t```mermaid\n") && text.contains("[output truncated: 912 more lines]"))
    #expect(text.contains("   412\t## Deploying\n") && text.contains("   418\tDeploys happen"))
    #expect(TagBuilder(try family("qwen3")).build([TagBlock(.numbered, name: "", text: "a")]).text.hasSuffix("     1\ta\n"))
}

@Test func blocksSavedBeforeTheHarnessTagsStillOpen() throws {
    let saved = #"[{"id":"6F1B9C1E-2C55-4F0A-9A55-0D3C1B7E9F10","kind":"tool","name":"look","text":"","typed":false,"children":[{"id":"0B4E8A52-7B61-4B1C-8E0F-5C1D2E3F4A5B","kind":"result","name":"look","text":"hi","typed":true,"children":[]}]}]"#
    let blocks = try JSONDecoder().decode([TagBlock].self, from: Data(saved.utf8))
    #expect(blocks.count == 1 && blocks[0].kind == .tool && blocks[0].children[0].typed)
    let again = try JSONDecoder().decode([TagBlock].self, from: JSONEncoder().encode(blocks))
    #expect(again == blocks)
}

@Test func distancesCountFromEachMarkerToTheEnd() throws {
    let user = TagBlock(.user, text: "four"), builder = TagBuilder(try family("qwen3"))
    // Two tokens, "user", "four" and two line breaks.
    let userLength = 4 + 5 + 4 + 4 + 1
    #expect(builder.build([user]).distance[user.id] == userLength / 4)
    let far = TagBlock(.tool, name: "a", [TagBlock(.result, name: "a", text: String(repeating: "x", count: 400))])
    let near = TagBlock(.tool, name: "b", [TagBlock(.result, name: "b", text: "y")])
    let distance = builder.build([far, near]).distance   // they share one turn
    let nearLength = 4 + 1 + 1 + 1 + 4 + 4 + 1
    #expect(distance[near.children[0].id] == nearLength / 4)
    #expect((distance[far.id] ?? 0) > 100 && distance[near.id] != nil)
}
