import SwiftUI
import Testing
@testable import SkyfallOnboarding

@Suite("Nacre's mark")
struct ShellTests {
    private let square = CGRect(x: 0, y: 0, width: 100, height: 100)

    @Test("Both drawings are four ribs and a base, and stay in their square", arguments: [0, 0.5, 1])
    func staysInside(open: Double) {
        for shell in [Shell.fine, .bold] {
            let pieces = shell.outlines(in: square, open: open)
            #expect(pieces.count == 5)
            for piece in pieces {
                #expect(!piece.isEmpty)
                #expect(square.contains(piece.boundingRect))
            }
        }
    }

    @Test("The voice spreads the ribs and leaves the base")
    func opens() {
        let rest = Shell.bold.outlines(in: square), open = Shell.bold.outlines(in: square, open: 1)
        #expect(open[0].boundingRect.minX < rest[0].boundingRect.minX)
        #expect(open[3].boundingRect.maxX > rest[3].boundingRect.maxX)
        #expect(open[4].boundingRect == rest[4].boundingRect)
    }
}
