import AppKit
import SwiftUI
import SkyfallCore
import SkyfallOnboarding
import SkyfallL10n
import SkyfallSession

// ---------------------------------------------------------------------------
// The overlay views
//
// Every view reads a SessionSnapshot value, so the live app (folding events
// into a snapshot) and the ImageRenderer snapshot harness (bench/gui/) drive
// the exact same views. Colors, corners and buttons come from Theme: neutral
// surfaces, electric blue for what can be pressed, red for errors, and the
// sheen of `Pearl` for the voice and the work. The session's words go through
// Display.
// ---------------------------------------------------------------------------

// MARK: - App Icon

/// The app icon's mark, live: the shell opens with the mic input level
/// (SkyfallMarkView). Replaces both the wordmark and the separate waveform
/// next to the mic.
struct AppIconView: View {
    @Environment(\.l10n) private var l10n
    /// Skyfall may act in every app without asking.
    let actsEverywhere: Bool
    let level: Double
    let muted: Bool
    var working: Bool = false
    /// The bar is folded: while Skyfall waits for "Hey Skyfall" the mark
    /// stands still, in full color.
    var folded: Bool = false
    var awaitsPhrase = false
    var side: CGFloat = BarMorph.markSide
    /// The pink disc behind the mark: see `SkyfallMarkView`.
    var disc: Double = 0

    var body: some View {
        ZStack(alignment: .topTrailing) {
            SkyfallMarkView(activity: activity, rms: level, disc: disc)
                .frame(width: side, height: side)

            if actsEverywhere {
                Circle()
                    .fill(Theme.error)
                    .frame(width: 7, height: 7)
                    .overlay { Circle().strokeBorder(.white, lineWidth: 1) }
                    .offset(x: 2, y: -2)
                    .accessibilityLabel(l10n.string("icon.allowed", table: .session))
            }
        }
        .accessibilityElement()
        .accessibilityLabel(accessibilityLabel)
    }

    private var activity: SkyfallMarkView.Activity {
        if working { return .working }
        if muted { return .muted }
        return folded && awaitsPhrase ? .idle : .listening
    }

    var accessibilityLabel: String {
        var label = l10n.string("appName", table: .common)
        if actsEverywhere { label += l10n.string("icon.allApps", table: .session) }
        if muted {
            label += l10n.string("icon.muted", table: .session)
        } else if folded {
            label += l10n.string(awaitsPhrase ? "icon.waiting" : "icon.listening", table: .session)
        }
        return label
    }
}

// MARK: - Bar

/// The floating bottom bar. Collapses to the orb when idle.
public struct SkyfallBarView: View {
    @Environment(\.l10n) private var l10n
    public var snapshot: SessionSnapshot
    /// Bring the target app/window forward (the ↗ arrow).
    public var onReveal: () -> Void = {}
    /// Resume a live plan paused by physical takeover (explicit action only).
    public var onResume: () -> Void = {}
    /// Undo the latest live action where the platform allows it.
    public var onUndo: () -> Void = {}
    /// Double-click on the wordmark or idle orb restores the default HUD spot.
    public var onResetPosition: () -> Void = {}
    /// Toggle microphone mute/unmute.
    public var onToggleMic: () -> Void = {}
    /// A request is being typed: the status line makes room for the field,
    /// which RequestFieldController lays over it.
    var typing = false
    /// The card is open above and offers the undo itself.
    var hasCard = false
    /// A click on the folded bar: type a request.
    var onType: () -> Void = {}

    public init(
        snapshot: SessionSnapshot,
        onReveal: @escaping () -> Void = {}, onResume: @escaping () -> Void = {},
        onUndo: @escaping () -> Void = {}, onResetPosition: @escaping () -> Void = {},
        onToggleMic: @escaping () -> Void = {}
    ) {
        self.snapshot = snapshot
        self.onReveal = onReveal
        self.onResume = onResume
        self.onUndo = onUndo
        self.onResetPosition = onResetPosition
        self.onToggleMic = onToggleMic
    }

    /// What the person wants to see while nothing goes on.
    var idle = IdleBar.open
    /// Skyfall waits for "Hey Skyfall".
    var wakes = false

    /// Something goes on: a request, typing, speech.
    var isBusy: Bool {
        typing || snapshot.isActive() || snapshot.isAttending(wakes: wakes)
    }

    /// The bar has something to show; otherwise it folds to the orb.
    var isExpanded: Bool {
        if isBusy { return true }
        guard idle == .open else { return false }
        // On but not listening yet: starting. Folding for that moment would
        // only flicker.
        return snapshot.state == .listening || snapshot.micEnabled || snapshot.policy.actsEverywhere
    }

    public var body: some View {
        if isExpanded {
            content(mark: icon(l10n: l10n), l10n: l10n)
                .panelSurface(cornerRadius: BarMorph.cornerRadius)
        } else {
            SkyfallOrbView(state: snapshot.state)
                .onTapGesture(count: 2, perform: onResetPosition)
                .help(l10n.string("bar.drag", table: .session))
        }
    }

    /// Identity: the app icon's mark, which follows the mic level.
    func icon(folded: Bool = false, side: CGFloat = BarMorph.markSide, disc: Double = 0, l10n: L10n) -> some View {
        AppIconView(
            actsEverywhere: snapshot.policy.actsEverywhere,
            level: snapshot.inputLevel,
            muted: !snapshot.micEnabled,
            working: snapshot.state == .acting || snapshot.state == .stopping,
            folded: folded,
            awaitsPhrase: snapshot.awaitsPhrase,
            side: side,
            disc: disc
        )
        // The folded bar opens on the first click; waiting for a second one
        // would make it feel slow.
        .onTapGesture(count: folded ? 1 : 2, perform: folded ? onType : onResetPosition)
        .help(l10n.string(folded ? foldedHelp : "bar.drag", table: .session))
        .accessibilityAddTraits(folded ? .isButton : [])
        .accessibilityAction { if folded { onType() } }
    }

    private var foldedHelp: String {
        guard snapshot.micEnabled else { return "bar.type.muted" }
        return snapshot.awaitsPhrase ? "bar.type.waiting" : "bar.type.listening"
    }

    /// The microphone is off and no request is running.
    private var canType: Bool {
        typing || (!snapshot.micEnabled && (snapshot.response != nil || !snapshot.isActive()))
    }

    /// Nothing but listening for whatever is said.
    var isOnlyListening: Bool {
        guard !typing, !snapshot.isActive(), !snapshot.paused, snapshot.undoOffer == nil, !snapshot.statusIsError else { return false }
        return snapshot.statusText == nil && snapshot.state != .speaking
    }

    /// The bar as a line of the island: the mark is beside the notch, and what
    /// moves there says that it works.
    var islandRow: some View {
        HStack(spacing: 6) {
            if typing {
                Color.clear.frame(width: IslandStage.fieldWidth)
            } else {
                HStack(spacing: 6) {
                    if snapshot.statusIsError {
                        Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11, weight: .medium))
                    } else if isDone {
                        Image(systemName: "checkmark").font(.system(size: 10, weight: .semibold))
                    }
                    Text(isDone ? Display.say("C’est fait", "Done") : Display.line(statusWords(l10n: .app), limit: 40))
                        .font(.system(size: 12, weight: .medium))
                        .lineLimit(1)
                        .contentTransition(.identity)
                }
                .foregroundStyle(snapshot.statusIsError ? Theme.error : Theme.ink)
                .help(Display.text(statusWords(l10n: .app)))
                .accessibilityElement()
                .accessibilityLabel(isDone ? Display.say("C’est fait", "Done") : Display.text(statusWords(l10n: .app)))
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .onTapGesture(perform: onType)
                .allowsHitTesting(canType)
            }
            Spacer(minLength: 6)
            if snapshot.paused {
                Button(Display.say("Reprendre", "Resume"), action: onResume)
                    .buttonStyle(TinyPillStyle(prominent: true))
                    .help(Display.say("Reprendre la demande en pause", "Resume the paused request"))
                    .accessibilityLabel(Display.say("Reprendre la demande", "Resume the request"))
            }
            if let offer = snapshot.undoOffer {
                Button(action: onUndo) { SmallCircle(symbol: "arrow.uturn.backward", tint: Theme.ink) }
                    .buttonStyle(QuietButtonStyle())
                    .help([Display.text(offer.label), offer.shortcut].compactMap { $0 }.joined(separator: " "))
                    .accessibilityLabel(Display.text(offer.label))
            }
            if !typing, snapshot.isActive(), snapshot.isRunning { StopButtonView { PanelController.stopRequested?() } }
            if !typing, snapshot.isActive(), !snapshot.steps.isEmpty { StepsToggle(isOn: false) }
            Button(action: onToggleMic) {
                SmallCircle(symbol: snapshot.micEnabled ? "mic.fill" : "mic.slash.fill", tint: snapshot.micEnabled ? Theme.ink : Theme.inkSoft)
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(QuietButtonStyle())
            .help(snapshot.micEnabled ? Display.say("Couper le micro", "Mute the microphone") : Display.say("Activer le micro", "Turn the microphone on"))
            .accessibilityLabel(snapshot.micEnabled ? Display.say("Couper le micro", "Mute the microphone") : Display.say("Activer le micro", "Turn the microphone on"))
        }
    }

    /// The request is over and went well.
    private var isDone: Bool {
        snapshot.isActive() && snapshot.response == .completed && !snapshot.statusIsError
            && (snapshot.statusText == nil || snapshot.statusText == "Done")
    }

    /// Everything on the bar, without its surface.
    func content(mark: some View, l10n: L10n) -> some View {
        HStack(spacing: BarMorph.spacing) {
            mark

            // Status line + thin progress bar (only during an active request).
            Group {
                if typing {
                    Color.clear.frame(width: BarMorph.statusWidth)
                } else {
                    CappedWidth(limit: 420) {
                        VStack(alignment: .leading, spacing: 5) {
                            statusLine(l10n: l10n)
                            let isDone = snapshot.response != nil || snapshot.isActionDone
                            if !isDone, !snapshot.awaitsPerson, snapshot.progress != nil {
                                ProgressBarView(progress: snapshot.progress)
                                    .frame(width: 240, height: 3)
                            }
                        }
                    }
                    .frame(minWidth: BarMorph.statusWidth, alignment: .leading)
                }
            }
            .frame(minHeight: 32)
            .contentShape(Rectangle())
            // The field is only as high as its text; around it, and on what
            // is said while the microphone is off, a click means typing too.
            .onTapGesture(perform: onType)
            .allowsHitTesting(canType)

            Spacer(minLength: 4)

            controls
            extras
        }
        .padding(.horizontal, BarMorph.padding)
        .padding(.vertical, 12)
        .fixedSize()
    }

    /// The app it will act in, and the microphone.
    private var controls: some View {
        HStack(spacing: 6) {
            if let target = snapshot.target { TargetChipView(target: target, onReveal: onReveal) }
            Button(action: onToggleMic) {
                Image(systemName: snapshot.micEnabled ? "mic.fill" : "mic.slash.fill")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(snapshot.micEnabled ? Theme.ink : Theme.inkSoft)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Theme.tray))
                    .contentShape(Circle())
            }
            .buttonStyle(QuietButtonStyle())
            .help(l10n.string(snapshot.micEnabled ? "mute" : "unmute", table: .common))
            .accessibilityLabel(l10n.string(snapshot.micEnabled ? "mute" : "unmute", table: .common))
        }
    }

    @ViewBuilder
    private var extras: some View {
            if snapshot.paused {
                Button(action: onResume) {
                    Text(Display.say("Reprendre", "Resume"))
                }
                .buttonStyle(PrimaryPillStyle(.small))
                .help(Display.say("Reprendre la demande en pause", "Resume the paused request"))
                .accessibilityLabel(Display.say("Reprendre la demande", "Resume the request"))
            }

            if !hasCard, let offer = snapshot.undoOffer {
                Button(action: onUndo) {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.uturn.backward")
                            .font(.system(size: 10, weight: .semibold))
                        Text([Display.text(offer.label), offer.shortcut].compactMap { $0 }.joined(separator: " "))
                    }
                }
                .buttonStyle(SecondaryPillStyle(.small))
                .help(Display.text(offer.label))
                .accessibilityLabel(Display.text(offer.label))
            }
    }

    @ViewBuilder
    private func statusLine(l10n: L10n) -> some View {
        let statusWords = statusWords(l10n: l10n)
        HStack(spacing: 7) {
            // The mark beside it moves while something is done.
            if snapshot.statusIsError {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.error)
            }
            Text(snapshot.statusIsError ? Display.text(statusWords) : Display.line(statusWords))
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(snapshot.statusIsError ? Theme.error : Theme.ink)
                // Errors can say how to put things right: they are read whole,
                // even while the microphone disables hit testing and tooltips.
                .lineLimit(snapshot.statusIsError ? nil : 1)
                .fixedSize(horizontal: false, vertical: true)
        }
        .help(Display.text(statusWords))
        .accessibilityElement()
        .accessibilityLabel(Display.text(statusWords))
    }

    private func statusWords(l10n: L10n) -> String {
        // The card asks; saying it twice is noise.
        if snapshot.awaitsPerson { return Display.say("À toi de répondre", "Your turn") }
        if let text = SessionDisplay(l10n).status(snapshot) { return text }
        let key = shownState == .listening && snapshot.awaitsPhrase ? "bar.wake" : "state." + shownState.rawValue
        return l10n.string(key, table: .session)
    }

    private var shownState: SessionState {
        snapshot.state == .micMuted && snapshot.micEnabled ? .listening : snapshot.state
    }

    static func timerString(_ elapsed: TimeInterval, l10n: L10n = .app) -> String {
        let seconds = Int(elapsed)
        return l10n.format("bar.timer", table: .session, Int32(seconds / 60), Int32(seconds % 60))
    }
}

/// One view, as wide as it wants up to a limit and as high as it is at that
/// width. A frame with a `maxWidth` in a `fixedSize` bar takes the height of
/// the text on one line, and wrapped lines are cut off.
private struct CappedWidth: Layout {
    var limit: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = min(proposal.width ?? limit, limit)
        return subviews.first?.sizeThatFits(ProposedViewSize(width: width, height: nil)) ?? .zero
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: nil))
    }
}

/// The live bar: folds to the orb and unfolds from it. The mark is one view
/// throughout, so it slides between its two places while the surface grows
/// out of the orb around it.
struct FoldingBarView: View {
    static func animation(expanded: Bool, reduceMotion: Bool) -> Animation? {
        // No bounce: the surface would leave the panel and be cut off.
        reduceMotion ? nil : .smooth(duration: expanded ? 0.42 : 0.34)
    }

    var bar: SkyfallBarView
    var expanded: Bool
    /// The unfolded bar's size; the view fills it until it is folded.
    var barSize: CGSize
    /// Where the orb rests, in this view.
    var orbCenter: CGPoint
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        BarMorph(progress: expanded ? 1 : 0, bar: bar, expanded: expanded, barSize: barSize, orbCenter: orbCenter)
            .animation(Self.animation(expanded: expanded, reduceMotion: reduceMotion), value: expanded)
    }
}

/// The live bar's shadow, in the panel behind it, folding along with it.
struct FoldingBarShadow: View {
    var expanded: Bool
    var barSize: CGSize
    var orbCenter: CGPoint
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Morph(progress: expanded ? 1 : 0, barSize: barSize, orbCenter: orbCenter)
            .animation(FoldingBarView.animation(expanded: expanded, reduceMotion: reduceMotion), value: expanded)
    }

    struct Morph: View, Animatable {
        nonisolated var progress: Double
        var barSize: CGSize
        var orbCenter: CGPoint

        nonisolated var animatableData: Double {
            get { progress }
            set { progress = newValue }
        }

        var body: some View {
            let amount = min(1, max(0, progress))
            // The orb is drawn a little inside its frame.
            let inset = BarMorph.orbSide * 0.05 * (1 - amount)
            let rect = BarMorph.surface(amount, barSize: barSize, orbCenter: orbCenter).insetBy(dx: inset, dy: inset)
            PanelShadow(cornerRadius: BarMorph.cornerRadius - inset)
                .frame(width: rect.width, height: rect.height)
                .offset(x: rect.minX, y: rect.minY)
                .frame(width: barSize.width, height: barSize.height, alignment: .topLeading)
                .padding(PanelShadow.margin)
                .transaction { $0.animation = nil }
        }
    }
}

/// One moment between the orb (progress 0) and the bar (progress 1).
struct BarMorph: View, Animatable {
    @Environment(\.l10n) private var l10n
    static let orbSide: CGFloat = 44
    static let markSide: CGFloat = 30
    static let padding: CGFloat = 16
    static let spacing: CGFloat = 12
    static let statusWidth: CGFloat = 250
    /// Where the status line starts: after the mark.
    static let statusX = padding + markSide + spacing
    /// Half the bar, a pill; more than half the orb, whose circle they make too.
    static let cornerRadius: CGFloat = 28

    nonisolated var progress: Double
    var bar: SkyfallBarView
    var expanded: Bool
    var barSize: CGSize
    var orbCenter: CGPoint

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    private var amount: CGFloat { min(1, max(0, progress)) }

    private func between(_ folded: CGFloat, _ unfolded: CGFloat) -> CGFloat {
        folded + (unfolded - folded) * amount
    }

    var surface: CGRect { Self.surface(amount, barSize: barSize, orbCenter: orbCenter) }

    static func surface(_ amount: CGFloat, barSize: CGSize, orbCenter: CGPoint) -> CGRect {
        func between(_ folded: CGFloat, _ unfolded: CGFloat) -> CGFloat {
            folded + (unfolded - folded) * amount
        }
        let minX = between(orbCenter.x - orbSide / 2, 0)
        let maxX = between(orbCenter.x + orbSide / 2, barSize.width)
        let minY = between(orbCenter.y - orbSide / 2, 0)
        let maxY = between(orbCenter.y + orbSide / 2, barSize.height)
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    var markCenter: CGPoint {
        CGPoint(
            x: between(orbCenter.x, Self.padding + Self.markSide / 2),
            y: between(orbCenter.y, barSize.height / 2)
        )
    }

    var body: some View {
        let surface = surface
        ZStack(alignment: .topLeading) {
            if amount > 0.001 {
                Color.clear
                    .frame(width: surface.width, height: surface.height)
                    .panelSurface(cornerRadius: Self.cornerRadius)
                    .offset(x: surface.minX, y: surface.minY)

                bar.content(mark: Color.clear.frame(width: Self.markSide, height: Self.markSide), l10n: l10n)
                    .frame(width: barSize.width, height: barSize.height)
                    // Along with the mark, which would slide over the text.
                    .offset(
                        x: markCenter.x - Self.padding - Self.markSide / 2,
                        y: markCenter.y - barSize.height / 2
                    )
                    .mask(alignment: .topLeading) {
                        RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
                            .frame(width: surface.width, height: surface.height)
                            .offset(x: surface.minX, y: surface.minY)
                    }
                    // In once there is room for it, out before the room goes.
                    .opacity(max(0, (amount - 0.35) / 0.65))
                    .allowsHitTesting(expanded)
                    .accessibilityHidden(!expanded)
            }
            bar.icon(folded: !expanded, side: between(Self.orbSide, Self.markSide), disc: 1 - amount, l10n: l10n)
                .position(markCenter)
        }
        .frame(width: barSize.width, height: barSize.height, alignment: .topLeading)
        // Everything here follows `progress`. A panel that changes size in the
        // same update moves the coordinates, and that must not animate.
        .transaction { $0.animation = nil }
    }
}

/// The idle orb: the bar collapsed to the sparkle.
public struct SkyfallOrbView: View {
    @Environment(\.l10n) private var l10n
    public var state: SessionState

    public init(state: SessionState = .micMuted) {
        self.state = state
    }

    public var body: some View {
        // The app icon's mark, still, on a disc of its own: it needs no panel
        // fill behind it.
        SkyfallMarkView(activity: .idle, disc: 1)
            .frame(width: 44, height: 44)
            .contentShape(Circle())
        .accessibilityElement()
        .accessibilityLabel(l10n.string("appName", table: .common))
        .accessibilityValue(l10n.string(state == .listening ? "orb.listening" : "orb.idle", table: .session))
    }
}

private struct CloseButtonView: View {
    var help: String
    var onClose: () -> Void

    var body: some View {
        Button(action: onClose) { SmallCircle(symbol: "xmark") }
            .buttonStyle(QuietButtonStyle())
            .help(help)
            .accessibilityLabel(help)
    }
}

private struct StopButtonView: View {
    @Environment(\.l10n) private var l10n
    var onStop: () -> Void

    var body: some View {
        Button(action: onStop) { SmallCircle(symbol: "stop.fill", tint: Theme.ink) }
            .buttonStyle(QuietButtonStyle())
            .help(Display.say("Arrêter la demande en cours", "Stop the request"))
            .accessibilityLabel(Display.say("Arrêter la demande", "Stop the request"))
            .accessibilityHint(Display.say("Annule la demande en cours, sans couper le micro.", "Cancels the current request and leaves the microphone on."))
    }
}

// MARK: - Progress, waveform, target chip

struct ProgressBarView: View {
    @Environment(\.l10n) private var l10n
    var progress: Double?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.hairline)
                Capsule()
                    .fill(LinearGradient(colors: Theme.pearl, startPoint: .leading, endPoint: .trailing))
                    .frame(width: geo.size.width * max(0, min(1, progress ?? 0)))
            }
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.4), value: progress ?? 0)
        .accessibilityElement()
        .accessibilityLabel(l10n.string("progress.label", table: .session))
        .accessibilityValue(
            progress.map { l10n.format("progress.value", table: .session, Int64($0 * 100)) }
                ?? l10n.string("progress.indeterminate", table: .session)
        )
    }
}

/// The app and the place in it that a request is about; a click brings it
/// forward.
struct TargetChipView: View {
    var target: TargetInfo
    var onReveal: () -> Void
    @State private var hovering = false

    var body: some View {
        let name = target.location ?? target.appName, help = Display.say("Passer à \(target.appName)", "Switch to \(target.appName)")
        Button(action: onReveal) {
            HStack(spacing: 6) {
                if let icon = target.icon {
                    Image(nsImage: icon).resizable().frame(width: 18, height: 18)
                }
                Text(name)
                    .font(.system(size: 12))
                    .foregroundStyle(hovering ? Theme.ink : Theme.inkSoft)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: 180, alignment: .leading)
            }
            .padding(.horizontal, 9)
            .frame(height: 30)
            .background(Capsule().fill(hovering ? Theme.tray : .clear))
            .contentShape(Capsule())
        }
        .buttonStyle(QuietButtonStyle())
        .onHover { hovering = $0 }
        .animation(.smooth(duration: 0.15), value: hovering)
        .fixedSize()
        .help(name == target.appName ? help : "\(name) — \(help)")
        .accessibilityLabel(help)
        .accessibilityValue(name)
    }
}

// MARK: - Card

/// The request card: the quote, the step tracker, and the footer (undo, stop,
/// local-model badge). It rests just above the bar.
public struct SkyfallCardView: View {
    @Environment(\.l10n) private var l10n
    public var snapshot: SessionSnapshot
    public var confirm: () -> Void = {}
    public var permit: (PermissionAnswer) -> Void = { _ in }
    public var answer: (Bool) -> Void = { _ in }
    public var cancel: () -> Void = {}
    public var undo: () -> Void = {}
    public var onStop: () -> Void = {}
    public var onClose: () -> Void = {}
    /// The text field covers the bar's status line: the card says it instead.
    var typing = false
    var showsSteps = StepsToggle.saved
    /// Right under the notch, without a status line over it.
    var underNotch = false

    public init(
        snapshot: SessionSnapshot, confirm: @escaping () -> Void = {},
        permit: @escaping (PermissionAnswer) -> Void = { _ in },
        answer: @escaping (Bool) -> Void = { _ in },
        cancel: @escaping () -> Void = {}, undo: @escaping () -> Void = {},
        onStop: @escaping () -> Void = {}, onClose: @escaping () -> Void = {}
    ) {
        self.snapshot = snapshot
        self.onClose = onClose
        self.confirm = confirm
        self.permit = permit
        self.answer = answer
        self.cancel = cancel
        self.undo = undo
        self.onStop = onStop
    }

    public static let width: CGFloat = 372
    private static let spacing: CGFloat = 8

    private var liveHeight: CGFloat?

    public var body: some View {
        if let height = liveHeight {
            VStack(alignment: .leading, spacing: Self.spacing) {
                main
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: 0, maxHeight: .infinity, alignment: .top)
                    .clipped()
                if hasFooter { footer }
            }
            .modifier(CardPadding(top: underNotch ? 6 : 12))
            .frame(height: max(0, height))
        } else {
            VStack(alignment: .leading, spacing: Self.spacing) {
                main
                if hasFooter { footer }
            }
            .modifier(CardPadding(top: underNotch ? 6 : 12))
            .panelSurface(cornerRadius: CardShape.cornerRadius)
        }
    }

    /// The live card at `height`, on its way to its own: the footer stays at
    /// the bottom, and what does not fit yet comes out from behind it.
    func content(height: CGFloat) -> some View {
        // Return the view itself so SwiftUI installs its environment before
        // evaluating the live card, just as it does in the measuring host.
        var live = self
        live.liveHeight = height
        return live
    }

    private struct CardPadding: ViewModifier {
        var top: CGFloat

        func body(content: Content) -> some View {
            content
                .padding(.horizontal, 16)
                .padding(.top, top)
                .padding(.bottom, 14)
                .frame(width: SkyfallCardView.width)
        }
    }

    private var closeHelp: String {
        snapshot.response == nil
            ? l10n.string("card.stopClose", table: .session)
            : l10n.string("close", table: .common)
    }

    var coveredStatus: String? {
        // The finished steps show that a request is done.
        (typing || (underNotch && snapshot.statusIsError)) && !snapshot.isActionDone ? snapshot.statusText : nil
    }

    /// Changes when a part comes or goes.
    private var parts: [String] {
        [
            snapshot.partialAnswer == nil ? "" : "answer",
            snapshot.proposedAction.map { "\($0.kind)" } ?? "",
            snapshot.permission == nil ? "" : "permission",
            coveredStatus ?? "",
            "\(snapshot.confirming) \(snapshot.shownOnly) \(snapshot.steps.isEmpty) \(showsSteps)",
        ]
    }

    /// Something to read or to answer; without it the island needs no card.
    var hasContent: Bool {
        if snapshot.partialAnswer != nil || snapshot.permission != nil || snapshot.confirming || snapshot.shownOnly { return true }
        if let kind = snapshot.proposedAction?.kind, [.answer, .decline, .ask].contains(kind) { return true }
        return coveredStatus != nil || snapshot.statusIsError || (showsSteps && !snapshot.steps.isEmpty)
    }

    private var main: some View {
        CardMain(parts: parts, spacing: Self.spacing) {
            HStack(alignment: .top, spacing: 6) {
                VStack(alignment: .leading, spacing: 1) {
                    if let agent = snapshot.requestedBy {
                        Text(Display.say("Demandé par \(agent)", "Asked by \(agent)")).font(.system(size: 11)).foregroundStyle(Theme.inkSoft)
                    }
                    Text(snapshot.request?.text ?? "")
                        // What was asked steps back once there is an answer.
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(hasContent ? Theme.inkSoft : Theme.ink)
                        .lineLimit(2)
                        // Two requests faded over each other cannot be read.
                        .contentTransition(.identity)
                }
                .padding(.top, 4)
                .help(snapshot.request?.text ?? "")
                .accessibilityElement()
                .accessibilityLabel(
                    snapshot.requestedBy.map { l10n.format("card.requestBy", table: .session, $0) }
                        ?? l10n.string("request", table: .common)
                )
                .accessibilityValue(snapshot.request?.text ?? "")
                Spacer(minLength: 4)
                if snapshot.isRunning, !snapshot.offersNo { StopButtonView(onStop: onStop) }
                if !snapshot.steps.isEmpty { StepsToggle(isOn: showsSteps) }
                CloseButtonView(help: closeHelp, onClose: onClose)
            }
            .cardPart(0)

            Group {
                if coveredStatus != nil, let status = SessionDisplay(l10n).status(snapshot) {
                    ActionBodyRow(
                        icon: snapshot.statusIsError ? "exclamationmark.triangle.fill" : "info.circle",
                        text: Display.text(status), isError: snapshot.statusIsError
                    )
                }

                // The proposed action's own body: the answer reply, the decline
                // reason, the clarification question. Point-borne kinds (click,
                // press, type, scroll, open) live on the pointer overlay.
                if let partial = snapshot.partialAnswer {
                    ReplyText(text: partial)
                } else {
                    ActionBodyView(action: snapshot.proposedAction, answer: answer)
                }

                if let app = snapshot.permission {
                    PermissionStripView(
                        app: app, details: snapshot.confirmDetails, byAgent: snapshot.requestedBy != nil,
                        answer: permit
                    )
                } else if snapshot.confirming {
                    ConfirmStripView(
                        action: snapshot.proposedAction, details: snapshot.confirmDetails,
                        confirm: confirm, cancel: cancel
                    )
                } else if snapshot.shownOnly {
                    ActionBodyRow(
                        icon: "eye",
                        text: l10n.string(snapshot.policy == .showOnly ? "card.shownPolicy" : "card.shown", table: .session)
                    )
                }
            }
            .cardPart(1)
            .transition(.cardSwap)

            if showsSteps, !snapshot.steps.isEmpty {
                StepTrackerView(steps: snapshot.steps)
                    .padding(.top, 6)
                    .cardPart(2)
                    .transition(.cardSwap)
            }
        }
    }

    /// The undo, and with the steps how long it took and where it ran.
    private var hasFooter: Bool { snapshot.undoOffer != nil || (showsSteps && !snapshot.steps.isEmpty) }

    private var footer: some View {
        HStack(spacing: 8) {
            if let offer = snapshot.undoOffer {
                Button(action: undo) {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.uturn.backward")
                            .font(.system(size: 9, weight: .bold))
                        Text([Display.text(offer.label), offer.shortcut].compactMap { $0 }.joined(separator: " "))
                    }
                }
                .buttonStyle(TinyPillStyle())
                .help(Display.say("\(Display.text(offer.label)) dans \(offer.appName ?? "l’app")", "\(Display.text(offer.label)) in \(offer.appName ?? "the app")"))
                .accessibilityLabel(Display.say("Annuler la dernière action", "Undo the last action"))
                .accessibilityValue(Display.text(offer.label))
            }
            if showsSteps, let elapsed = snapshot.elapsedSeconds() {
                // A long step changes nothing else on the card: the time goes on by itself.
                if snapshot.responseDoneAt == nil {
                    TimelineView(.periodic(from: .now, by: 1)) { _ in time(snapshot.elapsedSeconds() ?? elapsed) }
                } else {
                    time(elapsed)
                }
            }
            Spacer()
            if showsSteps { LocalModelBadgeView() }
        }
        .cardPart(3)
    }

    private func time(_ elapsed: TimeInterval) -> some View {
        Text(SkyfallBarView.timerString(elapsed))
            .monospacedDigit()
            .font(.system(size: 11))
            .foregroundStyle(Theme.inkSoft)
            .help(Display.say("Durée de la demande", "Time taken"))
            .accessibilityLabel(Display.say("Durée : \(Int(elapsed)) secondes", "Time taken: \(Int(elapsed)) seconds"))
    }
}

/// Shows or hides how the request was worked out. Off until asked for, and
/// remembered.
struct StepsToggle: View {
    static let key = "survole.showsSteps"
    static var saved: Bool { UserDefaults.standard.bool(forKey: key) }

    var isOn: Bool

    var body: some View {
        Button {
            UserDefaults.standard.set(!isOn, forKey: Self.key)
            PanelController.stepsToggled?()
        } label: {
            SmallCircle(symbol: "chevron.down").rotationEffect(.degrees(isOn ? 180 : 0))
        }
        .buttonStyle(QuietButtonStyle())
        .help(isOn ? Display.say("Cacher les étapes", "Hide the steps") : Display.say("Voir les étapes", "Show the steps"))
        .accessibilityLabel(isOn ? Display.say("Cacher les étapes", "Hide the steps") : Display.say("Voir les étapes", "Show the steps"))
    }
}

/// The round controls of the card and of the island's line.
private struct SmallCircle: View {
    var symbol: String
    var tint = Theme.inkSoft
    @State private var hovering = false

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: 22, height: 22)
            .background(Circle().fill(hovering ? Theme.hairline : Theme.tray))
            .contentShape(Circle())
            .onHover { hovering = $0 }
            .animation(.smooth(duration: 0.15), value: hovering)
    }
}

struct TinyPillStyle: ButtonStyle {
    var tint = Theme.ink
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: prominent ? .semibold : .medium))
            .lineLimit(1)
            .foregroundStyle(prominent ? .white : tint)
            .padding(.horizontal, 13)
            .frame(height: 26)
            .background(Capsule().fill(prominent ? Theme.electricFill : configuration.isPressed ? Theme.hairline : Theme.tray))
            .overlay { if Contrast.enabled, !prominent { Capsule().strokeBorder(Theme.inkSoft, lineWidth: 1) } }
            .contentShape(Capsule())
            .pressed(configuration.isPressed)
    }
}

private extension SessionSnapshot {
    var isRunning: Bool { state == .acting || state == .stopping || paused }
}

/// The parts of the card above its footer; one that comes or goes fades.
private extension AnyTransition {
    /// What goes is gone before what comes shows: they share the same place.
    static var cardSwap: AnyTransition {
        .asymmetric(
            insertion: .opacity.animation(.smooth(duration: 0.22).delay(0.1)),
            removal: .opacity.animation(.easeOut(duration: 0.08))
        )
    }
}

private struct CardMain<Content: View>: View {
    var parts: [String]
    var spacing: CGFloat
    @ViewBuilder var content: Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) { content }
            .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: parts)
            // The card's own movement does not count as a change in here.
            .geometryGroup()
    }
}

/// The proposed action's body inside the card: the answer reply, the decline
/// reason, or the clarification question, with Yes/No when those answer it. Point-borne kinds show
/// nothing here (the pointer overlay carries them).
struct ActionBodyView: View {
    @Environment(\.l10n) private var l10n
    var action: ProposedAction?
    var answer: (Bool) -> Void

    var body: some View {
        switch action?.kind {
        case .some(.answer):
            ReplyText(text: Display.reply(action?.text ?? "")).transition(.cardSwap)
        case .some(.decline):
            ReplyText(text: Display.text(action?.text ?? "")).transition(.cardSwap)
        case .some(.ask):
            // The session's own words decide whether yes or no answers it.
            VStack(alignment: .leading, spacing: 10) {
                ReplyText(text: Display.text(action?.question ?? ""))
                if isYesNoQuestion(action?.question ?? "") {
                    HStack(spacing: 8) {
                        Spacer(minLength: 0)
                        Button(Display.say("Non", "No")) { answer(false) }
                            .buttonStyle(TinyPillStyle())
                            .accessibilityLabel(Display.say("Répondre non", "Answer no"))
                        Button(Display.say("Oui", "Yes")) { answer(true) }
                            .buttonStyle(TinyPillStyle(prominent: true))
                            .accessibilityLabel(Display.say("Répondre oui", "Answer yes"))
                    }
                }
            }
            .transition(.cardSwap)
        default:
            EmptyView()
        }
    }
}

/// What Nacre says: the words alone, without a box in the box.
private struct ReplyText: View {
    var text: String

    var body: some View {
        Text(text)
            .font(.system(size: 13.5))
            .lineSpacing(2.5)
            .foregroundStyle(Theme.ink)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One icon + text row of the action body.
private struct ActionBodyRow: View {
    var icon: String
    var text: String
    var isError = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(isError ? Theme.error : Theme.inkSoft)
                .accessibilityHidden(true)
            Text(text)
                .font(.system(size: 13))
                .lineSpacing(2)
                .foregroundStyle(isError ? Theme.error : Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}

/// The confirmation strip: an irreversible action waits for an explicit
/// confirm, by a physical click.
struct ConfirmStripView: View {
    @Environment(\.l10n) private var l10n
    var action: ProposedAction?
    var details: ConfirmationDetails?
    var confirm: () -> Void
    var cancel: () -> Void

    private var confirmTitle: String {
        let display = SessionDisplay(l10n)
        if let details {
            let act = Display.act(details)
            return Display.say("\(act.prefix(1).uppercased())\(act.dropFirst()) dans \(Display.app(details.app)) ?", "\(act.prefix(1).uppercased())\(act.dropFirst()) in \(Display.app(details.app))?")
        }
        let name = action?.label ?? action?.visionTarget ?? l10n.string("confirm.fallback", table: .session)
        switch action?.kind {
        case .key: return l10n.format("confirm.press", table: .session, action?.keys ?? "")
        case .type: return l10n.format("confirm.type", table: .session, action?.text ?? "")
        case .scroll: return l10n.format("confirm.scroll", table: .session, display.direction(action?.direction))
        case .open: return l10n.format("confirm.open", table: .session, action?.app ?? name)
        case .openURL: return l10n.format("confirm.open", table: .session, action?.label ?? name)
        default: return l10n.format("confirm.click", table: .session, name)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Image(systemName: "hand.raised.fill")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.inkSoft)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(confirmTitle)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    if let covers = details?.covers {
                        Text(Display.say("Relis le formulaire : ce oui vaut aussi pour \(covers == 1 ? "le document suivant" : "les \(covers) documents suivants").", "Check the form: this yes also covers the next \(covers == 1 ? "document" : "\(covers) documents")."))
                            .font(.system(size: 11.5))
                            .foregroundStyle(Theme.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let doubt = details?.doubt {
                        Text(Display.text(doubt))
                            .font(.system(size: 11.5))
                            .foregroundStyle(Theme.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                Button(Display.say("Annuler", "Cancel"), action: cancel)
                    .buttonStyle(TinyPillStyle())
                    .accessibilityLabel(Display.say("Annuler la confirmation", "Cancel"))
                HardwareConfirmControl(title: Display.say("Confirmer", "Confirm"), label: Display.say("Confirmer l’action", "Confirm the action"), action: confirm)
            }
        }
    }
}

/// "Nacre peut-il cliquer et écrire dans Safari ?": asked where the action is, so the
/// reason is on screen. Allowing takes a physical click, like Confirm.
struct PermissionStripView: View {
    @Environment(\.l10n) private var l10n
    var app: AppPermissionRequest
    var details: ConfirmationDetails?
    /// An agent asks: "always" is for the person's own requests.
    var byAgent = false
    var answer: (PermissionAnswer) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Image(systemName: "cursorarrow.click")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.inkSoft)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(Display.permission(app))
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    if let details {
                        Text(Display.say("Prochaine étape : \(Display.act(details))", "Next step: \(Display.act(details))"))
                            .font(.system(size: 11.5))
                            .foregroundStyle(Theme.inkSoft)
                            .lineLimit(1)
                    }
                    Text((byAgent ? Display.say("Valable jusqu’à la déconnexion de l’agent. ", "Until the agent disconnects. ") : "")
                        + Display.say("Il demande toujours avant d’envoyer, de supprimer ou d’acheter.", "It still asks before sending, deleting or buying."))
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack(spacing: 8) {
                Button(Display.say("Juste me montrer", "Just show me")) { answer(.showOnly) }
                    .buttonStyle(QuietButtonStyle())
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.inkSoft)
                Spacer()
                if app.bundleId != nil, !byAgent {
                    HardwareConfirmControl(
                        title: l10n.string("permission.always", table: .session),
                        label: l10n.format("permission.alwaysIn", table: .session, app.name),
                        prominent: false, action: { answer(.always) }
                    )
                }
                HardwareConfirmControl(
                    title: byAgent ? l10n.string("allow", table: .common) : l10n.string("permission.once", table: .session),
                    label: l10n.format(
                        byAgent ? "permission.agentIn" : "permission.onceIn", table: .session, app.name
                    ),
                    action: { answer(.once) }
                )
            }
        }
        .accessibilityElement(children: .contain)
    }
}

/// A button only a hardware mouse click activates. AXPress and AppleScript
/// return false and do nothing. (The bar panel never becomes key, so the
/// control never receives key presses.)
private struct HardwareConfirmControl: NSViewRepresentable {
    @Environment(\.l10n) private var l10n
    var title: String
    var label: String
    var prominent = true
    var action: () -> Void

    func makeNSView(context: Context) -> HardwareConfirmNSView {
        let view = HardwareConfirmNSView()
        update(view)
        return view
    }

    func updateNSView(_ nsView: HardwareConfirmNSView, context: Context) {
        update(nsView)
    }

    /// As wide as its words.
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: HardwareConfirmNSView, context: Context) -> CGSize? {
        HardwareConfirmNSView.size(title: title)
    }

    private func update(_ view: HardwareConfirmNSView) {
        view.title = title
        view.prominent = prominent
        view.setAccessibilityLabel(label)
        view.setAccessibilityHelp(l10n.string("confirm.help", table: .session))
        view.onConfirm = action
        view.needsDisplay = true
    }
}

final class HardwareConfirmNSView: NSView {
    /// Every hardware click on such a button, before its action runs (wired by
    /// AppDelegate: the session takes it as the proof).
    static var clicked: ((TapEvent) -> Void)?
    /// A program's click on such a button.
    static var refused: (() -> Void)?

    var onConfirm: (() -> Void)?
    var title = L10n.app.string("confirm", table: .common)
    var prominent = true

    override var acceptsFirstResponder: Bool { true }
    override var canBecomeKeyView: Bool { true }

    /// The bar panel never becomes key, so every click on it is a "first
    /// mouse": without this AppKit swallows the click and the confirmation
    /// can never be given (it timed out instead).
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        // A plain view is left out unless it says so: VoiceOver could not find
        // the button.
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityEnabled(true)
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds, xRadius: bounds.height / 2, yRadius: bounds.height / 2)
        (prominent ? isPressed ? Theme.NS.electricPressed : Theme.NS.electricFill : isPressed ? Theme.NS.hairline : Theme.NS.tray).setFill()
        path.fill()
        let text = title as NSString
        let attrs = Self.attributes(prominent: prominent)
        let size = text.size(withAttributes: attrs)
        let origin = NSPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2)
        text.draw(at: origin, withAttributes: attrs)
    }

    private static func attributes(prominent: Bool) -> [NSAttributedString.Key: Any] {
        [
            .font: NSFont.systemFont(ofSize: 12, weight: prominent ? .semibold : .medium),
            .foregroundColor: prominent ? NSColor.white : Theme.NS.ink,
        ]
    }

    static func size(title: String) -> CGSize {
        CGSize(width: ceil((title as NSString).size(withAttributes: attributes(prominent: true)).width) + 26, height: 26)
    }

    /// The click it is held down with; the button shows it at once, and does it
    /// when it is let go inside. Sliding off gives it up.
    private var click: TapEvent?
    private var isPressed = false { didSet { if isPressed != oldValue { needsDisplay = true } } }

    override func mouseDown(with event: NSEvent) {
        guard let click = event.cgEvent.map({ TapEvent($0, type: $0.type) }), click.isHardware else {
            Self.refused?()
            return
        }
        self.click = click
        isPressed = true
        Self.clicked?(click)
    }

    override func mouseDragged(with event: NSEvent) { isPressed = click != nil && holds(event) }

    override func mouseUp(with event: NSEvent) {
        defer { (click, isPressed) = (nil, false) }
        guard let click, holds(event), event.cgEvent.map({ TapEvent($0, type: $0.type).isHardware }) == true else { return }
        // The proof is fresh however long it was held.
        Self.clicked?(click)
        onConfirm?()
    }

    private func holds(_ event: NSEvent) -> Bool { bounds.insetBy(dx: -8, dy: -8).contains(convert(event.locationInWindow, from: nil)) }

    override func keyDown(with event: NSEvent) {
        guard let cg = event.cgEvent, TapEvent(cg, type: cg.type).isHardware else { return }
        if event.keyCode == 36 || event.keyCode == 49 || event.keyCode == 76 {
            onConfirm?()
        } else {
            super.keyDown(with: event)
        }
    }

    override func accessibilityPerformPress() -> Bool {
        false
    }
}

// MARK: - Step tracker

/// One line for each step, filled once it is done; the one going on is half
/// filled and bold. As tall as its labels: two lines when a step needs them.
struct StepTrackerView: View {
    var steps: [Step]

    var body: some View {
        if !steps.isEmpty {
            HStack(alignment: .top, spacing: 6) {
                ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                    StepColumnView(step: step, index: index, total: steps.count).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .contain)
        }
    }
}

private struct StepColumnView: View {
    @Environment(\.l10n) private var l10n

    var step: Step
    var index: Int
    var total: Int
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiate
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var filled: CGFloat {
        switch step.status {
        case .completed: 1
        case .current: 0.5
        case .upcoming: 0
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Capsule().fill(differentiate ? Theme.inkSoft.opacity(0.5) : Theme.hairline)
                .overlay(alignment: .leading) {
                    GeometryReader { geo in
                        Capsule().fill(Theme.ink).frame(width: geo.size.width * filled)
                    }
                }
                .frame(height: 2.5)
                .animation(reduceMotion ? nil : .smooth(duration: 0.35), value: filled)
            Text(Display.text(step.title))
                .font(.system(size: 10.5, weight: step.status == .current ? .semibold : .regular))
                .foregroundStyle(step.status == .current ? Theme.ink : Theme.inkSoft)
                .lineLimit(2)
                .truncationMode(.middle)
        }
        .help([Display.text(step.title), step.detail.map(Display.text)].compactMap { $0 }.joined(separator: " · "))
        .accessibilityElement()
        .accessibilityLabel(Display.say("Étape \(index + 1) sur \(total), \(Display.text(step.title)), \(statusText)", "Step \(index + 1) of \(total), \(Display.text(step.title)), \(statusText)"))
        .accessibilityValue(step.detail.map(Display.text) ?? "")
    }

    private var statusText: String {
        switch step.status {
        case .completed: l10n.string("step.completed", table: .session)
        case .current: l10n.string("step.current", table: .session)
        case .upcoming: l10n.string("step.upcoming", table: .session)
        }
    }
}

// MARK: - Local model badge

/// "Sur ce Mac": the models run here. The popover says no more than is true.
struct LocalModelBadgeView: View {
    @Environment(\.l10n) private var l10n
    @State private var showPopover = false

    var body: some View {
        Button(action: { showPopover.toggle() }) {
            HStack(spacing: 5) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 8, weight: .semibold))
                Text(Display.say("Modèle local", "Local model"))
                    .font(.system(size: 10, weight: .medium))
            }
            .foregroundStyle(Theme.inkSoft)
            .padding(.horizontal, 8)
            .frame(height: 20)
            .background(Capsule().fill(Theme.tray))
            .contentShape(Capsule())
        }
        .buttonStyle(QuietButtonStyle())
        .popover(isPresented: $showPopover, arrowEdge: .top) {
            Text(Display.say("Les modèles tournent sur ce Mac. Tes demandes et le contenu de l’écran ne sont pas envoyés sur Internet.", "The models run on this Mac. Your requests and what is on the screen are not sent over the internet."))
                .font(.system(size: 12))
                .foregroundStyle(Theme.ink)
                .frame(width: 240, alignment: .leading)
                .padding(14)
        }
        .accessibilityLabel(l10n.string("model.title", table: .session))
        .accessibilityHint(l10n.string("model.hint", table: .session))
    }
}

// MARK: - Click ripples

/// The ripple feedback store: each performed click drops an expanding,
/// fading ring at its point on the click-through overlay. Points
/// count from the corner of the screen the overlay covers.
@MainActor
final class RippleStore: ObservableObject {
    struct Mark: Identifiable {
        let id = UUID()
        let point: CGPoint
    }

    @Published var marks: [Mark] = []
    @Published var expanded: Set<UUID> = []
    @Published var look = CursorLook()

    func addRipple(at point: CGPoint, reduceMotion: Bool = false) {
        let mark = Mark(point: point)
        marks.append(mark)
        if reduceMotion {
            // No expansion: a plain ring that fades out where it landed.
            withAnimation(.easeIn(duration: 0.4)) {
                _ = expanded.insert(mark.id)
            }
        } else {
            withAnimation(.easeOut(duration: 0.45)) {
                _ = expanded.insert(mark.id)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) {
            self.marks.removeAll { $0.id == mark.id }
            self.expanded.remove(mark.id)
        }
    }
}

/// The click-through ripple overlay: expanding rings where Skyfall clicked.
/// Purely visual — the panel ignores mouse events, so input passes through.
struct RippleOverlayView: View {
    @ObservedObject var store: RippleStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                Color.clear
                ForEach(store.marks) { mark in
                    let grew = store.expanded.contains(mark.id)
                    Circle()
                        .strokeBorder(store.look.tint.color, lineWidth: 2.5)
                        .frame(width: 26 * store.look.size, height: 26 * store.look.size)
                        .scaleEffect(reduceMotion ? 1 : (grew ? 2.4 : 1))
                        .opacity(grew ? 0 : 0.9)
                        .position(mark.point)
                }
            }
            .accessibilityElement(children: .ignore)
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Pointer preview

/// Where the pointer is while Skyfall draws. Apart from the snapshot: it
/// changes 60 times a second and only moves the cursor.
@MainActor
final class PointerTrack: ObservableObject {
    @Published var point: CGPoint?
}

/// The cursor at the pen, not at the middle of the area.
private struct DrawingCursor: View {
    @ObservedObject var track: PointerTrack
    let origin: CGPoint
    var look: CursorLook
    let start: CGPoint
    let canvas: CGSize
    let words: CursorWords

    var body: some View {
        let pen = track.point.map { CGPoint(x: $0.x - origin.x, y: $0.y - origin.y) }
        AgentCursorView(look: look, point: pen ?? start, canvas: canvas, words: words)
    }
}

/// Where an action is: only shown, being done, or done. The cursor's words
/// follow it, so "Clicking" never stands beside a click that waits for a yes.
public enum ActionPhase: Equatable {
    case proposed, performing, performed
}

/// The click-through overlay: Skyfall's cursor at the action's point, or a
/// banner for an action without one. It only draws; it never clicks.
public struct PointerPreviewView: View {
    @Environment(\.l10n) private var l10n
    public var action: ProposedAction
    public var phase: ActionPhase
    /// Snapshot mode: place the cursor at this canvas point instead of the
    /// action's screen point (the live panel uses the screen point).
    public var canvasPoint: CGPoint?
    /// The top-left corner of the screen the overlay covers, in the
    /// coordinates of the action's point.
    var origin = CGPoint.zero
    var look: CursorLook
    /// The cursor glides between targets of one request, not across requests.
    var requestID: String?
    var track: PointerTrack?
    /// Off under the notch, where the island says it.
    var showsBanner = true

    init(
        action: ProposedAction, phase: ActionPhase = .proposed, look: CursorLook = CursorLook(),
        requestID: String? = nil, canvasPoint: CGPoint? = nil, track: PointerTrack? = nil
    ) {
        self.track = track
        self.action = action
        self.phase = phase
        self.look = look
        self.requestID = requestID
        self.canvasPoint = canvasPoint
    }

    /// What the overlay shows for a snapshot; nil keeps it off the screen.
    static func content(of snapshot: SessionSnapshot, now: Date = Date()) -> (action: ProposedAction, phase: ActionPhase)? {
        guard snapshot.isActive(now: now) else { return nil }
        if let action = snapshot.performing {
            switch snapshot.response {
            case nil: return (action, .performing)
            case .completed: return (action, .performed)
            case .cancelled, .failed: return nil
            }
        }
        return snapshot.proposedAction.map { ($0, .proposed) }
    }

    public var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                Color.clear
                switch action.kind {
                case .answer, .decline, .ask:
                    // The card carries these; the overlay stays clear.
                    EmptyView()
                case .click, .type, .scroll, .drag, .point, .highlight:
                    if let target = action.point {
                        let point = canvasPoint ?? CGPoint(x: target.x - origin.x, y: target.y - origin.y)
                        if action.kind == .highlight { highlight(at: point) }
                        let words = CursorWords(action: action, phase: phase, l10n: l10n)
                        if action.kind == .drag, phase != .proposed, let track {
                            DrawingCursor(track: track, origin: origin, look: stuckToPen, start: point, canvas: geo.size, words: words)
                        } else {
                            AgentCursorView(look: look, point: point, canvas: geo.size, words: words)
                                .id(requestID)
                        }
                    } else {
                        banner
                    }
                case .annotate:
                    MarksView(marks: action.marks, color: look.tint.color).id(requestID)
                case .open, .openURL, .key:
                    banner
                }
            }
            .accessibilityElement()
            .accessibilityLabel(l10n.string("pointer.label", table: .session))
            .accessibilityValue(pointerValue)
        }
    }

    /// Gliding would trail behind the line.
    private var stuckToPen: CursorLook {
        var look = look
        look.glides = false
        return look
    }

    /// No screen point: a Skyfall banner at the top of the screen instead of
    /// an ambiguous cursor in the middle.
    private var banner: some View {
        VStack {
            if showsBanner { SkyfallNotificationBanner(action: action).id(notificationIdentity) }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.top, 28)
    }

    /// Identity for the notification banner: a new proposal re-creates the
    /// banner so its entrance animation plays once per proposal, not on
    /// every tick re-render.
    private var notificationIdentity: String {
        "\(action.kind)|\(action.label ?? "")|\(action.text ?? "")|\(action.keys ?? "")|\(action.app ?? "")"
    }

    private func highlight(at point: CGPoint) -> some View {
        let width = max(action.width ?? 80, 24)
        let height = max(action.height ?? 18, 12)
        return RoundedRectangle(cornerRadius: 6, style: .continuous)
            .strokeBorder(look.tint.color, lineWidth: 2)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(look.tint.color.opacity(0.16))
            )
            .frame(width: width, height: height)
            .position(x: point.x + width / 2, y: point.y + height / 2)
    }

    private var pointerValue: String {
        guard phase == .proposed else { return CursorWords(action: action, phase: phase, l10n: l10n).tag }
        let display = SessionDisplay(l10n)
        let target = action.label ?? action.visionTarget ?? l10n.string("target.name", table: .session)
        switch action.kind {
        case .click:
            return Display.say("Clic proposé sur \(action.label ?? action.visionTarget ?? "la cible"), rien n’est cliqué", "Would click \(action.label ?? action.visionTarget ?? "the target"), nothing is clicked")
        case .key:
            return Display.say("Touches proposées : \(action.keys ?? ""), rien n’est pressé", "Would press \(action.keys ?? ""), nothing is pressed")
        case .type:
            return Display.say("Texte proposé : \(action.text ?? ""), rien n’est écrit", "Would type \(action.text ?? ""), nothing is typed")
        case .scroll:
            return Display.say("Défilement proposé \(Display.direction(action.direction?.rawValue ?? "")), rien ne défile", "Would scroll \(Display.direction(action.direction?.rawValue ?? "")), nothing moves")
        case .drag:
            return Display.say("Dessin proposé, rien n’est dessiné", "Would draw, nothing is drawn")
        case .open:
            return Display.say("Ouverture proposée : \(action.app ?? ""), rien ne s’ouvre", "Would open \(action.app ?? ""), nothing is opened")
        case .openURL:
            return Display.say("Ouverture proposée : \(action.label ?? action.text ?? ""), rien ne s’ouvre", "Would open \(action.label ?? action.text ?? ""), nothing is opened")
        case .point:
            return Display.say("Montre \(action.label ?? action.visionTarget ?? "la cible"), rien n’est cliqué", "Points at \(action.label ?? action.visionTarget ?? "the target"), nothing is clicked")
        case .annotate:
            return Display.say("Dessins à l’écran : \(action.marks.count)", "Drawings on the screen: \(action.marks.count)")
        case .highlight:
            return Display.say("Surligne \(action.label ?? action.text ?? "le texte"), rien n’est cliqué", "Highlights \(action.label ?? action.text ?? "the text"), nothing is clicked")
        case .answer:
            return Display.say("Réponse : \(Display.reply(action.text ?? ""))", "Answer: \(Display.reply(action.text ?? ""))")
        case .decline:
            return Display.say("Refusé : \(Display.text(action.text ?? ""))", "Declined: \(Display.text(action.text ?? ""))")
        case .ask:
            return Display.text(action.question ?? "")
        }
    }
}

/// The app icon for an `open` action: the running app's icon, falling back to
/// the installed bundle's icon when the app has not launched yet (or its icon
/// is not loaded) — so the preview shows the real icon instead of a
/// placeholder.
private func appIcon(named name: String, bundleId: String? = nil) -> NSImage? {
    if let running = NSWorkspace.shared.runningApplications.first(where: { $0.localizedName == name }),
       let icon = running.icon {
        return icon
    }
    if let bundleId, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId) {
        return NSWorkspace.shared.icon(forFile: url.path)
    }
    return nil
}

/// A notification-style banner for previews that carry no screen point
/// (open, open URL, press). It is headlined from Nacre — mark and app name —
/// so it never reads as part of the target app, and it slides in when a new
/// proposal arrives (the pointer view re-creates it per proposal via `.id`).
private struct SkyfallNotificationBanner: View {
    @Environment(\.l10n) private var l10n
    let action: ProposedAction
    @State private var appeared = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 12) {
            // Who does it: the mark and the app name.
            SkyfallMarkView(activity: .idle)
                .frame(width: 26, height: 26)
            Text("Nacre")
                .font(Theme.heading(14))
                .tracking(-0.2)
            Rectangle().fill(Theme.hairline)
                .frame(width: 1, height: 18)
            actionContent
        }
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .frame(maxWidth: 460)
        .panelSurface(cornerRadius: 24)
        .background { PanelShadow(cornerRadius: 24) }
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared ? 0 : -14)
        .onAppear {
            withAnimation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 1)) {
                appeared = true
            }
        }
        .accessibilityElement()
        .accessibilityLabel(l10n.format("banner.notification", table: .session, summary))
    }

    private var summary: String {
        switch action.kind {
        case .open: return "Ouvrir \(action.label ?? "")"
        case .openURL: return Display.opening(action.text ?? action.label ?? "")
        case .key: return "Appuyer sur \(action.keys ?? "")"
        case .scroll: return scrollText
        case .drag: return l10n.string("verb.draw", table: .session)
        case .type: return l10n.format("banner.type", table: .session, action.text ?? "")
        default: return action.label ?? ""
        }
    }

    private var scrollText: String {
        let base = l10n.format("banner.scroll", table: .session, SessionDisplay(l10n).direction(action.direction))
        guard let amount = action.amount, amount > 1 else { return base }
        return l10n.format("banner.repeat", table: .session, base, Int64(amount))
    }

    @ViewBuilder
    private var actionContent: some View {
        switch action.kind {
        case .open:
            HStack(spacing: 8) {
                if let icon = appIcon(named: action.app ?? "", bundleId: action.appBundleId) {
                    Image(nsImage: icon)
                        .resizable()
                        .frame(width: 26, height: 26)
                }
                Text(l10n.format("step.open", table: .session, action.label ?? ""))
                    .font(.callout)
            }
        case .openURL:
            HStack(spacing: 8) {
                Image(systemName: "link")
                    .font(.system(size: 15, weight: .medium))
                Text(Display.opening(action.text ?? action.label ?? ""))
                    .font(.callout)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        case .key:
            HStack(spacing: 8) {
                Text(l10n.string("verb.press", table: .session))
                    .font(.callout)
                Text(action.keys ?? "")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.electric)
                    .padding(.horizontal, 10)
                    .frame(minWidth: 40, minHeight: 26)
                    .background(Capsule().fill(Theme.tray))
            }
        case .scroll:
            HStack(spacing: 8) {
                Image(systemName: action.direction == .up ? "arrow.up" : "arrow.down")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.electric)
                Text(scrollText)
                    .font(.callout)
            }
        case .type:
            HStack(spacing: 8) {
                Image(systemName: "text.bubble")
                    .font(.system(size: 15, weight: .medium))
                Text(l10n.format("step.type", table: .session, action.text ?? ""))
                    .font(.callout)
            }
        default:
            Text(action.label ?? "")
                .font(.callout)
        }
    }
}

struct LabelChipView: View {
    var text: String

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(PanelFill().clipShape(Capsule()))
            .overlay {
                Capsule().strokeBorder(Theme.hairline, lineWidth: 1)
            }
            .shadow(color: Theme.shadow.opacity(0.2), radius: 8, y: 3)
    }
}

// MARK: - Materials

/// An app/snapshot override for the system Reduce Transparency setting (the
/// system key path is read-only in the SDK, so the override rides beside it).
private struct ReduceTransparencyOverrideKey: EnvironmentKey {
    static let defaultValue = false
}

/// Snapshot mode: `ImageRenderer` has no window behind the view, so system
/// materials come out grey. The harness sets this and leaves the glass out,
/// over a desktop-like backdrop, so the PNGs look like the running app. The live app never sets it.
private struct SnapshotSurfaceKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var skyfallReduceTransparency: Bool {
        get { self[ReduceTransparencyOverrideKey.self] }
        set { self[ReduceTransparencyOverrideKey.self] = newValue }
    }

    var skyfallSnapshotSurface: Bool {
        get { self[SnapshotSurfaceKey.self] }
        set { self[SnapshotSurfaceKey.self] = newValue }
    }
}

/// System Settings › Accessibility › Display › Increase Contrast. SwiftUI
/// has no environment key for it, so the preference domain is read once per
/// process; under Increase Contrast the panels have a dark outline.
private enum Contrast {
    static let enabled: Bool = {
        guard let value = CFPreferencesCopyAppValue(
            "highContrastMode" as CFString,
            "com.apple.universalaccess" as CFString
        ) as? Int else { return false }
        return value != 0
    }()
}

/// The panel surface: white, or navy at night, with just enough glass behind it to belong to the
/// page, and a hairline of light. Solid white under Reduce Transparency; in
/// snapshot mode the same white without the glass, which ImageRenderer lacks.
private struct PanelSurface: View {
    var cornerRadius: CGFloat
    @Environment(\.accessibilityReduceTransparency) private var systemReduceTransparency
    @Environment(\.skyfallReduceTransparency) private var overrideReduceTransparency
    @Environment(\.skyfallSnapshotSurface) private var snapshotSurface

    private var reduceTransparency: Bool { systemReduceTransparency || overrideReduceTransparency }

    var body: some View {
        let shape = PanelShape(cornerRadius: cornerRadius)
        if reduceTransparency {
            shape.fill(Theme.surface).overlay { outline(shape) }
        } else if snapshotSurface {
            shape.fill(Theme.surface.opacity(Theme.surfaceOpacity)).overlay { outline(shape) }
        } else {
            shape.fill(Theme.surface.opacity(Theme.surfaceOpacity))
                .background { Color.clear.glassEffect(.regular, in: shape) }
                .overlay { outline(shape) }
                // Nothing of the glass outside the shape: the panel would cut it off.
                .clipShape(shape)
        }
    }

    private func outline(_ shape: PanelShape) -> some View {
        shape.strokeBorder(Contrast.enabled ? Theme.inkSoft : Theme.hairline.opacity(0.7), lineWidth: Contrast.enabled ? 1 : 0.5)
    }
}

/// Continuous corners, and a true pill once they meet: continuous ones leave a
/// small flat edge there.
struct PanelShape: InsettableShape {
    var cornerRadius: CGFloat
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let rect = rect.insetBy(dx: inset, dy: inset), half = min(rect.width, rect.height) / 2, radius = max(0, cornerRadius - inset)
        return radius >= half
            ? Path(roundedRect: rect, cornerRadius: max(0, half), style: .circular)
            : Path(roundedRect: rect, cornerRadius: radius, style: .continuous)
    }

    func inset(by amount: CGFloat) -> PanelShape {
        var shape = self
        shape.inset += amount
        return shape
    }
}

/// What lifts a surface off the screen. Drawn only around the shape: under the
/// glass it would show through. It reaches up to `margin` past its frame, and a
/// panel that ends sooner cuts it off into a faint rectangle.
struct PanelShadow: View {
    static let margin: CGFloat = 56

    var cornerRadius: CGFloat

    var body: some View {
        let shape = PanelShape(cornerRadius: cornerRadius)
        ZStack {
            shape.fill(Theme.shadow.opacity(0.2)).blur(radius: 18).offset(y: 9)
            shape.fill(Theme.shadow.opacity(0.12)).blur(radius: 2).offset(y: 0.5)
        }
        .mask {
            Rectangle()
                .padding(-Self.margin)
                .overlay { shape.blendMode(.destinationOut) }
                .compositingGroup()
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension View {
    /// White over glass, or solid white under Reduce Transparency.
    func panelSurface(cornerRadius: CGFloat) -> some View {
        background { PanelSurface(cornerRadius: cornerRadius) }
    }
}

/// The fill of small shapes: the card arrow, label chips, keys.
struct PanelFill: View {
    var body: some View { Rectangle().fill(Theme.surface) }
}
