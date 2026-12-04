import XCTest

/// Two things that made a dictation wait or lose its cleanup: a model server on this Mac that
/// had to load its model first, and an answer with a stray closing tag of the model's thinking.
final class FasterDictationTests: XCTestCase {
    private let ollama = AIProviderConfig(provider: .custom, model: "qwen3.8:27b-mlx")
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    // MARK: - Waking the model while the user speaks

    func testALocalServerIsWokenWhenNothingWasAskedOfItYet() {
        XCTAssertTrue(AIClient.shouldWarmUp(ollama, lastContact: nil, now: now))
        XCTAssertTrue(AIClient.shouldWarmUp(AIProviderConfig(provider: .custom, baseURL: "http://studio.local:1234/v1"), lastContact: nil, now: now))
    }

    func testAHostedProviderIsNeverWoken() {
        XCTAssertFalse(AIClient.shouldWarmUp(AIProviderConfig(provider: .gemini), lastContact: nil, now: now))
        XCTAssertFalse(AIClient.shouldWarmUp(AIProviderConfig(provider: .openAI), lastContact: nil, now: now))
        XCTAssertFalse(AIClient.shouldWarmUp(AIProviderConfig(provider: .custom, baseURL: "https://proxy.example.com/v1"), lastContact: nil, now: now))
        XCTAssertFalse(AIClient.shouldWarmUp(nil, lastContact: nil, now: now))
    }

    func testAServerAskedAMomentAgoIsNotWokenAgain() {
        XCTAssertFalse(AIClient.shouldWarmUp(ollama, lastContact: now.addingTimeInterval(-30), now: now))
        XCTAssertFalse(AIClient.shouldWarmUp(ollama, lastContact: now.addingTimeInterval(-AIClient.warmUpPause + 1), now: now))
        XCTAssertTrue(AIClient.shouldWarmUp(ollama, lastContact: now.addingTimeInterval(-AIClient.warmUpPause), now: now))
        XCTAssertTrue(AIClient.shouldWarmUp(ollama, lastContact: now.addingTimeInterval(-600), now: now))
    }

    func testTheWakingRequestCarriesNoDictationAndAsksForOneToken() throws {
        let body = AIClient.warmUpBody(for: ollama)
        XCTAssertEqual(body["model"] as? String, "qwen3.8:27b-mlx")
        XCTAssertEqual(body["max_tokens"] as? Int, 1)
        let messages = try XCTUnwrap(body["messages"] as? [[String: String]])
        XCTAssertEqual(messages, [["role": "user", "content": "OK"]])
        // Qwen3 would think first; the waking request switches that off like every other one.
        XCTAssertEqual(body["reasoning_effort"] as? String, "none")
        XCTAssertNil(AIClient.warmUpBody(for: AIProviderConfig(provider: .custom, model: "llama3.2"))["reasoning_effort"])
    }

    // MARK: - Who was asked when

    func testOnlyTheFirstOfTwoStartsMayWakeTheServer() {
        let contacts = AIClient.LocalContacts()
        XCTAssertTrue(contacts.claimWarmUp(for: ollama, now: now))
        XCTAssertFalse(contacts.claimWarmUp(for: ollama, now: now.addingTimeInterval(8)))
        XCTAssertTrue(contacts.claimWarmUp(for: ollama, now: now.addingTimeInterval(AIClient.warmUpPause)))
    }

    func testADictationThatAskedTheServerCountsAsContact() {
        let contacts = AIClient.LocalContacts()
        // Noted when the request leaves, not when the answer is back: a request still running or
        // one the server failed has asked it all the same.
        contacts.note(ollama, now: now)
        XCTAssertFalse(contacts.claimWarmUp(for: ollama, now: now.addingTimeInterval(1)))
        XCTAssertTrue(contacts.claimWarmUp(for: ollama, now: now.addingTimeInterval(61)))
    }

    func testAnotherModelOrServerIsWokenOnItsOwn() {
        let contacts = AIClient.LocalContacts()
        XCTAssertTrue(contacts.claimWarmUp(for: ollama, now: now))
        XCTAssertTrue(contacts.claimWarmUp(for: AIProviderConfig(provider: .custom, model: "qwen3.5:9b"), now: now))
        XCTAssertTrue(contacts.claimWarmUp(for: AIProviderConfig(provider: .custom, model: "qwen3.8:27b-mlx", baseURL: "http://127.0.0.1:1234/v1"), now: now))
        XCTAssertFalse(contacts.claimWarmUp(for: AIProviderConfig(provider: .gemini), now: now))
    }

    func testManyStartsAtOnceWakeTheServerOnce() {
        let contacts = AIClient.LocalContacts()
        let granted = Counter()
        DispatchQueue.concurrentPerform(iterations: 200) { _ in
            if contacts.claimWarmUp(for: ollama, now: now) { granted.add() }
        }
        XCTAssertEqual(granted.value, 1)
    }

    private final class Counter: @unchecked Sendable {
        private let lock = NSLock()
        private var count = 0
        func add() { lock.lock(); count += 1; lock.unlock() }
        var value: Int { lock.lock(); defer { lock.unlock() }; return count }
    }

    // MARK: - A stray closing tag of the thinking

    func testAStrayClosingTagLeavesTheAnswerAfterIt() {
        let answer = "Wir treffen uns am Mittwoch um zehn Uhr.\n</think>\n\nWir treffen uns am Mittwoch um zehn Uhr."
        XCTAssertEqual(AIClient.strippingReasoning(answer), "Wir treffen uns am Mittwoch um zehn Uhr.")
        XCTAssertEqual(AIClient.strippingReasoning("Gedanken ohne Anfang.</THINK>Die Antwort."), "Die Antwort.")
    }

    func testAStrayClosingTagAtTheEndKeepsTheTextBeforeIt() {
        XCTAssertEqual(AIClient.strippingReasoning("Wir treffen uns am Mittwoch.\n</think>\n"), "Wir treffen uns am Mittwoch.")
        XCTAssertEqual(AIClient.strippingReasoning("</think>"), "")
    }

    func testAnAnswerWithItsThinkingBlockStaysAsBefore() {
        XCTAssertEqual(AIClient.strippingReasoning("<think>Erst prüfen.</think>\n\nDie Antwort."), "Die Antwort.")
        XCTAssertEqual(AIClient.strippingReasoning("Kein Denkblock hier."), "Kein Denkblock hier.")
    }
}
