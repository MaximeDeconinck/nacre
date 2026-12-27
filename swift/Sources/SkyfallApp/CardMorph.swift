import SkyfallOnboarding
import SwiftUI

/// The shape of the card on its way out of the bar: a circle rises from behind
/// the middle of the bar, then spreads into the card. Everything is a function
/// of one `progress`, so the card and its shadow, in two panels, stay together.
/// That progress is a critically damped spring: turned round half way, the card
/// goes back from where it is, with the speed it had.
enum CardShape {
    /// Between the bar and the card.
    static let gap: CGFloat = 8
    /// Room around the card in its panel.
    static let slack: CGFloat = 24
    static let cornerRadius: CGFloat = Theme.Radius.panel
    private static let hiddenDiameter: CGFloat = 36
    private static let diameter: CGFloat = 60

    /// When it has settled.
    static let openTime = 0.6
    static let closeTime = 0.42

    static func animation(open: Bool, reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .spring(response: open ? 0.42 : 0.3, dampingFraction: 1)
    }

    /// How far a step that runs from `start` to `end` has come, 0 to 1.
    static func step(_ progress: Double, _ start: Double, _ end: Double) -> Double {
        min(1, max(0, (progress - start) / (end - start)))
    }

    /// Slow at both ends; it never goes past: nothing was thrown.
    private static func eased(_ time: Double) -> Double { time * time * (3 - 2 * time) }

    /// From the middle of the card's bottom edge, y down.
    static func surface(_ progress: Double, card: CGSize, barHeight: CGFloat) -> CGRect {
        func between(_ a: CGFloat, _ b: CGFloat, _ amount: Double) -> CGFloat { a + (b - a) * amount }
        let rise = 1 - pow(1 - step(progress, 0, 0.42), 3)
        let side = between(hiddenDiameter, diameter, rise)
        // The width leads, so it is a capsule for a moment.
        let width = between(side, card.width, eased(step(progress, 0.24, 0.94)))
        let height = between(side, card.height, eased(step(progress, 0.30, 1)))
        let bottom = between(gap + barHeight / 2 + hiddenDiameter / 2, 0, rise)
        return CGRect(x: -width / 2, y: bottom - height, width: width, height: height)
    }

    static func cornerRadius(_ surface: CGRect, _ progress: Double) -> CGFloat {
        let round = diameter / 2 + (cornerRadius - diameter / 2) * step(progress, 0.4, 0.9)
        return min(round, surface.width / 2, surface.height / 2)
    }

    /// Nothing shines through the bar's glass before it starts.
    static func opacity(_ progress: Double) -> Double { step(progress, 0, 0.08) }

    /// The card's parts come in from the top down.
    static func reveal(_ progress: Double, part: Int) -> Double {
        let start = 0.40 + 0.09 * Double(part)
        return step(progress, start, start + 0.32)
    }
}

extension EnvironmentValues {
    /// How far the card has opened; its parts appear along with it.
    @Entry var cardProgress: Double = 1
}

extension View {
    /// Part `part` of the card, counted from the top.
    func cardPart(_ part: Int) -> some View { modifier(CardPart(part: part)) }
}

private struct CardPart: ViewModifier {
    var part: Int
    @Environment(\.cardProgress) private var progress

    func body(content: Content) -> some View {
        let shown = CardShape.reveal(progress, part: part)
        let left = pow(1 - shown, 2)
        content
            .blur(radius: 8 * left)
            .offset(y: 14 * left)
            .opacity(shown)
    }
}

/// Animates the card's height when its content changes.
private struct Growing<Content: View>: View, Animatable {
    nonisolated var height: CGFloat
    var content: @MainActor (CGFloat) -> Content

    init(height: CGFloat, @ViewBuilder content: @escaping @MainActor (CGFloat) -> Content) {
        self.height = height
        self.content = content
    }

    nonisolated var animatableData: CGFloat {
        get { height }
        set { height = newValue }
    }

    var body: some View { content(height) }
}

/// What the card's panel and the shadow's panel behind it have in common.
struct CardStage {
    var open: Bool
    var cardSize: CGSize
    var barHeight: CGFloat
}

/// The live card. Its panel reaches down behind the bar, where it starts.
struct LiveCardView: View {
    var card: SkyfallCardView
    var stage: CardStage
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Growing(height: stage.cardSize.height) { height in
            CardMorph(
                progress: stage.open ? 1 : 0, card: card, open: stage.open,
                cardSize: CGSize(width: stage.cardSize.width, height: height), barHeight: stage.barHeight
            )
            .animation(CardShape.animation(open: stage.open, reduceMotion: reduceMotion), value: stage.open)
        }
        .animation(stage.open && !reduceMotion ? .smooth(duration: 0.35) : nil, value: stage.cardSize.height)
    }
}

/// The live card's shadow, in the panel behind it.
struct LiveCardShadow: View {
    var stage: CardStage
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Growing(height: stage.cardSize.height) { height in
            Morph(
                progress: stage.open ? 1 : 0,
                cardSize: CGSize(width: stage.cardSize.width, height: height), barHeight: stage.barHeight
            )
            .animation(CardShape.animation(open: stage.open, reduceMotion: reduceMotion), value: stage.open)
        }
        .animation(stage.open && !reduceMotion ? .smooth(duration: 0.35) : nil, value: stage.cardSize.height)
    }

    struct Morph: View, Animatable {
        nonisolated var progress: Double
        var cardSize: CGSize
        var barHeight: CGFloat

        nonisolated var animatableData: Double {
            get { progress }
            set { progress = newValue }
        }

        var body: some View {
            let surface = CardShape.surface(progress, card: cardSize, barHeight: barHeight)
            PanelShadow(cornerRadius: CardShape.cornerRadius(surface, progress))
                .frame(width: surface.width, height: surface.height)
                .opacity(CardShape.opacity(progress))
                .onCardStage(surface, barHeight: barHeight)
                .padding(PanelShadow.margin)
                .transaction { $0.animation = nil }
        }
    }
}

/// One moment between the circle behind the bar (progress 0) and the card.
struct CardMorph: View, Animatable {
    nonisolated var progress: Double
    var card: SkyfallCardView
    var open: Bool
    var cardSize: CGSize
    var barHeight: CGFloat

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let surface = CardShape.surface(progress, card: cardSize, barHeight: barHeight)
        let radius = CardShape.cornerRadius(surface, progress)
        ZStack {
            Color.clear.panelSurface(cornerRadius: radius)
            // As wide as it will be, so no text wraps anew on the way.
            card.content(height: surface.height)
                .environment(\.cardProgress, progress)
                .frame(width: surface.width, height: surface.height)
                .mask { RoundedRectangle(cornerRadius: radius, style: .continuous) }
                .allowsHitTesting(open)
                .accessibilityHidden(!open)
        }
        .frame(width: surface.width, height: surface.height)
        .opacity(CardShape.opacity(progress))
        .onCardStage(surface, barHeight: barHeight)
        // Everything here follows `progress` and the height. A panel that
        // changes size in the same update must not animate.
        .transaction { $0.animation = nil }
    }
}

private extension View {
    /// Puts the surface where it belongs in a panel that ends at the bar's bottom.
    func onCardStage(_ surface: CGRect, barHeight: CGFloat) -> some View {
        offset(y: surface.maxY - CardShape.gap - barHeight)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }
}
