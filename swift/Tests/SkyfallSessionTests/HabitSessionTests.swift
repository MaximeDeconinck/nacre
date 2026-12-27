import Foundation
import Testing
@testable import SkyfallCore
@testable import SkyfallSession

/// Yeses remembered and routines, through the whole session.
@Suite struct HabitSessionTests {
    /// A page whose button d1 finds, but not surely enough to press it.
    private func page(_ label: String = "Add to cart") throws -> LiveHarness {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("skyfall-habit-\(UUID().uuidString).txt")
        try ["AXButton|\(label)|100|400|190|24", "AXButton|Reviews|400|400|190|24", "AXLink|Home|100|100|80|24"].joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
        let model = FakeModel()
        // The two picks disagree: it asks instead of pressing.
        model.decideResult = ModelDecision(index: 0, p: 0.97)
        model.shuffledResult = ModelDecision(index: 1, p: 0.97)
        let harness = LiveHarness(tree: url, elements: try parseTreeFile(url), appName: "Shop", model: model)
        harness.driver.screenFollowUpProvider = { _, _ in .complete }
        let defaults = try #require(UserDefaults(suiteName: "habit-session-\(UUID().uuidString)"))
        harness.driver.habits = HabitStore(defaults)
        harness.driver.routines = RoutineStore(defaults)
        harness.enableLive()
        return harness
    }

    private func done(_ harness: LiveHarness, _ count: Int) async throws {
        try await harness.collector.waitUntil { events in
            events.filter { if case .responseDone = $0 { true } else { false } }.count >= count
        }
    }

    @Test("After a yes, the same words press it at once; no, not that forgets it")
    func remembered() async throws {
        let harness = try page()
        harness.driver.submitRequest("go on then I'll take this one")
        try await done(harness, 1)
        try #require(harness.collector.all.lastProposedAction()?.kind == .ask)
        #expect(!harness.postedAnything())
        #expect(harness.driver.consumeAnswer("Yes."))
        try await done(harness, 2)
        #expect(harness.driver.habits?.all.map(\.control) == ["Add to cart"])
        harness.driver.submitRequest("um, go on then I'll take this one please")
        try await done(harness, 3)
        #expect(harness.collector.all.lastProposedAction()?.kind == .click)
        #expect(harness.collector.all.lastResponse() == .completed)
        harness.driver.submitRequest("no, not that")
        #expect(harness.driver.habits?.all.isEmpty == true)
    }

    @Test("What cannot be taken back is confirmed, never learnt")
    func risky() async throws {
        let harness = try page("Empty")
        harness.driver.submitRequest("go on then, I'm done with all this")
        try await done(harness, 1)
        #expect(harness.collector.all.lastProposedAction()?.kind == .ask)
        #expect(!harness.postedAnything())
        // The yes says which one it is, not to go ahead: that is still confirmed.
        #expect(harness.driver.consumeAnswer("Yes."))
        try await done(harness, 2)
        #expect(harness.collector.all.contains { if case .confirmRequest = $0 { true } else { false } })
        #expect(!harness.postedAnything())
        #expect(harness.driver.habits?.all.isEmpty == true)
    }

    @Test("Said once, kept; when its hour comes it is offered, and a yes makes the request")
    func routine() async throws {
        let harness = try page()
        harness.driver.submitRequest("every Monday at 9, click Reviews")
        try await done(harness, 1)
        let routine = try #require(harness.driver.routines?.all.first)
        #expect(routine.what == "click Reviews")
        #expect(!harness.postedAnything())
        #expect(harness.driver.offer(routine))
        try await done(harness, 2)
        #expect(harness.collector.all.lastProposedAction()?.kind == .ask)
        #expect(!harness.postedAnything())
        // One question at a time.
        #expect(!harness.driver.offer(routine))
        #expect(harness.driver.consumeAnswer("Yes."))
        try await done(harness, 3)
        #expect(harness.collector.all.lastProposedAction()?.kind == .click)
        #expect(harness.postedAnything())
    }

    @Test("A no leaves the routine for its next day")
    func notThisTime() async throws {
        let harness = try page()
        harness.driver.submitRequest("every Monday at 9, click Reviews")
        try await done(harness, 1)
        let routine = try #require(harness.driver.routines?.all.first)
        #expect(harness.driver.offer(routine))
        try await done(harness, 2)
        #expect(harness.driver.consumeAnswer("No."))
        try await Task.sleep(for: .milliseconds(300))
        #expect(!harness.postedAnything())
        #expect(harness.driver.routines?.all.count == 1)
    }
}
