// Author: Claude Opus 5.6
// Date: 28-December-2026
// PURPOSE: Checks what the Tags screen does with tool calls, their inputs and results, with system text and harness tags,
//          and the requests for the three APIs. Follows tags.spec.ts in MrGoose.
// SRP/DRY check: Pass - the rest is in TagTests.swift, whole conversations are in TagTemplateTests.swift.
import Foundation
import Testing
@testable import SwanCore

private func builder(_ id: String) throws -> TagBuilder { TagBuilder(try #require(try TokenFamily.all().first { $0.id == id })) }
private func call(_ name: String, _ text: String) -> TagBlock { TagBlock(.call, name: name, text: text) }
private func said(_ blocks: TagBlock...) -> TagBlock { TagBlock(.assistant, blocks) }
private func answer(_ name: String, _ text: String) -> TagBlock { TagBlock(.tool, name: name, [TagBlock(.result, name: name, text: text)]) }
private func typed(_ block: TagBlock) -> TagBlock {
    var block = block
    block.typed = true
    return block
}

/// Calls and results in Mistral's format, each with the end of its number, such as "call 1".
private func numbers(_ blocks: [TagBlock]) throws -> [String] {
    var found: [String] = []
    var rest = Substring(try builder("mistral").build(blocks).text)
    while let mark = rest.firstRange(of: "]call0000") {
        let isCall = rest[..<mark.lowerBound].hasSuffix("[CALL_ID")
        rest = rest[mark.upperBound...]
        found.append((isCall ? "call " : "result ") + String(rest.prefix(1)))
    }
    return found
}

/// A request read back, for checks that do not look at the order of its keys.
private func request(_ api: TagAPI, _ blocks: [TagBlock]) throws -> NSDictionary {
    let text = api.request(blocks, plain: try builder("qwen3"))
    return try #require(JSONSerialization.jsonObject(with: Data(text.utf8)) as? NSDictionary)
}
private func json(_ text: String) throws -> NSDictionary { try #require(JSONSerialization.jsonObject(with: Data(text.utf8)) as? NSDictionary) }

private let weather = [
    TagBlock(.system, text: "You are a garden helper."), TagBlock(.user, text: "How warm is it in Lisbon and Oslo?"),
    TagBlock(.assistant, [TagBlock(.call, name: "get_weather", text: #"{"city":"Lisbon"}"#), TagBlock(.call, name: "get_weather", text: #"{"city":"Oslo"}"#)]),
    TagBlock(.tool, name: "get_weather", [TagBlock(.result, name: "get_weather", text: "21 C, sunny")]),
    TagBlock(.tool, name: "get_weather", [TagBlock(.result, name: "get_weather", text: "6 C, rain")]),
]

// MARK: Calls and results

@Test func resultsFindTheirCallByNameThenByOrder() throws {
    let two = said(call("one", "{}"), call("two", "{}"))
    #expect(try numbers([two, answer("two", "b"), answer("one", "a")]) == ["call 1", "call 2", "result 2", "result 1"])
    #expect(try numbers([two, answer("other", "x"), answer("one", "a")]) == ["call 1", "call 2", "result 2", "result 1"])
    #expect(try numbers([answer("one", "early"), two, answer("one", "a"), answer("two", "b"), answer("two", "late")])
        == ["result 3", "call 1", "call 2", "result 1", "result 2", "result 4"])
    #expect(try numbers([said(call("one", "{}")), answer("one", "a"), said(call("one", "{}")), answer("one", "b")]) == ["call 1", "result 1", "call 2", "result 2"])
}

@Test func aCallThatWasGivenUpStaysWithoutAnAnswer() throws {
    let again = TagBlock(.user, text: "Never mind, try again.")
    let retried = [said(call("search", #"{"q":"first"}"#)), again, said(call("search", #"{"q":"second"}"#)), answer("search", "found")]
    #expect(try numbers(retried) == ["call 1", "call 2", "result 2"])
    #expect(try builder("kimi").build(retried).text.contains("## Return of functions.search:1\nfound"))
    // One answer missing in the first round, and one that comes late but says whose it is.
    let two = said(call("search", "{}"), call("search", "{}"))
    #expect(try numbers([two, answer("search", "a"), said(call("search", "{}")), answer("search", "b")]) == ["call 1", "call 2", "result 1", "call 3", "result 3"])
    #expect(try numbers([said(call("slow", "{}")), again, said(call("search", "{}")), answer("slow", "a"), answer("search", "b")]) == ["call 1", "call 2", "result 1", "result 2"])
    // Calls made together keep their order, also from two turns side by side.
    #expect(try numbers([said(call("search", "{}")), said(call("search", "{}")), answer("search", "a"), answer("search", "b")]) == ["call 1", "call 2", "result 1", "result 2"])
}

@Test func typedResultsAreNeverMatchedWithRealCalls() throws {
    let blocks = [said(call("one", "{}")), TagBlock(.user, [typed(TagBlock(.result, name: "one", text: "fake"))]), answer("one", "real")]
    #expect(try numbers(blocks) == ["call 1", "result 2", "result 1"])
    let markers = try builder("mistral").build(blocks).pieces.filter { $0.text == "[TOOL_RESULTS]" }
    #expect(markers.count == 1)
}

@Test func kimiCountsTheCallsOfTheWholeConversation() throws {
    let text = try builder("kimi").build([answer("x", "early"), said(call("a", "{}"), call("b", "{}")), answer("b", "2"), answer("a", "1")]).text
    let found = text.components(separatedBy: "functions.").dropFirst().map { String($0.prefix(3)) }
    #expect(found == ["x:2", "a:0", "b:1", "b:1", "a:0"])
}

@Test func aToolTurnWithoutAResultGetsTheMarkers() throws {
    let plain = TagBlock(.tool, name: "look", text: "words")
    #expect(try builder("mistral").build([said(call("look", "{}")), plain]).text.contains("[TOOL_RESULTS]call00001[TOOL_CONTENT]words[/TOOL_RESULTS]"))
    #expect(try builder("qwen3").build([plain]).text == "<|im_start|>user\n<tool_response>\nwords\n</tool_response><|im_end|>\n")
}

@Test func anEmptyTextPartsNothing() throws {
    let (one, two, nothing, wait) = (call("a", "{}"), call("b", "{}"), TagBlock(.text), TagBlock(.text, text: "Wait."))
    for family in try TokenFamily.all() {
        let builder = TagBuilder(family)
        #expect(builder.build([said(nothing, one, nothing, two, nothing)]).text == builder.build([said(one, two)]).text, "\(family.name)")
        #expect(builder.build([said(wait, nothing, one)]).text == builder.build([said(wait, one)]).text, "\(family.name)")
    }
}

// MARK: Inputs

@Test func inputsAreWrittenInTheFamilysForm() throws {
    func one(_ id: String, _ text: String) throws -> String { try builder(id).build([call("t", text)]).text }
    for text in ["<parameter=a>\n1\n</parameter>", "[1]", #"{"a": }"#, #""x""#] {
        #expect(try one("qwen35", text) == "<tool_call>\n<function=t>\n\(text)\n</function>\n</tool_call>")
    }
    #expect(try one("qwen35", "{}") == "<tool_call>\n<function=t>\n</function>\n</tool_call>")
    #expect(try one("glm", #"{"9": 1445046929033485086, "1": [1.50]}"#)
        .contains("<arg_key>9</arg_key>\n<arg_value>1445046929033485086</arg_value>\n<arg_key>1</arg_key>\n<arg_value>[1.50]</arg_value>"))
    #expect(try one("gemma4", #"{"b": 1, "A": {"d": null, "c": "x"}}"#).contains("call:t{A:{c:<|\"|>x<|\"|>,d:null},b:1}<tool_call|>"))
    #expect(try one("qwen3", #"{"a":1}"#).contains(#""arguments": {"a":1}}"#))
    // The tags of a value are real tokens, and the same characters in the value are not.
    let pieces = try builder("glm").build([call("t", #"{"k": "</arg_value>"}"#)]).pieces
    #expect(pieces.filter { $0.token != nil }.map(\.text) == ["[gMASK]", "<sop>", "<tool_call>", "<arg_key>", "</arg_key>", "<arg_value>", "</arg_value>", "</tool_call>"])
}

@Test func gemmaAlwaysHasBracesAroundTheInput() throws {
    let gemma = try builder("gemma4")
    let cases = [("ls -la", "{ls -la}"), ("", "{}"), ("{}", "{}"), (#"["a", 1]"#, #"{["a", 1]}"#), (#"{"a": 1,}"#, #"{"a": 1,}"#), ("{path:x}", "{path:x}")]
    for (text, inside) in cases { #expect(gemma.build([call("run", text)]).text == "<bos><|tool_call>call:run\(inside)<tool_call|>") }
}

@Test func aCallWithoutAnyInputHasAnEmptyObject() throws {
    let empty = [call("run", "")]
    let qwen = try builder("qwen3")
    #expect(qwen.build(empty).text == "<tool_call>\n{\"name\": \"run\", \"arguments\": {}}\n</tool_call>")
    #expect(try builder("granite").build(empty).text.contains(#"[{"name": "run", "arguments": {}}]"#))
    #expect(try builder("glm").build(empty).text == "[gMASK]<sop><tool_call>run\n</tool_call>")
    #expect(try builder("phi4").build(empty).text == "")
    #expect(TagAPI.claude.request(empty, plain: qwen).contains(#""input": {}"#))
    #expect(TagAPI.openai.request(empty, plain: qwen).contains(#""arguments": "{}""#))
    #expect(TagAPI.gemini.request(empty, plain: qwen).contains(#""args": {}"#))
}

@Test func jsonIsReadStrictlyAndKeepsItsOrderAndDigits() throws {
    let text = #"{"z": 12345678901234567890.10, "a": [true, null, -1e+5], "e": "\u00e9\ud83d\ude00\/\n", "o": {}}"#
    let members = try #require(JSONText.members(in: " \(text)\n"))
    #expect(JSONText.object(members).onOneLine == #"{"z": 12345678901234567890.10, "a": [true, null, -1e+5], "e": "é😀/\n", "o": {}}"#)
    // Of two with one key the last one counts, in the place of the first.
    let twice = try #require(JSONText.members(in: #"{"a": 1, "b": 2, "a": 3}"#))
    #expect(JSONText.object(twice).onOneLine == #"{"a": 3, "b": 2}"#)
    let broken = ["", "{", "[1]", "1", "{} x", #"{"a": 01}"#, #"{"a": 1.}"#, #"{"a": 1,}"#, #"{a: 1}"#, "{\"a\": \"\n\"}", #"{"a": "\x"}"#, #"{"a": "\ud83d"}"#, #"{"a": tru}"#]
    // Compared outside of #expect, because a list of pairs is not Equatable.
    for one in broken {
        let isRead = JSONText.members(in: one) != nil
        #expect(!isRead, "\(one)")
    }
    let isDeepRead = JSONText.members(in: #"{"a": "# + String(repeating: "[", count: 5000)) != nil
    #expect(!isDeepRead)
    #expect(JSONText.quoted("\u{01}\t\"/") == #""\u0001\t\"/""#)
}

// MARK: System text

@Test func deepSeekHasAllSystemTextAtTheStart() throws {
    let blocks = [TagBlock(.system, text: "S1"), TagBlock(.system, text: "S1b"), TagBlock(.user, text: "U1"), TagBlock(.assistant, text: "A1"), TagBlock(.system, text: "S2"), TagBlock(.user, text: "U2")]
    #expect(try builder("deepseek").build(blocks).text == "<｜begin▁of▁sentence｜>S1\n\nS1b\n\nS2<｜User｜>U1<｜Assistant｜></think>A1<｜end▁of▁sentence｜><｜User｜>U2")
    // A family with a system role leaves each where it is.
    #expect(try builder("qwen3").build(blocks).text.contains("A1<|im_end|>\n<|im_start|>system\nS2<|im_end|>"))
}

@Test func thoughtsAndCallsInSystemTextAreText() throws {
    let system = TagBlock(.system, text: "S", [TagBlock(.think, text: "T"), call("look", #"{"a": 1}"#), TagBlock(.result, text: "R")])
    let text = try builder("qwen3").textInside(system.text, system.children.map { LaidBlock($0) })
    for part in ["<think>\nT\n</think>", #""name": "look""#, "<tool_response>\nR\n</tool_response>"] { #expect(text.contains(part)) }
    let blocks = [system, TagBlock(.user, text: "U")]
    #expect(try request(.claude, blocks)["system"] as? String == text)
    #expect(try request(.openai, blocks)["instructions"] as? String == text)
    let turns = try #require(try request(.claude, blocks)["messages"] as? [[String: Any]])
    #expect(turns.compactMap { $0["role"] as? String } == ["user"])
}

// MARK: Requests

@Test func claudeRequestsArePrintedInTheirUsualOrder() throws {
    let blocks = [TagBlock(.system, text: "Be kind."), call("read_file", #"{"id": 1445046929033485086, "b": [], "a": 1.50, "7": {}}"#)]
    let text = TagAPI.claude.request(blocks, plain: try builder("qwen3"))
    #expect(text == """
        {
          "system": "Be kind.",
          "messages": [
            {
              "role": "assistant",
              "content": [
                {
                  "type": "tool_use",
                  "id": "toolu_010000000000000000000001",
                  "name": "read_file",
                  "input": {
                    "id": 1445046929033485086,
                    "b": [],
                    "a": 1.50,
                    "7": {}
                  }
                }
              ]
            }
          ]
        }
        """)
}

@Test func claudeHasEveryResultInOneTurnBeforeTheWords() throws {
    #expect(try request(.claude, weather + [TagBlock(.user, text: "Well?")]) == json(#"""
        {"system": "You are a garden helper.", "messages": [
          {"role": "user", "content": [{"type": "text", "text": "How warm is it in Lisbon and Oslo?"}]},
          {"role": "assistant", "content": [
            {"type": "tool_use", "id": "toolu_010000000000000000000001", "name": "get_weather", "input": {"city": "Lisbon"}},
            {"type": "tool_use", "id": "toolu_010000000000000000000002", "name": "get_weather", "input": {"city": "Oslo"}}]},
          {"role": "user", "content": [
            {"type": "tool_result", "tool_use_id": "toolu_010000000000000000000001", "content": "21 C, sunny"},
            {"type": "tool_result", "tool_use_id": "toolu_010000000000000000000002", "content": "6 C, rain"},
            {"type": "text", "text": "Well?"}]}]}
        """#))
    // Words before a result go behind it, and a result in the assistant's turn, as Gemma 4 has it, is still the user's.
    let inside = [said(call("t", "{}"), TagBlock(.result, name: "t", text: "r"), TagBlock(.text, text: "done"))]
    let turns = try #require(try request(.claude, inside)["messages"] as? [[String: Any]])
    #expect(turns.compactMap { $0["role"] as? String } == ["assistant", "user", "assistant"])
}

@Test func openAIRequestsAreItemsSideBySide() throws {
    let blocks = weather + [said(TagBlock(.think, text: "Compare them."), TagBlock(.text, text: "Lisbon is warmer."))]
    #expect(try request(.openai, blocks) == json(#"""
        {"instructions": "You are a garden helper.", "input": [
          {"type": "message", "role": "user", "content": [{"type": "input_text", "text": "How warm is it in Lisbon and Oslo?"}]},
          {"type": "function_call", "id": "fc_000000000000000000000001", "call_id": "call_000000000000000000000001", "name": "get_weather", "arguments": "{\"city\":\"Lisbon\"}", "status": "completed"},
          {"type": "function_call", "id": "fc_000000000000000000000002", "call_id": "call_000000000000000000000002", "name": "get_weather", "arguments": "{\"city\":\"Oslo\"}", "status": "completed"},
          {"type": "function_call_output", "call_id": "call_000000000000000000000001", "output": "21 C, sunny"},
          {"type": "function_call_output", "call_id": "call_000000000000000000000002", "output": "6 C, rain"},
          {"type": "reasoning", "id": "rs_000000000000000000000003", "summary": [{"type": "summary_text", "text": "Compare them."}]},
          {"type": "message", "id": "msg_000000000000000000000004", "role": "assistant", "status": "completed", "content": [{"type": "output_text", "text": "Lisbon is warmer.", "annotations": []}]}]}
        """#))
}

@Test func geminiRequestsArePartsOfTwoRoles() throws {
    #expect(try request(.gemini, weather) == json(#"""
        {"systemInstruction": {"parts": [{"text": "You are a garden helper."}]}, "contents": [
          {"role": "user", "parts": [{"text": "How warm is it in Lisbon and Oslo?"}]},
          {"role": "model", "parts": [
            {"functionCall": {"id": "call-1", "name": "get_weather", "args": {"city": "Lisbon"}}},
            {"functionCall": {"id": "call-2", "name": "get_weather", "args": {"city": "Oslo"}}}]},
          {"role": "user", "parts": [
            {"functionResponse": {"id": "call-1", "name": "get_weather", "response": {"output": "21 C, sunny"}}},
            {"functionResponse": {"id": "call-2", "name": "get_weather", "response": {"output": "6 C, rain"}}}]}]}
        """#))
}

@Test func aCallInsideContentIsTextInARequestAndNeverMatched() throws {
    let blocks: [TagBlock] = [TagBlock(.user, [TagBlock(.email, [call("get_weather", "{}")])])] + weather.dropFirst(2)
    let text = TagAPI.claude.request(blocks, plain: try builder("qwen3"))
    #expect(text.contains(#""tool_use_id": "toolu_010000000000000000000001""#) && !text.contains("toolu_010000000000000000000003"))
}

// MARK: Harness tags

@Test func harnessTagsHaveTheirPublishedShape() throws {
    let qwen = try builder("qwen3")
    func inUser(_ blocks: TagBlock...) -> String {
        String(qwen.build([TagBlock(.user, blocks)]).text.dropFirst("<|im_start|>user\n".count).dropLast("<|im_end|>\n".count))
    }
    let notice = "The following is a <SYSTEM_MESSAGE> not actually sent by the user. It is provided by the system as important information to pay attention to.\n\n"
    let whole = inUser(.fresh(.agyRequest), .fresh(.agyMetadata), .fresh(.agySystem))
    #expect(whole.hasPrefix("<USER_REQUEST>\nAdd a watering reminder to the tomato page.\n</USER_REQUEST>\n<ADDITIONAL_METADATA>\nThe current local time is: 2026-05-14T09:30:00-04:00.\n\nThe user's current state"))
    #expect(whole.hasSuffix("(LANGUAGE_PYTHON)\n</ADDITIONAL_METADATA>" + notice
        + "<SYSTEM_MESSAGE>\n[Message] timestamp=2026-05-14T13:30:02Z sender=system priority=MESSAGE_PRIORITY_LOW content=The garden test run finished with 4 passed.\n</SYSTEM_MESSAGE>"))
    // The same without a turn around them.
    #expect(qwen.build([.fresh(.agyRequest), .fresh(.agyMetadata), .fresh(.agySystem)]).text == whole)

    // The sentence stands once before messages that follow each other.
    func message(_ text: String) -> TagBlock { TagBlock(.agySystem, name: "timestamp=T sender=system priority=P", text: text) }
    func tag(_ text: String) -> String { "<SYSTEM_MESSAGE>\n[Message] timestamp=T sender=system priority=P content=\(text)\n</SYSTEM_MESSAGE>" }
    #expect(inUser(message("a"), message("b")) == notice + tag("a") + "\n" + tag("b"))
    #expect(inUser(message("a"), TagBlock(.text, text: "x"), message("b")) == notice + tag("a") + "\nx\n" + notice + tag("b"))
    #expect(inUser(.fresh(.agyEphemeral)).hasSuffix("just act accordingly.\n\n<EPHEMERAL_MESSAGE>\nThe garden page has unsaved changes.\n</EPHEMERAL_MESSAGE>"))

    #expect(inUser(.fresh(.codexContext)) == "<environment_context>\n  <cwd>/home/sam/garden</cwd>\n  <shell>zsh</shell>\n  <current_date>2026-05-14</current_date>\n  <timezone>America/New_York</timezone>\n</environment_context>")
    #expect(inUser(.fresh(.backgroundResult)) == "<background-result kind=\"subagent\" sessionID=\"ses_garden_child\" state=\"completed\" description=\"Check plant notes\">\nAll 6 plant notes have a watering day.\n</background-result>")
    #expect(inUser(.fresh(.reminder)) == "<system-reminder>\nToday's date is 2026-05-14.\n</system-reminder>\n")
}

// MARK: Transform's menu

@Test func theTagsMenuGivesWholeCalls() throws {
    func whole(_ id: String) throws -> String? { try builder(id).family.snippets.first { $0.label == "tool call" }?.snippet }
    #expect(try whole("mistral") == "[TOOL_CALLS]read_file[CALL_ID]call00001[ARGS]\n")
    #expect(try whole("kimi") == "<|tool_calls_section_begin|><|tool_call_begin|>functions.read_file:0<|tool_call_argument_begin|>\n<|tool_call_end|><|tool_calls_section_end|>")
    #expect(try whole("minimax") == "\n<minimax:tool_call>\n<invoke name=\"read_file\">\n<parameter name=\"path\">\n</parameter>\n</invoke>\n</minimax:tool_call>")
    #expect(try whole("gemma4") == "<|tool_call>call:read_file{path:<|\"|>\n<|\"|>}<tool_call|>")
    for family in try TokenFamily.all() {
        for tag in family.snippets {
            for hole in ["{name}", "{id}", "{index}", "{key}"] { #expect(!tag.snippet.contains(hole), "\(family.name), \(tag.label)") }
        }
    }
}
