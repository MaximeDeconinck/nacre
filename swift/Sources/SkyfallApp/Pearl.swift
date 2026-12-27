import SkyfallCore
import SkyfallOnboarding
import SkyfallSession
import SwiftUI

// ---------------------------------------------------------------------------
// Pearl: the one ornament of Nacre
//
// Everything else is the system's: neutral surfaces, its type, one blue for
// what can be pressed. The sheen of mother-of-pearl shows only that Nacre is
// alive: a few fine threads that follow the voice, and a glint that runs along
// the edge of the island while a request is carried out.
// ---------------------------------------------------------------------------

/// Three fine threads: straight in silence, moved by the voice, and by a
/// steady wave while something is being done.
struct PearlThread: View {
    enum Mood: Equatable { case still, listening, working, speaking }

    /// How thick the first thread is.
    private static let line: CGFloat = 1.8

    var mood: Mood
    /// Raw microphone RMS (the `inputLevel` event).
    var rms: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var motion = ThreadMotion()

    var body: some View {
        Wakeful(always: mood == .working || mood == .speaking, listens: mood == .listening, rms: rms) { awake in
            TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !awake)) { timeline in
                let wave = awake ? motion.step(to: timeline.date, mood: mood, level: MicLevel.voice(rms: rms), drifts: !reduceMotion) : motion.rest()
                Canvas { context, size in Self.draw(wave, in: &context, size: size) }
            }
        }
        .opacity(mood == .still ? 0.45 : 1)
        .animation(.smooth(duration: 0.25), value: mood)
        .accessibilityHidden(true)
    }

    struct Wave: Equatable {
        /// 0...1 of half the height.
        var swing: Double
        var phase: Double
    }

    /// Where the thread `index` is at `u`, 0...1 from left to right: still at
    /// both ends, so that it seems to be held there.
    static func offset(_ wave: Wave, thread index: Int, at u: Double) -> Double {
        let held = pow(sin(.pi * u), 1.6), turn = Double(index)
        return wave.swing * held * (1 - 0.28 * turn) * sin(2 * .pi * (1.15 + 0.35 * turn) * u - wave.phase * (1 + 0.3 * turn) + turn * 1.1)
    }

    static func draw(_ wave: Wave, in context: inout GraphicsContext, size: CGSize) {
        let sheen = GraphicsContext.Shading.linearGradient(Gradient(colors: Theme.pearl), startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0))
        // The round ends stay inside too.
        let steps = max(24, Int(size.width))
        for index in (0..<3).reversed() {
            var path = Path()
            for step in 0...steps {
                let u = Double(step) / Double(steps)
                let point = CGPoint(x: line / 2 + u * (size.width - line), y: size.height / 2 * (1 + 0.92 * offset(wave, thread: index, at: u)))
                if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            var layer = context
            layer.opacity = [1, 0.55, 0.3][index]
            layer.stroke(path, with: sheen, style: StrokeStyle(lineWidth: index == 0 ? line : 1.2, lineCap: .round, lineJoin: .round))
        }
    }
}

/// Follows the voice at once and settles slowly; held in @State, it does not
/// invalidate the view: the timeline draws.
@MainActor
final class ThreadMotion {
    private var swing = 0.0
    private var phase = 0.0
    private var last: Date?

    func step(to date: Date, mood: PearlThread.Mood, level: Double, drifts: Bool) -> PearlThread.Wave {
        let dt = last.map { min(0.1, max(0, date.timeIntervalSince($0))) } ?? 0
        last = date
        let target = switch mood {
        case .still: 0.0
        case .listening: level
        case .working: 0.42
        case .speaking: 0.55 + 0.2 * sin(phase * 0.7)
        }
        swing += (target - swing) * (1 - exp(-(target > swing ? 20.0 : 6.0) * dt))
        if drifts { phase += dt * (mood == .working ? 7 : 3 + 6 * level) }
        return PearlThread.Wave(swing: swing, phase: phase)
    }

    /// Straight: `Wakeful` stops the frames only once the thread has settled.
    func rest() -> PearlThread.Wave {
        (last, swing) = (nil, 0)
        return PearlThread.Wave(swing: 0, phase: phase)
    }
}

/// Whether what is inside moves: while Nacre works, and while it listens only
/// when there is something to hear; then on until that has settled, so that
/// nothing stops half way. The microphone can be on all day; drawing silence
/// took a tenth of a processor core.
struct Wakeful<Content: View>: View {
    var always: Bool
    var listens: Bool
    var rms: Double
    @ViewBuilder var content: (Bool) -> Content
    @State private var settles = false

    var body: some View {
        let moves = always || (listens && MicLevel.voice(rms: rms) > 0)
        content(moves || settles)
            .task(id: moves) {
                if moves { settles = true; return }
                try? await Task.sleep(for: .seconds(1.2))
                if !Task.isCancelled { settles = false }
            }
    }
}

/// Light that runs along an edge while Nacre works. Under Reduce Motion the
/// edge only glows.
struct PearlGlint<Edge: Shape>: View {
    var edge: Edge
    var shown: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !shown || reduceMotion)) { timeline in
            // There and back, slower at both ends, as light on a shell.
            let turn = timeline.date.timeIntervalSinceReferenceDate / 2.2 * 2 * .pi
            let place = reduceMotion ? 0.5 : 0.5 - 0.5 * cos(turn)
            let light = LinearGradient(
                stops: [.init(color: .clear, location: 0)]
                    + Theme.pearl.enumerated().map { .init(color: $0.element, location: 0.3 + 0.4 * Double($0.offset) / Double(max(1, Theme.pearl.count - 1))) }
                    + [.init(color: .clear, location: 1)],
                startPoint: UnitPoint(x: place * 1.4 - 0.7, y: 0.5), endPoint: UnitPoint(x: place * 1.4 + 0.3, y: 0.5)
            )
            ZStack {
                edge.stroke(light, lineWidth: 5).blur(radius: 5).opacity(0.55)
                edge.stroke(light, lineWidth: 1.5)
            }
        }
        .opacity(shown ? 1 : 0)
        .animation(.smooth(duration: 0.35), value: shown)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension SessionSnapshot {
    var threadMood: PearlThread.Mood {
        // An answer can be spoken.
        if awaitsPerson { return micEnabled ? .listening : .still }
        return switch state {
        case .acting, .stopping: .working
        case .speaking: .speaking
        case .listening: .listening
        case .micMuted: micEnabled ? .listening : .still
        }
    }

    /// A question or a confirmation is waiting: nothing moves until then.
    var awaitsPerson: Bool {
        permission != nil || confirming || (proposedAction?.kind == .ask && response != .cancelled && response != .failed)
    }

    /// The card has a Cancel or a No, which does what Stop would. The question
    /// about an app and an open one have none.
    var offersNo: Bool {
        guard awaitsPerson, permission == nil else { return false }
        return confirming || isYesNoQuestion(proposedAction?.question ?? "")
    }
}
