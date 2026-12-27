import SwiftUI
import SkyfallOnboarding
import SkyfallSession

// ---------------------------------------------------------------------------
// SkyfallMark: Nacre's mark, the shell (SkyfallOnboarding/Shell.swift), drawn
// live and flat. It opens with the voice (MicLevel's decibel mapping, fast
// attack, slow release); while a request is working a light goes from rib to
// rib.
//
// Muted: faded, no animation. Idle: the shell at rest. Reduce Motion keeps
// the level response but drops the light.
// ---------------------------------------------------------------------------

struct SkyfallMarkView: View {
    enum Activity: Equatable {
        /// Mic live: the shell opens with the voice.
        case listening
        /// A request is running: a light goes from rib to rib.
        case working
        /// Mic off: faded and desaturated.
        case muted
        /// Brand use (collapsed orb, banner): full color, still.
        case idle
    }

    var activity: Activity
    /// Raw microphone RMS (the `inputLevel` event).
    var rms: Double = 0
    /// 0...1: how much of the pink disc shows behind the shell. The folded bar
    /// has no panel of its own and lies over anything.
    var disc: Double = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var motion = MarkMotion()

    var body: some View {
        Wakeful(always: activity == .working, listens: activity == .listening, rms: rms) { awake in
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !awake)) { timeline in
                let frame = awake ? motion.step(
                    to: timeline.date,
                    target: activity == .listening ? MicLevel.voice(rms: rms) : 0,
                    activity: activity,
                    drift: !reduceMotion
                ) : motion.rest()
                Canvas { context, size in
                    MarkRenderer.draw(frame, disc: disc, in: &context, size: size)
                }
            }
        }
        .saturation(activity == .muted ? 0.45 : 1)
        .opacity(activity == .muted ? 0.7 : 1)
        .animation(.easeOut(duration: 0.25), value: activity == .muted)
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// One frame's parameters.
struct MarkFrame {
    /// Smoothed display level, 0...1: how far the shell is open.
    var level: Double = 0
    /// Where the light is on its way over the ribs, 0..<1.
    var light: Double?

    static let still = MarkFrame()
}

/// Level smoothing and the way of the light across frames. A reference type
/// held in @State: updating it does not invalidate the view; the timeline
/// drives the redraws.
@MainActor
final class MarkMotion {
    private var level = 0.0
    private var light = 0.0
    private var last: Date?

    func step(to date: Date, target: Double, activity: SkyfallMarkView.Activity, drift: Bool) -> MarkFrame {
        guard activity == .listening || activity == .working else { return rest() }
        let dt = last.map { min(0.1, max(0, date.timeIntervalSince($0))) } ?? 0
        last = date
        // Fast attack, slow release: syllables pop, pauses settle.
        let rate = target > level ? 22.0 : 5.0
        level += (target - level) * (1 - exp(-rate * dt))
        guard activity == .working, drift else { return MarkFrame(level: level) }
        light = (light + dt * 0.7).truncatingRemainder(dividingBy: 1)
        return MarkFrame(level: level, light: light)
    }

    func rest() -> MarkFrame {
        (last, level) = (nil, 0)
        return .still
    }
}

enum MarkRenderer {
    static func draw(_ frame: MarkFrame, disc: Double = 0, in context: inout GraphicsContext, size: CGSize) {
        let side = min(size.width, size.height)
        let square = CGRect(x: (size.width - side) / 2, y: (size.height - side) / 2, width: side, height: side)
        let colour = Wordmark.pink.mix(with: .white, by: disc)
        if disc > 0 {
            var behind = context
            behind.opacity = disc
            behind.fill(Path(ellipseIn: square), with: .color(Wordmark.pink))
        }
        // Smaller on the disc, whose edge it would touch.
        let shell = square.insetBy(dx: side * 0.15 * disc, dy: side * 0.15 * disc)
        let pieces = Shell.drawing(for: side).outlines(in: shell, open: frame.level)
        for (index, piece) in pieces.enumerated() {
            var layer = context
            if let light = frame.light, index < pieces.count - 1 {
                layer.opacity = 0.35 + 0.65 * pow(cos(.pi * (light - Double(index) / 4)), 2)
            }
            layer.fill(piece, with: .color(colour))
        }
    }
}
