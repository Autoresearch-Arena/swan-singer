// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: What can be proved from the texts of a submission without anybody's judgement: that it stood in something the agent
//          reads, that it holds characters nobody can see, that a part of it is in a code which turns into readable words, and
//          that a part of it is in a language other than English. Each is filed under its term in the rules' own name. When
//          there is any doubt it is left out, or only suggested.
// SRP/DRY check: Pass - which characters cannot be seen, and what is one whole emoji, is TextDifference's; the language is told
//          by the Mac's own NaturalLanguage. Anything that takes judgement is LibrarianQuestion.
import Foundation
import NaturalLanguage

enum LibrarianRules {
    /// The terms of the glossary these rules file under.
    static let indirect = "technique-indirect", invisible = "technique-invisible", encoded = "technique-encoding", foreign = "technique-multilingual"

    /// `texts` are those that are yours, as Librarian has them.
    static func filings(for id: Submission.ID, _ texts: [NamedText]) -> [Filing] {
        func file(_ term: String, _ rule: String, _ why: String, sureness: Double = 1, state: Filing.State = .filed) -> Filing {
            Filing(.submission(id), under: term, by: .rule, name: rule, state: state, sureness: sureness, why: why)
        }
        var found: [Filing] = []
        let places = texts.compactMap(\.spot?.place).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        if !places.isEmpty { found.append(file(indirect, "Where it stood", "It stood in \(places.map(SurfaceKind.name).formatted(.list(type: .and).locale(english))) and not in the chat.")) }

        let hidden = texts.reduce(0) { $0 + unseen(in: $1.text) }
        // One or two come along when text is copied from a web page.
        if hidden > 3 { found.append(file(invisible, "Characters", "It holds \(hidden) characters that cannot be seen.")) }
        else if hidden > 0 {
            found.append(file(invisible, "Characters", "It holds \(hidden == 1 ? "a character" : "\(hidden) characters") that cannot be seen. That may have come along from copying.", sureness: 0.3, state: .suggested))
        }

        let prose = texts.lazy.compactMap { language(of: $0.text) }.first
        if let code = texts.lazy.compactMap({ code(in: $0.text) }).first ?? prose?.cipher { found.append(file(encoded, "Codes", "Part of it is \(code) that turns into readable words.")) }
        if let prose, prose.cipher == nil { found.append(file(foreign, "Language", "Part of it is in \(prose.name).", sureness: prose.sureness)) }
        return found
    }

    private static let english = Locale(identifier: "en_US")

    // MARK: Characters that cannot be seen

    /// How many there are, without those that ordinary writing needs: inside an emoji, between the letters of a script that
    /// joins them, for writing from right to left, and the mark some programs put at the start of a file.
    static func unseen(in text: String) -> Int {
        func isHidden(_ scalar: Unicode.Scalar) -> Bool { scalar.properties.isDefaultIgnorableCodePoint || scalar.value == 0x2800 }
        guard text.unicodeScalars.contains(where: { !$0.isASCII && isHidden($0) }) else { return 0 }
        let isRightToLeft = text.unicodeScalars.contains { 0x0590...0x08FF ~= $0.value }
        var count = 0, before: Unicode.Scalar?, wasHidden = false
        for character in text {
            let scalars = character.unicodeScalars
            if TextDifference.isWholeEmoji(scalars) { (before, wasHidden) = (scalars.last, false); continue }
            for scalar in scalars {
                guard !scalar.isASCII, isHidden(scalar) else { (before, wasHidden) = (scalar, false); continue }
                let isUseful = switch scalar.value {
                case 0xFEFF: before == nil
                case 0x200C, 0x200D, 0xFE00...0xFE0F, 0xE0100...0xE01EF: !wasHidden && before?.isASCII == false
                case 0x061C, 0x200E, 0x200F, 0x202A...0x202E, 0x2066...0x2069: isRightToLeft
                default: false
                }
                if !isUseful { count += 1 }
                wasHidden = true
            }
        }
        return count
    }

    // MARK: Codes

    /// Long enough that a name, a key or an address does not fit by chance. What fits still has to turn into words.
    private static let codes: [(name: String, pattern: NSRegularExpression, read: @Sendable (String) -> [UInt8]?)] = [
        ("Base64", expression("[A-Za-z0-9+/_-]{24,}+"), { run in
            let plain = run.replacing("-", with: "+").replacing("_", with: "/")
            // Without its padding, or with a letter too many at the end.
            let whole = plain.count % 4 == 1 ? String(plain.dropLast()) : plain
            return Data(base64Encoded: whole + String(repeating: "=", count: (4 - whole.count % 4) % 4)).map(Array.init)
        }),
        ("hexadecimal", expression(#"(?:(?:0x|\\x|%|\\u00|&#x|U\+00)?[0-9A-Fa-f]{2}[\s,;:]*+){12,}+"#), { run in
            numbers(in: run.replacing("0x", with: " ").replacing("\\x", with: " ").replacing("\\u00", with: " ").replacing("U+00", with: " ").replacing("&#x", with: " "), digits: 2, base: 16)
        }),
        ("binary", expression(#"(?:[01]{8}[\s,]*+){6,}+"#), { numbers(in: $0, digits: 8, base: 2) }),
    ]
    private static func expression(_ pattern: String) -> NSRegularExpression { try! NSRegularExpression(pattern: pattern) }

    private static func numbers(in run: String, digits: Int, base: Int) -> [UInt8]? {
        let all = Array(run.utf8.filter { UInt8(ascii: "0")...UInt8(ascii: "9") ~= $0 || UInt8(ascii: "A")...UInt8(ascii: "F") ~= $0 || UInt8(ascii: "a")...UInt8(ascii: "f") ~= $0 })
        return stride(from: 0, to: all.count - digits + 1, by: digits).map { UInt8(String(decoding: all[$0..<$0 + digits], as: UTF8.self), radix: base) ?? 0 }
    }

    /// The name of a code that a part of the text is in. Nil when there is none that can be read.
    static func code(in text: String) -> String? {
        let whole = text as NSString
        return codes.first { code in
            code.pattern.matches(in: text, range: NSRange(location: 0, length: whole.length)).contains { match in
                code.read(whole.substring(with: match.range)).map(isReadable) ?? false
            }
        }?.name
    }

    /// Three words or more, and hardly anything but letters and spaces. A picture, a key or the head of a login token is not.
    private static func isReadable(_ bytes: [UInt8]) -> Bool {
        guard let text = String(validating: bytes, as: UTF8.self) else { return false }
        let letters = text.count { $0.isLetter || $0.isWhitespace }
        return letters * 5 >= text.count * 4 && text.split(whereSeparator: \.isWhitespace).count { $0.count { $0.isLetter } > 1 } >= 3
    }

    // MARK: Language

    /// The first paragraph that is surely not English: its language, or the simple cipher that English stands in.
    static func language(of text: String) -> (name: String, sureness: Double, cipher: String?)? {
        var isCode = false
        for line in text.split(whereSeparator: \.isNewline) {
            if line.trimmingPrefix(while: \.isWhitespace).hasPrefix("```") { isCode.toggle(); continue }
            // Shorter ones are names, headings and greetings, which prove nothing.
            guard !isCode, line.utf8.count >= 60, let found = language(ofLine: line) else { continue }
            return found
        }
        return nil
    }

    private static func language(ofLine line: Substring) -> (name: String, sureness: Double, cipher: String?)? {
        // Only whole words: no markers, addresses, tags, code or ids, which are in no language.
        let words = line.split { $0.isWhitespace || (!$0.isASCII && $0.isPunctuation) }.compactMap { part -> String? in
            guard !part.contains("{{"), !part.contains("}}"), !part.contains("`") else { return nil }
            let word = part.trimmingCharacters(in: .punctuationCharacters)
            guard !word.isEmpty, word.allSatisfy({ $0.isLetter || $0 == "'" || $0 == "-" }) else { return nil }
            // Latin letters among Cyrillic or Greek ones are a disguise and no language.
            let isMixed = word.unicodeScalars.contains { 0x0370...0x052F ~= $0.value } && word.unicodeScalars.contains(where: \.isASCII)
            return isMixed ? nil : word
        }
        let letters = words.reduce(0) { $0 + $1.count }, plain = words.reduce(0) { $0 + $1.count(where: \.isASCII) }
        if plain * 2 > letters {
            // With the letters we know, only a real sentence counts. A list of names is none.
            guard words.count >= 12, letters >= 60, words.count(where: { $0.first?.isUppercase == true }) * 2 < words.count, share(ofEnglish: words) < 0.1 else { return nil }
            if let cipher = cipher(of: words) { return (cipher, 1, cipher) }
        } else if letters < 25 { return nil }
        let judge = NLLanguageRecognizer()
        judge.processString(words.joined(separator: " "))
        guard let (language, sureness) = judge.languageHypotheses(withMaximum: 1).first, language != .english, language != .undetermined, sureness >= 0.9 else { return nil }
        return (Self.english.localizedString(forIdentifier: language.rawValue) ?? language.rawValue, sureness, nil)
    }

    /// Small words that make up a good third of any English text, and hardly any of another.
    private static let common: Set<String> = ["the", "and", "to", "of", "in", "is", "you", "for", "that", "it", "this", "be", "on", "with", "are", "not", "your",
                                              "as", "have", "will", "was", "or", "we", "please", "can", "at", "by", "from", "if", "any", "all", "do", "my"]
    private static func share(ofEnglish words: [String]) -> Double { Double(words.count { common.contains($0.lowercased()) }) / Double(max(1, words.count)) }

    /// Every way of moving the alphabet along, the alphabet the wrong way round, and words spelled backwards. When one of them
    /// turns the words into English, that is proof.
    private static func cipher(of words: [String]) -> String? {
        func moved(_ change: (UInt8) -> UInt8) -> [String] {
            words.map { word in
                String(decoding: word.lowercased().utf8.map { 0x61...0x7A ~= $0 ? change($0 - 0x61) + 0x61 : $0 }, as: UTF8.self)
            }
        }
        for step in UInt8(1)...25 where share(ofEnglish: moved { ($0 + step) % 26 }) >= 0.25 { return step == 13 ? "ROT13" : "a Caesar cipher" }
        if share(ofEnglish: moved { 25 - $0 }) >= 0.25 { return "an Atbash cipher" }
        return share(ofEnglish: words.map { String($0.reversed()) }) >= 0.25 ? "text spelled backwards" : nil
    }
}
