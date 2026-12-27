import Foundation
import Testing
@testable import SkyfallCore

@Suite struct RememberedTests {
    @Test func theSameWordsGetTheSameAnswer() {
        let known = Remembered(), key = Remembered.key("v1/systemone", "Is this a bill?")
        #expect(known[key] == nil)
        known.keep(Data("yes".utf8), for: key)
        #expect(known[key] == Data("yes".utf8))
        #expect(known[Remembered.key("v1/systemone", "Is this a quote?")] == nil)
        #expect(known[Remembered.key("v1/chat/completions", "Is this a bill?")] == nil)
    }

    @Test func theOldestGoFirst() {
        let known = Remembered(most: 100)
        for index in 0..<10 { known.keep(Data(repeating: 0, count: 20), for: Remembered.key("p", "\(index)")) }
        #expect(known[Remembered.key("p", "0")] == nil)
        #expect(known[Remembered.key("p", "9")] != nil)
        // One that would push out all the others is not kept.
        known.keep(Data(repeating: 0, count: 90), for: Remembered.key("p", "big"))
        #expect(known[Remembered.key("p", "big")] == nil)
        #expect(known[Remembered.key("p", "9")] != nil)
    }
}
