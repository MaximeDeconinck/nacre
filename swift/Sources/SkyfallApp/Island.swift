import AppKit
import SkyfallCore
import SkyfallL10n
import SkyfallOnboarding
import SkyfallSession
import SwiftUI

// ---------------------------------------------------------------------------
// Island: the bar and the card as one black shape that grows out of the notch
//
// Its panel never moves or changes size; only the shape in it does, so an
// animation resizes no window. What the shape leaves clear lets clicks
// through. At rest it is exactly the notch and cannot be seen; a click there
// opens the text field.
// ---------------------------------------------------------------------------

/// Where the bar lives.
enum BarPlace: String, CaseIterable {
    /// Out of the notch, on a screen that has one.
    case notch
    case bottom

    static let key = "skyfall.barPlace"

    static func saved(in defaults: UserDefaults = .standard) -> BarPlace {
        defaults.string(forKey: key).flatMap(BarPlace.init) ?? .notch
    }

    /// The size of a screen's notch; nil without one.
    @MainActor static func notch(of screen: NSScreen) -> CGSize? {
        guard screen.safeAreaInsets.top > 0, let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea else { return nil }
        return CGSize(width: screen.frame.width - left.width - right.width, height: screen.safeAreaInsets.top)
    }
}

struct IslandStage: Equatable {
    enum Phase: Equatable {
        case rest
        /// Listening for whatever is said: only beside the notch.
        case strip
        /// The status line under it.
        case row
        case card
    }

    /// Beside the notch, each side, where there is room for it...
    static let fullWing: CGFloat = 36
    /// ...and the least that can be read.
    static let leastWing: CGFloat = 23
    /// The mark and the thread together on one side.
    static let pairWing: CGFloat = 58
    /// Between it and the nearest menu or icon.
    static let gap: CGFloat = 8
    static let rowHeight: CGFloat = 32
    /// Between the edge and what is in it.
    static let padding: CGFloat = 16
    /// The room to type a request.
    static let fieldWidth: CGFloat = 250

    var notch: CGSize
    var phase: Phase
    var cardSize: CGSize
    /// The status line with its controls.
    var rowWidth: CGFloat = 250
    /// The field needs its line, also over a card.
    var isTyping = false
    var hovered = false
    /// What is free beside the notch: see `NotchNeighbours`.
    var room = NotchRoom()

    /// Listening, what stands beside the notch, and where.
    enum Wings: Equatable {
        /// The mark on the left, the thread on the right, as far from the notch.
        case both(CGFloat)
        /// Menus or icons reach the notch on the other side. The mark moves
        /// with the voice too: it is the one that stays when only one fits.
        case left(CGFloat), right(CGFloat)
        /// Not even that: it stays in the notch, as at rest.
        case none
    }

    var wings: Wings {
        let left = Self.clear(room.left), right = Self.clear(room.right), widest = max(left, right)
        if min(left, right) >= Self.leastWing { return .both(min(Self.fullWing, left, right)) }
        guard widest >= Self.leastWing else { return .none }
        let wing = widest >= Self.pairWing ? Self.pairWing : min(Self.fullWing, widest)
        return right >= left ? .right(wing) : .left(wing)
    }

    private static func clear(_ room: CGFloat) -> CGFloat { max(0, (room - gap).rounded(.down)) }

    /// Past the notch on each side.
    private var reach: (left: CGFloat, right: CGFloat) {
        switch wings {
        case .both(let wing): (wing, wing)
        case .left(let wing): (wing, 0)
        case .right(let wing): (0, wing)
        case .none: (0, 0)
        }
    }
    /// From the middle of the notch to the middle of the shape.
    var shift: CGFloat { phase == .strip ? (reach.right - reach.left) / 2 : 0 }
    /// Which sides stand out of the notch, and flare at the screen's edge.
    var flares: (left: Bool, right: Bool) {
        switch phase {
        case .rest: (false, false)
        case .strip: (reach.left > 0, reach.right > 0)
        case .row, .card: (true, true)
        }
    }
    var isOpen: Bool { flares.left || flares.right }
    var showsThread: Bool { phase != .strip || max(reach.left, reach.right) == Self.pairWing || reach.left == reach.right }

    /// From the edge to the mark, and from the other edge to the thread. Open,
    /// they stand over the text and the last button.
    private var edge: CGFloat {
        switch phase {
        case .row, .card: Self.padding
        case .rest, .strip: min(10, max(6, max(reach.left, reach.right) - 17))
        }
    }
    /// No wider than what is left of the wing.
    var markSide: CGFloat { phase == .strip && isOpen ? min(18, max(reach.left, reach.right) - edge - 1) : 18 }
    /// As wide as the mark is drawn, so that one side mirrors the other.
    var threadWidth: CGFloat { markSide * (1 - 2 * Shell.margin) }

    /// Where the mark and the thread start, as drawn, from the shape's left.
    var places: (mark: CGFloat, thread: CGFloat) {
        let first = edge, last = size.width - edge - threadWidth, beside = threadWidth + 9
        guard phase == .strip else { return (first, last) }
        switch wings {
        case .both, .none: return (first, last)
        case .left: return (first, first + (showsThread ? beside : 0))
        case .right: return (last - (showsThread ? beside : 0), last)
        }
    }

    var size: CGSize {
        switch phase {
        case .rest:
            hovered
                ? CGSize(width: notch.width + 2 * min(9, Self.clear(room.left), Self.clear(room.right)), height: notch.height + 6)
                : notch
        case .strip: CGSize(width: notch.width + reach.left + reach.right, height: notch.height)
        case .row: CGSize(width: rowSpan, height: notch.height + Self.rowHeight)
        case .card: CGSize(width: max(cardSize.width, isTyping ? rowSpan : 0), height: cardTop + cardSize.height)
        }
    }

    /// No narrower than the notch with what is beside it.
    private var rowSpan: CGFloat { max(rowWidth + Self.padding * 2, notch.width + Self.fullWing * 2) }

    /// Where the card starts: it says itself what the line would.
    var cardTop: CGFloat { notch.height + (isTyping ? Self.rowHeight : 0) }

    var showsRow: Bool { phase == .row || (phase == .card && isTyping) }

    /// Where the status line is, from the middle of the screen's top edge, y
    /// down: the text field lies there.
    var status: CGRect {
        CGRect(x: -size.width / 2 + Self.padding, y: notch.height, width: Self.fieldWidth, height: Self.rowHeight - 6)
    }

    /// Critically damped: nothing was thrown, so nothing bounces. A spring
    /// starts from where the shape is, also when it turns round half way.
    func animation(from old: Phase, reduceMotion: Bool) -> Animation {
        if reduceMotion { return .easeOut(duration: 0.15) }
        let opens = Self.rank(phase) >= Self.rank(old)
        return .spring(response: opens ? 0.4 : 0.34, dampingFraction: 1)
    }

    private static func rank(_ phase: Phase) -> Int {
        switch phase {
        case .rest: 0
        case .strip: 1
        case .row: 2
        case .card: 3
        }
    }
}

/// Square at the screen's edge with a small flare, round below, as the notch.
struct NotchShape: Shape {
    var left: CGFloat
    var right: CGFloat
    var radius: CGFloat
    /// Only what can be seen of it: not the side at the screen's edge.
    var isEdge = false

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, CGFloat> {
        get { AnimatablePair(AnimatablePair(left, right), radius) }
        set { (left, right, radius) = (newValue.first.first, newValue.first.second, newValue.second) }
    }

    /// The flares lie outside `rect`, over the menu bar.
    func path(in rect: CGRect) -> Path {
        let radius = min(radius, rect.width / 2, rect.height / 2), left = min(left, rect.height / 2), right = min(right, rect.height / 2)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX - left, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.minY + left), control: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - radius))
        path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.maxY), tangent2End: CGPoint(x: rect.minX + radius, y: rect.maxY), radius: radius)
        path.addLine(to: CGPoint(x: rect.maxX - radius, y: rect.maxY))
        path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.maxY), tangent2End: CGPoint(x: rect.maxX, y: rect.maxY - radius), radius: radius)
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + right))
        path.addQuadCurve(to: CGPoint(x: rect.maxX + right, y: rect.minY), control: CGPoint(x: rect.maxX, y: rect.minY))
        if !isEdge { path.closeSubpath() }
        return path
    }
}

/// What the island shows; one object, so that a change animates from what was.
@MainActor
final class IslandModel: ObservableObject {
    @Published var stage = IslandStage(notch: CGSize(width: 185, height: 32), phase: .rest, cardSize: .zero)
    @Published var bar: SkyfallBarView
    @Published var card: SkyfallCardView

    init(bar: SkyfallBarView, card: SkyfallCardView) { (self.bar, self.card) = (bar, card) }

    func change(to stage: IslandStage, reduceMotion: Bool) {
        guard stage != self.stage else { return }
        withAnimation(stage.animation(from: self.stage.phase, reduceMotion: reduceMotion)) { self.stage = stage }
    }
}

struct IslandView: View {
    @ObservedObject var model: IslandModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var stage: IslandStage { model.stage }

    var body: some View {
        let size = stage.size
        let isOpen = stage.isOpen, flares = stage.flares
        let shape = NotchShape(left: flares.left ? 7 : 0, right: flares.right ? 7 : 0, radius: stage.phase == .card ? 22 : stage.phase == .row ? 16 : 10)
        ZStack(alignment: .top) {
            wings
                .frame(width: size.width, height: stage.notch.height, alignment: .leading)
                .modifier(Appearing(shown: isOpen, reduceMotion: reduceMotion))
            model.bar.islandRow
                .padding(.horizontal, IslandStage.padding)
                .frame(width: size.width, height: IslandStage.rowHeight - 6)
                .offset(y: stage.notch.height)
                // The card takes its place: the line would say "C’est fait" on its way out.
                .modifier(Appearing(shown: stage.showsRow, reduceMotion: reduceMotion, leavesAtOnce: stage.phase == .card))
            Revealing(progress: stage.phase == .card ? 1 : 0) {
                model.card.content(height: stage.cardSize.height)
            }
            .frame(width: SkyfallCardView.width)
            .fixedSize()
            .offset(y: stage.cardTop)
            .opacity(stage.phase == .card ? 1 : 0)
            .allowsHitTesting(stage.phase == .card)
            .accessibilityHidden(stage.phase != .card)
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .background(Color.black)
        .clipShape(shape)
        // The flares, which the clip above keeps.
        .background { shape.fill(.black) }
        .overlay { PearlGlint(edge: NotchShape(left: shape.left, right: shape.right, radius: shape.radius, isEdge: true), shown: isOpen && model.bar.snapshot.threadMood == .working) }
        .contentShape(shape)
        .onHover { inside in
            var next = stage
            next.hovered = inside
            model.change(to: next, reduceMotion: reduceMotion)
        }
        .onTapGesture { if stage.phase == .rest || stage.phase == .strip { model.bar.onType() } }
        .help(stage.phase == .rest ? L10n.app.say("Clique pour écrire une demande.", "Click to type a request.") : "")
        .offset(x: stage.shift)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Nacre")
    }

    private var wings: some View {
        // Placed, not laid out: what changes side slides behind the notch.
        let places = stage.places
        return ZStack(alignment: .leading) {
            // The mark has a margin of its own.
            model.bar.icon(side: stage.markSide, l10n: .app).offset(x: places.mark - stage.markSide * Shell.margin)
            IslandSignal(snapshot: model.bar.snapshot).frame(width: stage.threadWidth).offset(x: places.thread).opacity(stage.showsThread ? 1 : 0)
        }
    }

    /// Out of a blur, a moment after the shape has made room.
    private struct Appearing: ViewModifier {
        var shown: Bool
        var reduceMotion: Bool
        var leavesAtOnce = false

        func body(content: Content) -> some View {
            content
                .blur(radius: shown || reduceMotion ? 0 : 6)
                .scaleEffect(shown || reduceMotion ? 1 : 0.92, anchor: .top)
                .opacity(shown ? 1 : 0)
                .animation(shown ? .smooth(duration: 0.3).delay(reduceMotion ? 0 : 0.08) : leavesAtOnce ? nil : .smooth(duration: 0.14), value: shown)
                .allowsHitTesting(shown)
                .accessibilityHidden(!shown)
        }
    }
}

/// Hands the card its own opening, so that its parts come in one by one.
private struct Revealing<Content: View>: View, Animatable {
    nonisolated var progress: Double
    var content: @MainActor () -> Content

    init(progress: Double, @ViewBuilder content: @escaping @MainActor () -> Content) {
        (self.progress, self.content) = (progress, content)
    }

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View { content().environment(\.cardProgress, min(1, max(0, progress))) }
}

/// Right of the notch: the voice, the work or the muted microphone.
struct IslandSignal: View {
    var snapshot: SessionSnapshot

    var body: some View {
        ZStack(alignment: .trailing) {
            if snapshot.threadMood == .still {
                Image(systemName: "mic.slash.fill").font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.5)).transition(.opacity)
            } else {
                PearlThread(mood: snapshot.threadMood, rms: snapshot.inputLevel).transition(.opacity)
            }
        }
        .animation(.smooth(duration: 0.2), value: snapshot.threadMood)
        .frame(height: 20)
        .accessibilityHidden(true)
    }
}

/// The island's panel: over the menu bar, as wide and high as it ever gets.
final class IslandPanel: OverlayPanel {
    static let room = CGSize(width: 700, height: 720)

    override init(content: NSView, frame: CGRect = .zero, allowCapture: Bool = false) {
        super.init(content: content, frame: frame, allowCapture: allowCapture)
        level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        // The notch is black by day too.
        appearance = NSAppearance(named: .darkAqua)
    }

    /// Up into the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// Settings › Général: where the bar is.
struct BarPlaceRow: View {
    @State private var place = BarPlace.saved()

    var body: some View {
        if NSScreen.screens.contains(where: { BarPlace.notch(of: $0) != nil }) {
            Picker(L10n.app.say("Emplacement", "Place"), selection: Binding(get: { place }, set: change)) {
                Text(L10n.app.say("Encoche", "Notch")).tag(BarPlace.notch)
                Text(L10n.app.say("Bas de l’écran", "Bottom of the screen")).tag(BarPlace.bottom)
            }
            .pickerStyle(.segmented)
        }
    }

    private func change(_ new: BarPlace) {
        place = new
        UserDefaults.standard.set(new.rawValue, forKey: BarPlace.key)
        PanelController.placeChanged?(new)
    }
}
