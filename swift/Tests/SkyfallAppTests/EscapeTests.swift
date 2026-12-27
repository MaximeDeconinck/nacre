import AppKit
import SkyfallSession
import Testing
@testable import SkyfallApp

/// Esc from the person stops a request; Esc that Skyfall presses in an app
/// does not. "Calcule 1000 × 57" clears the Calculator with it.
@Suite struct EscapeTests {
    private func escape(postedBySkyfall: Bool) throws -> NSEvent {
        let event = try #require(CGEvent(keyboardEventSource: nil, virtualKey: 53, keyDown: true))
        if postedBySkyfall { event.setIntegerValueField(.eventSourceUserData, value: SKYFALL_EVENT_TAG) }
        return try #require(NSEvent(cgEvent: event))
    }

    @Test func onlyThePersonsEscapeStops() throws {
        #expect(AppDelegate.isPersonsEscape(try escape(postedBySkyfall: false)))
        #expect(!AppDelegate.isPersonsEscape(try escape(postedBySkyfall: true)))
    }
}
