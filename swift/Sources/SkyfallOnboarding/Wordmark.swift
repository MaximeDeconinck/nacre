import SwiftUI

/// "NACRE" as its logo is drawn: outlines only, no font is shipped.
public struct Wordmark: View {
    /// The pink of the logo.
    public static let pink = Color(red: 233 / 255, green: 133 / 255, blue: 221 / 255)

    private let height: CGFloat

    public init(height: CGFloat) { self.height = height }

    public var body: some View {
        WordmarkShape()
            .aspectRatio(WordmarkShape.box.width / WordmarkShape.box.height, contentMode: .fit)
            .frame(height: height)
            .foregroundStyle(Self.pink)
            .accessibilityElement()
            .accessibilityLabel("Nacre")
    }
}

private struct WordmarkShape: Shape {
    static let box = letters.boundingRect

    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width / Self.box.width, rect.height / Self.box.height)
        return Self.letters.applying(
            CGAffineTransform(translationX: rect.minX, y: rect.minY).scaledBy(x: scale, y: scale).translatedBy(x: -Self.box.minX, y: -Self.box.minY)
        )
    }

    private static let letters = Path(outline: outline)

    private static let outline = "M0 714H46V64H48L581 714H639V0H593V650H591L58 0H0ZM687 714H739L844 484H1238L1343 714H1395L1067 0H1015ZM1041 52 1220 444H862ZM2097 443C2070 598 1950 690 1792 690C1573 690 1458 536 1458 357C1458 177 1588 24 1792 24C1926 24 2051 87 2085 224H2131C2095 65 1964 -16 1792 -16C1530 -16 1412 184 1412 357C1412 593 1575 730 1792 730C2006 730 2127 579 2143 443ZM2238 714H2284V389H2602C2743 389 2783 424 2786 548C2789 657 2793 702 2806 714H2852C2838 688 2834 646 2832 516C2831 439 2785 379 2698 368V366C2799 343 2844 263 2844 189C2844 39 2740 0 2603 0H2238ZM2284 40H2607C2708 40 2798 70 2798 186C2798 349 2640 349 2595 349H2284ZM2941 714H3511V674H2987V364H3484V324H2987V40H3505V0H2941Z"
}

extension Path {
    /// The drawing of an SVG path with absolute M, L, H, V, C and Z.
    init(outline: String) {
        self.init()
        var at = CGPoint.zero
        let scanner = Scanner(string: outline)
        scanner.charactersToBeSkipped = CharacterSet(charactersIn: " ,")
        func number() -> CGFloat? { scanner.scanDouble().map { CGFloat($0) } }
        func point() -> CGPoint? { number().flatMap { x in number().map { CGPoint(x: x, y: $0) } } }
        while let command = scanner.scanCharacter() {
            switch command {
            case "M":
                if let to = point() { move(to: to); at = to }
                // More points after a move are lines, as SVG has it.
                while let to = point() { addLine(to: to); at = to }
            case "Z": closeSubpath()
            case "L": while let to = point() { addLine(to: to); at = to }
            case "H": while let x = number() { at.x = x; addLine(to: at) }
            case "V": while let y = number() { at.y = y; addLine(to: at) }
            case "C": while let a = point(), let b = point(), let to = point() { addCurve(to: to, control1: a, control2: b); at = to }
            default: break
            }
        }
    }
}
