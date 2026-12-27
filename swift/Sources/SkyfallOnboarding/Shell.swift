import SwiftUI

/// Nacre's mark: a shell drawn by hand, four ribs and their base, in one flat
/// colour. Two drawings of the same shell: `fine` for the large sizes, and
/// `bold`, with fewer and thicker lines, which stays readable at 18 points.
/// assets/app_icon.svg, app_icon_small.svg and site/ hold the same lines.
public struct Shell: Sendable {
    /// The ribs from left to right, then the base.
    let pieces: [Path]
    let line: CGFloat

    /// The square both are drawn in, with room for the shell to open.
    static let box = CGRect(x: 26, y: 4, width: 482, height: 482)
    /// The clear margin left of the bold drawing, as a part of its side.
    public static let margin: CGFloat = 0.045
    /// Where the ribs turn when it opens.
    private static let hinge = CGPoint(x: 155, y: 385)
    /// The middle of the fan, in radians clockwise from the top.
    private static let axis = 0.7

    public static let fine = Shell(pieces: [
        "M92 300C98 236 122 160 158 104C174 78 194 54 214 46C232 50 240 72 234 98C222 146 170 246 116 322",
        "M197 192C226 142 270 104 304 96C322 100 328 120 320 144C302 194 226 296 152 354",
        "M290 208C326 176 366 154 396 153C412 158 416 176 408 198C390 250 312 338 208 394",
        "M350 290C380 274 414 266 438 270C458 275 467 290 465 312C460 350 438 378 410 391C376 406 344 404 314 417C290 426 262 416 236 418",
        "M92 300C74 292 66 312 69 338C78 366 120 398 156 425C180 440 204 445 224 443C236 420 208 402 182 384",
    ].map(Path.init(outline:)), line: 24)

    public static let bold = Shell(pieces: [
        "M88 306C98 232 124 154 162 98C178 72 198 50 216 46C236 52 242 74 235 100C222 146 176 230 128 312",
        "M206 178C236 134 274 104 306 96C326 102 332 122 322 148C302 198 240 280 172 346",
        "M298 200C332 172 370 154 400 153C418 160 420 178 410 202C390 252 324 322 226 382",
        "M360 284C388 272 418 266 440 270C462 276 470 292 466 316C458 354 436 380 406 393C356 412 300 414 240 420",
        "M88 306C68 304 64 324 70 344C82 372 122 402 158 428C184 442 208 446 228 443C238 436 240 428 238 420",
    ].map(Path.init(outline:)), line: 36)

    /// The drawing for a mark of that size.
    public static func drawing(for side: CGFloat) -> Shell { side < 60 ? bold : fine }

    /// The outline of each piece in `rect`. `open`, 0...1: how far the ribs
    /// spread; the base stays where it is.
    public func outlines(in rect: CGRect, open: Double = 0) -> [Path] {
        let side = min(rect.width, rect.height), scale = side / Self.box.width
        let fit = CGAffineTransform(translationX: rect.midX - side / 2, y: rect.midY - side / 2)
            .scaledBy(x: scale, y: scale).translatedBy(x: -Self.box.minX, y: -Self.box.minY)
        let style = StrokeStyle(lineWidth: line * scale, lineCap: .round, lineJoin: .round)
        return pieces.enumerated().map { index, piece in
            let moved = open > 0 && index < pieces.count - 1 ? Self.spread(piece, by: open) : piece
            return moved.applying(fit).strokedPath(style)
        }
    }

    /// Turns every point away from the middle of the fan, the more so the
    /// farther it is from the hinge.
    private static func spread(_ path: Path, by open: Double) -> Path {
        func turned(_ p: CGPoint) -> CGPoint {
            let x = p.x - hinge.x, y = p.y - hinge.y
            let reach = min(1, max(0, (hypot(x, y) - 60) / 200)) * open
            let angle = axis + (atan2(x, -y) - axis) * (1 + 0.16 * reach)
            let radius = hypot(x, y) * (1 + 0.04 * reach)
            return CGPoint(x: hinge.x + radius * sin(angle), y: hinge.y - radius * cos(angle))
        }
        var spread = Path()
        path.forEach { element in
            switch element {
            case let .move(to): spread.move(to: turned(to))
            case let .line(to): spread.addLine(to: turned(to))
            case let .quadCurve(to, control): spread.addQuadCurve(to: turned(to), control: turned(control))
            case let .curve(to, a, b): spread.addCurve(to: turned(to), control1: turned(a), control2: turned(b))
            case .closeSubpath: spread.closeSubpath()
            }
        }
        return spread
    }
}

/// The mark at rest, in the pink of the name.
struct ShellMark: View {
    let side: CGFloat

    var body: some View {
        Canvas { context, size in
            for piece in Shell.drawing(for: side).outlines(in: CGRect(origin: .zero, size: size)) {
                context.fill(piece, with: .color(Wordmark.pink))
            }
        }
        .frame(width: side, height: side)
        .accessibilityHidden(true)
    }
}
