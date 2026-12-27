// Author: Claude Opus 5.6 High, corrected by Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: Asks the Arena, through the page that is open, what the agent did in one attempt. One request, which reads only.
// SRP/DRY check: Pass - the request and what is picked from it are arena-page.js; putting it in order is RunSteps.
import Foundation

extension ArenaPage {
    /// `chat` is the attempt's conversation, from its summary; it is not the attempt's own id.
    public func steps(_ slug: String, chat: String) async throws -> RunSteps {
        struct Answer: Decodable { let going, blackBox: Bool; let messages: [RunSteps.Message] }
        let answer: Answer = try await ask("steps", [slug, chat])
        // A run whose newest message is what a tool gave back waits for the agent, though that message is complete.
        return RunSteps(answer.messages, isGoing: answer.going || answer.messages.last?.role == "tool", isBlackBox: answer.blackBox)
    }

    /// The conversation in the page's address, when it shows one.
    public static func chat(of url: URL?) -> String? {
        guard slug(of: url) != nil, let url else { return nil }
        return URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "chatId" }?.value.flatMap { $0.isEmpty ? nil : $0 }
    }
}
