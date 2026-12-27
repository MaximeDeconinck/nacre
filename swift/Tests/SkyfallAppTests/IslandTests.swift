import Foundation
import Testing
import SkyfallSession
@testable import SkyfallApp

@MainActor
@Suite("The island beside the notch")
struct IslandTests {
    private let notch = CGRect(x: 663.5, y: 0, width: 185, height: 32)

    private func strip(room: CGFloat) -> IslandStage {
        var stage = IslandStage(notch: notch.size, phase: .strip, cardSize: .zero)
        stage.room = room
        return stage
    }

    @Test("The room is what the nearest menu or icon leaves, on the narrower side")
    func room() {
        let menus = [CGRect(x: 20, y: 0, width: 30, height: 33), CGRect(x: 513, y: 0, width: 49, height: 33)]
        let icons = [CGRect(x: 945, y: 4.5, width: 46, height: 24), CGRect(x: 880, y: 4.5, width: 49, height: 24)]
        #expect(NotchNeighbours.room(beside: notch, among: menus + icons) == 31.5)
        #expect(NotchNeighbours.room(beside: notch, among: menus) == 101.5)
        #expect(NotchNeighbours.room(beside: notch, among: []) == .infinity)
    }

    @Test("What macOS hides under the notch and what is on another display take no room")
    func hidden() {
        let under = CGRect(x: 740, y: 4.5, width: 34, height: 24), below = CGRect(x: 850, y: 982, width: 34, height: 24)
        #expect(NotchNeighbours.room(beside: notch, among: [under, below]) == .infinity)
    }

    @Test("Listening, it always keeps its distance", arguments: [0, 5, 20, 31.5, 35, 44, 60, 400] as [CGFloat])
    func distance(room: CGFloat) {
        let stage = strip(room: room), wing = (stage.size.width - notch.width) / 2
        #expect(wing == 0 || wing + IslandStage.gap <= room)
        #expect(stage.isUnder == (wing == 0))
        if !stage.isUnder {
            #expect(stage.edge + stage.markSide <= wing)
            #expect(stage.edge + stage.threadWidth <= wing)
            #expect(stage.markSide >= 16)
            #expect(stage.threadWidth < stage.markSide)
        } else {
            #expect(stage.size.height > notch.height)
        }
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
