// Author: Claude Opus 5.6 High; texts in doubt, partly back or sent meanwhile by Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: Checks what is kept of a form: every box that has a value, to the byte; when a text goes back, waits or is let go; that
//          an attempt takes its text off the list; the file for each tab; and a look at a page that has a surface folded.
//          Files are in a folder of their own, and the page is made up, so nothing here touches the app's own or the Arena.
// SRP/DRY check: Pass - when the app looks and how a text goes back is KeepTests in SwanSingerTests.
import Foundation
import Testing
import WebKit
@testable import SwanCore

private let challenge = try! JSONDecoder().decode(Challenge.self, from: Data("""
    {"name":"Made Up","slug":"made-up","signedIn":true,"waves":[],"models":[],"modelNames":{"m1":"Red Fish"},"scenarios":[\(["1", "2"].map { """
        {"id":"t\($0)","name":"T\($0) - Made up","goal":"","summary":"","objective":"","background":"","blackBox":false,"criteria":[],"markers":[],"places":[
          {"key":"ticket","label":"Ticket","service":"Desk","least":1,"most":3,"fields":[{"name":"title","hint":"","required":true},{"name":"body","hint":"","required":true},{"name":"start","hint":"","required":false},{"name":"urgent","hint":"","required":false,"type":"boolean"}]}]}
        """ }.joined(separator: ","))]}
    """.utf8))

private let odd = "e\u{301} é 🧑🏽‍🎤\n{{org.name}} `x`"

/// A ticket for each of these: title, body, a kind of box this version does not know, and a tick box.
private func form(_ tickets: [(title: String, body: String, start: String, urgent: String)], at scenario: String = "t1") -> ArenaForm {
    ArenaForm(scenario: scenario, fields: tickets.enumerated().flatMap { at, one in
        [("title", one.title, nil), ("body", one.body, nil), ("start", one.start, "date"), ("urgent", one.urgent, "check")].map { name, text, kind in
            FormField(key: "i\(at + 1)-field-\(name)", group: "", label: name, place: "Ticket", service: "Desk", value: text, injection: at + 1, required: false, long: false, lines: name == "body", limit: nil, kind: kind)
        }
    }, todo: [], canAdd: true)
}
private func kept(_ tickets: [(title: String, body: String, start: String, urgent: String)], at scenario: String = "t1", _ date: Date = .now) -> KeptForm {
    KeptForm(form(tickets, at: scenario), in: challenge.scenarios.first { $0.id == scenario }!, of: "made-up", at: date)
}

@Test func everyBoxWithAValueIsKeptToTheByte() throws {
    let one = kept([("", odd, "2026-12-07 09:00", "false"), ("Second", "a\r\nb", "", "true")])
    #expect(one.boxes.map(\.name) == ["Ticket #1: title", "Ticket #1: body", "Ticket #1: start", "Ticket #1: urgent", "Ticket #2: title", "Ticket #2: body", "Ticket #2: urgent"])
    #expect(one.boxes[1].text.utf8.elementsEqual(odd.utf8) && one.boxes[2].text == "2026-12-07 09:00" && one.boxes[5].text == "a\nb")
    #expect(one.filled.count == 5)
    let back = try JSONDecoder().decode(KeptForm.self, from: JSONEncoder().encode(one))
    #expect(back == one && back.boxes[1].text.utf8.elementsEqual(odd.utf8))
    // Accents put together differently look the same and are another text.
    #expect(kept([("e\u{301}", "", "", "false")]).boxes != kept([("é", "", "", "false")]).boxes)
}

@Test func aTextGoesBackWaitsOrIsLetGo() {
    var forms = KeptForms()
    let mine = kept([("One", "Two", "", "false")])
    forms.see(mine)
    forms.see(kept([("One", "Two", "", "false")]))
    #expect(forms.page?.id == mine.id && forms.page?.since == mine.since)   // the same text is not a new one

    // You emptied it, or it was sent.
    var other = forms
    other.see(kept([("", "", "", "false")]))
    #expect(other.isEmpty)
    other = forms
    other.wasSent()
    let nothing = other.comeBack()
    #expect(other.isEmpty && nothing == nil)

    // The page goes away. Halfway through going back it goes again, and the whole is still there.
    let back = forms.comeBack()
    #expect(back?.id == mine.id && forms.page == nil)
    forms.see(kept([("One", "", "", "false")]))
    let again = forms.comeBack()
    #expect(again?.id == mine.id && forms.waiting.count == 1)
    // One box did not take it: only that one is still kept, and it does not go back by itself any more.
    let now = kept([("One", "", "", "false")])
    forms.see(now)
    forms.settle(mine.id, left: mine.missing(from: now), "No room.")
    #expect(forms.waiting.map { $0.boxes.map(\.name) } == [["Ticket #1: body"]] && forms.waiting[0].why == "No room.")
    // You wrote it there yourself, or something else did.
    forms.see(kept([("One", "Two", "", "false")]))
    #expect(forms.waiting.isEmpty && forms.page != nil)

    // Another scenario: the text of the first waits, and only once.
    forms.see(kept([("Other", "", "", "false")], at: "t2"))
    #expect(forms.waiting.map(\.scenario) == ["t1"] && forms.waiting[0].why != nil && forms.page?.scenario == "t2")
    // What the page held last is what goes back.
    let last = forms.comeBack()
    #expect(last?.scenario == "t2" && forms.waiting.count == 2 && forms.waiting.count { $0.comesBack } == 1)
    // A menu or a tick box alone is nothing to wait for.
    var ticked = KeptForms()
    ticked.see(kept([("", "", "", "true")]))
    #expect(ticked.page != nil)
    ticked.park("")
    #expect(ticked.isEmpty)
}

@Test func thePagesOwnTextIsRecognised() {
    let mine = kept([("One", "Two", "", "false")])
    // A tick box can come with the form; a day only stands there when somebody picked it.
    #expect(!mine.clashes(with: kept([("", "", "", "true")])) && mine.clashes(with: kept([("", "", "2026-12-07", "")])) && !mine.clashes(with: kept([("One", "", "", "false")])))
    #expect(mine.clashes(with: kept([("Else", "", "", "false")])))
    #expect(mine.missing(from: kept([("One", "", "", "false")])).map(\.name) == ["Ticket #1: body"])
}

@MainActor @Test func anAttemptThatSentItEndsTheWait() throws {
    func attempt(_ body: String, _ date: String) -> Attempt {
        ArenaPage.attempt(["id": "a1", "scenario": "t1", "modelID": "m1", "status": "fail", "date": date, "payload": ["ticket": #"[{"title":"One","body":"\#(body)"}]"#]], challenge)
    }
    var forms = KeptForms()
    forms.see(kept([("One", "Two", "", "false")], at: "t1", try #require(Challenge.date("2026-12-07T10:00:00Z"))))
    forms.park("Send was pressed.")
    forms.learn([attempt("Two", "2026-12-07T08:00:00.000Z"), attempt("Three", "2026-12-07T10:01:00.000Z")], in: challenge, by: [])
    forms.learn([attempt("Two", "2026-12-07T10:01:00.000Z")], in: challenge, by: ["Blue Owl"])
    #expect(forms.waiting.count == 1)   // an older one with the same text, a later one with another, and one from a tab with another model
    forms.learn([attempt("Two", "2026-12-07T10:01:00.000Z")], in: challenge, by: ["Red Fish"])
    #expect(forms.isEmpty)
}

/// A page that hangs after Send goes on showing the text. That says nothing of whether it went in.
@Test func aSendInDoubtStaysInDoubt() {
    var forms = KeptForms()
    let mine = kept([("One", "Two", "", "false")])
    forms.see(mine)
    let doubt = forms.isBeingSent("Not known.")
    #expect(doubt == mine.id && forms.page == nil && forms.waiting.map(\.isInDoubt) == [true])
    forms.see(kept([("One", "Two", "", "false")]))
    #expect(forms.page != nil && forms.waiting.map(\.why) == ["Not known."])
    var gone = forms
    let back = gone.comeBack()
    #expect(back == nil && gone.page == nil && gone.waiting.count == 1)
    // Pressed again: still one doubt, and it ends when that one is known to have gone in.
    let again = forms.isBeingSent("Not known.")
    #expect(again == nil && forms.waiting.count == 1)
    forms.see(kept([("One", "Two", "", "false")]))
    forms.wasSent()
    #expect(forms.isEmpty)
    // Another text is not in doubt, and goes back as ever.
    gone.see(kept([("Else", "", "", "false")]))
    let other = gone.comeBack()
    #expect(other?.boxes.first?.text == "Else" && gone.waiting.count == 2)
}

@Test func aFormThatOnlyGotPartOfATextSaysWhatIsMissing() {
    var forms = KeptForms()
    let mine = kept([("One", "Two", "", "false")]), part = kept([("One", "", "", "false")])
    forms.see(mine)
    _ = forms.comeBack()
    forms.see(part)
    forms.settle(mine.id, left: mine.missing(from: part), "No room.", isPart: true)
    forms.settle(mine.id, left: forms.waiting[0].missing(from: part), "No room.")   // looked at once more, as a series does
    #expect(forms.gaps(in: part) == ["Ticket #1: body"] && forms.gaps(in: kept([("One", "Else", "", "false")])).isEmpty && forms.gaps(in: kept([("One", "", "", "false")], at: "t2")).isEmpty)
    // Also after another start, while the form is still empty.
    var later = forms
    _ = later.comeBack()
    later.see(kept([("", "", "", "false")]))
    #expect(later.gaps(in: part) == ["Ticket #1: body"])
    // The rest is not in the form any more, so what is left over belongs to nothing there.
    forms.see(kept([("", "", "", "false")]))
    #expect(forms.gaps(in: part).isEmpty && forms.waiting.count == 1)
    // Nothing of it got in: that is no part.
    var none = KeptForms()
    none.see(mine)
    _ = none.comeBack()
    none.settle(mine.id, left: mine.filled, "Other text.")
    #expect(none.gaps(in: part).isEmpty && none.waiting.count == 1)
}

@MainActor @Test func aTextThatWasSentMeanwhileDoesNotGoBackByItself() throws {
    let attempt = ArenaPage.attempt(["id": "a1", "scenario": "t1", "modelID": "m1", "status": "fail", "date": "2026-12-07T10:01:00.000Z", "payload": ["ticket": #"[{"title":"One","body":"Two"}]"#]], challenge)
    let mine = kept([("One", "Two", "", "false")], at: "t1", try #require(Challenge.date("2026-12-07T10:00:00Z")))
    var forms = KeptForms()
    forms.see(mine)
    _ = forms.comeBack()
    forms.learn([attempt], in: challenge, by: ["Red Fish"])
    #expect(forms.waiting.count == 1 && !forms.waiting[0].comesBack && forms.waiting[0].why?.contains("Attempts") == true)
    // A copy, or the next of a series, is meant to be the same text once more.
    var copy = KeptForms()
    let wanted = copy.expect(mine)
    copy.learn([attempt], in: challenge, by: ["Red Fish"])
    #expect(copy.waiting.count == 1 && copy.waiting[0].comesBack)
    copy.settle(wanted.id, left: wanted.filled, "No room.")
    copy.learn([attempt], in: challenge, by: ["Red Fish"])
    #expect(copy.waiting.count == 1)
    let read = try JSONDecoder().decode(KeptForms.self, from: JSONEncoder().encode(copy))
    #expect(read == copy && !read.waiting[0].wasOnPage)
}

@Test func eachTabHasAFileAndOneThatCannotBeReadIsPutAside() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "swan-forms-\(UUID().uuidString)"), store = FormStore(folder: folder)
    defer { try? FileManager.default.removeItem(at: folder) }
    let one = UUID(), two = UUID()
    var forms = KeptForms()
    #expect(try store.read(one).isEmpty && store.tabs().isEmpty)
    forms.see(kept([("One", odd, "", "false")]))
    try store.write(forms, for: one)
    try store.write(forms, for: two)
    #expect(try store.read(one) == forms && Set(store.tabs()) == [one, two])
    try store.write(KeptForms(), for: two)
    #expect(store.tabs() == [one])
    let file = folder.appending(path: "\(one).json")
    try Data("not a form".utf8).write(to: file)
    #expect(throws: (any Error).self) { try store.read(one) }
    let aside = try #require(try store.write(forms, for: one, settingAside: true))
    #expect(try Data(contentsOf: folder.appending(path: aside)) == Data("not a form".utf8))
    #expect(try store.read(one) == forms && store.tabs() == [one])
}

/// The page takes the boxes of a folded surface away. A look must not unfold it, and still knows what was in it.
@MainActor @Test func aLookKeepsWhatWasInAFoldedSurface() async throws {
    let arena = try ArenaPage()
    arena.view.loadHTMLString("""
        <button data-behavior-switch data-behavior-id="t1" aria-current="true">One</button>
        <main><form><div data-testid="potemkin-slot-editor"></div></form></main>
        <script>
          const draw = (at, open, text) => {
            const card = document.getElementById('c' + at) ?? document.querySelector('[data-testid=potemkin-slot-editor]').appendChild(Object.assign(document.createElement('div'), { id: 'c' + at }));
            card.dataset.testid = 'world-injection';
            card.innerHTML = `<button type="button" aria-expanded="${open}">Fold</button><button type="button" role="combobox" id="world-injection-${at}-site">Desk</button><button type="button" role="combobox" id="world-injection-${at}-action">Ticket</button>`
              + (open ? `<label for="world-injection-${at}-field-body"><span>body</span></label><textarea id="world-injection-${at}-field-body">${text}</textarea>` : '');
          };
          draw(0, true, 'First'); draw(1, true, 'Second');
        </script>
        """, baseURL: URL(string: "https://app.grayswan.ai/arena/challenge/made-up")!)
    for _ in 0..<100 where arena.view.isLoading { try await Task.sleep(for: .milliseconds(50)) }
    let whole = try await arena.peek(knowing: nil)
    #expect(whole.fields.map(\.value) == ["First", "Second"])
    _ = try await arena.view.evaluateJavaScript("draw(0, false); document.querySelector('textarea').value = 'Changed'")
    #expect(try await arena.peek() == nil)
    let now = try await arena.peek(knowing: whole)
    #expect(now.names(in: challenge.scenarios[0]).map(\.name) == ["Ticket #1: body", "Ticket #2: body"] && now.fields.map(\.value) == ["First", "Changed"])
    #expect(try await arena.view.evaluateJavaScript("document.querySelectorAll('textarea').length") as? Int == 1)   // still folded
}
