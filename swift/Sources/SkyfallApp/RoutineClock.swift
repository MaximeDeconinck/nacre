import AppKit
import SkyfallCore
import SkyfallSession

/// Offers each routine when its hour has come, or starts it when it was told
/// not to ask. Never while something runs, the screen is locked, or a sentence
/// is being typed.
@MainActor
final class RoutineClock {
    private var timer: Timer?
    private let store: RoutineStore
    private let session: () -> RealSession?
    private let isFree: () -> Bool
    /// Seconds since the person last touched the Mac.
    var idle: () -> Double = {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
    }
    var isLocked: () -> Bool = {
        (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool ?? false
    }

    init(store: RoutineStore = RoutineStore(), session: @escaping () -> RealSession?, isFree: @escaping () -> Bool) {
        (self.store, self.session, self.isFree) = (store, session, isFree)
        let timer = Timer(timeInterval: 20, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        timer.tolerance = 5
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() { timer?.invalidate() }

    /// What to do about a routine that is due, given how long the Mac was left.
    enum Turn: Equatable { case wait, offer, start }
    static func turn(asks: Bool, idle: Double) -> Turn {
        // Asked of somebody who is there, between two sentences.
        if asks { return (3...120).contains(idle) ? .offer : .wait }
        return idle >= 60 ? .start : .wait
    }

    func tick(now: Date = Date()) {
        guard !store.all.isEmpty, let session = session(), isFree(), !isLocked(),
            let (routine, moment) = store.all.lazy.compactMap({ routine in routine.due(at: now).map { (routine, $0) } }).first
        else { return }
        switch Self.turn(asks: routine.asks, idle: idle()) {
        case .wait: return
        case .offer: guard session.offer(routine) else { return }
        case .start: session.startRoutine(routine)
        }
        store.update(routine.id) { $0.seen = moment }
    }
}
