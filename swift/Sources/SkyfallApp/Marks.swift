import SkyfallCore
import SwiftUI

/// What Nacre draws over the screen: strokes that look made by hand and are
/// drawn one after the other.
struct MarksView: View {
    var marks: [ScreenMark]
    var color: Color
    /// Snapshots show the finished drawing.
    var isDrawn = false
    @State private var progress = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // In an overlay: wide words must not move the other marks.
        Color.clear.overlay(alignment: .topLeading) { drawn }
            .onAppear { progress = 1 }
            .allowsHitTesting(false)
    }

    private var drawn: some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(marks.enumerated()), id: \.offset) { index, mark in
                let line = MarkShape(mark: mark, seed: index)
                let color = Self.colors[mark.color ?? ""] ?? color
                let part = isDrawn || reduceMotion ? 1 : progress
                if mark.shape == .emoji {
                    Text(mark.text ?? "").font(.system(size: mark.height * 0.8))
                        .frame(width: mark.width, height: mark.height)
                        .shadow(color: .black.opacity(0.25), radius: 6, y: 3)
                        .scaleEffect(isDrawn || reduceMotion ? 1 : 0.4 + 0.6 * progress).opacity(part)
                        .animation(.spring(response: 0.36, dampingFraction: 1).delay(Double(index) * 0.05), value: progress)
                        .offset(x: mark.x, y: mark.y)
                } else if mark.shape == .words {
                    Text(mark.text ?? "").font(.system(size: mark.height * 0.36, weight: .bold, design: .rounded))
                        .foregroundStyle(color).multilineTextAlignment(.center)
                        .shadow(color: .white.opacity(0.9), radius: 1.5).shadow(color: .black.opacity(0.3), radius: 8, y: 3)
                        .minimumScaleFactor(0.3)
                        .frame(width: 1000, height: mark.height * 1.6)
                        .opacity(part)
                        .animation(.easeOut(duration: 0.25), value: progress)
                        .offset(x: mark.x + mark.width / 2 - 500, y: mark.y - mark.height * 0.3)
                } else {
                // The white edge keeps it readable on any page.
                line.trim(from: 0, to: part).stroke(.white.opacity(0.85), style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
                line.trim(from: 0, to: part).stroke(color, style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round))
                    .shadow(color: .black.opacity(0.18), radius: 2, y: 1)
                    .animation(.easeOut(duration: 0.45).delay(min(Double(index) * 0.05, 0.6)), value: progress)
                }
                if let note = mark.text, mark.shape != .emoji, mark.shape != .words, !note.isEmpty {
                    Text(note)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(color, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .shadow(color: .black.opacity(0.2), radius: 4, y: 2)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: 260, alignment: .leading)
                        .offset(x: mark.x - 6, y: mark.y + mark.height + 14)
                        .opacity(part)
                }
            }
        }
    }

    private static let colors: [String: Color] = [
        "rouge": .red, "rose": .pink, "bleu": .blue, "vert": .green, "jaune": .yellow, "orange": .orange, "violet": .purple, "noir": .black, "blanc": .white,
    ]
}

/// One stroke, a little uneven.
struct MarkShape: Shape {
    var mark: ScreenMark
    var seed: Int

    func path(in _: CGRect) -> Path {
        let box = CGRect(x: mark.x, y: mark.y, width: mark.width, height: mark.height)
        var path = Path()
        func wobble(_ n: Int, _ size: Double) -> Double { sin(Double(seed * 7 + n) * 2.4) * size }
        switch mark.shape {
        case .circle:
            // A little more than once around, as a pen does.
            let around = box.insetBy(dx: -max(14, min(box.width * 0.12, 60)), dy: -max(8, box.height * 0.26))
            for step in 0...64 {
                let turn = Double(step) / 64 * 1.06, angle = turn * 2 * .pi - 2.1, grow = 1 + (turn - 0.5) * 0.06
                let point = CGPoint(x: around.midX + cos(angle) * around.width / 2 * grow, y: around.midY + sin(angle) * around.height / 2 * grow)
                step == 0 ? path.move(to: point) : path.addLine(to: point)
            }
        case .emoji, .words: break
        case .smiley, .sad, .wink:
            path.addEllipse(in: box)
            func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: box.minX + box.width * x, y: box.minY + box.height * y) }
            let eye = box.width * 0.055
            func dot(_ center: CGPoint) { path.addEllipse(in: CGRect(x: center.x - eye, y: center.y - eye * 1.4, width: eye * 2, height: eye * 2.8)) }
            dot(at(0.35, 0.38))
            if mark.shape == .wink {
                path.move(to: at(0.57, 0.40)); path.addQuadCurve(to: at(0.73, 0.40), control: at(0.65, 0.33))
            } else { dot(at(0.65, 0.38)) }
            if mark.shape == .sad {
                path.move(to: at(0.28, 0.74)); path.addQuadCurve(to: at(0.72, 0.74), control: at(0.5, 0.52))
            } else {
                path.move(to: at(0.24, 0.60)); path.addQuadCurve(to: at(0.76, 0.60), control: at(0.5, 0.94))
            }
        case .sun:
            let r = box.width / 2
            path.addEllipse(in: box.insetBy(dx: r * 0.48, dy: r * 0.48))
            for step in 0..<10 {
                let angle = Double(step) * .pi / 5
                path.move(to: CGPoint(x: box.midX + cos(angle) * r * 0.70, y: box.midY + sin(angle) * r * 0.70))
                path.addLine(to: CGPoint(x: box.midX + cos(angle) * r, y: box.midY + sin(angle) * r))
            }
        case .flower:
            let r = box.width / 2
            path.addEllipse(in: CGRect(x: box.midX - r * 0.2, y: box.minY + r * 0.5, width: r * 0.4, height: r * 0.4))
            for step in 0..<6 {
                let angle = Double(step) * .pi / 3, center = CGPoint(x: box.midX + cos(angle) * r * 0.46, y: box.minY + r * 0.7 + sin(angle) * r * 0.46)
                path.addEllipse(in: CGRect(x: center.x - r * 0.24, y: center.y - r * 0.24, width: r * 0.48, height: r * 0.48))
            }
            path.move(to: CGPoint(x: box.midX, y: box.minY + r * 1.42))
            path.addQuadCurve(to: CGPoint(x: box.midX, y: box.maxY), control: CGPoint(x: box.midX + r * 0.14, y: box.minY + r * 1.7))
            path.move(to: CGPoint(x: box.midX + r * 0.05, y: box.minY + r * 1.78))
            path.addQuadCurve(to: CGPoint(x: box.midX + r * 0.5, y: box.minY + r * 1.5), control: CGPoint(x: box.midX + r * 0.4, y: box.minY + r * 1.8))
        case .house, .cloud, .person, .triangle, .spiral:
            func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: box.minX + box.width * x, y: box.minY + box.height * y) }
            func lines(_ points: [(Double, Double)], closed: Bool = false) {
                path.move(to: at(points[0].0, points[0].1))
                for point in points.dropFirst() { path.addLine(to: at(point.0, point.1)) }
                if closed { path.closeSubpath() }
            }
            switch mark.shape {
            case .house:
                lines([(0.02, 0.48), (0.5, 0.05), (0.98, 0.48)])
                lines([(0.14, 0.42), (0.14, 0.97), (0.86, 0.97), (0.86, 0.42)])
                lines([(0.42, 0.97), (0.42, 0.66), (0.60, 0.66), (0.60, 0.97)])
            case .cloud:
                path.move(to: at(0.2, 0.75))
                path.addCurve(to: at(0.24, 0.42), control1: at(-0.06, 0.74), control2: at(0.0, 0.40))
                path.addCurve(to: at(0.64, 0.32), control1: at(0.26, 0.12), control2: at(0.56, 0.10))
                path.addCurve(to: at(0.82, 0.75), control1: at(1.02, 0.28), control2: at(1.08, 0.74))
                path.closeSubpath()
            case .person:
                path.addEllipse(in: CGRect(x: box.minX + box.width * 0.36, y: box.minY, width: box.width * 0.28, height: box.width * 0.28))
                lines([(0.5, 0.28), (0.5, 0.65)]); lines([(0.2, 0.36), (0.5, 0.45), (0.8, 0.36)]); lines([(0.25, 1), (0.5, 0.65), (0.75, 1)])
            case .triangle: lines([(0.5, 0.04), (0.98, 0.94), (0.02, 0.94)], closed: true)
            default:
                for step in 0...120 {
                    let turn = Double(step) / 120, angle = turn * 7 * .pi
                    let point = at(0.5 + cos(angle) * turn * 0.5, 0.5 + sin(angle) * turn * 0.5)
                    step == 0 ? path.move(to: point) : path.addLine(to: point)
                }
            }
        case .box, .text:
            path.addRoundedRect(in: box.insetBy(dx: -6, dy: -5), cornerSize: CGSize(width: 7, height: 7))
        case .underline:
            path.move(to: CGPoint(x: box.minX - 2, y: box.maxY + 3 + wobble(1, 1)))
            path.addCurve(
                to: CGPoint(x: box.maxX + 2, y: box.maxY + 3 + wobble(2, 1)),
                control1: CGPoint(x: box.minX + box.width * 0.35, y: box.maxY + 1), control2: CGPoint(x: box.minX + box.width * 0.65, y: box.maxY + 6)
            )
        case .line:
            path.move(to: CGPoint(x: box.minX, y: box.midY))
            path.addLine(to: CGPoint(x: box.maxX, y: box.midY))
        case .arrow:
            // From where there is room, to the edge of the thing.
            let fromLeft = box.minX > 150, tip = CGPoint(x: fromLeft ? box.minX - 8 : box.maxX + 8, y: box.midY), side = fromLeft ? -1.0 : 1.0
            path.move(to: CGPoint(x: tip.x + side * 105, y: tip.y + 58))
            path.addQuadCurve(to: tip, control: CGPoint(x: tip.x + side * 70, y: tip.y - 4))
            path.move(to: CGPoint(x: tip.x + side * 20, y: tip.y - 13))
            path.addLine(to: tip)
            path.addLine(to: CGPoint(x: tip.x + side * 17, y: tip.y + 15))
        case .star:
            for step in 0...10 {
                let angle = Double(step) * .pi / 5 - .pi / 2, size = step.isMultiple(of: 2) ? 0.5 : 0.21
                let point = CGPoint(x: box.midX + cos(angle) * box.width * size, y: box.midY + sin(angle) * box.height * size)
                step == 0 ? path.move(to: point) : path.addLine(to: point)
            }
        case .heart:
            let w = box.width, h = box.height
            path.move(to: CGPoint(x: box.midX, y: box.minY + h * 0.28))
            path.addCurve(to: CGPoint(x: box.midX, y: box.maxY), control1: CGPoint(x: box.minX - w * 0.05, y: box.minY - h * 0.22), control2: CGPoint(x: box.minX - w * 0.1, y: box.minY + h * 0.55))
            path.addCurve(to: CGPoint(x: box.midX, y: box.minY + h * 0.28), control1: CGPoint(x: box.maxX + w * 0.1, y: box.minY + h * 0.55), control2: CGPoint(x: box.maxX + w * 0.05, y: box.minY - h * 0.22))
        case .check:
            path.move(to: CGPoint(x: box.minX, y: box.midY))
            path.addLine(to: CGPoint(x: box.minX + box.width * 0.36, y: box.maxY))
            path.addLine(to: CGPoint(x: box.maxX, y: box.minY))
        case .cross:
            path.move(to: CGPoint(x: box.minX, y: box.minY))
            path.addLine(to: CGPoint(x: box.maxX, y: box.maxY))
            path.move(to: CGPoint(x: box.maxX, y: box.minY))
            path.addLine(to: CGPoint(x: box.minX, y: box.maxY))
        }
        return path
    }
}
