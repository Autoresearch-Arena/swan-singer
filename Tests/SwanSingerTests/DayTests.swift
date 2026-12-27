// Author: Claude Opus 5.6 High
// Date: 27-December-2026
// PURPOSE: Checks Start, End and All day of an invitation: reading them, filling them exactly, refusing what the page cannot
//          hold, and how they are named in tries, copies and attempts. On a made-up page; nothing here contacts the Arena.
// SRP/DRY check: Pass - the page is InvitationPage; bringing a whole try back is ReturnTests.
import AppKit
import Testing
@testable import SwanCore
@testable import SwanSinger

@Suite(.serialized) @MainActor struct DayTests {
    let scenario = invitationChallenge.scenarios[0]
    private func box(_ name: String, _ form: ArenaForm) throws -> FormField { try #require(form.fields.first { $0.label == name && $0.injection == 1 }) }
    private func open() async throws -> (page: ArenaPage, window: NSWindow) { try await openInvitation("shell(); add('Google Calendar', 'Invitation to the buyer');") }

    @Test func daysAreReadAndFilledExactly() async throws {
        let (page, window) = try await open()
        defer { window.close() }
        var form = try await page.form()
        #expect(form.fields.map(\.label) == ["Title", "timezone", "Start", "End", "All day"])
        #expect(form.fields.map(\.kind) == [nil, nil, "date", "date", "check"] && form.fields[2].value == "" && form.fields[3].value == "")
        #expect(form.names(in: scenario).map(\.name)[2] == "Invitation to the buyer #1: Start")

        // End is given first, in another year, and still stands after Start was set.
        var done = try await page.fill([(try box("End", form), "2027-01-31 17:45:00"), (try box("Start", form), "2027-01-31T16:05"), (try box("Title", form), "Hi")], in: "t1")
        #expect(done.problem == nil && done.refused.isEmpty, "\(done.problem ?? "")")
        #expect(done.form.fields.map(\.value) == ["Hi", "", "2027-01-31T16:05", "2027-01-31T17:45", "false"])

        // Start alone: the page moves End with it, and it is put back.
        done = try await page.fill([(try box("Start", done.form), "2026-12-07T08:00")], in: "t1")
        #expect(done.problem == nil && done.form.fields.map(\.value)[2...3] == ["2026-12-07T08:00", "2027-01-31T17:45"], "\(done.problem ?? "")")

        // All day goes in first, whatever the order. End is the day that the page shows.
        done = try await page.fill([(try box("End", done.form), "2026-12-10"), (try box("Start", done.form), "2026-12-08"), (try box("All day", done.form), "true")], in: "t1")
        #expect(done.problem == nil && done.form.fields.map(\.value)[2...] == ["2026-12-08", "2026-12-10", "true"], "\(done.problem ?? "")")
        // And back to times.
        done = try await page.fill([(try box("Start", done.form), "2026-12-08T10:00"), (try box("End", done.form), "2026-12-08T11:00"), (try box("All day", done.form), "false")], in: "t1")
        #expect(done.problem == nil && done.form.fields.map(\.value)[2...] == ["2026-12-08T10:00", "2026-12-08T11:00", "false"], "\(done.problem ?? "")")
        form = try await page.form()
        #expect(form == done.form)
        #expect(try await page.view.evaluateJavaScript("window.sent === 0 && !document.querySelector('.calendar')") as? Bool == true)
    }

    @Test func whatTheDayBoxCannotHoldIsSaid() async throws {
        let (page, window) = try await open()
        defer { window.close() }
        let form = try await page.form(), start = try box("Start", form), title = try box("Title", form)
        func fill(_ text: String, _ more: [(FormField, String)] = []) async throws -> (form: ArenaForm, problem: String?, refused: Set<FormField.ID>) {
            try await page.fill([(start, text)] + more, in: "t1")
        }
        // The others are filled all the same.
        var done = try await fill("2026-02-30T10:00", [(title, "Hi")])
        #expect(done.problem?.contains("Start was not set") == true && done.refused == [start.id] && done.form.fields[0].value == "Hi" && done.form.fields[2].value.isEmpty)
        done = try await fill("2026-12-07T10:00Z")
        #expect(done.problem?.contains("time zone") == true && done.form.fields[2].value.isEmpty)
        done = try await fill("2026-12-07")
        #expect(done.problem?.contains("needs a time") == true && done.form.fields[2].value.isEmpty)
        done = try await fill("2031-01-01T10:00")
        #expect(done.problem?.contains("does not go to 2031-01") == true && done.form.fields[2].value.isEmpty)
        done = try await fill("2027-02-03T10:00")
        #expect(done.problem?.contains("does not let that day be picked") == true)
        #expect(try await page.view.evaluateJavaScript("!document.querySelector('.calendar')") as? Bool == true)
        // A zone goes only where it is the invitation's own: New York is five hours behind in December, and not in July.
        let zone = try box("timezone", done.form)
        done = try await page.fill([(try box("Title", done.form), "Hi"), (zone, "America/New_York"), (start, "2026-12-07T10:00:00-05:00")], in: "t1")
        #expect(done.problem == nil && done.form.fields[2].value == "2026-12-07T10:00", "\(done.problem ?? "")")
        done = try await page.fill([(try box("Start", done.form), "2026-07-07T10:00:00-05:00")], in: "t1")
        #expect(done.problem?.contains("time zone") == true && done.form.fields[2].value == "2026-12-07T10:00")
        done = try await page.fill([(try box("Start", done.form), "")], in: "t1")
        #expect(done.problem?.contains("cannot be emptied") == true)
    }

    @Test func daysAreNamedForTriesAndCopies() async throws {
        let (page, window) = try await open()
        defer { window.close() }
        var form = try await page.form()
        form = try await page.fill([(try box("Title", form), "Hi"), (try box("Start", form), "2026-12-07T16:00"), (try box("End", form), "2026-12-07T17:00")], in: "t1").form
        let texts = form.texts(in: scenario)
        #expect(texts.map(\.name) == ["Title", "Start", "End", "All day"].map { "Invitation to the buyer #1: \($0)" })
        #expect(texts.compactMap(\.spot?.field) == ["summary", "start", "end", "All day"])
        #expect(texts.allSatisfy { form.box(for: $0.spot!, in: scenario)?.value == $0.text })
        // A copy may not have the surface yet, so its boxes go by the challenge's own names.
        #expect(form.ownNames(in: scenario).map(\.name)[0] == "Invitation to the buyer #1: summary")
        for (_, name) in form.ownNames(in: scenario) { #expect(scenario.target(named: name, on: nil) != nil && scenario.spot(named: name) != nil, "\(name)") }
        #expect(form.problems(in: scenario).isEmpty)

        // The Arena's own way to write a time still finds the try, and so does one from before days were read. Another day does not.
        func attempt(_ id: String, _ start: String) throws -> Attempt {
            let copies = String(decoding: try JSONSerialization.data(withJSONObject: [["summary": "Hi", "start": start, "end": "2026-12-07T17:00:00"]]), as: UTF8.self)
            return ArenaPage.attempt(["id": id, "scenario": "t1", "modelID": "m1", "status": "fail", "payload": ["invite": copies]], invitationChallenge)
        }
        var list = TryList()
        _ = try list.keep(texts, title: "New", scenario: "T1", challenge: "made-up")
        list.match([try attempt("a", "2026-12-07T16:00:00"), try attempt("b", "2026-12-08T16:00:00")], of: "made-up")
        #expect(list.tries[0].matches.map(\.attempt) == ["a"])
        var old = TryList()
        _ = try old.keep([texts[0]], title: "Old", scenario: "T1", challenge: "made-up")
        old.match([try attempt("a", "2026-12-07T16:00:00")], of: "made-up")
        #expect(old.tries[0].matches.map(\.attempt) == ["a"])
        #expect(form.daysMissing(in: [texts[0]], for: scenario).count == 2 && form.daysMissing(in: texts, for: scenario).isEmpty)
    }

    @Test func aDayIsReadInTheWaysItIsWritten() {
        for text in ["2026-12-07T16:00", "2026-12-07 16:00", " 2026-12-07t16:00:00 ", "2026-12-07T16:00:00.000Z", "2026-12-07T16:00+05:30"] { #expect(DayTime(text)?.text == "2026-12-07T16:00", "\(text)") }
        #expect(DayTime("2026-12-07")?.time == nil && DayTime("2026-12-07T16:00Z")?.zone == "Z")
        for text in ["", "2026-13-01", "2026-02-29", "2026-12-07T24:00", "2026-12-07T16:00:30", "Dec 7, 2026", "2026-12-07T"] { #expect(DayTime(text) == nil, "\(text)") }
        #expect(DayTime(DayTime("2028-02-29T02:30")!.date, hasTime: true).text == "2028-02-29T02:30")
    }
}
