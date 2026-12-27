import Testing
@testable import SkyfallApp

@Suite @MainActor struct RoutineClockTests {
    @Test("Asked of somebody who is there and not typing; started alone when nobody is")
    func turns() {
        #expect(RoutineClock.turn(asks: true, idle: 1) == .wait)
        #expect(RoutineClock.turn(asks: true, idle: 10) == .offer)
        #expect(RoutineClock.turn(asks: true, idle: 900) == .wait)
        #expect(RoutineClock.turn(asks: false, idle: 10) == .wait)
        #expect(RoutineClock.turn(asks: false, idle: 90) == .start)
    }
}
