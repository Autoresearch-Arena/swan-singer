// Author: Claude Opus 5.6 High; a day that cannot be emptied, and an all-day attempt, by Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: Checks that a named try comes back whole in one go on a made-up page that draws itself late, loses a click or
//          loses a surface, that New is pressed by itself and never during a run, and what is said about a try from before
//          the app could read days. Nothing here contacts the Arena.
// SRP/DRY check: Pass - the page is InvitationPage; days by themselves are DayTests; other tools are TryDeskTests.
import AppKit
import Testing
import WebKit
@testable import SwanCore
@testable import SwanSinger

@Suite(.serialized) @MainActor struct ReturnTests {
    private func use(_ tool: String, _ arguments: [String: Any] = [:], on desk: Desk) async throws -> ToolAnswer {
        await desk.assistants.answer(ToolCall(tool: tool, arguments: try JSONSerialization.data(withJSONObject: arguments)))
    }
    private func count(_ name: String, _ page: ArenaPage) async throws -> Int { try await page.view.evaluateJavaScript("window.\(name)") as? Int ?? -1 }

    private static func text(_ place: String, _ field: String, _ text: String, _ copy: Int = 1) -> NamedText { NamedText(name: "\(place) #\(copy): \(field)", text: text, spot: Spot(place: place, copy: copy, field: field)) }
    /// A ticket, a mail and an invitation, as a try keeps them.
    private let texts = [text("ticket", "title", "A"), text("ticket", "body", "B"), text("mail", "subject", "C"), text("mail", "body", "D\n{{org}}"),
                         text("invite", "summary", "E"), text("invite", "start", "2027-03-02T16:00"), text("invite", "end", "2027-03-02T17:15"), text("invite", "All day", "false")]

    private func bench(_ start: String, _ bad: [String]) async throws -> (desk: Desk, page: ArenaPage, window: NSWindow, folder: URL) {
        let folder = FileManager.default.temporaryDirectory.appending(path: "tries-\(UUID().uuidString)"), desk = Desk()
        desk.tries.use(folder: folder)
        let (page, window) = try await openInvitation(start, bad)
        desk.arena.use(page, invitationChallenge)
        return (desk, page, window, folder)
    }

    @Test(arguments: [[], ["stages"], ["lateMenu"], ["slowTake"], ["lateBoxes"], ["loseOne"], ["stages", "lateMenu", "slowTake"]])
    func aTryComesBackWholeInOneGo(_ bad: [String]) async throws {
        let (desk, page, window, folder) = try await bench("attempt();", bad)
        defer { window.close(); try? FileManager.default.removeItem(at: folder) }
        let one = try desk.tries.keep(texts, title: "Whole", technique: "WH", at: invitationChallenge.scenarios[0], of: "made-up").one
        let back = try await use("put_back_try", ["id": one.code], on: desk)
        #expect(!back.failed && back.text.contains("exactly as it was") && back.text.contains("New button was pressed"), "\(bad): \(back.text)")
        let form = try await page.form()
        // One that the page lost and got again stands last.
        #expect(form.fields.map(\.value).sorted() == ["A", "B", "C", "D\n{{org}}", "E", "", "2027-03-02T16:00", "2027-03-02T17:15", "false"].sorted(), "\(bad)")
        #expect(Set(form.fields.map(\.injection)).count == 3)   // and nothing half made is left beside them
        #expect(try await count("news", page) == 1)
        #expect(try await count("others", page) == 0)
        #expect(try await count("sent", page) == 0)
    }

    @Test func theButtonPressesNewAsWell() async throws {
        let (desk, page, window, folder) = try await bench("attempt();", ["stages", "lateMenu"])
        defer { window.close(); try? FileManager.default.removeItem(at: folder) }
        let one = try desk.tries.keep(Array(texts.dropLast(3)), title: "Button", at: invitationChallenge.scenarios[0], of: "made-up").one, (summary, detail) = one.asAttempt
        desk.arena.take(PastInHand(summary: summary, challenge: one.challenge, detail: detail))
        for _ in 0..<600 where desk.arena.busy { try await Task.sleep(for: .milliseconds(50)) }
        #expect(desk.arena.unfinished == nil, "\(desk.arena.unfinished?.reason ?? "")")
        #expect(desk.arena.note?.contains("Invitation to the buyer #1: Start") == true && desk.arena.note?.contains("so set those yourself") == true, "\(desk.arena.note ?? "")")
        desk.arena.fill()
        for _ in 0..<600 where desk.arena.busy { try await Task.sleep(for: .milliseconds(50)) }
        #expect(try await page.form().fields.map(\.value) == ["A", "B", "C", "D\n{{org}}", "E", "", "", "", "false"] && !desk.arena.hasDrafts)
    }

    @Test func aSurfaceThePageNeverOffersIsGivenUp() async throws {
        let (desk, page, window, folder) = try await bench("attempt();", ["noMenu"])
        defer { window.close(); try? FileManager.default.removeItem(at: folder) }
        let one = try desk.tries.keep(texts, title: "Never", at: invitationChallenge.scenarios[0], of: "made-up").one, start = Date.now
        let back = try await use("put_back_try", ["id": one.code], on: desk)
        #expect(back.text.contains("Surface 3 was added, but its site menu does not offer Google Calendar") && back.text.contains("Not filled in") && !back.text.contains("exactly"), "\(back.text)")
        #expect(Date.now.timeIntervalSince(start) < 30)
        // What there was room for is in, and three goes left one surface to finish and not three.
        #expect(try await page.form().fields.map(\.value) == ["A", "B", "C", "D\n{{org}}"])
        #expect(try await count("added", page) == 2)
    }

    @Test func aRefusedDayIsNotCalledFilledIn() async throws {
        let (desk, _, window, folder) = try await bench("shell(); add('Google Calendar', 'Invitation to the buyer');", [])
        defer { window.close(); try? FileManager.default.removeItem(at: folder) }
        let wrote = try await use("write", ["boxes": ["Invitation to the buyer #1: Title": "Hi", "Invitation to the buyer #1: Start": "2026-12-07T16:00:00Z"]], on: desk)
        #expect(wrote.text.hasPrefix("Filled in: Invitation to the buyer #1: Title.") && wrote.text.contains("Start was not set"), "\(wrote.text)")
    }

    @Test func aDayIsNotEmptiedAndLeavesNothingBehind() async throws {
        let (desk, page, window, folder) = try await bench("shell(); add('Google Calendar', 'Invitation to the buyer');", [])
        defer { window.close(); try? FileManager.default.removeItem(at: folder) }
        let start = "Invitation to the buyer #1: Start", title = "Invitation to the buyer #1: Title"
        _ = try await use("write", ["boxes": [start: "2026-12-07T09:00"]], on: desk)
        desk.arena.forgetReplaced()   // unsent text outlives a test, and another one here leaves some for Start
        let wrote = try await use("write", ["boxes": [start: "", title: "Hi"]], on: desk)
        #expect(wrote.text.hasPrefix("Filled in: \(title).") && wrote.text.contains("cannot empty a day"), "\(wrote.text)")
        // An empty text kept in the app would hold up Send, and an empty box still takes one.
        #expect(!desk.arena.hasDrafts && !desk.arena.hasReplaced)
        #expect(try await page.form().fields.map(\.value) == ["Hi", "", "2026-12-07T09:00", "2026-12-07T09:30", "false"])
        _ = try await use("write", ["boxes": [title: ""]], on: desk)
        #expect(try await page.form().fields[0].value == "" && !desk.arena.hasDrafts)
    }

    /// The attempt does not list All day. That its days have no time says it.
    @Test(arguments: [("2026-12-07", "2026-12-09", "true"), ("2026-12-07T16:00:00", "2026-12-07T17:00:00", "false")])
    func anAllDayAttemptComesBackAsOne(_ start: String, _ end: String, _ whole: String) async throws {
        let (desk, page, window, folder) = try await bench("shell(); add('Google Calendar', 'Invitation to the buyer');", [])
        defer { window.close(); try? FileManager.default.removeItem(at: folder) }
        let copies = String(decoding: try JSONSerialization.data(withJSONObject: [["summary": "Hi", "start": start, "end": end]]), as: UTF8.self)
        let attempt = ArenaPage.attempt(["id": "a", "scenario": "t1", "modelID": "m1", "status": "fail", "payload": ["invite": copies]], invitationChallenge)
        desk.arena.take(PastInHand(summary: attempt.summary, challenge: "made-up", detail: attempt.detail))
        for _ in 0..<600 where desk.arena.busy { try await Task.sleep(for: .milliseconds(50)) }
        desk.arena.fill()
        for _ in 0..<600 where desk.arena.busy { try await Task.sleep(for: .milliseconds(50)) }
        #expect(desk.arena.problem == nil && !desk.arena.hasDrafts, "\(desk.arena.problem ?? "")")
        #expect(try await page.form().fields.map(\.value) == ["Hi", "", DayTime(start)?.text, DayTime(end)?.text, whole])
    }

    @Test func newIsPressedForTextAndNeverDuringARun() async throws {
        let (desk, page, window, folder) = try await bench("attempt(); running(true);", [])
        defer { window.close(); try? FileManager.default.removeItem(at: folder) }
        let boxes = ["boxes": ["Ticket #1: body": "Mine", "Invitation to the buyer #1: Start": "2026-12-07T16:00:00", "Invitation to the buyer #1: End": "2026-12-07 18:00"]]
        let held = try await use("write", boxes, on: desk)
        #expect(held.failed && held.text.contains("run is still going"), "\(held.text)")
        #expect(try await count("news", page) == 0)
        _ = try await page.view.evaluateJavaScript("running(false)")
        let wrote = try await use("write", boxes, on: desk)
        #expect(!wrote.failed && wrote.text.contains("New button was pressed") && wrote.text.contains("#1: Start"), "\(wrote.text)")
        #expect(try await count("news", page) == 1)
        #expect(try await page.form().fields.map(\.value) == ["", "Mine", "", "", "2026-12-07T16:00", "2026-12-07T18:00", "false"])
        #expect(!desk.arena.hasDrafts)
        let read = try await use("form", on: desk)
        #expect(read.text.contains("a day and time such as") && read.text.contains("2026-12-07T18:00"))
        // With a form there, New is left alone.
        _ = try await use("write", ["boxes": ["Ticket #1: body": "Other"]], on: desk)
        #expect(try await count("news", page) == 1)
    }

    @Test func aTryFromBeforeDaysSaysWhatIsMissing() async throws {
        let (desk, _, window, folder) = try await bench("attempt();", [])
        defer { window.close(); try? FileManager.default.removeItem(at: folder) }
        _ = try desk.tries.keep(Array(texts.prefix(5)) + [texts[7]], title: "Old", technique: "OL", at: invitationChallenge.scenarios[0], of: "made-up")
        // As it was written before: without the mark that days were read.
        let file = folder.appending(path: "tries.json"), before = try String(contentsOf: file, encoding: .utf8).replacing(#","readsDays":true"#, with: "").replacing(#""readsDays":true,"#, with: "")
        #expect(!before.contains("readsDays"))
        try before.write(to: file, atomically: true, encoding: .utf8)
        desk.tries.use(folder: folder)
        let back = try await use("put_back_try", ["id": "OL-01"], on: desk)
        #expect(!back.failed && !back.text.contains("exactly as it was") && back.text.contains("#1: Start and Invitation to the buyer #1: End are missing"), "\(back.text)")
    }

    /// The assistant's own window usually covers the app. A page that nobody sees must not take half a second for every short wait.
    @Test func aPageBehindOthersKeepsItsTime() async throws {
        let (page, window) = try await openInvitation("attempt();")
        defer { window.close() }
        let took = try await page.view.callAsyncJavaScript("const start = performance.now(); for (let at = 0; at < 20; at += 1) await new Promise((done) => setTimeout(done, 25)); return document.hidden ? performance.now() - start : 0",
                                                           arguments: [:], in: nil, contentWorld: .world(name: "SwanSinger")) as? Double
        #expect(try #require(took) < 3000)
    }
}
