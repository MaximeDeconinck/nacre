import CoreGraphics
import Testing
@testable import SkyfallSession

/// Text typed after a shortcut must not carry its modifier: Safari dropped the
/// address typed after ⌘L.
@Suite struct TextEventTests {
    @Test func typedTextCarriesNoModifier() throws {
        for keyDown in [true, false] {
            let event = try #require(CGEventPoster().textEvent("https://youtube.com", keyDown: keyDown))
            #expect(event.flags.isEmpty)
        }
    }
}
