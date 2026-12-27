import AppKit
import SwiftUI

// ---------------------------------------------------------------------------
// Theme: every color, corner, shadow and button of Nacre, in one place.
//
// The surfaces, the text and the lines are the system's neutrals; one electric
// blue for what one can press; the sheen of mother-of-pearl only for what is
// alive (`Pearl`). The sky is kept for the setup window. `Look` says whether
// the day or the night one is shown.
// Text on the surfaces keeps a contrast of at least 4.5:1 in both, also over a
// black or a white page (ThemeTests measures it).
// ---------------------------------------------------------------------------

public enum Theme {
    // MARK: Colors

    /// Titles and text.
    public static let ink = Color(nsColor: NS.ink)
    /// Captions and quiet controls.
    public static let inkSoft = Color(nsColor: NS.inkSoft)

    /// The accent on a surface: links, symbols, outlines, progress.
    public static let electric = Color(nsColor: NS.electric)
    /// The accent under white: buttons, finished steps. The same at night.
    public static let electricFill = Color(nsColor: NS.electricFill)

    public static let sky = Color(hex: 0x8CCBFF)
    /// Quiet controls, and selected cards.
    public static let tray = Color(light: 0xEFEFF2, dark: 0x2F2F32)
    /// The background of windows and quiet panels.
    public static let backdrop = Color(light: 0xF6F6F8, dark: 0x161618)
    /// Hairlines and tracks.
    public static let hairline = Color(nsColor: NS.hairline)

    /// The sheen of mother-of-pearl, from left to right.
    public static let pearl = [
        Color(light: 0x3E8BFF, dark: 0x8EC5FF), Color(light: 0x8B7BF7, dark: 0xC0B4FF),
        Color(light: 0xE87BB4, dark: 0xFFB8DA), Color(light: 0xF0A36F, dark: 0xFFDCC2),
    ]

    public static let pink = Color(hex: 0xFFB8D6)
    /// Pink that can be read on white.
    public static let pinkInk = Color(light: 0xC02672, dark: 0xFF9CC8)

    public static let error = Color(nsColor: NS.error)
    public static let errorMist = Color(light: 0xFFEEF0, dark: 0x3A2024)

    public static let surface = Color(nsColor: NS.surface)

    /// The same for AppKit drawing.
    public enum NS {
        public static let ink = NSColor(light: 0x1D1D1F, dark: 0xF5F5F7)
        public static let inkSoft = NSColor(light: 0x5C5C61, dark: 0xA6A6AB)
        public static let electric = NSColor(light: 0x1557FF, dark: 0x78AAFF)
        public static let electricFill = NSColor(hex: 0x1557FF)
        /// The same under the finger.
        public static let electricPressed = NSColor(hex: 0x0E43CC)
        public static let error = NSColor(light: 0xC4183F, dark: 0xFF8FA5)
        public static let surface = NSColor(light: 0xFFFFFF, dark: 0x1C1C1E)
        public static let hairline = NSColor(light: 0xDCDCE0, dark: 0x3C3C40)
        public static let tray = NSColor(light: 0xEFEFF2, dark: 0x2F2F32)
    }

    // MARK: Gradients

    /// The sky of the landing page, deep above and pale below.
    public static let skyGradient = LinearGradient(
        colors: [Color(hex: 0x4FA6FF), Color(hex: 0x9AD6FF), Color(hex: 0xE4F5FF)],
        startPoint: .top, endPoint: .bottom
    )
    /// Behind the setup window's rail.
    public static let railGradient = LinearGradient(
        colors: [Color(light: 0xBFE1FF, dark: 0x1D3C70), Color(light: 0xE6F4FF, dark: 0x1B2136), Color(light: 0xFFF1F7, dark: 0x1C1C1E)],
        startPoint: .top, endPoint: .bottom
    )

    // MARK: Shape

    public enum Radius {
        public static let panel: CGFloat = 26
        public static let block: CGFloat = 16
        public static let tile: CGFloat = 11
        public static let small: CGFloat = 8
    }

    /// How opaque the surface of a floating panel is over the glass: enough for
    /// the text to be read over any page.
    public static let surfaceOpacity = 0.92

    public static let shadow = Color.black

    // MARK: Type

    /// Headings are tight and bold.
    public static func heading(_ size: CGFloat) -> Font { .system(size: size, weight: .bold) }
}

/// The look the user chose. By default it is the one of the system.
public enum Look: String, CaseIterable, Sendable {
    case automatic, light, dark

    private static let key = "skyfall.look"

    public static func saved(in defaults: UserDefaults = .standard) -> Look {
        defaults.string(forKey: key).flatMap(Look.init) ?? .automatic
    }

    public func save(in defaults: UserDefaults = .standard) { defaults.set(rawValue, forKey: Self.key) }

    /// nil follows the system.
    public var appearance: NSAppearance? {
        switch self {
        case .automatic: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

public extension Color {
    init(light: UInt32, dark: UInt32) { self.init(nsColor: NSColor(light: light, dark: dark)) }

    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

public extension NSColor {
    convenience init(light: UInt32, dark: UInt32) {
        let (day, night) = (NSColor(hex: light), NSColor(hex: dark))
        self.init(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? night : day }
    }

    convenience init(hex: UInt32) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: 1
        )
    }
}

// MARK: - Buttons

/// The answer to a press, at once and not when the button is let go: it gives
/// way a little. Under Reduce Motion it only dims.
private struct Pressed: ViewModifier {
    var isPressed: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .scaleEffect(isPressed && !reduceMotion ? 0.96 : 1)
            .opacity(isPressed ? 0.85 : 1)
            .animation(.easeOut(duration: 0.1), value: isPressed)
    }
}

public extension View {
    func pressed(_ isPressed: Bool) -> some View { modifier(Pressed(isPressed: isPressed)) }
}

/// A button without a shape of its own, for `.plain`, which hardly shows a press.
public struct QuietButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(isEnabled ? 1 : 0.5).pressed(configuration.isPressed)
    }
}

/// The electric-blue pill, flat as the system's own.
public struct PrimaryPillStyle: ButtonStyle {
    public enum Size { case small, regular }

    var size: Size
    @Environment(\.isEnabled) private var isEnabled

    public init(_ size: Size = .regular) { self.size = size }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: size == .small ? 12 : 13, weight: .semibold))
            .lineLimit(1)
            .foregroundStyle(.white)
            .padding(.horizontal, size == .small ? 14 : 18)
            .frame(minHeight: size == .small ? 26 : 34)
            .background { Capsule(style: .circular).fill(Theme.electricFill) }
            .opacity(isEnabled ? 1 : 0.45)
            .brightness(configuration.isPressed ? -0.06 : 0)
            .contentShape(Capsule())
            .pressed(configuration.isPressed)
    }
}

/// The quiet pill beside it.
public struct SecondaryPillStyle: ButtonStyle {
    var size: PrimaryPillStyle.Size
    var tint: Color
    @Environment(\.isEnabled) private var isEnabled

    public init(_ size: PrimaryPillStyle.Size = .regular, tint: Color = Theme.ink) {
        self.size = size
        self.tint = tint
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: size == .small ? 12 : 13, weight: .medium))
            .lineLimit(1)
            .foregroundStyle(tint)
            .padding(.horizontal, size == .small ? 12 : 16)
            .frame(minHeight: size == .small ? 26 : 34)
            .background {
                Capsule(style: .circular).fill(configuration.isPressed ? Theme.hairline : Theme.tray)
            }
            .opacity(isEnabled ? 1 : 0.5)
            .contentShape(Capsule())
            .pressed(configuration.isPressed)
    }
}
