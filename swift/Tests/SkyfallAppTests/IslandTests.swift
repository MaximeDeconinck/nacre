import Foundation
import Testing
import SkyfallSession
@testable import SkyfallApp

@MainActor
@Suite("The island beside the notch")
struct IslandTests {
    private let notch = CGRect(x: 663.5, y: 0, width: 185, height: 32)

    @Test("The room is what the nearest menu or icon leaves, on the narrower side")
    func room() {
        let menus = [CGRect(x: 20, y: 0, width: 30, height: 33), CGRect(x: 513, y: 0, width: 49, height: 33)]
        let icons = [CGRect(x: 945, y: 4.5, width: 46, height: 24), CGRect(x: 880, y: 4.5, width: 49, height: 24)]
        #expect(NotchNeighbours.room(beside: notch, among: menus + icons) == NotchRoom(left: 101.5, right: 31.5))
        #expect(NotchNeighbours.room(beside: notch, among: menus) == NotchRoom(left: 101.5))
        #expect(NotchNeighbours.room(beside: notch, among: []) == NotchRoom())
    }

    @Test("What macOS hides under the notch and what is on another display take no room")
    func hidden() {
        let under = CGRect(x: 740, y: 4.5, width: 34, height: 24), below = CGRect(x: 850, y: 982, width: 34, height: 24)
        #expect(NotchNeighbours.room(beside: notch, among: [under, below]) == NotchRoom())
    }

    @Test(
        "Listening, it keeps its distance on both sides and never goes lower than the notch",
        arguments: [0, 14, 20, 31, 31.5, 44, 65, 67, 400] as [CGFloat], [0, 14, 20, 31, 31.5, 44, 65, 67, 400] as [CGFloat]
    )
    func distance(left: CGFloat, right: CGFloat) {
        var stage = IslandStage(notch: notch.size, phase: .strip, cardSize: .zero)
        stage.room = NotchRoom(left: left, right: right)
        #expect(stage.size.height == notch.height)
        // How far the shape goes past the notch.
        let out = (left: stage.size.width / 2 - stage.shift - notch.width / 2, right: stage.size.width / 2 + stage.shift - notch.width / 2)
        #expect(out.left == 0 || out.left + IslandStage.gap <= left)
        #expect(out.right == 0 || out.right + IslandStage.gap <= right)
        #expect(stage.isOpen == (max(left, right) >= 31))
        guard stage.isOpen else { return }
        // What is drawn stays out of the notch, which hides it, and inside the shape.
        let hidden = out.left...(out.left + notch.width)
        for (x, shown) in [(stage.places.mark, true), (stage.places.thread, stage.showsThread)] where shown {
            #expect(x >= 6 && x + stage.threadWidth <= stage.size.width - 6 + 0.001)
            #expect(x + stage.threadWidth < hidden.lowerBound || x > hidden.upperBound)
        }
        #expect(stage.markSide >= 16)
    }

    @Test("Menus up to the notch leave the right side, and room on both sides makes them mirror each other")
    func sides() {
        var stage = IslandStage(notch: notch.size, phase: .strip, cardSize: .zero)
        stage.room = NotchRoom(left: 14, right: 67)
        #expect(stage.wings == .right(58) && stage.showsThread)
        stage.room = NotchRoom(left: 14, right: 40)
        #expect(stage.wings == .right(32) && !stage.showsThread)
        stage.room = NotchRoom(left: 101.5, right: 31.5)
        #expect(stage.wings == .both(23) && stage.shift == 0)
        #expect(abs(stage.places.mark - (stage.size.width - stage.places.thread - stage.threadWidth)) < 0.001)
        // A request opens around the notch again.
        stage.phase = .row
        #expect(stage.shift == 0 && stage.showsThread)
    }

    @Test("The thread is straight once nobody speaks and nothing is being done")
    func straight() {
        let motion = ThreadMotion()
        var now = Date(timeIntervalSinceReferenceDate: 0), wave = motion.rest()
        func run(_ mood: PearlThread.Mood, level: Double, for seconds: Double) {
            for _ in 0..<Int(seconds * 60) {
                now += 1.0 / 60
                wave = motion.step(to: now, mood: mood, level: level, drifts: true)
            }
        }
        run(.working, level: 0, for: 1)
        #expect(wave.swing > 0.3)
        run(.listening, level: 0, for: 1.2)
        // Less than a hundredth of a point: `Wakeful` stops the frames here.
        #expect(wave.swing < 0.001)
        #expect(motion.rest().swing == 0)
        // The noise of a room.
        #expect(MicLevel.voice(rms: 0) == 0)
        #expect(MicLevel.voice(rms: 1) == 1)
    }
}
