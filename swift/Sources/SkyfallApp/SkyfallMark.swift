import SwiftUI
import SkyfallOnboarding
import SkyfallSession

// ---------------------------------------------------------------------------
// SkyfallMark: Nacre's mark (assets/app_icon_mark.svg), drawn live: a ball of
// sky, a pointer that flies over it, and a white and a pink bank of clouds.
// The clouds are the voice meter: their height follows the microphone
// (MicLevel's decibel mapping, fast attack, slow release) and they drift
// faster while the user speaks or a request is working; the pointer rises
// with the voice.
//
// Muted: flat clouds, faded, no animation. Idle: the full-color mark, still.
// Reduce Motion keeps the level response but drops the drift.
// ---------------------------------------------------------------------------

struct SkyfallMarkView: View {
    enum Activity: Equatable {
        /// Mic live: the clouds follow the voice.
        case listening
        /// A request is running: a steady, quicker drift.
        case working
        /// Mic off: flat and desaturated.
        case muted
        /// Brand use (collapsed orb, banner): full color, still.
        case idle
    }

    var activity: Activity
    /// Raw microphone RMS (the `inputLevel` event).
    var rms: Double = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var motion = MarkMotion()

    var body: some View {
        Wakeful(always: activity == .working, listens: activity == .listening, rms: rms) { awake in
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !awake)) { timeline in
                let frame = motion.step(
                    to: timeline.date,
                    target: activity == .listening ? MicLevel.display(rms: rms) : 0,
                    activity: activity,
                    drift: !reduceMotion
                )
                Canvas { context, size in
                    MarkRenderer.draw(frame, in: &context, size: size)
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
    /// Smoothed display level, 0...1.
    var level: Double
    /// Cloud phase, radians.
    var phase: Double
    /// Cloud height as a fraction of the ball's radius.
    var amplitude: Double

    static let still = MarkFrame(level: 0, phase: 0.9, amplitude: 0.2)
}

/// Level smoothing and phase accumulation across frames. A reference type
/// held in @State: updating it does not invalidate the view; the timeline
/// drives the redraws.
@MainActor
final class MarkMotion {
    private var level = 0.0
    private var phase = MarkFrame.still.phase
    private var breath = 0.0
    private var last: Date?

    func step(to date: Date, target: Double, activity: SkyfallMarkView.Activity, drift: Bool) -> MarkFrame {
        switch activity {
        case .idle:
            last = nil
            level = 0
            return .still
        case .muted:
            last = nil
            level = 0
            return MarkFrame(level: 0, phase: MarkFrame.still.phase, amplitude: 0.05)
        case .listening, .working:
            break
        }
        let dt = last.map { min(0.1, max(0, date.timeIntervalSince($0))) } ?? 0
        last = date
        // Fast attack, slow release: syllables pop, pauses settle.
        let rate = target > level ? 22.0 : 5.0
        level += (target - level) * (1 - exp(-rate * dt))
        breath += dt
        if drift {
            let speed = activity == .working ? 3.2 : 1.1 + 5.5 * level
            phase = (phase + dt * speed).truncatingRemainder(dividingBy: 2 * .pi)
        }
        let amplitude: Double
        if activity == .working {
            amplitude = 0.2 + 0.05 * sin(breath * 2.4)
        } else {
            amplitude = 0.11 + 0.36 * level
        }
        return MarkFrame(level: level, phase: phase, amplitude: amplitude)
    }
}

enum MarkRenderer {
    private static let skyBall = Gradient(stops: [
        .init(color: Color(hex: 0x1557FF), location: 0),
        .init(color: Color(hex: 0x4FA6FF), location: 0.45),
        .init(color: Color(hex: 0xBFE6FF), location: 1),
    ])

    static func draw(_ frame: MarkFrame, in context: inout GraphicsContext, size: CGSize) {
        let side = min(size.width, size.height)
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        // Leave room for the halo inside the frame.
        let r = side * 0.45
        let ball = Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r))

        // Pink halo: grows with the voice.
        if frame.level > 0.02 {
            var halo = context
            halo.addFilter(.blur(radius: side * 0.05))
            halo.opacity = 0.35 + 0.65 * frame.level
            halo.stroke(ball, with: .color(Color(hex: 0xFF8FBF)), lineWidth: side * 0.09)
        }

        context.fill(ball, with: .linearGradient(
            skyBall, startPoint: CGPoint(x: center.x, y: center.y - r), endPoint: CGPoint(x: center.x, y: center.y + r)
        ))

        var sky = context
        sky.clip(to: ball)
        // The shine of the upper left edge.
        do {
            var shine = sky
            shine.addFilter(.blur(radius: side * 0.06))
            shine.fill(
                Path(ellipseIn: CGRect(x: center.x - r * 0.85, y: center.y - r * 1.05, width: r * 1.1, height: r * 0.6)),
                with: .color(.white.opacity(0.4))
            )
        }
        let height = r * frame.amplitude
        sky.fill(
            cloudPath(center: center, r: r, base: 0.36, height: height, phase: frame.phase + 1.9),
            with: .color(Color(hex: 0xFFB8D6))
        )
        sky.fill(
            cloudPath(center: center, r: r, base: 0.58, height: height * 0.8, phase: frame.phase),
            with: .color(.white)
        )

        // An edge, or the white clouds would run out into a white bar.
        context.stroke(ball, with: .color(Color(hex: 0x8CCBFF).opacity(0.9)), lineWidth: max(0.75, side * 0.018))

        let pointer = pointerPath(
            center: CGPoint(x: center.x + r * 0.03, y: center.y - r * (0.16 + 0.08 * frame.level)),
            radius: r * 0.5 * (1 + 0.12 * frame.level)
        )
        let edge = StrokeStyle(lineWidth: r * 0.17, lineCap: .round, lineJoin: .round)
        do {
            var shadow = context
            shadow.addFilter(.blur(radius: side * 0.035))
            shadow.translateBy(x: 0, y: side * 0.035)
            shadow.fill(pointer, with: .color(Color(hex: 0x0B2F9E).opacity(0.55)))
            shadow.stroke(pointer, with: .color(Color(hex: 0x0B2F9E).opacity(0.55)), style: edge)
        }
        context.fill(pointer, with: .color(.white))
        context.stroke(pointer, with: .color(.white), style: edge)
    }

    /// A bank of clouds: round tops over the bottom of the ball.
    private static func cloudPath(center: CGPoint, r: CGFloat, base: CGFloat, height: CGFloat, phase: Double) -> Path {
        let steps = 48
        var path = Path()
        path.move(to: CGPoint(x: center.x - r * 1.1, y: center.y + r * 1.1))
        for step in 0...steps {
            let u = Double(step) / Double(steps) * 2 - 1 // -1...1 across the ball
            let top = pow(abs(sin(u * 2.6 + phase / 2)), 0.8)
            path.addLine(to: CGPoint(x: center.x + CGFloat(u) * r * 1.1, y: center.y + r * base - CGFloat(top) * height))
        }
        path.addLine(to: CGPoint(x: center.x + r * 1.1, y: center.y + r * 1.1))
        path.closeSubpath()
        return path
    }

    /// The pointer, its tip up and to the left. The round line around it
    /// rounds its corners.
    private static func pointerPath(center c: CGPoint, radius R: CGFloat) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: c.x - R * 0.72, y: c.y - R * 0.72))
        path.addLine(to: CGPoint(x: c.x + R * 0.86, y: c.y - R * 0.10))
        path.addLine(to: CGPoint(x: c.x + R * 0.14, y: c.y + R * 0.14))
        path.addLine(to: CGPoint(x: c.x - R * 0.10, y: c.y + R * 0.86))
        path.closeSubpath()
        return path
    }
}
