import AVFoundation
import AppKit
import Foundation
import SkyfallCore
import SkyfallVoice

// ---------------------------------------------------------------------------
// RealSession — microphone + voice + the SkyfallCore cascade, as events
//
// A request arrives from the microphone (transcript final) or from the
// request field (typed). The request runs the cascade's stages itself, in
// the same order as `cascadeRun`, emitting an event at each stage boundary
// so the overlay shows the request's *actual* stages: Understand (request
// received) → Find target (rule / model / vision) → Preview action (the
// proposed click shown on screen). Stages that did not run never become
// steps. Nothing is injected in an app nobody allowed (see ActingPolicy).
// ---------------------------------------------------------------------------

/// The request to resume when the person chooses a control.
struct PendingChoice: Sendable {
    let label: String
    let request: String
    /// The steps already done when the question came up.
    let history: [String]
    /// A yes/no question proposes one control. For twins the answer names it.
    var proposed: Element?
}

private final class AgentBox: @unchecked Sendable {
    private let lock = NSLock()
    private var task: AgentTask?

    var value: AgentTask? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return task
        }
        set {
            lock.lock()
            defer { lock.unlock() }
            task = newValue
        }
    }

    func clear(_ ended: AgentTask) {
        lock.lock()
        defer { lock.unlock() }
        if task === ended { task = nil }
    }
}

final class ActiveRequest: @unchecked Sendable {
    let info: RequestInfo
    let cancelled = CancelFlag()
    private let lock = NSLock()

    // Confirmation.
    var pendingConfirm = false
    var confirmationIrreversible = false
    var confirmationGeneration = 0
    var confirmationTask: Task<Void, Never>?
    var hardwareProof: HardwareProof?
    /// When the click its own button reported was made. The event tap gets
    /// the same click separately, before or after.
    var reportedClickMs: Double?
    var approvedIndex: Int?
    /// The buttons one yes was given to for every document of the run.
    var agreedInRun: Set<String> = [], askedInRun: String?
    /// The step under way moves the person's own mouse.
    var usesMouse = false
    /// Where the person left the pointer, to put it back there after the
    /// step; nil once they moved it themselves.
    var mouseHome: CGPoint?
    /// How far the person moved the mouse during the step.
    var personMovedPt: CGFloat = 0
    var approvedBy: ActionLogEntry.Confirmation?
    /// When a click confirmed the plan, until something else is confirmed:
    /// its release and the hand leaving the button are not a takeover.
    var confirmedByClickAtMs: Double?
    var confirmClickHeld = false

    // Live plan.
    var plan: [PlannedAction] = []
    var planIndex = 0
    var target: TargetInfo?
    var decision: Decision?
    var expectedAppName: String?
    var expectedPid: Int32 = 0
    var actionCount = 0
    var currentTaskText: String
    var continuationText: String?
    /// The live loop re-reads the screen after a non-instant plan and decides
    /// the next step from the original request.
    var screenFollowUp = false
    /// Read once: on the screen it leads to, the same words may mean less.
    var fieldTask: FieldTask?
    var relay: RelayRun?
    /// Set once d1 steers, see `Pilot`.
    var pilot: PilotRun?
    /// The first part of what is still being said.
    var isEarly = false
    /// The person carries out the steps, see `Lesson`.
    var teaches = false
    /// What the person did since a step was shown to them.
    var lessonInput: [TapEvent]?
    var performedSummaries: [String] = []
    /// What the user clicked while the plan was paused, and in which process.
    var userClicks: [(name: String, pid: Int32)] = []
    /// The person clicked something during an agent's step. The agent hears
    /// that, and never what it was: it may be in an app the agent must not
    /// know of.
    var personClicked = false
    var lastActionSignature: String?
    var lastAction: PlannedAction?
    /// Whether the screen reacted to the last step; nil when not checked.
    var lastStepChanged: Bool?
    /// The planned step needs a confirmation the action alone does not show:
    /// the cascade flagged it, or the model wrote the text itself.
    var planNeedsConfirm = false
    var planIrreversible = false
    var paused = false
    var executing = false
    var executionGeneration = 0
    /// The app the pending confirmation asks permission for; nil when it
    /// confirms an action.
    var permissionApp: AppPermissionRequest?
    /// Apps allowed until this request ends (`AppPermissionRequest.key`).
    var allowedApps: Set<String> = []

    /// A preview-only request (the onboarding practice request) shows the
    /// proposed action and completes without executing it, whatever the acting policy.
    let previewOnly: Bool
    /// The question this request answers by choosing a control.
    let choice: PendingChoice?
    /// Where the mouse was when this was asked; nil when it does not matter.
    var pointer: CGPoint?
    /// The coding agent that asked for this; nil for the person's own.
    let agent: AgentTask?
    /// What is to be done: the request's text, or for an answer the request
    /// that led to the question.
    /// A follow-up with the words it leans on.
    var fullText: String?
    var goal: String { choice?.request ?? fullText ?? info.text }
    /// The history says who asked.
    var loggedText: String { agent.map { "\($0.client): \(info.text)" } ?? info.text }

    init(info: RequestInfo, previewOnly: Bool = false, choice: PendingChoice? = nil, agent: AgentTask? = nil) {
        self.info = info
        self.agent = agent
        self.previewOnly = previewOnly
        self.choice = choice
        self.currentTaskText = choice?.request ?? info.text
    }

    func withLock<T>(_ body: (ActiveRequest) -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body(self)
    }
}

final class CancelFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false

    func set() {
        lock.lock()
        value = true
        lock.unlock()
    }

    func clear() {
        lock.lock()
        value = false
        lock.unlock()
    }

    var isSet: Bool {
        lock.lock()
        defer { lock.unlock() }
        return value
    }
}

/// A decision prepared from a stable partial. It is only consumed after the
/// final transcript normalizes to the same text.
private struct SpeculativeResult: @unchecked Sendable {
    let target: TargetInfo
    let decision: Decision
    let timings: Timings
    /// The tree the decide ran against: a changed tree re-runs safety.
    let treeFingerprint: String
}

private struct SpeculativeJob: Sendable {
    let normalizedText: String
    let startedAt: Double
    let task: Task<SpeculativeResult?, Never>
    let decided: DecisionBox
    let answer: AnswerRelay
}

/// Holds the answer a speculation writes until its request exists: before the
/// final transcript nothing may be shown.
private final class AnswerRelay: @unchecked Sendable {
    private let lock = NSLock()
    private var latest: String?
    private var show: ReplyProgress?

    func receive(_ text: String) {
        lock.withLock {
            latest = text
            show?(text)
        }
    }

    /// Shows the text so far, then the rest as it comes. Under the lock, so
    /// that newer text never comes first.
    func start(_ show: @escaping ReplyProgress) {
        lock.withLock {
            self.show = show
            if let latest { show(latest) }
        }
    }
}

/// Lets one update through per interval; called from the model's thread.
private final class UpdatePacer: @unchecked Sendable {
    private let lock = NSLock()
    private var lastMs: Double?

    /// Nil to skip this update, else whether it is the first.
    func pass(at now: Double, every intervalMs: Double) -> Bool? {
        lock.withLock {
            if let lastMs, now - lastMs < intervalMs { return nil }
            defer { lastMs = now }
            return lastMs == nil
        }
    }
}

/// The speculative decision as soon as it exists, readable without waiting.
private final class DecisionBox: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Decision?

    var value: Decision? { lock.withLock { stored } }
    func set(_ decision: Decision) { lock.withLock { stored = decision } }
}

/// A held fragment (round 10b item 1): a final transcript with no request
/// phrase, kept for the join window while the rest of the utterance may
/// follow. Mutated only under the session lock.
private final class HeldFragment: @unchecked Sendable {
    let id: Int
    let text: String
    let heldAtMs: Double
    /// Speech resumed inside the window: the timer no longer releases.
    var speechResumed = false

    init(id: Int, text: String, heldAtMs: Double) {
        self.id = id
        self.text = text
        self.heldAtMs = heldAtMs
    }
}

/// A partial counts as a complete request when the instant-layer grammar
/// parses it, or it opens with a verb and carries an object (round 10).
func isCompleteRequest(_ text: String) -> Bool {
    if SkyfallCore.parseRequest(text) != nil { return true }
    let words = SkyfallCore.words(text)
    guard words.count >= 2 else { return false }
    return SkyfallCore.SELECTION_VERBS.contains(words[0])
        || SkyfallCore.OPERATION_VERBS.contains(words[0])
}

/// To show where something is is all of it: a next step would click it. So is
/// a shortcut: looking for more to do after "bigger" only ends in doubt.
private func isWhole(_ decision: Decision) -> Bool {
    switch decision.actions.first {
    case .point: decision.actions.count == 1
    // ⌘L with an address is a page, like an opened one: the page is all of it.
    case .press(let combo): decision.actions.count == 1 || combo.keys == "cmd+l"
    case .openURL: decision.actions.count == 1 && !decision.continues
    default: false
    }
}

/// The step-tracker title of one planned action.
/// "Export as PDF…" already ends in the dots a status line adds.
private func withoutDots(_ name: String) -> String {
    name.hasSuffix("\u{2026}") ? String(name.dropLast()) : name
}

private func stepTitle(_ action: PlannedAction) -> String {
    switch action {
    case .click(let element, _, _): return element.shownName
    case .clickPoint(_, _, let target): return target
    case .press(let combo): return combo.display
    case .type(let text, _): return "Type \"\(text)\""
    case .scroll(let direction, _, _): return "Scroll \(direction.rawValue)"
    case .drag: return "Draw"
    case .open(let app): return "Open \(app.name)"
    case .openURL(let url, _): return "Open \(url)"
    case .point(_, _, _, let target): return "Point at \(target)"
    case .highlight(let text, _, _, _, _): return "Highlight \(text)"
    case .annotate(_, let what): return what
    case .answer: return "Answer"
    case .decline: return "Decline"
    case .ask: return "Ask"
    }
}

/// Compact identity of a live action, used to stop a follow-up that would
/// repeat the step that just ran.
private func liveActionSignature(_ action: PlannedAction) -> String {
    switch action {
    case .click(let element, _, _): return "click:\(element.role):\(element.label)"
    case .clickPoint(let x, let y, let target):
        return "clickPoint:\(Int(x)),\(Int(y)):\(target)"
    case .press(let combo): return "press:\(combo.keys)"
    case .type(let text, _): return "type:\(text)"
    case .scroll(let direction, let amount, _):
        return "scroll:\(direction.rawValue):\(amount)"
    case .drag(let lines, let element): return "drag:\(element.label):\(lines)"
    case .open(let app): return "open:\(app.bundleId)"
    case .openURL(let url, let browser): return "openURL:\(url):\(browser?.bundleId ?? "")"
    case .point(_, let x, let y, let target): return "point:\(Int(x)),\(Int(y)):\(target)"
    case .highlight(let text, let x, let y, _, _): return "highlight:\(text):\(Int(x)),\(Int(y))"
    case .annotate(let marks, let what): return "annotate:\(what):\(marks.count)"
    case .answer(let text): return "answer:\(text)"
    case .decline(let reason): return "decline:\(reason)"
    case .ask(let question): return "ask:\(question)"
    }
}

/// Steps that are meant to be repeated once the screen has moved on: paging
/// and moving the selection. Anything else done twice may toggle back or
/// buy a second one.
private func isRepeatableStep(_ action: PlannedAction) -> Bool {
    switch action {
    case .scroll: return true
    case .press(let combo):
        return combo.modifiers.isEmpty && ["up", "down", "left", "right", "tab"].contains(combo.key)
    case .click(let element, _, _):
        return ["next", "continue", "next page", "previous", "previous page", "show more", "load more", "suivant", "suivante", "continuer", "page suivante", "précédent", "page précédente", "afficher plus", "voir plus", "charger plus"]
            .contains(element.label.lowercased())
    default: return false
    }
}

private func isScroll(_ action: PlannedAction) -> Bool {
    if case .scroll = action { return true }
    return false
}

/// A plain character key: several in a row ("2 + 2 =") need no settling.
private func isCharacterKey(_ action: PlannedAction?) -> Bool {
    if case .press(let combo)? = action { return combo.modifiers.isEmpty && combo.key.count == 1 }
    return false
}

/// One line of live-loop history for the next decide prompt.
func livePerformedSummary(_ action: PlannedAction) -> String {
    switch action {
    case .click(let element, _, _):
        return "click \(element.label)" + (element.context.map { " (\($0))" } ?? "") + switchNote(element)
    case .clickPoint(_, _, let target): return "click \(target)"
    case .press(let combo): return "press \(combo.display)"
    case .type(let text, let into):
        if let into { return "type \(isSecret(into) ? "a password" : "\"\(text)\"") into \(into.label)" }
        return "type \"\(text)\""
    case .scroll(let direction, let amount, _):
        return "scroll \(direction.rawValue) \(amount)"
    case .drag(let lines, _): return "draw \(lines.count) line\(lines.count == 1 ? "" : "s")"
    case .open(let app): return "open \(app.name)"
    case .openURL(let url, let browser):
        if let browser { return "open \(url) in \(browser.name)" }
        return "open \(url)"
    case .point(_, _, _, let target): return "point at \(target)"
    case .highlight(let text, _, _, _, _): return "highlight \(text)"
    case .annotate(_, let what): return "annotate \(what)"
    case .answer(let text): return "answer \(text)"
    case .decline(let reason): return "decline \(reason)"
    case .ask(let question): return "ask \(question)"
    }
}

/// The status line of one proposed action.
private func actionSummary(_ action: PlannedAction) -> String {
    switch action {
    case .click(let element, _, _): return "Proposed: \(element.shownName)"
    case .clickPoint(_, _, let target): return "Proposed: \(target)"
    case .press(let combo): return "Proposed: press \(combo.display)"
    case .type(let text, _): return "Proposed: type \"\(text)\""
    case .scroll(let direction, _, _): return "Proposed: scroll \(direction.rawValue)"
    case .drag: return "Proposed: draw"
    case .open(let app): return "Proposed: open \(app.name)"
    case .openURL(let url, _): return "Proposed: open \(url)"
    case .point(_, _, _, let target): return "Proposed: point at \(target)"
    case .highlight(let text, _, _, _, _): return "Proposed: highlight \(text)"
    case .annotate(_, let what): return what
    case .answer:
        // The card owns the answer. Its first line can be an entire paragraph.
        return "Answering…"
    case .decline(let reason): return "Declined: \(reason)"
    case .ask(let question): return question
    }
}

public final class RealSession: SessionDriver, @unchecked Sendable {
    public weak var session: SkyfallSession?

    // MARK: Injectables (tests, --real-check)

    /// A model to use instead of spawning the FFI backend (fake models in
    /// tests, the real one in production when nil).
    public var modelOverride: (any Model)?
    /// What the person wants every time; nil keeps none.
    public var standingOrders: StandingOrderStore?
    /// The yeses that are remembered; nil remembers none.
    public var habits: HabitStore?
    /// Nil: what is shown is forgotten when Nacre quits.
    public var shownStore: ShownStore?
    /// The requests made again on their day.
    public var routines: RoutineStore?
    /// How fast steps are carried out, read before each one.
    public var gesturePace: @Sendable () -> GesturePace = { .balanced }
    /// Test seams for what a relay reads and copies.
    public var pageTextOverride: String?
    public var selectionOverride: String?
    public var clipboardOverride: (@Sendable (String) -> Void)?
    /// How long a message window or a page may take to open.
    public var fieldWaitMs = 8_000.0
    /// A tree file to walk instead of the live AX tree (fixture trees).
    public var treeFileOverride: URL?
    /// Tests and the benchmark: the commands of an app's closed menus, and
    /// choosing one, instead of the live menus.
    public var menuCommandsProvider: ((pid_t) -> [Element])?
    public var menuChooser: ((Element) -> Bool)?
    /// Tests: pressing an element through Accessibility, and whether it is
    /// part of a web page, instead of asking the app.
    public var elementPresser: ((Element) -> Bool)?
    public var webAreaProvider: ((Element) -> Bool)?
    /// A screen image for the vision stage instead of a live capture.
    public var visionImageOverride: URL?
    /// Round 10 phase 3: the AXObserver-backed tree freshness cache.
    private let treeFreshness = TreeFreshness()
    /// Reuses the grounding of an unchanged screenshot.
    private let visionCache = VisionCache()
    /// One user of the model at a time: a cascade is several calls that share
    /// the engine's prepared sessions, so a background prefill or a
    /// speculative decide must not run in between.
    private let modelWork = NSLock()
    /// Front-app override for the instant layer (tests).
    public var frontAppOverride: FrontAppInfo?
    /// Confidence floor for the model stage, like `ActArgs.threshold`.
    public var threshold: Double = 0.5
    /// Optional extra confirmation for low-risk actions; high-risk actions are
    /// still confirmed by the cascade regardless of these preferences.
    public var confirmAppLaunches = false
    public var confirmRoutineActions = false
    /// Hands-free is the default; hold-to-talk listens only while ⌥Space is held.
    public var voiceSettings = VoiceSettings()
    private var holdToTalkPressed = false
    private var lastScrollMemory: (direction: Direction, amount: Int)?
    private var prefetchingTree = false
    /// The thumbnail provider: `TargetReader.thumbnail` in production, a test's
    /// image in tests. A provider set alongside the fixture-tree or front-app
    /// override still captures — the override is the test seam.
    public var thumbnailProvider: (@Sendable (Int32) async -> NSImage?)?

    // MARK: Live control injectables (round 12)

    /// The acting policy and the allowed apps (persisted).
    public let liveSettings: LiveSettings
    /// The local action log (Application Support/Skyfall).
    public let actionLog: ActionLog
    /// Pause-latency samples (event -> paused and released).
    public let pauseMetrics = LivePauseMetrics()
    /// Tests: injected event poster instead of real CGEvents.
    public var eventPosterOverride: InputPosting?
    /// Tests: injected event tap instead of the listen-only CGEventTap.
    public var eventTapOverride: EventTapInstalling?
    /// Tests: injected screen probe instead of the live AX tree.
    public var screenProbeOverride: LiveScreenProbe?
    /// Tests/app: the front app as (pid, name) for per-step verification.
    public var liveFrontAppProvider: (@Sendable () -> (pid: Int32, name: String)?)?
    /// Tests: deterministic app launching for `open` actions.
    public var liveAppOpener: (@Sendable (AppRef) async -> LiveOpenedApp)?
    /// Tests/bench: opens a URL instead of the user's browser. The app is the
    /// browser the request named, if any.
    public var liveURLOpener: (@Sendable (URL, AppRef?) -> Bool)?
    /// Tests/bench: the focused field of the injected screen.
    public var focusedFieldProvider: (@Sendable () -> FocusedField?)?
    /// Tests: whether macOS shows a password or permission prompt.
    public var systemPromptProvider: (@Sendable () -> Bool)?
    /// Tests: called right after one action posts, before settle waiting.
    public var liveEventPostedHook: (@Sendable (PlannedAction, Int, Int) -> Void)?
    /// App: called with the point whenever a click or vision-grounded click
    /// is about to be performed, so the UI can show a click ripple there.
    /// Invoked on the live loop's task — hop to the main actor in the UI.
    public var clickFeedback: ((CGPoint) -> Void)?
    /// Where the pointer is while it draws. Called off the main thread.
    public var dragFeedback: ((CGPoint) -> Void)?
    /// Returns when Skyfall's cursor shows at the start of a drawing: nothing
    /// is drawn by a pointer that looks like the person's own.
    public var dragCursorShown: (@Sendable (CGPoint) async -> Void)?
    /// Before a step of an agent: the app's own text field gives the keyboard
    /// back. Later it would get in the way of the step, or get its keys.
    public var willStartAgentStep: (@Sendable () async -> Void)?
    /// Tests: fixed target chip instead of reading the frontmost app.
    public var targetOverride: TargetInfo?
    /// Tests: the request before this one, instead of the recorded decision.
    /// The app that covers a point, and its process (tests).
    public var coveringAppProvider: (@Sendable (CGPoint) -> (name: String, pid: Int32)?)?
    /// The control on top of the one to draw in, and its process (tests).
    public var controlOverProvider: (@Sendable (CGPoint) -> (name: String, pid: Int32)?)?
    /// The control the user clicked, and its process (tests).
    public var clickedControlProvider: (@Sendable (CGPoint) -> (name: String, pid: Int32)?)?
    /// Whether "this" may mean the control under the mouse.
    public var pointing: PointingSettings {
        get { withLock { pointingValue } }
        set { withLock { pointingValue = newValue } }
    }
    /// After "Hey Skyfall" alone, how long the request may take to begin.
    public var wakeWindowMs: Double = 8000
    /// Finds the control under the mouse, and says where the mouse is (tests).
    public var pointedControlProvider: (@Sendable (CGPoint) -> PointedControl?)?
    public var pointerProvider: (@Sendable () -> CGPoint?)?
    public var previousRequestOverride: FollowUpContext?
    /// Tests: a scripted decision for a continuation request ("add 2 and 2").
    public var followUpDecisionProvider: (@Sendable (String) async -> Decision?)?
    /// Tests: a scripted decision after a live step, given the original goal
    /// and the actions already performed.
    public var screenFollowUpProvider: (@Sendable (String, [String]) async -> LiveNextStep)?
    /// Confirmation auto-cancel timeout (15 s in production).
    public var confirmationTimeoutMs: Double = 15_000
    /// A whole form is to be read before the first one of several is sent.
    public var runTimeoutMs: Double = 120_000
    /// The question about an app is new to the reader: it waits longer.
    public var permissionTimeoutMs: Double = 60_000
    /// How long any question about an agent's request waits.
    public var agentTimeoutMs: Double = 180_000
    /// An agent that gave the mouse back goes on when it was left alone for
    /// this long.
    public var agentMouseIdleMs: Double = 1500
    /// An agent's step takes the mouse only after it was left alone for this
    /// long. While the person goes on using it, the step waits, and after
    /// `agentMouseWaitMs` the card says so.
    public var agentMouseFreeMs: Double = 400
    public var agentMouseWaitMs: Double = 10_000
    /// Where the person left the pointer (tests); nil: ask macOS.
    var mouseHomeProvider: (@Sendable () -> CGPoint?)?
    private var lastPersonInputMs: Double = 0
    /// Tests: the bundle identifier of the app a step acts in.
    public var appIdentifierProvider: (@Sendable (_ pid: Int32) -> String?)?
    /// How recent a hardware event must be to confirm (500 ms).
    public var hardwareProofWindowMs: Double = 500
    /// Wait for an AX notification after each step (1.5 s at most).
    public var settleTimeoutMs: Double = 1500
    /// The least time between two updates of an answer being written.
    public var answerUpdateMs: Double = 50
    /// Settle poll granularity.
    public var settlePollMs: Double = 8
    /// The screen has settled once notifications pause for this long...
    public var settleQuietMs: Double = 80
    /// ...or this long after the first one, for apps that never go quiet.
    public var settleNoisyMs: Double = 600
    /// How long a page that reports itself loading may extend the wait.
    public var pageLoadTimeoutMs: Double = 2500
    /// The same for a coding agent, which reads the screen right after: it
    /// would take the old page for the new one.
    public var agentPageLoadTimeoutMs: Double = 8000
    /// How long `look` waits for a page that is still loading.
    public var agentLookLoadTimeoutMs: Double = 4000
    /// How long after a step a browser may take to begin loading.
    public var pageLoadStartMs: Double = 300
    /// How long a step waits for its target (or its app) to appear.
    public var targetWaitMs: Double = 500

    /// Where the models live: the bundle's `models/` or the repo's (round 9).
    private let modelsRoot: URL
    private let ownPid = Int32(ProcessInfo.processInfo.processIdentifier)
    private let vadDebugEnabled = ProcessInfo.processInfo.environment["SKYFALL_VAD_DEBUG"] != nil

    private func vadDebugLog(_ message: String) {
        guard vadDebugEnabled else { return }
        FileHandle.standardError.write(
            "[\(String(format: "%.1f", uptimeMs()))] \(message)\n".data(using: .utf8)!
        )
    }

    private let lock = NSLock()
    private var mic: MicSource?
    /// The @MainActor voice session (Parakeet or Apple). Loaded lazily.
    private var voiceSession: UnifiedVoiceSession?
    private var voiceFeeder: VoiceAudioFeeder?
    private var micEnabled: Bool
    private var micStarting = false
    private var request: ActiveRequest?
    /// Typed while another request ran; starts as soon as that one has ended.
    private var nextRequest: String?
    private var replyEcho = ReplyEcho()
    /// Whether the microphone can hear the replies (tests say so themselves).
    var playsAloud: () -> Bool = AudioOutputs.playAloud
    /// Until then speech needs no wake phrase.
    private var awakeUntilMs: Double = 0
    private var questionAskedMs: Double = 0
    /// The coding agent whose request is running. Has a lock of its own:
    /// `send` is also called with `lock` held.
    private let agentBox = AgentBox()
    /// What is known of each connected agent.
    let agentMemories = AgentMemories()
    private var pointingValue = PointingSettings()
    private var pointerTrail = PointerTrail()
    /// The mouse at the end of the last thing said, until a request takes it.
    private var spokenPointer: (point: CGPoint, atMs: Double)?
    /// When the voice detector last noticed someone starting to speak.
    private var speechBeganMs: Double?
    private let takeoverQueue = DispatchQueue(label: "skyfall.takeover")
    /// The person types over a running request: no step may post input, which
    /// would land in the text field.
    private var heldForTyping = false
    /// An Esc in the text field reaches the session twice, in either order: from
    /// the field and from the event tap. When only one has come, it is here.
    private var fieldEscapeMs: Double?
    private var tapEscapeMs: Double?
    private static let escapePairMs: Double = 500
    /// No step posts input before this: the app in front is only just getting
    /// the keyboard back from the text field.
    private var keyboardBackAtMs: Double = 0
    private var recentResponseTimesMs: [Double] = []
    private var policyValue: ActingPolicy
    private var liveInputStorage: LiveInputController?
    private var liveTap: EventTapInstalling?
    private var tapInstalled = false
    /// Anchor for takeover movement detection: the physical cursor position
    /// whenever no plan is executing. Tiny trackpad drift must not pause a
    /// plan; only deliberate movement past the threshold counts.
    private var takeoverAnchor: CGPoint?
    private var undoState: (offer: UndoOffer, appName: String?, requestText: String)?
    private lazy var screenWords = ScreenWords(
        mayRead: { [weak self] in self?.mayReadScreenWords() ?? false },
        read: { [weak self] in await self?.readScreenWords() },
        changed: { [weak self] in self?.sendScreenWords() }
    )
    private lazy var defaultScreenProbe = TreeFreshnessProbe(treeFreshness)

    /// End-to-end time from request submission to the proposed action.
    public var performanceSummary: (lastMs: Double?, medianMs: Double?) {
        withLock {
            guard let last = recentResponseTimesMs.last else { return (nil, nil) }
            let sorted = recentResponseTimesMs.sorted()
            let middle = sorted.count / 2
            let median = sorted.count.isMultiple(of: 2)
                ? (sorted[middle - 1] + sorted[middle]) / 2
                : sorted[middle]
            return (last, median)
        }
    }

    // Voice plumbing (audio thread in, serial queue out).
    private var pendingSpeech = [Float]()
    private var lastPartialMs: Double = 0
    /// The last time the VAD was inside speech: partials keep running for
    /// the endpoint's silence threshold plus one cadence tick after it, so
    /// the stabilizing partials (the text stops changing in the tail) still
    /// land. Idle listening - no recent speech - decodes nothing.
    private var lastSpeakingMs: Double = 0
    /// Speech has been buffered since the last endpoint: the trim that keeps
    /// idle listening bounded must not eat the earlier words of a paused
    /// utterance, so it only runs with no speech buffered.
    private var speechBuffered = false
    private var lastLevelMs: Double = 0
    private var lastLevel: Double = 0
    private var partialGeneration = 0
    /// Absolute input samples since the current VAD was created/reset.
    private var audioSamplesProcessed = 0
    private var lastPartialText: String?
    private var samePartialCount = 0
    private var earlyEndpointTriggered = false
    private var speculativeJob: SpeculativeJob?
    private var earlyClause: String?
    private var earlyStep: String?
    private var earlyOpening: Task<Void, Never>?
    private var earlyOpened: String?
    /// The first order of a request, carried out before its last word.
    private var earlyDone: String?
    /// A plan that was shown, and the one the person said yes to.
    private var offeredProject: (goal: String, project: Project)?
    /// The routine whose hour has come: first to be asked about, then the one
    /// a yes starts.
    private var dueRoutine: Routine?
    private var offeredRoutine: (routine: Routine, question: String)?
    /// Looking on while the person shows a task; what was shown last, with the
    /// documents that are left. See Shown.swift.
    private var shownWatch: ShownWatch?
    private var lastShown: (shown: Shown, left: [URL])?
    /// The table it was shown with, or last done for.
    private var lastTable: [[String]]?
    private var offeredShown: String?
    /// What a yes to the pending question teaches.
    private var pendingHabit: Habit?
    /// Learnt or used a moment ago: "non, pas ça" forgets it.
    private var lastHabit: (habit: Habit, atMs: Double)?
    private var agreedProject: (goal: String, project: Project)?
    /// The same for the files of a folder, or one file that may be the right one.
    private var offeredTidy: (request: String, question: String, plan: Tidy)?
    private var agreedTidy: (request: String, plan: Tidy)?
    /// What the last step did, said in place of "Done": "3 mots corrigés".
    private var doneNote: String?
    /// For a page with a button for each thing: since when it is looked at for
    /// this line, what it had before the search and a moment ago; and what the
    /// page looked like when the last button was pressed. See ShownEach.swift.
    private var sought: (mark: String?, since: Double, before: [String], last: [String]?)?
    private var pressedOn: (names: Set<String>, since: Double)?
    /// The things that were not found, out of how many, and the rest of the note.
    private var soughtNone: [String] = []
    private var toDo = 0
    private var afterDone = ""
    /// It names what is left to the person: an answer to read, not a line that goes away.
    private var doneNoteStays = false
    /// What is missing for some documents is asked after it.
    private var doneAsks = false
    /// The shown task and the document it is being done for, until that one is finished.
    private var underWay: (shown: String, mark: String, request: ObjectIdentifier?)?
    /// The documents that lack one value, each to be asked about in turn, and
    /// the question that is open.
    private var gaps: [Shown.Gap] = []
    /// The document that is being attached, for a task shown by hand.
    private var toGive: URL?
    /// The documents a site did not take, left to the person.
    private var refused: Set<String> = []
    /// What the page said before the first document, and before the one of
    /// `linesMark`: what is new after that is what the site answers.
    private var linesFirst: Set<String>?, linesBefore: Set<String>?, linesMark: String?
    /// The document that seemed to go through just before: a site may still say no.
    private var justTaken: (paper: String, mark: String, values: [String], before: Set<String>)?
    /// What the fields held as they were last sent, and for which document.
    private var lastHeld: (fields: [String], values: [String])?, paperUnderWay: String?
    /// The step whose control is not there, and since when.
    private var lostSince: (step: Shown.Step, ms: Double)?
    private static let refusedNote = "refused by the site"
    private static func lines(_ page: String) -> [String] { page.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) } }
    private var askedGap: (gap: Shown.Gap, question: String)?
    /// What to say once this table is open.
    /// `stays`: it says what was found, and is there until it was read.
    private var tableNote: (url: String, note: String, stays: Bool)?
    private var lessonStepMsValue: Double = 90_000
    /// A held fragment (round 10b item 1): a final with no request phrase,
    /// kept for the join window while the rest of the utterance may follow.
    private var heldFragment: HeldFragment?
    private var heldFragmentSeq = 0
    /// Round 11b item 7: the audio feed ended (endOfAudio). A fragment held
    /// from here on can never be joined - no later segment can arrive - so
    /// it goes through at once instead of waiting out the join window.
    private var audioEnded = false
    /// The question of a pending yes/no `ask`: the next yes/no final is its
    /// answer, not a new request.
    private var pendingAsk: String?
    /// Only an explicit yes accepts the proposed control.
    private var pendingProposal: PendingChoice?
    /// Set when the pending ask is about controls with the same name.
    private var pendingChoice: PendingChoice?
    /// The target chip last sent: a thumbnail capture that lands late must not
    /// overwrite a newer chip for a different target.
    private var currentTarget: TargetInfo?
    /// The partial cadence in ms; the stable-partial speculation (round 10)
    /// needs a 250 ms cadence, the round-6 design used 1 s.
    public var partialIntervalMs: Double = 1000
    /// A partial decode still running: a new partial is dropped while it does.
    private var partialDecoding = false
    /// VAD silence threshold in ms: 300 is round 6's recommendation; the
    /// early-endpoint measurement runs 200.
    public var vadSilenceMs: Double = 300
    /// Round 10 phase 2: close the segment early on a stable complete
    /// partial (the endpoint fires on text stability, not VAD silence).
    public var earlyEndpoint: Bool = false
    /// Round 10 phase 2: run a speculative decide from the stable partial
    /// while the utterance is still open.
    public var speculativeDecide: Bool = false

    /// Round 10b item 1: the join window in ms - a held fragment waits this
    /// long for the rest of the utterance before it goes through alone.
    public var joinWindowMs: Double = 700
    /// A held fragment never outlives this, even when speech resumed inside
    /// its window (a cough, a dropped or empty decode): it is dropped, not
    /// glued onto an unrelated later utterance.
    public var maxHoldMs: Double = 8000

    // Round 10: the per-utterance stage timeline.
    var timeline: UtteranceTimeline?
    private var completedTimelines: [UtteranceRecord] = []

    /// The speech engine this session transcribes with.
    public let voiceEngineKind: VoiceEngineKind

    public init(
        micEnabled: Bool = true, modelsRoot: URL? = nil,
        liveSettings: LiveSettings = LiveSettings(),
        actionLog: ActionLog = .shared,
        voiceEngine: VoiceEngineKind? = nil
    ) {
        self.micEnabled = micEnabled
        self.modelsRoot = modelsRoot ?? SkyfallCore.modelRoot()
        self.liveSettings = liveSettings
        self.actionLog = actionLog
        self.policyValue = liveSettings.policy
        self.voiceEngineKind = voiceEngine ?? VoiceSettings().engine
        // Made here: it is used from several threads, and lazy is not safe there.
        _ = screenWords
    }

    /// What this session does with an action it found.
    public var actingPolicy: ActingPolicy { withLock { policyValue } }

    /// True when an action may be performed, if need be after asking.
    private var canAct: Bool { actingPolicy != .showOnly }

    /// False when the person turned every confirmation off.
    /// That choice was made for the person's own requests, not for an agent's.
    private func confirms(_ active: ActiveRequest) -> Bool { !active.withLock({ $0.teaches }) && actingPolicy != .neverAsk || active.agent != nil }

    private func send(_ event: SessionEvent) {
        if case .inputLevel = event {} else { agentBox.value?.note(event) }
        session?.send(event)
    }

    /// Lock-guarded access to the mutable state. NSLock's lock/unlock are
    /// unavailable directly from async contexts (region isolation), so every
    /// critical section goes through this synchronous helper.
    private func withLock<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }

    // MARK: SessionDriver

    public func start() async {
        KeyboardLayout.shared.startObserving()
        // Asking installs the tap when there is something to ask about: a
        // new user has not granted anything yet.
        if actingPolicy.actsEverywhere, !configureLiveTap() {
            refuseAlways()
        } else {
            send(.actingPolicy(actingPolicy))
        }
        if micEnabled {
            await startMic()
        } else {
            send(.state(.micMuted))
        }
    }

    /// Stop and mark the owner together, even if only its audio is left.
    private func requestStopLocked() -> ActiveRequest? {
        send(.replyStopRequested)
        request?.cancelled.set()
        return request
    }

    public func cancelCurrentRequest() {
        let running = withLock { () -> ActiveRequest? in
            nextRequest = nil
            return requestStopLocked()
        }
        if let running { stop(running) }
    }

    public func setActingPolicy(_ policy: ActingPolicy) {
        let stopping = withLock {
            policyValue = policy
            liveSettings.policy = policy
            return policy == .showOnly ? requestStopLocked() : nil
        }
        switch policy {
        case .always, .neverAsk:
            if configureLiveTap() {
                send(.actingPolicy(policy))
            } else {
                refuseAlways()
            }
        case .ask:
            send(.actingPolicy(.ask))
        case .showOnly:
            if let tap = withLock({ () -> EventTapInstalling? in
                let tap = liveTap
                tapInstalled = false
                return tap
            }) {
                tap.stop()
            }
            let released = withLock { liveInputStorage?.releaseAllHeld() }?.count ?? 0
            if released > 0 { vadDebugLog("show only: released \(released) held input(s)") }
            if let active = stopping {
                active.withLock {
                    $0.executionGeneration += 1
                    $0.executing = false
                    $0.paused = false
                    $0.pendingConfirm = false
                    $0.confirmationTask?.cancel()
                    $0.confirmationTask = nil
                }
                finish(active, .cancelled)
            }
            // A waiting or paused plan skipped the pipeline's seal: seal now
            // so the next request does not reuse this utterance's timeline.
            withLock {
                undoState = nil
                sealTimelineLocked(reason: "show-only", force: true)
            }
            send(.actingPolicy(.showOnly))
            send(.undoOffer(nil))
        }
    }

    /// Global stop: cancels any in-flight request (including during model
    /// inference), releases held inputs, and ends the plan at once.
    public func globalStop() {
        cancelCurrentRequest()
        // Also with no request: nothing stays held down.
        if canAct { _ = withLock { liveInputStorage?.releaseAllHeld() } }
    }

    private func stop(_ active: ActiveRequest) {
        guard canAct else {
            vadDebugLog("cancel: \(active.info.id.prefix(8)) \(active.info.text.prefix(30))")
            withLock {
                if request === active { send(.state(.stopping)) }
            }
            return
        }
        let released = withLock { liveInputStorage?.releaseAllHeld() }?.count ?? 0
        active.withLock {
            $0.executionGeneration += 1
            $0.executing = false
            $0.pendingConfirm = false
            $0.paused = false
            $0.confirmationTask?.cancel()
            $0.confirmationTask = nil
        }
        let message = released > 0 ? "Stopped — released \(released) held input(s)" : "Stopped"
        actionLog.record(ActionLogEntry(
            request: active.loggedText, action: "Stop", target: nil,
            app: active.withLock { $0.expectedAppName },
            result: released > 0 ? "stopped (released \(released) held input)" : "stopped"
        ))
        withLock {
            if request === active { send(.statusText(message)) }
        }
        finish(active, .cancelled, seal: "global-stop")
    }

    public func setVoiceActivation(_ activation: VoiceActivation) {
        voiceSettings.activation = activation
        withLock { holdToTalkPressed = false }
        send(.holdingToTalk(false))
        if activation == .holdToTalk {
            send(.statusText("Hold ⌥Space to talk"))
        }
        stayAwake(forMs: 0)
    }

    // MARK: Wake phrase

    /// What of `text` is meant for Skyfall; nil for talk in the room. Without
    /// the phrase that is a call to stop, the answer to an open question, the
    /// rest of a sentence, and what follows shortly after the phrase.
    private func addressed(_ text: String) -> String? {
        guard voiceSettings.activation == .wakePhrase else { return text }
        if let rest = afterWakePhrase(text, nameAlone: voiceSettings.wakesOnNameAlone) { return rest }
        let now = uptimeMs()
        let (awake, joining, active, asked, choosing) = withLock {
            // It counts when they began: a long request may outlast the time.
            (min(speechBeganMs ?? now, now) < awakeUntilMs, heldFragment != nil, request,
             pendingAsk != nil && now - questionAskedMs < 30_000, pendingChoice != nil)
        }
        if awake || joining { return text }
        // Also with nothing running: a reply may be read aloud.
        if RequestGate.isStop(text) { return text }
        let confirming = active?.withLock { $0.pendingConfirm } ?? false
        if confirming || asked {
            // Only a no: "no, open the window" said in the room must not
            // start something else.
            if RequestGate.isNegative(text) { return RequestGate.tokens(text).count <= 4 ? "No." : nil }
            if RequestGate.isAnswer(text) || RequestGate.isGoAhead(text) { return text }
        }
        return asked && choosing && namesChoice(text) ? text : nil
    }

    /// Listen without the phrase for a while; 0 ends that.
    private func stayAwake(forMs duration: Double) {
        let until = duration > 0 ? uptimeMs() + duration : 0
        withLock { awakeUntilMs = until }
        send(.awaitsPhrase(voiceSettings.activation == .wakePhrase && duration <= 0))
        guard duration > 0 else { return }
        screenWords.refresh()
        Task.detached { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(duration * 1_000_000))
            guard let self, withLock({ self.awakeUntilMs }) == until else { return }
            stayAwake(forMs: 0)
        }
    }

    /// The voice reads `text` aloud from now on.
    public func replyStarted(_ text: String) {
        let aloud = playsAloud()
        withLock { replyEcho.started(text, atMs: uptimeMs(), aloud: aloud) }
    }

    public func replyEnded() {
        withLock { replyEcho.ended(atMs: uptimeMs()) }
    }

    /// `VoiceSettings.cancelsEcho` changed: the microphone has to start again,
    /// with or without taking the Mac's own sound out.
    public func echoCancellationChanged() { inputDeviceChanged() }

    public func setHoldToTalkPressed(_ pressed: Bool) {
        guard voiceSettings.holdToTalk else { return }
        let changed = withLock { () -> Bool in
            let was = holdToTalkPressed
            holdToTalkPressed = pressed
            return was != pressed
        }
        guard changed else { return }
        send(.holdingToTalk(pressed))
        if pressed {
            send(.statusText("Listening…"))
            prefetchTree()
        } else {
            flushHoldToTalk()
        }
    }

    public func setMicEnabled(_ enabled: Bool) {
        setMicEnabled(enabled, keepingQuestion: false)
    }

    /// Off while a request is typed. A question Skyfall asked stays open: the
    /// typed text may be its answer.
    public func muteForTyping() {
        setMicEnabled(false, keepingQuestion: true)
    }

    /// While the person types over a running request its steps wait: the text
    /// field has the keyboard. A plan that was about to act pauses, and goes
    /// on with Resume.
    public func holdForTyping(_ held: Bool) {
        // Before looking at the plan: one that starts now sees it instead.
        withLock { heldForTyping = held }
        if held, let active = withLock({ request }) {
            pause(active, reason: "you are typing")
        }
    }

    /// Esc closed the text field. The event tap reports the same key press, and
    /// may do so only after the field is gone: that one must not stop the request.
    public func typingEndedByEscape() {
        let now = LiveClock.nowMs()
        withLock {
            let tapCameFirst = tapEscapeMs.map { now - $0 < Self.escapePairMs } ?? false
            tapEscapeMs = nil
            fieldEscapeMs = tapCameFirst ? nil : now
        }
    }

    /// Whether this Esc from the tap was meant for the text field.
    private func isFieldEscape() -> Bool {
        let now = LiveClock.nowMs()
        return withLock {
            if let closed = fieldEscapeMs {
                fieldEscapeMs = nil
                if now - closed < Self.escapePairMs { return true }
            }
            if heldForTyping { tapEscapeMs = now }
            return heldForTyping
        }
    }

    /// The text field gave the keyboard back. The app in front has it only a
    /// moment later, and a keystroke posted before that would be lost.
    public func keyboardReturns(withinMs delay: Double = 150) {
        withLock { keyboardBackAtMs = LiveClock.nowMs() + delay }
    }

    private func waitForKeyboard() async {
        while true {
            let left = withLock { keyboardBackAtMs } - LiveClock.nowMs()
            guard left > 0 else { return }
            try? await Task.sleep(nanoseconds: UInt64(left * 1_000_000))
        }
    }

    /// The card with the question was closed: a later "yes" answers nothing.
    public func dismissQuestion() {
        withLock { clearQuestionLocked() }
    }

    private func setMicEnabled(_ enabled: Bool, keepingQuestion: Bool) {
        withLock { micEnabled = enabled }
        if enabled {
            Task { await startMic() }
        } else {
            let stopped = withLock { () -> MicSource? in
                let mic = self.mic
                self.mic = nil
                return mic
            }
            stopped?.stop()
            Task { await self.resetVoiceSession() }
            withLock {
                pendingSpeech.removeAll()
                partialDecoding = false
                timeline = nil
                audioSamplesProcessed = 0
                lastPartialText = nil
                samePartialCount = 0
                earlyEndpointTriggered = false
                speculativeJob?.task.cancel()
                speculativeJob = nil
                heldFragment = nil
                if !keepingQuestion { clearQuestionLocked() }
            }
            send(.inputLevel(0))
            // A running request keeps its state, and with it the spinner, the
            // Stop button and what the status line says. Its end reports this.
            if withLock({ request == nil }) { send(.state(.micMuted)) }
        }
    }

    /// Another microphone was chosen in Settings: listen to that one. With the
    /// microphone off there is nothing to do; turning it on reads the choice.
    public func inputDeviceChanged() {
        let old = withLock { () -> MicSource? in
            let mic = self.mic
            self.mic = nil
            return mic
        }
        guard let old else { return }
        old.stop()
        Task { await startMic() }
    }

    @discardableResult
    public func confirmPendingRequest() -> Bool {
        guard let active = withLock({ request }), active.withLock({ $0.pendingConfirm }) else {
            return false
        }
        guard hasHardwareProof(active) else { return false }
        return accept(active, byClick: true)
    }

    /// Answer "Let Skyfall click and type in …?". Allowing takes the same
    /// proof as a risky action: software must not grant itself an app.
    @discardableResult
    public func answerPermission(_ answer: PermissionAnswer) -> Bool {
        guard let active = withLock({ request }),
            let app = active.withLock({ $0.pendingConfirm ? $0.permissionApp : nil })
        else { return false }
        if case .showOnly = answer {
            active.withLock {
                $0.pendingConfirm = false
                $0.permissionApp = nil
                $0.confirmationGeneration += 1
                $0.executionGeneration += 1
            }
            finish(active, .completed, seal: "shown-only", events: [.replyStopRequested, .shownOnly])
            return true
        }
        guard hasHardwareProof(active) else { return false }
        if case .always = answer, let bundleId = app.bundleId {
            liveSettings.allowApp(bundleId: bundleId, name: app.name)
        }
        return accept(active, byClick: true)
    }

    /// A click on Confirm or Allow, from the button itself. The tap sees the
    /// same click on its own path: when the main thread is busy that comes
    /// after the button, or too late, and a real click was refused.
    public func reportConfirmingClick(_ event: TapEvent) {
        guard LiveConfirmationGate.isHardwareConfirmEvent(event),
            let active = withLock({ request })
        else { return }
        active.withLock {
            guard $0.pendingConfirm else { return }
            $0.reportedClickMs = event.timestampMs
            $0.hardwareProof = HardwareProof(
                type: event.type, timestampMs: LiveClock.nowMs(), location: event.location
            )
        }
    }

    /// A program clicked Confirm or Allow. A mouse utility or a remote
    /// desktop can be the reason, so say what is wrong.
    public func reportRefusedClick() {
        guard let active = withLock({ request }), active.withLock({ $0.pendingConfirm }) else { return }
        send(.statusText("That click came from a program. Use the mouse or trackpad itself."))
    }

    private func hasHardwareProof(_ active: ActiveRequest) -> Bool {
        let proof = active.withLock { $0.hardwareProof }
        guard let proof, LiveClock.nowMs() - proof.timestampMs <= hardwareProofWindowMs else {
            send(.statusText("Confirmation needs a physical click or key press"))
            send(.error("Confirmation refused: hardware input required"))
            return false
        }
        return true
    }

    /// The pending confirmation was accepted. A yes for an app allows its
    /// routine steps; it never stands in for confirming a risky one.
    private func accept(_ active: ActiveRequest, byClick: Bool) -> Bool {
        active.withLock {
            $0.pendingConfirm = false
            $0.confirmationTask?.cancel()
            $0.confirmationTask = nil
            if let app = $0.permissionApp {
                $0.allowedApps.insert(app.key)
                if app.bundleId != nil { $0.agent?.memory.allow(app.key) }
                $0.permissionApp = nil
            } else {
                $0.approvedIndex = $0.planIndex
                $0.approvedBy = byClick ? .click : .yes
                if let key = $0.askedInRun { $0.agreedInRun.insert(key) }
                $0.askedInRun = nil
            }
            $0.confirmationGeneration += 1
            if byClick {
                $0.hardwareProof = nil
                $0.confirmedByClickAtMs = LiveClock.nowMs()
                $0.confirmClickHeld = true
            }
        }
        send(.confirmResolved)
        return startOrResumeConfirmed(active)
    }

    #if DEBUG
    /// The click on "Confirmer", for a trial with nobody at the Mac. The
    /// installed app is a release build and has no such thing.
    public func agreeInTrial() {
        reportConfirmingClick(TapEvent(type: .leftMouseDown))
        _ = confirmPendingRequest()
    }
    #endif

    @discardableResult
    public func confirmPendingRequestByVoice() -> Bool {
        guard let active = withLock({ request }), active.withLock({ $0.pendingConfirm }) else {
            return false
        }
        // An agent could have the Mac say yes.
        if active.agent != nil {
            send(.statusText("A coding agent asked for this. Click the button to allow it."))
            return false
        }
        let irreversible = active.withLock { $0.confirmationIrreversible }
        if irreversible {
            send(.statusText("Irreversible actions need a click or key press"))
            return false
        }
        return accept(active, byClick: false)
    }

    /// Resume a paused live plan. Only an explicit call does this.
    public func resumeLiveRequest() {
        guard canAct, let active = withLock({ request }) else { return }
        let canResume: Int? = active.withLock {
            guard $0.paused, !$0.pendingConfirm, !$0.cancelled.isSet else { return nil }
            $0.paused = false
            $0.executing = true
            $0.executionGeneration += 1
            return $0.executionGeneration
        }
        guard let generation = canResume else { return }
        adoptUserSteps(active)
        send(.livePaused(nil))
        send(.state(.acting))
        send(.statusText("Resumed"))
        Task.detached(priority: .userInitiated) { [weak self] in
            guard let self else { return }
            let outcome = await self.executeLivePlan(active, generation: generation)
            await self.handleLiveOutcome(outcome, active: active)
        }
    }

    /// Undo the latest live action where the platform allows it.
    @discardableResult
    public func undoLastAction() -> Bool {
        guard canAct else { return false }
        guard let state = withLock({ undoState }) else { return false }
        // The undo shortcut goes to the frontmost app: it must be the app the
        // action happened in, or ⌘Z would undo something else.
        if let expected = state.appName {
            let front = frontAppOverride?.name ?? NSWorkspace.shared.frontmostApplication?.localizedName
            guard front == expected else {
                send(.statusText("Switch back to \(expected) to undo"))
                return false
            }
        }
        // It may have been blocked since.
        let front = NSWorkspace.shared.frontmostApplication
        let frontId = bundleIdentifier(pid: front?.processIdentifier ?? 0)
        let frontName = state.appName ?? front?.localizedName ?? "this app"
        if liveSettings.isBlocked(bundleId: frontId, name: frontName) {
            send(.statusText(Self.blockedMessage(frontName)))
            return false
        }
        let combo: KeyCombo
        let label: String
        switch state.offer.kind {
        case .typing:
            guard let c = KeyCombo(machine: "cmd+z") else { return false }
            combo = c
            label = "Undo typing"
        case .reopenTab:
            guard let c = KeyCombo(machine: "cmd+shift+t") else { return false }
            combo = c
            label = "Reopen tab"
        case .putBack:
            guard let c = KeyCombo(machine: "cmd+z") else { return false }
            combo = c
            label = "Put Back"
        }
        liveInput().press(combo)
        actionLog.record(ActionLogEntry(
            request: state.requestText,
            action: "undo: \(label) (\(state.offer.shortcut ?? combo.display))",
            target: state.offer.label, app: state.appName, result: "undone"
        ))
        withLock { undoState = nil }
        send(.undoOffer(nil))
        send(.statusText("\(label) — \(state.offer.shortcut ?? combo.display)"))
        return true
    }

    // MARK: Microphone

    private func startMic() async {
        let proceed = withLock { () -> Bool in
            if !micEnabled || micStarting || mic != nil { return false }
            micStarting = true
            audioEnded = false
            return true
        }
        guard proceed else { return }

        let status = AVCaptureDevice.authorizationStatus(for: .audio)
        switch status {
        case .authorized:
            await beginListening()
        case .notDetermined:
            // Ask in the background: a prompt nobody answers (headless run)
            // must not block session start; the mic stays muted until it is.
            withLock { micStarting = false }
            Task.detached(priority: .userInitiated) { [weak self] in
                guard let self else { return }
                let granted = await AVCaptureDevice.requestAccess(for: .audio)
                if granted { await self.startMic() }
            }
            send(.state(.micMuted))
        default:
            // Denied or restricted: the waveform shows a muted state.
            withLock { micStarting = false }
            send(.state(.micMuted))
        }
    }

    /// Ends the start that `startMic` began: `micStarting` is cleared together
    /// with the outcome, so a change made meanwhile is either seen here or
    /// finds the microphone.
    private func beginListening() async {
        // Round 6's stack loads lazily (~0.7 s, ~1.1 GB): on the first mic
        // start, not on session start.
        if await loadVoice() == false {
            withLock { micStarting = false }
            send(.state(.micMuted))
            return
        }
        while true {
            // Turned off while the voice model loaded: do not open it at all.
            let stillWanted = withLock { () -> Bool in
                if !micEnabled { micStarting = false }
                return micEnabled
            }
            guard stillWanted else { return reportMicOff() }

            let choice = MicChoice(voiceSettings)
            let mic = MicSource(deviceUID: choice.deviceUID, cancelsEcho: choice.cancelsEcho)
            mic.onChunk = { [weak self] sound, rms in
                // It may be turned off while it is still starting.
                guard let self, !ignoresMicrophone, withLock({ self.micEnabled }) else { return }
                handleMic(sound, rms: rms)
            }
            mic.onEchoCancellation = { [weak self] missing in
                self?.send(.echoCancellationMissing(missing))
            }
            do {
                try mic.start()
            } catch {
                mic.stop()
                // Another one chosen meanwhile may work.
                let reopens = withLock { () -> Bool in
                    let outcome = choice.outcome(enabled: micEnabled, wanted: MicChoice(voiceSettings))
                    if outcome != .reopen { micStarting = false }
                    return outcome == .reopen
                }
                if reopens { continue }
                send(.voiceFailed("microphone failed to start (\(error))"))
                send(.state(.micMuted))
                return
            }
            // Before "listening", or the bar takes the phrase for said and opens
            // for a moment.
            stayAwake(forMs: 0)
            // It took a moment, and `self.mic` was nil: turning the microphone
            // off or choosing another one had nothing to stop.
            let outcome = withLock { () -> MicChoice.Outcome in
                let outcome = choice.outcome(enabled: micEnabled, wanted: MicChoice(voiceSettings))
                if outcome != .reopen { micStarting = false }
                if outcome == .listen {
                    self.mic = mic
                    // Under the lock, so that it comes before a later "muted".
                    send(.state(.listening))
                }
                return outcome
            }
            switch outcome {
            case .listen: return watchScreenWords()
            case .reopen: mic.stop()
            case .discard:
                mic.stop()
                return reportMicOff()
            }
        }
    }

    /// The microphone was turned off while it was starting.
    private func reportMicOff() {
        send(.inputLevel(0))
        // Under the lock, so that it comes before a later "listening".
        withLock { if request == nil, !micEnabled { send(.state(.micMuted)) } }
    }

    /// Load the voice session once; false when the assets are missing.
    private func loadVoice() async -> Bool {
        if withLock({ voiceSession != nil }) { return true }
        send(.voiceStarting(voiceEngineKind == .appleSpeechAnalyzer ? "Starting Apple speech…" : "Loading voice model…"))
        do {
            try await startVoiceSession()
        } catch {
            send(.voiceFailed(voiceLoadError(error)))
            return false
        }
        // Round 11, section D: listening has started - load the language
        // model in the background so the first request does not pay it.
        warmModel()
        return true
    }

    private func voiceLoadError(_ error: Error) -> String {
        switch voiceEngineKind {
        case .parakeet:
            return "voice stack unavailable (sherpa-onnx dylib, Parakeet model or Silero VAD missing)"
        case .qwen3ASR:
            return "voice stack unavailable (sherpa-onnx dylib, Qwen3-ASR model or Silero VAD missing)"
        case .appleSpeechAnalyzer:
            return "Apple speech unavailable (\(error))"
        }
    }

    /// Create, start, and subscribe to the @MainActor voice session.
    private func startVoiceSession() async throws {
        if withLock({ voiceSession != nil }) { return }
        let kind = voiceEngineKind
        let session = await MainActor.run { UnifiedVoiceSession(kind: kind) }
        await session.setHandler { [weak self] event in
            self?.handleVoiceEvent(event)
        }
        try await session.start(
            modelsRoot: modelsRoot,
            silenceMs: vadSilenceMs,
            partialIntervalMs: partialIntervalMs
        )
        let feeder = session.feeder
        withLock {
            voiceSession = session
            voiceFeeder = feeder
        }
    }

    private func handleVoiceEvent(_ event: VoicePipelineEvent) {
        switch event {
        case .activity(let speaking):
            if speaking {
                // Not for every word said in the room.
                if voiceSettings.activation != .wakePhrase || withLock({ awakeUntilMs }) > uptimeMs() { prefetchTree() }
                withLock {
                    lastSpeakingMs = uptimeMs()
                    speechBeganMs = lastSpeakingMs
                    if heldFragment != nil {
                        heldFragment?.speechResumed = true
                    }
                }
            }
        case .partial(let text, let decodeMs, let startedAt, let settled):
            handleDecodedPartial(text, decodeMs: decodeMs, started: startedAt, settled: settled)
        case .endpoint(let start, let end):
            let now = uptimeMs()
            withLock {
                spokenPointer = pointerTrail.point(atMs: now - vadSilenceMs).map { ($0, now) }
                if timeline == nil {
                    timeline = UtteranceTimeline(sampleOrigin: audioSamplesProcessed)
                }
                timeline?.noteSegment(startSample: start, endSample: end)
                if let timeline { timeline.noteEndpoint(at: timeline.mark(now)) }
            }
        case .final(let text, let decodeMs, let startedAt, let spoken):
            processDecodedFinal(text, decodeMs: decodeMs, started: startedAt, spoken: spoken)
        }
    }

    private func resetVoiceSession() async {
        let session = withLock { voiceSession }
        await session?.reset()
    }

    public static let unheardLevel = 0.000_001
    /// A trial run plays recordings: the room must not be heard with them.
    public var ignoresMicrophone = false

    /// The audio thread's view of the mic: level for the waveform, samples
    /// handed to the @MainActor voice session.
    private func handleMic(_ sound: CleanedSound, rms: Double) {
        let now = uptimeMs()
        let holdBlocked = voiceSettings.holdToTalk && !withLock({ holdToTalkPressed })
        let pointer = pointerNow()
        let feeder = withLock { () -> VoiceAudioFeeder? in
            if let pointer { pointerTrail.note(pointer, atMs: now) }
            // Flat while the key is up, but not zero: that means a dead
            // microphone.
            let level = holdBlocked ? min(rms, Self.unheardLevel) : rms
            if MicLevel.isNews(level, last: lastLevel, since: now - lastLevelMs) {
                (lastLevelMs, lastLevel) = (now, level)
                send(.inputLevel(level))
            }
            guard voiceFeeder != nil else { return nil }
            if holdBlocked { return nil }
            if timeline == nil {
                timeline = UtteranceTimeline(sampleOrigin: audioSamplesProcessed)
            }
            audioSamplesProcessed += sound.voice.count
            return voiceFeeder
        }
        feeder?.feed(sound)
    }

    /// Stability detection, the speculation gate and the early endpoint, from
    /// one decoded partial transcript (the mic cadence or the test seam).
    func handleDecodedPartial(_ text: String, decodeMs: Double, started: Double, settled: Bool = false) {
        if heardWhileReplying(text) != .user { return }
        guard let forUs = addressed(text) else { return }
        // The phrase was just said: read the screen while the rest comes.
        if forUs != text, withLock({ lastPartialText == nil }) { prefetchTree() }
        let text = forUs.isEmpty ? text : forUs
        openEarly(text)
        beginEarly(text)
        var stable = false
        withLock {
            if timeline == nil {
                timeline = UtteranceTimeline(sampleOrigin: audioSamplesProcessed)
            }
            guard let timeline else { return }
            let at = timeline.mark(started)
            let logged = SkyfallCore.redactIfSecureSpeech(text, spoken: true)
            timeline.notePartial(at: at, decodeMs: decodeMs, text: logged, textEnabled: StageLog.shared.textEnabled)
            let normalized = SkyfallVoice.normalizeText(text)
            if !normalized.isEmpty, normalized == lastPartialText {
                samePartialCount += 1
            } else {
                lastPartialText = normalized
                samePartialCount = normalized.isEmpty ? 0 : 1
                // A differing partial cancels a running speculation: the
                // utterance is still growing.
                if let speculativeJob, !normalized.isEmpty,
                    speculativeJob.normalizedText != normalized
                {
                    speculativeJob.task.cancel()
                    self.speculativeJob = nil
                    timeline.speculation = "cancelled"
                }
            }
            stable = samePartialCount >= 2 || (settled && !normalized.isEmpty)
            if stable { timeline.noteStable(at: at) }
        }
        // A held fragment keeps showing as the live transcript until it is
        // joined or released (round 10b item 1).
        let heldText = withLock { heldFragment?.text }
        let shown = SkyfallCore.redactIfSecureSpeech(heldText ?? text, spoken: true)
        send(.transcriptPartial(shown))
        if shown == SkyfallCore.PASSWORD_REDACTION { return }
        guard stable else { return }
        // Speculate and close early only on a complete request: a stable
        // fragment ("open calculator") of a longer one must not decide, and
        // a filler-only partial never does (round 10b item 1).
        guard !forUs.isEmpty, isCompleteRequest(Self.settledRequest(text)), !SkyfallCore.endsInCorrection(text),
            !RequestGate.isFiller(text)
        else { return }

        if speculativeDecide { startSpeculativeDecision(text: text) }
        if earlyEndpoint { closeEndpointEarly() }
    }

    /// "Ouvre Notes et crée une…": the app opens while the person still
    /// speaks. Only an app, only once they went on to another order, and only
    /// when it would open without a question: opening it again does nothing.
    private func openEarly(_ spoken: String) {
        let first = Relay.opensFirst(spoken)
        let isSteady = withLock { () -> Bool in
            defer { earlyClause = first?.clause }
            return first != nil && earlyClause == first?.clause && earlyOpened != first?.clause && request == nil
        }
        guard isSteady, let first, canAct, actingPolicy != .showOnly, !confirmAppLaunches,
            let app = AppIndex.shared.resolve(first.app).singleApp,
            actingPolicy.actsEverywhere || liveSettings.allowedApps[app.bundleId] != nil,
            blockedReason(.open(app: app), expectedName: "", expectedPid: 0) == nil else { return }
        withLock { earlyOpened = first.clause }
        vadDebugLog("early: \(first.clause)")
        let opening = Task { [weak self] in
            guard let self else { return }
            _ = if let opener = self.liveAppOpener { await opener(app) } else { await self.openApplication(app) }
        }
        withLock { earlyOpening = opening }
    }

    /// Any other first order: a search, a click, a new tab.
    private func beginEarly(_ spoken: String) {
        let first = Relay.beginsWith(spoken)
        let isSteady = withLock { () -> Bool in
            defer { earlyStep = first }
            return first != nil && earlyStep == first && earlyDone == nil && request == nil && pendingAsk == nil
        }
        guard isSteady, let first, canAct, actingPolicy != .showOnly, !confirmRoutineActions else { return }
        if let url = Relay.page(of: first) {
            guard let address = URL(string: url), let browser = NSWorkspace.shared.urlForApplication(toOpen: address).flatMap({ Bundle(url: $0)?.bundleIdentifier }),
                actingPolicy.actsEverywhere || liveSettings.allowedApps[browser] != nil,
                blockedReason(.openURL(url: url, browser: nil), expectedName: "", expectedPid: 0) == nil else { return }
            withLock { earlyDone = first }
            vadDebugLog("early: \(first)")
            _ = liveURLOpener?(address, nil) ?? NSWorkspace.shared.open(address)
            return
        }
        Task { [weak self] in
            guard let self else { return }
            let target = if let targetOverride { targetOverride } else { await TargetReader.read(excludePid: ownPid) }
            let bundle = frontAppInfo(for: target)?.bundleId ?? ""
            guard actingPolicy.actsEverywhere || liveSettings.allowedApps[bundle] != nil else { return }
            let isFree = withLock { () -> Bool in
                guard request == nil, earlyDone == nil else { return false }
                earlyDone = first
                return true
            }
            if isFree, !submit(first, previewOnly: false, asWritten: true, agent: nil, isEarly: true) { withLock { earlyDone = nil } }
        }
    }

    private func heardWhileReplying(_ text: String, spoken: ClosedRange<Double>? = nil) -> ReplyEcho.Heard {
        let now = uptimeMs()
        return withLock { replyEcho.judge(text, spoken: spoken ?? min(speechBeganMs ?? now, now)...now) }
    }

    /// The request in what was said: without the fillers before it and
    /// without what the speaker took back.
    private static func settledRequest(_ spoken: String) -> String {
        SkyfallCore.withoutCorrectedPart(
            RequestGate.stripPreamble(SkyfallCore.leadingCorrection(spoken) ?? spoken)
        )
    }

    /// Begin one background cascade when the partial is stable. A later
    /// matching final transcript can reuse this result; a mismatch discards it.
    private func startSpeculativeDecision(text spoken: String) {
        // The final is submitted with its leading filler stripped; key the
        // speculation on the same text so "okay open safari" can hit.
        let text = Self.settledRequest(spoken)
        let normalized = SkyfallVoice.normalizeText(text)
        guard !normalized.isEmpty else { return }
        // Never speculate on filler-only partials (round 10b item 1).
        guard !RequestGate.isFiller(text) else { return }
        // What is under the mouse is read once, when the request is made.
        guard pointerRequest(for: text) == nil else { return }
        // Never speculate on irreversible requests: they wait for the final
        // transcript (round 10 phase 2).
        guard !SkyfallCore.needsConfirmation(task: normalized, label: "") else { return }
        withLock {
            // A held fragment means the utterance is still being joined: the
            // final text is not the partial's (round 10b item 1).
            guard request == nil, speculativeJob == nil, heldFragment == nil else { return }
            let startedAt = uptimeMs()
            let decided = DecisionBox()
            let answer = AnswerRelay()
            let task = Task.detached(priority: .userInitiated) { [weak self] () -> SpeculativeResult? in
                guard let self else { return nil }
                return await self.prepareSpeculativeDecision(text: text, decided: decided, answer: answer)
            }
            speculativeJob = SpeculativeJob(
                normalizedText: normalized, startedAt: startedAt, task: task, decided: decided,
                answer: answer
            )
            timeline?.speculation = "started"
        }
    }

    /// Force the VAD to emit its current speech before its normal silence
    /// timeout. Called only after two identical partials.
    private func closeEndpointEarly() {
        let shouldFlush = withLock { () -> Bool in
            guard !earlyEndpointTriggered, voiceSession != nil else { return false }
            earlyEndpointTriggered = true
            return true
        }
        guard shouldFlush else { return }
        Task { await self.flushVoiceSession() }
    }

    private func flushVoiceSession() async {
        let session = withLock { voiceSession }
        await session?.flush()
    }

    /// Run the same target/tree/cascade work as a request, without publishing
    /// events. The result is cached until the matching final transcript
    /// arrives; `nil` when the decision needs vision, which a speculation
    /// never uses.
    private func prepareSpeculativeDecision(
        text: String, decided: DecisionBox, answer: AnswerRelay
    ) async -> SpeculativeResult? {
        let target: TargetInfo
        if let targetOverride { target = targetOverride } else { target = await TargetReader.read(excludePid: ownPid) }
        var timings = Timings()
        guard let elements = try? requestTree(target: target, timings: &timings),
            !Task.isCancelled
        else { return nil }
        guard let decision = try? await decide(
            text, elements: elements, frontApp: frontAppInfo(for: target), pid: target.pid, noVision: true,
            followUp: currentFollowUpContext(), timings: &timings,
            publish: { decided.set($0) }, answerProgress: { answer.receive($0) }
        ), !decision.visionSkipped else { return nil }
        return SpeculativeResult(
            target: target, decision: decision, timings: timings,
            treeFingerprint: SkyfallCore.treeFingerprint(elements)
        )
    }

    // MARK: Deciding

    /// The whole walked tree for a request: cached while fresh, or a fixture.
    private func requestTree(target: TargetInfo, timings: inout Timings) throws -> [Element] {
        if let treeFile = treeFileOverride { return try parseTreeFile(treeFile) }
        if let probe = screenProbeOverride {
            return try probe.freshTree(frontPid: pid_t(target.pid), excludePid: ownPid)
        }
        let tree = try treeFreshness.liveTree(frontPid: target.pid, excludePid: ownPid)
        timings.axWalkMs = tree.walkMs
        return tree.tree.elements
    }

    /// The commands in the closed menus of an app; none for a fixture.
    private func menuCommands(pid: pid_t) -> [Element] {
        if let menuCommandsProvider { return menuCommandsProvider(pid) }
        guard treeFileOverride == nil, screenProbeOverride == nil else { return [] }
        return closedMenuCommands(pid: pid)
    }

    private func frontAppInfo(for target: TargetInfo) -> FrontAppInfo? {
        if let frontAppOverride { return frontAppOverride }
        guard target.pid > 0 else { return nil }
        return FrontAppInfo(
            name: target.appName,
            bundleId: NSRunningApplication(processIdentifier: target.pid)?.bundleIdentifier, title: target.location
        )
    }

    private func actArgs(
        _ task: String, noVision: Bool = false, overflow: [Element] = [],
        followUp: FollowUpContext? = nil
    ) -> ActArgs {
        var args = ActArgs(
            task: task, treeFile: treeFileOverride, image: visionImageOverride,
            threshold: threshold, noVision: noVision, shortlist: nil,
            model: modelsRoot.appendingPathComponent(SkyfallCore.LITERT_MODEL_FILENAME),
            litertLib: nil, dispatchDir: nil, front: nil, noSafetyCheck: false,
            visionCache: visionCache, followUp: followUp,
            lastScroll: withLock { lastScrollMemory }
        )
        args.overflow = overflow
        if let steps = actionLog.pastSteps { args.readHistory = steps }
        return args
    }

    /// The session's model, loading it when nothing has yet. `nil` when the
    /// load failed: the cascade then spawns its own and reports the error.
    private func readyModel() async -> (any Model)? {
        if let modelOverride { return modelOverride }
        warmModel()
        return await warmedModelOrWaiting()
    }

    /// Decide one request on a walked tree. The rule stages run first and
    /// need no model, so an instant command never waits for one to load or
    /// for a prefill.
    private func decide(
        _ request: String, elements: [Element], frontApp: FrontAppInfo?, pid: pid_t? = nil, noVision: Bool = false,
        followUp: FollowUpContext? = nil, timings: inout Timings,
        publish: ((Decision) -> Void)? = nil, answerProgress: ReplyProgress? = nil, isPart: Bool = false, isLesson: Bool = false
    ) async throws -> Decision {
        // "Utilise Gmail pour les mails": the same steps, in that app.
        let orders = standingOrders?.orders ?? StandingOrders()
        func adapted(_ decision: Decision) -> Decision {
            var decision = decision
            decision.actions = decision.actions.map { orders.adapted($0, request: request) }
            return decision
        }
        let started = DispatchTime.now()
        if !isPart, !isLesson, let decision = kept(request, elements: elements, frontApp: frontApp, pid: pid, timings: timings, started: started) {
            publish?(decision)
            return decision
        }
        let decision = adapted(try await decidePlainly(
            request, elements: elements, frontApp: frontApp, pid: pid, noVision: noVision, followUp: followUp, timings: &timings,
            publish: publish.map { publish in { publish(adapted($0)) } }, answerProgress: answerProgress, isPart: isPart, isLesson: isLesson
        ))
        // About to ask what a yes given before answers.
        guard !isPart, !isLesson, case .ask? = decision.actions.first, let yeses = habits?.all, !yeses.isEmpty, let model = await readyModel() as? any ChoosingModel else { return decision }
        return (try? modelWork.withLock {
            try Habits.settled(decision, request, habits: yeses, elements: elements, frontApp: frontApp, model: model, started: started, menus: { pid.map { menuCommands(pid: $0) } ?? [] })
        }) ?? decision
    }

    /// What Nacre keeps of the person: routines and the yeses they gave.
    private func kept(_ request: String, elements: [Element], frontApp: FrontAppInfo?, pid: pid_t?, timings: Timings, started: DispatchTime) -> Decision? {
        func said(_ action: PlannedAction, _ note: String, _ keeps: Keeping? = nil) -> Decision {
            var decision = Decision(task: request, stage: .rule, p: 1, timings: timings, note: note, actions: [action])
            decision.keeps = keeps
            return decision
        }
        // Its hour has come: asked first, started by a yes.
        if let due = withLock({ () -> Routine? in
            defer { dueRoutine = nil }
            return dueRoutine
        }), CustomWords.apply(due.what) == request {
            let question = due.question
            withLock { offeredRoutine = (due, question) }
            return said(.ask(question: question), Self.routineNote)
        }
        if let store = routines, let change = Routine.read(request) { return said(.answer(text: store.apply(change, keeps: false)), "routine kept", .routine(change)) }
        guard let store = habits else { return nil }
        if let change = Habits.read(request) {
            return said(.answer(text: change == .forgetHabits ? Tongue.say("C’est oublié. Je te redemanderai.", "Forgotten. I\u{2019}ll ask you again.") : Habits.told(store.all)), "habits", change)
        }
        guard store.isOn else { return nil }
        return Habits.decision(request, habits: store.all, elements: elements, frontApp: frontApp, timings: timings, started: started, menus: { pid.map { menuCommands(pid: $0) } ?? [] })
    }
    private static let routineNote = "routine: its hour has come"

    /// Once this is what was asked for, not while it is still being said.
    private func keep(_ decision: Decision) {
        if let habit = decision.habit, let habits {
            var habit = habit
            habit.last = Date()
            habits.learn(habit)
            withLock { lastHabit = (habit, uptimeMs()) }
        }
        switch decision.keeps {
        case .forgetHabits?: habits?.clear()
        case .routine(let change)?:
            guard let store = routines else { return }
            let named: Routine? = if case .start(let words) = change, store.about(words).count == 1 { store.about(words).first } else { nil }
            _ = store.apply(change)
            if let named { startRoutine(named) }
            guard case .add(let routine) = change, RoutineStore.namesPlace(routine.what) else { return }
            Task { @MainActor in
                let place = DeskControls.placeInFront()
                store.update(routine.id) { $0.place = place }
            }
        case .listHabits?, nil: break
        }
    }

    /// Asks whether to start this routine now. False when something else is
    /// going on: it can be offered again in a moment.
    public func offer(_ routine: Routine) -> Bool {
        let free = withLock { () -> Bool in
            guard request == nil, pendingAsk == nil, pendingChoice == nil else { return false }
            dueRoutine = routine
            return true
        }
        guard free else { return false }
        Tongue.hear(routine.what)
        let taken = submit(routine.what, previewOnly: false, asWritten: true, agent: nil)
        if !taken { withLock { dueRoutine = nil } }
        return taken
    }

    /// Makes the request of the routine, in the folder or on the page it was
    /// said about.
    public func startRoutine(_ routine: Routine) {
        Task { [weak self] in
            if let place = routine.place {
                let app = NSWorkspace.shared.urlForApplication(toOpen: place).flatMap { Bundle(url: $0)?.bundleIdentifier }
                guard place.isFileURL ? FileManager.default.fileExists(atPath: place.path) : true, NSWorkspace.shared.open(place) else {
                    self?.send(.statusText(Tongue.say("Je ne trouve plus « \(place.lastPathComponent) », le dossier de cette routine.", "I can’t find “\(place.lastPathComponent)” any more, the folder of this routine.")))
                    return
                }
                for _ in 0..<20 where NSWorkspace.shared.frontmostApplication?.bundleIdentifier != app { try? await Task.sleep(for: .milliseconds(150)) }
                try? await Task.sleep(for: .milliseconds(place.isFileURL ? 500 : 1500))
            }
            // The answer that started it is still being shown.
            for _ in 0..<40 where self?.withLock({ self?.request != nil }) == true { try? await Task.sleep(for: .milliseconds(100)) }
            self?.submitRequest(routine.what)
        }
    }

    /// "Non, pas ça", right after a habit was followed: it is forgotten.
    /// True when nothing else was said.
    private func refusesHabit(_ text: String) -> Bool {
        guard let last = withLock({ () -> Habit? in
            guard request == nil, pendingAsk == nil, let lastHabit, uptimeMs() - lastHabit.atMs < 60_000 else { return nil }
            return lastHabit.habit
        }), Habits.refuses(text) else { return false }
        withLock { lastHabit = nil }
        habits?.forget(last)
        // "Annule" also takes back what was done.
        if !Set(words(text)).isDisjoint(with: ["annule", "undo", "reviens"]) { return false }
        let reply = Tongue.say("D’accord, je te redemanderai la prochaine fois.", "All right, I\u{2019}ll ask you next time.")
        send(.proposedAction(ProposedAction(action: .answer(text: reply), p: nil, stage: .rule, needsConfirmation: false)))
        send(.statusText(reply))
        return true
    }

    private func decidePlainly(
        _ request: String, elements: [Element], frontApp: FrontAppInfo?, pid: pid_t?, noVision: Bool,
        followUp: FollowUpContext?, timings: inout Timings,
        publish: ((Decision) -> Void)?, answerProgress: ReplyProgress?, isPart: Bool, isLesson: Bool
    ) async throws -> Decision {
        let started = DispatchTime.now()
        let request = isLesson ? request : isPart ? Plainly.said(request, app: frontApp?.name) : completed(request, front: frontApp)
        let asked = Relay.inItsApp(request, frontApp: frontApp?.bundleId)
        let task = isWebBrowser(frontApp?.bundleId) ? Counting.withNames(asked, elements: Pilot.onPage(elements, goal: asked)) ?? asked : asked
        // "Signe toujours Max".
        if !isPart, let store = standingOrders, let change = StandingOrders.read(task) {
            var orders = store.orders
            var decision = Decision(task: task, stage: .rule, p: 1, timings: timings, note: "standing order", actions: [.answer(text: orders.apply(change))])
            decision.orders = change
            publish?(decision)
            return decision
        }
        if !isPart, !isLesson, let decision = await shown(task, elements: elements, app: frontApp, pid: pid, timings: &timings) {
            publish?(decision)
            return decision
        }
        // The project the person just agreed to.
        if !isPart, let project = withLock({ () -> Project? in
            defer { agreedProject = nil }
            return agreedProject?.goal == request ? agreedProject?.project : nil
        }), let decision = await relayDecision(RelayRun(Relay(parts: project.steps)), elements: elements, app: frontApp, pid: pid, timings: &timings) {
            publish?(decision)
            return decision
        }
        if !isPart, !isLesson, let decision = await game(task, app: frontApp, pid: pid, timings: timings) {
            publish?(decision)
            return decision
        }
        if !isPart, !isLesson, let decision = await lookup(task, app: frontApp, timings: timings) {
            publish?(decision)
            return decision
        }
        if !isPart, !isLesson, let decision = await offers(task, app: frontApp, pid: pid, timings: timings) {
            publish?(decision)
            return decision
        }
        if !isPart, !isLesson, !noVision, let decision = await pile(task, app: frontApp, pid: pid, timings: timings) {
            publish?(decision)
            return decision
        }
        if !isPart, !isLesson, let decision = await anywhere(task, noVision: noVision, app: frontApp, timings: timings) {
            publish?(decision)
            return decision
        }
        if !isPart, !isLesson, let decision = await papers(task, request: request, app: frontApp, timings: timings) {
            publish?(decision)
            return decision
        }
        if !isPart, !isLesson, let decision = await pictureText(task, app: frontApp, pid: pid, timings: timings) {
            publish?(decision)
            return decision
        }
        if !isPart, !isLesson, let decision = await pageTable(task, elements: elements, app: frontApp, pid: pid, timings: timings) {
            publish?(decision)
            return decision
        }
        // "Entoure le total".
        if let drawing = Drawing.read(task) ?? withLock({ lastDrawing.flatMap { uptimeMs() - $0.at < 90_000 ? $0.drawing.changed(by: task) : nil } }) {
            withLock { lastDrawing = drawing.target == .nothing ? nil : (drawing, uptimeMs()) }
            let decision = await drawn(drawing, task: task, elements: elements, app: frontApp, pid: pid, timings: timings)
            publish?(decision)
            return decision
        }
        // "Apprends-moi à créer un rappel".
        if !isPart, let lesson = Lesson.read(task) {
            var decision = try await decide(
                lesson, elements: elements, frontApp: frontApp, pid: pid, noVision: noVision, followUp: followUp, timings: &timings, isLesson: true
            )
            decision.teaches = !isQuestion(decision)
            if decision.teaches { decision.needsConfirmation = false }
            publish?(decision)
            return decision
        }
        // "Prends l'adresse dans ce mail et ouvre-la dans Plans".
        // "Rappelle-moi d'appeler Paul" calls nobody.
        let isDesk = Everyday.isAtTheDesk(task, elements: elements, front: frontApp)
        let isWhole = isDesk || Everyday.namesFolder(task) || Everyday.isReminder(task)
        var relay = isPart || isWhole ? nil : Relay.read(task)
        if let cut = relay, !isLesson, !Relay.isInstant(task), Relay.leavesOut(task), let model = await readyModel() as? any ChoosingModel,
            let other = try? modelWork.withLock({ try model.relay(insteadOf: cut, task) { relayPage(elements: elements, app: frontApp, pid: pid) } }) { relay = other }
        if let relay, relay.takesSomething,
            let decision = await relayDecision(RelayRun(relay), elements: elements, app: frontApp, pid: pid, timings: &timings) {
            publish?(decision)
            return decision
        }
        let screen = screenCandidates(elements, task: task)
        var args = actArgs(task, noVision: noVision, overflow: screen.overflow, followUp: followUp)
        args.answerProgress = answerProgress
        args.earlier = withLock { conversation }?.exchange(before: task, now: uptimeMs())
        if let pid, pid > 0, treeFileOverride == nil, screenProbeOverride == nil,
            !keepsSecrets(name: frontApp?.name, bundleId: frontApp?.bundleId) {
            args.readPage = { SkyfallCore.readWindow(pid: pid, elements: elements).items }
            if isWebBrowser(frontApp?.bundleId) { args.readWhole = { LongPage.text(pid: pid) } }
            args.seeWindow = { try Eyes.picture(ofWindowOf: pid) }
        }
        // "Remplis que le nom et l'adresse, c'est dans mes documents".
        if !isPart, !isLesson, !noVision, let part = PaperForm.part(task), PaperForm.labels(elements).count >= 2 {
            let only = PaperForm.chosen(part.only, in: elements)
            if only != nil || part.isStrict {
                var decision = Decision(task: task, stage: .rule, p: 1, timings: timings, note: "part of a form", actions: [.decline(reason: Tongue.say("Je ne vois pas « \(part.only) » parmi les champs vides : \(PaperForm.labels(elements).joined(separator: ", ")).", "I can't see “\(part.only)” among the empty fields: \(PaperForm.labels(elements).joined(separator: ", "))."))])
                if let only { decision = await filled(task, words: part.words, elements: elements.filter { !FieldTask.isField($0) || only.contains($0.label) }, app: frontApp, pid: pid, timings: timings) }
                decision.timings.totalMs = elapsedMsPublic(started)
                publish?(decision)
                return decision
            }
        }
        // "Quel est le loyer dans mon bail ?"
        if !isPart, !isLesson, !noVision, treeFileOverride == nil, screenProbeOverride == nil, let asked = PaperTask.asked(task), let answer = await fromPaper(asked, progress: answerProgress) {
            var decision = Decision(task: task, stage: .rule, p: 1, timings: timings, note: "a file of the Mac", actions: [answer])
            decision.timings.totalMs = elapsedMsPublic(started)
            publish?(decision)
            return decision
        }
        // "Remplis ce formulaire avec ma facture d'électricité".
        if !isPart, !isLesson, !noVision, let words = PaperForm.read(task) {
            var decision = await filled(task, words: words, elements: elements, app: frontApp, pid: pid, timings: timings)
            decision.timings.totalMs = elapsedMsPublic(started)
            publish?(decision)
            return decision
        }
        // Several fields to fill: "envoie à … objet … et rédige …".
        if !isDesk, let fieldTask = FieldTask.read(task, app: frontApp, elements: elements),
            let step = await firstFieldStep(fieldTask, elements: elements, app: frontApp, pid: pid), let action = Self.action(step) {
            var decision = Decision(task: task, stage: .rule, p: 1, timings: timings, note: "\(fieldTask.kind.rawValue): field by field", actions: [action.0])
            decision.element = action.0.targetElement
            action.0.targetElement.map { decision.follow($0) }
            decision.fieldTask = fieldTask
            decision.needsConfirmation = action.sends
            decision.isFirstPart = true
            decision.timings.totalMs = elapsedMsPublic(started)
            publish?(decision)
            return decision
        }
        // No rule is sure of it: d1 may hear one of the tools in it. Two orders
        // in one sentence are one tool only when that is certain.
        if !isPart, !isLesson, !noVision, !isWhole {
            let rule = cascadeRules(args, elements: screen.top, frontApp: frontApp, timings: &timings, totalStarted: started)
            if rule.map(isLastResort) ?? true, var decision = await picked(task, request: request, elements: elements, app: frontApp, pid: pid, timings: timings, atLeast: relay == nil ? 0 : 0.7) {
                decision.timings.totalMs = elapsedMsPublic(started)
                publish?(decision)
                return decision
            }
        }
        // "Ouvre Notes, crée une note et écris …": part by part. When the first
        // one leads nowhere, the words may not have been a chain.
        if let relay, !Relay.isInstant(task),
            let decision = await relayDecision(RelayRun(relay), elements: elements, app: frontApp, pid: pid, timings: &timings), !isQuestion(decision) {
            publish?(decision)
            return decision
        }
        if !isPart, !isLesson, !isWhole, relay == nil, let taken = await modelRelay(task, elements: elements, app: frontApp, pid: pid),
            let decision = await relayDecision(RelayRun(taken, isGuess: true), elements: elements, app: frontApp, pid: pid, timings: &timings), !isQuestion(decision) {
            publish?(decision)
            return decision
        }
        let rule = cascadeRules(args, elements: screen.top, frontApp: frontApp, timings: &timings, totalStarted: started)
        if var rule, !isLastResort(rule) || isLesson {
            if case .openURL(let url, _)? = rule.actions.first, MacControl(address: url) == .timeLeft { rule.actions = [.answer(text: await MacControls.timeLeft())] }
            // "Annule" with "Enregistrer sous" open closes that, there is nothing to undo.
            if case .press(let combo)? = rule.actions.first, combo.keys == "cmd+z", rule.actions.count == 1, screenProbeOverride == nil, treeFileOverride == nil, await DeskControls.isDialogOpen() {
                rule.actions = [.press(KeyCombo(modifiers: [], key: "escape"))]
            }
            // The files moved or renamed for them just before: the Finder knows nothing of it.
            if case .press(let combo)? = rule.actions.first, combo.keys == "cmd+z", rule.actions.count == 1, frontApp?.bundleId == "com.apple.finder", await DeskControls.lastTidy != nil {
                rule.actions = [.openURL(url: MacControl.untidy.address, browser: nil)]
            }
            if case .openURL(let url, _)? = rule.actions.first, MacControl(address: url) == .countWords { rule.actions = [.answer(text: await DeskControls.countedWords())] }
            publish?(rule)
            return rule
        }
        // A command the app has in a menu, said by its name or by what it does.
        if let pid, !asksWhere(task) {
            if let model = await readyModel() as? any ChoosingModel, menusComeLater(elements, frontApp: frontApp) {
                if let named = menuDecision(task, screen: elements, frontApp: frontApp, timings: timings, totalStarted: started, menus: { menuCommands(pid: pid) }) {
                    publish?(named)
                    return named
                }
                args.menusLater = { [self] in
                    var spent = Timings()
                    let found = try? menuByMeaning(
                        task, screen: elements, frontApp: frontApp, model: model, menus: { menuCommands(pid: pid) }, timings: &spent, totalStarted: started
                    )
                    return (found?.decision, found?.maybe)
                }
            } else if let model = await readyModel() as? any ChoosingModel {
                let found = try? modelWork.withLock({
                    try menuByMeaning(
                        task, screen: elements, frontApp: frontApp, model: model, menus: { menuCommands(pid: pid) },
                        timings: &timings, totalStarted: started
                    )
                })
                if let decision = found?.decision {
                    publish?(decision)
                    return decision
                }
                args.maybeMenu = found?.maybe
            } else if let decision = menuDecision(
                task, screen: elements, frontApp: frontApp, timings: timings, totalStarted: started, menus: { menuCommands(pid: pid) }
            ) {
                publish?(decision)
                return decision
            }
        }
        if let rule {
            publish?(rule)
            return rule
        }
        // "Trouve ce que j'ai payé pour l'eau", in front of a folder.
        if !isPart, !isLesson, relay == nil, let decision = await papers(task, request: request, app: frontApp, timings: timings, loosely: true) {
            publish?(decision)
            return decision
        }
        // "Organise mon week-end à Lille": the steps are asked about first.
        if !isPart, !isLesson, !noVision, relay == nil, Project.mayBe(task), let model = await readyModel() as? any ChoosingModel,
            let project = try? modelWork.withLock({ try model.project(task) }) {
            withLock { offeredProject = (request, project) }
            let decision = Decision(task: task, stage: .rule, p: 1, timings: timings, note: "project", actions: [.ask(question: project.question)])
            publish?(decision)
            return decision
        }
        // No rule knows it: something to read here first, or several orders?
        if !isPart, relay == nil, let guess = await modelRelay(task, elements: elements, app: frontApp, pid: pid, freely: true),
            let decision = await relayDecision(RelayRun(guess, isGuess: true), elements: elements, app: frontApp, pid: pid, timings: &timings), !isQuestion(decision) {
            publish?(decision)
            return decision
        }
        // "Do this and then do that": the model decides one step, so it gets
        // the first part; the live loop plans the rest from the full request.
        if let part = leadingPart(task) {
            var first = try await decide(
                part, elements: elements, frontApp: frontApp, pid: pid, noVision: noVision,
                followUp: followUp, timings: &timings, answerProgress: answerProgress
            )
            first.isFirstPart = true
            publish?(first)
            return first
        }
        var model = await readyModel()
        return try modelWork.withLock {
            var decision = try cascadeDecide(
                args, elements: screen.top, frontApp: frontApp, model: &model,
                timings: &timings, totalStarted: started
            )
            // "Je ne le vois pas" would leave the person there.
            if !isPart, !isLesson, case .answer(let text)? = decision.actions.first, let offer = Project.lookUp(task, insteadOf: text, elements: elements) {
                withLock { offeredProject = (request, offer) }
                decision.actions = [.ask(question: offer.question)]
            }
            publish?(decision)
            return decision
        }
    }

    // MARK: Conversation

    /// When a page was last opened in a tab of its own.
    private var openedTab: Double?
    /// The page that was in front then.
    private var tabBefore: String?

    /// The last request, for "encore" and "et à Tokyo ?".
    private var conversation: Conversation?
    /// The tool heard last, for "et la fibre ?".
    private var lastPicked: (tool: ToolPick.Tool, when: Pile.When?, place: ToolPick.Place, at: Double)?
    private var lastPaper: (url: URL, at: Double)?
    /// The offer told last, for "ouvre-le".
    private var lastOffer: (address: String, at: Double)?
    /// What was said and what it stood for; a speculation finds it too.
    private var completion: (said: String, full: String)?

    private func completed(_ request: String, front: FrontAppInfo?) -> String {
        if let known = withLock({ completion }), known.said == request { return known.full }
        let plain = Plainly.said(request, app: isWebBrowser(front?.bundleId) ? nil : front?.name)
        guard let conversation = withLock({ conversation }) else { return plain }
        // "Et ils me prennent combien par mois ?" is about the paper just read,
        // not about who was spoken of before it.
        if front?.bundleId == "com.apple.finder", withLock({ lastPaper.map { uptimeMs() - $0.at < 180_000 } }) == true, request.range(of: Tongue.current == .english ? "^(?:and|what about|how about) " : "^et ", options: [.regularExpression, .caseInsensitive]) != nil { return request }
        let full = conversation.complete(request, now: uptimeMs(), title: isWebBrowser(front?.bundleId) ? front?.title : nil)
        withLock { completion = (request, full ?? plain) }
        return full ?? plain
    }

    /// Returns the request in full when it was a follow-up.
    private func remember(_ request: String, _ decision: Decision) -> String? {
        withLock {
            let full = completion?.said == request ? completion!.full : request
            completion = nil
            var answer: String?
            if case .answer(let text)? = decision.actions.first { answer = text }
            // What led nowhere is not what the next words lean on.
            if isQuestion(decision), conversation != nil { return full == request ? nil : full }
            conversation = Conversation(request: full, answer: answer, at: uptimeMs(), after: conversation)
            return full == request ? nil : full
        }
    }

    // MARK: Over the screen

    /// For "plus gros", "en vert" just after.
    private var lastDrawing: (drawing: Drawing, at: Double)?

    private func drawn(_ drawing: Drawing, task: String, elements: [Element], app: FrontAppInfo?, pid: pid_t?, timings: Timings) async -> Decision {
        var found = ""
        func decided(_ action: PlannedAction) -> Decision { Decision(task: task, stage: .rule, p: 1, timings: timings, note: "drawing" + found, actions: [action]) }
        if drawing.target == .nothing { return decided(.annotate(marks: [], what: Tongue.say("J'ai effacé les dessins", "I rubbed out the drawings"))) }
        if case .unknown(let name) = drawing.target {
            return decided(.decline(reason: Tongue.say("Je ne sais pas dessiner « \(name) ». Je sais faire un smiley, un cœur, une maison, un animal, un objet courant, ou entourer ce qui est à l'écran.", "I can't draw “\(name)”. I can do a smiley, a heart, a house, an animal, an everyday object, or circle something on the screen.")))
        }
        let isPrivate = keepsSecrets(name: app?.name, bundleId: app?.bundleId)
        let texts = pid.map { isPrivate || $0 <= 0 || treeFileOverride != nil || screenProbeOverride != nil ? [] : shownTexts(pid: $0) } ?? []
        let screen = CGDisplayBounds(CGMainDisplayID())
        // The texts first: a link and its text have the same words.
        var marks = drawing.marks(on: texts + elements.filter { $0.menu == nil }, screen: (screen.width, screen.height))
        if marks.isEmpty, case .named(let name) = drawing.target {
            // Not in these words: the control that is called so, or what it says there.
            if let element = Drawing.control(called: name, in: elements) {
                marks = [drawing.mark(around: element)]
            } else if let model = await readyModel() as? any ChoosingModel {
                let page = relayPage(elements: elements, app: app, pid: pid)
                let whole = withLock { conversation }?.owned(name) ?? name
                let value = page.isEmpty ? nil : (try? modelWork.withLock({ try model.find(Relay.kind(of: name), said: Tongue.say("montre ", "show ") + whole, on: page) })) ?? nil
                found = ": \(whole) = \(value ?? "-")"
                if let value, let element = Drawing.element(called: value, in: texts + elements) {
                    marks = [drawing.mark(around: element, part: value)]
                } else if model.canSee, !isPrivate, let pid, pid > 0, treeFileOverride == nil, screenProbeOverride == nil {
                    // "Entoure le chat": nothing says it in words, the picture shows it.
                    guard CGPreflightScreenCaptureAccess() else { return decided(.decline(reason: Eyes.needsPermission)) }
                    if let place = try? modelWork.withLock({ try Eyes.find(name, in: Eyes.picture(ofWindowOf: pid), model: model) }) {
                        marks = [drawing.mark(around: place)]
                    }
                }
            }
        }
        guard !marks.isEmpty else {
            if case .named(let name) = drawing.target { return decided(.decline(reason: Tongue.say("Je ne vois pas « \(name) » à l'écran.", "I can't see “\(name)” on the screen."))) }
            return decided(.decline(reason: Tongue.say("Je n'en vois pas à l'écran.", "I can't see any on the screen.")))
        }
        return decided(.annotate(marks: marks, what: marks.count == 1 ? Tongue.say("C'est dessiné", "Drawn") : Tongue.say("\(marks.count) endroits marqués", "\(marks.count) places marked")))
    }

    // MARK: The files of a folder

    /// Sorts, names or finds the files of the folder in front by what is in
    /// them. Nil when the request is something else.
    private func papers(_ task: String, request: String, app: FrontAppInfo?, timings: Timings, loosely: Bool = false, picked: PaperTask? = nil) async -> Decision? {
        func decided(_ action: PlannedAction) -> Decision { Decision(task: task, stage: .rule, p: 1, timings: timings, note: "files by content", actions: [action]) }
        guard app?.bundleId == "com.apple.finder", treeFileOverride == nil, screenProbeOverride == nil else { return nil }
        if let agreed = withLock({ () -> Tidy? in
            defer { agreedTidy = nil }
            return agreedTidy?.request == request ? agreedTidy?.plan : nil
        }) {
            await MainActor.run { DeskControls.agreedTidy = agreed }
            return decided(.openURL(url: MacControl.tidy(rename: agreed.isRename).address, browser: nil))
        }
        guard let wish = picked ?? PaperTask.read(task, loosely: loosely), let model = await readyModel() as? any ChoosingModel, let here = await DeskControls.papersInFront() else { return nil }
        if case .find(let words, _) = wish, here.files.isEmpty || !FileNames.matching(words, in: here.files.map(\.lastPathComponent)).isEmpty { return nil }
        guard !here.files.isEmpty else { return decided(.decline(reason: Tongue.say("Il n’y a pas de fichier à ranger ici.", "There are no files to sort here."))) }
        guard here.files.count <= 300 else { return decided(.decline(reason: Tongue.say("Il y a \(here.files.count) fichiers ici, c’est trop d’un coup. Sélectionnes-en une partie.", "There are \(here.files.count) files here, too many at once. Select some of them."))) }
        if case .find = wish {} else if !Tidy.mayTouch(here.folder, inside: here.names) {
            return decided(.decline(reason: Tongue.say("Je ne touche pas à ce dossier : ses fichiers servent à une app ou à un programme.", "I leave this folder alone: an app or a program needs its files.")))
        }
        send(.statusText("Je lis \(here.files.count) fichier\(here.files.count > 1 ? "s" : "")…"))
        let papers = await Task.detached { Paper.read(here.files) }.value
        func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }
        func offer(_ plan: Tidy) -> Decision {
            withLock { offeredTidy = (request, plan.question, plan) }
            return decided(.ask(question: plan.question))
        }
        switch wish {
        case .sort(let own, let named):
            if own, here.folders.count < 2 { return decided(.decline(reason: Tongue.say("Il n’y a pas encore de dossiers ici. Dis « range ces fichiers » et j’en crée.", "There are no folders here yet. Say “sort these files” and I will make some."))) }
            var goals: [(url: URL, folder: String?)] = []
            for (index, paper) in papers.enumerated() {
                if Task.isCancelled { return nil }
                if index % 5 == 0 { send(.statusText("Je choisis un dossier : \(index + 1) sur \(papers.count)…")) }
                goals.append((paper.url, try? modelWork.withLock { try Folders.pick(for: paper, own: own ? here.folders : [], model: model).folder }))
            }
            var names: [URL: String] = [:]
            if named {
                for (index, paper) in papers.enumerated() where goals[index].folder != nil {
                    if Task.isCancelled { return nil }
                    send(.statusText("Je cherche un nom : \(index + 1) sur \(papers.count)…"))
                    names[paper.url] = (try? modelWork.withLock { try model.name(for: paper) }) ?? nil
                }
            }
            let plan = Tidy.sorted(goals, names: names, in: here.folder, exists: exists)
            return plan.moves.isEmpty ? decided(.decline(reason: Tongue.say("Je ne sais pas où ranger ces fichiers.", "I don’t know where to put these files."))) : offer(plan)
        case .rename:
            var names: [(url: URL, name: String?)] = []
            for (index, paper) in papers.enumerated() {
                if Task.isCancelled { return nil }
                send(.statusText("Je cherche un nom : \(index + 1) sur \(papers.count)…"))
                names.append((paper.url, (try? modelWork.withLock { try model.name(for: paper) }) ?? nil))
            }
            let plan = Tidy.renamed(names, in: here.folder, exists: exists)
            return plan.moves.isEmpty ? decided(.decline(reason: Tongue.say("Je ne trouve pas de meilleur nom à ces fichiers.", "I can’t find better names for these files."))) : offer(plan)
        case .find(let words, let open):
            var found = try? modelWork.withLock { try PaperSearch.find(words, in: papers, model: model) }
            // "Le véto" is written nowhere: LFM3 knows what such a paper says.
            if found?.p ?? 0 < PaperSearch.threshold, let again = try? modelWork.withLock({ try PaperSearch.find(words, near: model.wordsIn(paper: PaperSearch.known(words)), in: papers, model: model) }), again.p > found?.p ?? 0 { found = again }
            // Not a word for a paper, nor sure: it may be something else.
            if loosely, found?.p ?? 0 < PaperSearch.threshold { return nil }
            guard let index = found?.index else { return decided(.decline(reason: Tongue.say("Je ne vois rien qui ressemble à « \(words) » dans ce dossier.", "I see nothing like “\(words)” in this folder."))) }
            let url = papers[index].url
            _ = await DeskControls.show(url)
            if found?.p ?? 0 < PaperSearch.threshold { return decided(.answer(text: Tongue.say("Peut-être « \(url.lastPathComponent) » ? Je l’ai sélectionné.", "Maybe “\(url.lastPathComponent)”? I selected it."))) }
            if open { var steps = decided(.openURL(url: MacControl.select(url.lastPathComponent, .one).address, browser: nil)); steps.actions.append(.press(KeyCombo(machine: "cmd+o")!)); return steps }
            return decided(.answer(text: Tongue.say("C’est « \(url.lastPathComponent) ». Je l’ai sélectionné.", "It’s “\(url.lastPathComponent)”. I selected it.")))
        }
    }

    /// "Fais un tableau de toutes ces factures", "combien j'ai payé
    /// d'électricité cette année ?", "compare ces devis", "compare les hôtels
    /// que j'ai ouverts". See Pile.swift and OpenTabs.swift.
    private func pile(_ task: String, app: FrontAppInfo?, pid: pid_t?, timings: Timings, picked: Pile.Wish? = nil, tabs: OpenTabs.Wish? = nil) async -> Decision? {
        guard treeFileOverride == nil, screenProbeOverride == nil else { return nil }
        func said(_ action: PlannedAction) -> Decision { Decision(task: task, stage: .rule, p: 1, timings: timings, note: "a pile of papers", actions: [action]) }
        if isWebBrowser(app?.bundleId), let pid, let wish = tabs ?? OpenTabs.read(task) {
            guard let model = await readyModel() as? any ChoosingModel else { return nil }
            send(.statusText("Je lis tes onglets…"))
            let front = LongPage.text(pid: pid)
            let pages = await OpenTabs.pages(pid: pid) { [self] in send(.statusText(Tongue.say("Je lis l’onglet \($0) sur \($1)…", "Reading tab \($0) of \($1)…"))) }
            guard pages.count > 1 else { return said(.decline(reason: Tongue.say("Je ne vois qu’un onglet ici. Ouvre les pages à comparer dans la même fenêtre.", "I only see one tab here. Open the pages to compare in the same window."))) }
            send(.statusText(Tongue.say("Je compare…", "Comparing…")))
            guard let table = try? modelWork.withLock({ try OpenTabs.table(wish, pages: pages, model: model, front: front) }), table.rows.count > 2 else { return said(.decline(reason: Tongue.say("Je n’ai pas trouvé de quoi comparer ces onglets.", "I found nothing to compare these tabs by."))) }
            if let place = wish.app { return handOver(table, to: place, said: said, note: Tongue.say("\(table.rows.count - 1) onglets comparés dans", "\(table.rows.count - 1) tabs compared in")) }
            return said(.answer(text: OpenTabs.compared(table)))
        }
        guard let wish = picked ?? Pile.read(task), let model = await readyModel() as? any ChoosingModel else { return nil }
        var files: [URL] = []
        let isFolder = app?.bundleId == "com.apple.finder"
        if isFolder, let here = await DeskControls.papersInFront() { files = here.files }
        if files.isEmpty {
            // Not in front of a folder: all of the Mac, for one kind of bill.
            guard let about = wish.about ?? (isFolder ? "" : nil) else { return nil }
            guard !about.isEmpty else { return said(.decline(reason: Tongue.say("Il n’y a pas de document dans ce dossier.", "There are no documents in this folder."))) }
            send(.statusText(Tongue.say("Je cherche dans tes fichiers…", "Looking through your files…")))
            let scope = finderScope
            files = await Task.detached { FileFinder.bills(about, in: scope) }.value
        }
        guard files.count <= 200 else { return said(.decline(reason: Tongue.say("Il y a \(files.count) fichiers ici, c’est trop d’un coup. Sélectionnes-en une partie.", "There are \(files.count) files here, too many at once. Select some of them."))) }
        send(.statusText("Je lis \(files.count) document\(files.count > 1 ? "s" : "")…"))
        let list = files
        let papers = await Task.detached { Paper.read(list, most: Paper.wholeText) }.value
        var entries: [(entry: Pile.Entry, text: String)] = []
        for (index, paper) in papers.enumerated() {
            if Task.isCancelled { return nil }
            if index % 3 == 0 { send(.statusText(Tongue.say("Je lis les documents : \(index + 1) sur \(papers.count)…", "Reading the documents: \(index + 1) of \(papers.count)…"))) }
            if let entry = (try? modelWork.withLock { try Pile.entry(paper, wish.kind, about: wish.about, model: model) }) ?? nil { entries.append((entry, paper.text)) }
        }
        let found = Pile.sorted(entries, when: wish.when)
        let things = wish.kind == .quotes ? Tongue.say("devis", "a quote") : Tongue.say("facture", "a bill") + (wish.about.map { Tongue.say(" pour « \($0) »", " for “\($0)”") } ?? "") + (wish.when.map { " " + $0.said } ?? "")
        guard !found.entries.isEmpty else { return said(.decline(reason: Tongue.say("Je ne trouve pas de \(things) ici.", "I can’t find \(things) here."))) }
        switch wish {
        case .table(let kind, _, _, let place):
            let count = found.entries.count, sum = Pile.summed(found.entries)
            let note = kind == .quotes ? Tongue.say("\(count) devis comparés dans", "\(count) quotes compared in") : Tongue.say("\(count) facture\(count > 1 ? "s" : ""), \(sum) en tout, dans", "\(count) bill\(count > 1 ? "s" : ""), \(sum) in all, in")
            return handOver(Pile.table(found.entries, kind), to: place, said: said, note: note)
        case .total(let about, let when): return said(.answer(text: Pile.total(found.entries, about: about, when: when, twice: found.twice, undated: found.undated)))
        case .compare:
            guard found.entries.count > 1 else { return said(.decline(reason: Tongue.say("Je ne vois qu’un devis ici : « \(found.entries[0].url.lastPathComponent) ».", "I only see one quote here: “\(found.entries[0].url.lastPathComponent)”."))) }
            if ToolPick.wantsItOpen(task), let one = Pile.chosen(found.entries, task) { return said(.openURL(url: one.url.absoluteString, browser: nil)) }
            return said(.answer(text: Pile.compared(found.entries)))
        case .extreme(let end, _, _):
            if ToolPick.wantsItOpen(task), [.latest, .oldest].contains(end), let one = (end == .latest ? found.entries.last { $0.day != nil } : found.entries.first) { return said(.openURL(url: one.url.absoluteString, browser: nil)) }
            return said(Pile.extreme(found.entries, end).map { .answer(text: $0) } ?? .decline(reason: Tongue.say("Je ne trouve pas de quoi les départager.", "I find nothing to tell them apart by.")))
        }
    }

    // MARK: Words no rule knows

    /// The tool a small model hears in them, see ToolPick.swift: "l'électricité
    /// m'a coûté combien ?", in front of a folder of bills. Nil when it is
    /// none of them, and the request goes on its way.
    private func picked(_ task: String, request: String, elements: [Element], app: FrontAppInfo?, pid: pid_t?, timings: Timings, atLeast: Double = 0) async -> Decision? {
        guard treeFileOverride == nil, screenProbeOverride == nil, let place: ToolPick.Place = app?.bundleId == "com.apple.finder" ? .folder : isWebBrowser(app?.bundleId) ? .browser : .text,
            !keepsSecrets(name: app?.name, bundleId: app?.bundleId), let model = await readyModel() as? any ChoosingModel else { return nil }
        let here = place == .folder ? await DeskControls.papersInFront() : nil
        if place == .folder, here?.files.count ?? 0 < 2 { return nil }
        let written = place == .text ? await DeskControls.writtenText() : nil
        if place == .text, written == nil { return nil }
        // "Au début mets Cher Paul".
        if let written, let change = ToolPick.greeting(task, in: written) {
            return Decision(task: task, stage: .rule, p: 1, timings: timings, note: "tool: greeting", actions: [.openURL(url: MacControl.replace(change.old, change.new).address, browser: nil)])
        }
        let open = place == .browser ? pid.map(OpenTabs.titles) ?? [] : []
        // "Montre-moi plutôt celui à 94 euros": the tab with that price.
        if open.count > 1, let price = OpenTabs.pricedAt(task), let pid {
            send(.statusText("Je lis tes onglets…"))
            let pages = await OpenTabs.pages(pid: pid) { _, _ in }
            if let hit = OpenTabs.withPrice(price, in: pages), case let name = OneByOne.named(pages[hit], titles: open), let tab = open.firstIndex(of: name), OpenTabs.show(tab, pid: pid) {
                return Decision(task: task, stage: .rule, p: 1, timings: timings, note: "tool: tab by its price", actions: [.answer(text: Tongue.say("C’est « \(name) ».", "It’s “\(name)”."))])
            }
        }
        // Two of the tabs, by their names: both are read.
        let both = OpenTabs.allNamed(in: task, titles: open).map { open[$0] }
        if both.count > 1, ToolPick.wantsToldOnly(task), let pid {
            send(.statusText("Je lis tes onglets…"))
            let pages = await OpenTabs.pages(pid: pid) { _, _ in }.map { (OneByOne.named($0, titles: both), $0) }.filter { both.contains($0.0) }
            if pages.count > 1, let said = (try? modelWork.withLock { try OneByOne.answer(task, pages, model: model) }) ?? nil { return Decision(task: task, stage: .rule, p: 1, timings: timings, note: "tool: tabs by name", actions: [.answer(text: said)]) }
        }
        // Another of the tabs, by its name: that one is shown, then asked.
        if open.count > 1, ToolPick.wantsToldOnly(task), let pid, let other = OpenTabs.named(in: task, titles: open, front: app?.title), OpenTabs.show(other, pid: pid) {
            try? await Task.sleep(for: .milliseconds(300))
            var text = ""
            for _ in 0..<20 where text.count < 80 { text = LongPage.text(pid: pid) ?? ""; if text.count < 80 { try? await Task.sleep(for: .milliseconds(150)) } }
            let part = LongPage.passages(Planted.without(text).text, for: task)
            if text.count > 80, let said = (try? modelWork.withLock { try model.answer(task, from: part, progress: nil) })?.text { return Decision(task: task, stage: .model, p: 1, timings: timings, note: "tool: another tab", actions: [.answer(text: said)]) }
        }
        // "Et ils me prennent combien par mois ?": the paper just read.
        if place == .folder, ToolPick.onlyAsks(request), let more = ToolPick.goesOn(request),
            let paper = withLock({ lastPaper.flatMap { uptimeMs() - $0.at < 180_000 ? $0.url : nil } }), here?.files.contains(paper) == true,
            ToolPick.isStillAbout(Paper.read([paper], most: Paper.wholeText).first?.text ?? "", request),
            let told = await fromFolder(more, files: [paper], model: model, timings: timings) { return told }
        // "Et la fibre ?", after the electricity: the same question.
        let last = withLock { lastPicked.flatMap { uptimeMs() - $0.at < 180_000 && $0.place == place ? $0 : nil } }
        var tool: ToolPick.Tool, about: String?, when = ToolPick.when(task), isGuess = false
        if let last, let next = ToolPick.next(request), [.total, .extreme].contains(last.tool) {
            (tool, about, when) = (last.tool, next, when ?? last.when)
        } else if let found = (try? modelWork.withLock { try ToolPick.pick(task, in: place, title: app?.title, tabs: open, model: model) }) ?? nil, found.p >= atLeast {
            tool = found.tool
        } else if let written, let change = ToolPick.moved(task, in: written) {
            return Decision(task: task, stage: .rule, p: 1, timings: timings, note: "tool: a day moved", actions: [.openURL(url: MacControl.replace(change.old, change.new).address, browser: nil)])
        } else if place == .folder, ToolPick.asks(task), atLeast == 0 || ToolPick.onlyAsks(task) {
            tool = Pile.speaksOfQuotes(app?.title ?? "") && Pile.compares(task) ? .quotes : .read
        } else if place == .browser, open.count > 2, ToolPick.meansOneOfThem(task) {
            (tool, isGuess) = (.tabs, true)
        } else if place == .browser, ToolPick.onlyAsks(task), ToolPick.isOwn(task), let pid, let page = LongPage.text(pid: pid),
            let said = try? modelWork.withLock({ try model.sure(["Does the text on the screen contain the answer to this question?"], about: "Question in \(Tongue.current == .english ? "English" : "French"): \"\(task)\"\nText on the screen:\n\(page.prefix(4_000))") })[0], said < 0.3 {
            tool = .own
        } else { return nil }
        // A command the Finder has under that very name.
        if [.table, .sort, .rename].contains(tool), let pid, menuDecision(task, screen: elements, frontApp: app, timings: timings, totalStarted: .now(), menus: { menuCommands(pid: pid) }) != nil { return nil }
        func words() -> String? { (try? modelWork.withLock { try ToolPick.about(task, model: model) }) ?? nil }
        func remembered(_ decision: Decision?) -> Decision? {
            if decision != nil { withLock { lastPicked = (tool, when, place, uptimeMs()) } }
            return decision
        }
        switch tool {
        case .total:
            return remembered(await pile(task, app: app, pid: pid, timings: timings, picked: .total(about: about ?? ToolPick.spentOn(task) ?? words().flatMap { ToolPick.saysNothing($0) ? nil : $0 }, when: when)))
        case .extreme:
            // Quotes have no bill among them: they are compared.
            if Pile.speaksOfQuotes((app?.title ?? "") + " " + task) { return await pile(task, app: app, pid: pid, timings: timings, picked: .compare) }
            return remembered(await pile(task, app: app, pid: pid, timings: timings, picked: .extreme(ToolPick.end(task), about: about ?? ToolPick.billFor(task), when: when)))
        case .quotes:
            // "Y en a un qui veut un acompte ?": neither the price nor the time.
            if ToolPick.asks(task), !Pile.compares(task), let told = await fromEach(task, files: here?.files ?? [], model: model, timings: timings) { return told }
            return await pile(task, app: app, pid: pid, timings: timings, picked: .compare)
        case .table:
            let said = task.lowercased(), isQuotes = Pile.speaksOfQuotes(task)
            return await pile(task, app: app, pid: pid, timings: timings, picked: .table(isQuotes ? .quotes : .bills, about: nil, when: when, app: said.contains("excel") ? "Excel" : "Numbers"))
        case .read:
            if let told = await fromFolder(task, files: here?.files ?? [], model: model, timings: timings) { return told }
            return await fromEach(task, files: here?.files ?? [], model: model, timings: timings)
        case .find: return await papers(task, request: request, app: app, timings: timings, picked: .find(words() ?? task, open: false))
        case .sort: return await papers(task, request: request, app: app, timings: timings, picked: .sort(own: false))
        case .rename: return await papers(task, request: request, app: app, timings: timings, picked: .rename)
        case .form:
            guard elements.filter({ ["AXTextField", "AXTextArea", "AXComboBox"].contains($0.role) && $0.place != nil }).count >= 2 else { return nil }
            return await filled(task, words: ToolPick.with(task) ?? words() ?? "mes papiers", elements: elements, app: app, pid: pid, timings: timings)
        case .tabs:
            guard open.count > 1 else { return nil }
            if ToolPick.asks(task) || ToolPick.meansOneOfThem(task), let pid {
                send(.statusText("Je lis tes onglets…"))
                let front = LongPage.text(pid: pid)
                let pages = await OpenTabs.pages(pid: pid) { [self] in send(.statusText(Tongue.say("Je lis l’onglet \($0) sur \($1)…", "Reading tab \($0) of \($1)…"))) }
                let alike = (try? modelWork.withLock { try OpenTabs.alike(pages, front: front, model: model) }) ?? pages
                if alike.count > 1, let said = (try? modelWork.withLock {
                    try OneByOne.answer(task, alike.map { (OneByOne.named($0, titles: open), $0) }, model: model) ?? OpenTabs.answer(task, pages: alike, front: nil, model: model)
                }) ?? nil {
                    // "Reviens sur celui qui a la meilleure note": there, too.
                    if !ToolPick.onlyAsks(task), let best = OpenTabs.named(in: said.split(separator: "\n").first.map(String.init) ?? "", titles: open, front: nil) { _ = OpenTabs.show(best, pid: pid) }
                    return Decision(task: task, stage: .model, p: 1, timings: timings, note: "tool: tabs asked", actions: [.answer(text: said)])
                }
            }
            if isGuess || ToolPick.onlyAsks(task) { return nil }
            return await pile(task, app: app, pid: pid, timings: timings, tabs: OpenTabs.Wish(things: nil, columns: [], app: nil))
        case .words: return Decision(task: task, stage: .model, p: 1, timings: timings, note: "tool: words", actions: [.answer(text: await DeskControls.countedWords())])
        case .proofread: return Decision(task: task, stage: .model, p: 1, timings: timings, note: "tool: proofread", actions: [.openURL(url: MacControl.proofread.address, browser: nil)])
        case .change:
            guard let written, let change = (try? modelWork.withLock { try ToolPick.change(task, in: written, model: model) }) ?? nil else { return nil }
            return Decision(task: task, stage: .model, p: 1, timings: timings, note: "tool: change", actions: [.openURL(url: MacControl.replace(change.old, change.new).address, browser: nil)])
        case .own:
            guard let answer = await fromPaper((task, words() ?? task), progress: nil), case .answer = answer else { return nil }
            return Decision(task: task, stage: .model, p: 1, timings: timings, note: "tool: own", actions: [answer])
        case .recipe:
            // Answered from the page, by the same code as "pour six personnes".
            guard let people = Recipe.people(in: task), let page = pid.flatMap({ LongPage.text(pid: $0) }),
                let told = try? modelWork.withLock({ try Recipe.answer(Tongue.current == .english ? "the ingredients for \(people) people" : "les ingrédients pour \(people) personnes", page: { page }, table: { try model.table($0, from: $1) }) }) else { return nil }
            return Decision(task: task, stage: .model, p: 1, timings: timings, note: "tool: recipe", actions: [.answer(text: told)])
        }
    }

    /// "Regarde, je te montre", "c'est fini", "fais pareil pour les autres".
    private func shown(_ task: String, elements: [Element], app: FrontAppInfo?, pid: pid_t?, timings: inout Timings) async -> Decision? {
        let watch = withLock { shownWatch }, started = timings
        func said(_ text: String, asks: Bool = false) -> Decision {
            Decision(task: task, stage: .rule, p: 1, timings: started, note: "shown by hand", actions: [asks ? .ask(question: text) : .answer(text: text)])
        }
        let all = shownStore?.all ?? [], last = withLock { lastShown }
        // What was missing for one document: said now, or left.
        if let (gap, _) = withLock({ () -> (gap: Shown.Gap, question: String)? in defer { askedGap = nil }; return askedGap }) {
            if task.contains(gap.paper), task.lowercased().hasPrefix(Tongue.say("laisse", "leave")) {
                guard let next = nextGap() else { return said(Tongue.say("D’accord, je te le laisse.", "All right, I’ll leave it to you.")) }
                return said(next, asks: true)
            }
            if let value = gap.value(in: task) {
                withLock {
                    doneNote = last?.shown.rows == nil ? Tongue.say("« \(gap.paper) » est fait.", "“\(gap.paper)” is done.") : Tongue.say("« \(gap.paper) » : c’est fait.", "“\(gap.paper)”: done.")
                    (doneNoteStays, doneAsks, underWay) = (true, true, nil)
                }
                // Said once for all the lines that call it so, and for the next time.
                if gap.unlisted != nil, var shown = last?.shown {
                    shown.learn(gap, is: value)
                    shown.done = shownStore?.all.first { $0.id == shown.id }?.done ?? shown.done
                    shownStore?.keep(shown)
                    let alike = withLock { () -> [Shown.Gap] in
                        defer { gaps.removeAll { $0.field == gap.field && $0.unlisted == gap.unlisted } }
                        lastShown?.shown = shown
                        return gaps.filter { $0.field == gap.field && $0.unlisted == gap.unlisted }
                    }
                    if !alike.isEmpty {
                        return await carryOut(shown, times: ([gap] + alike).map { shown.sending($0.with(value), paper: $0.paper) }, left: [], lacking: [], already: "", goesOn: true, task, elements: elements, app: app, pid: pid, timings: &timings)
                    }
                }
                return await relayDecision(RelayRun(Relay(parts: Shown.run([(last?.shown).map { $0.sending(gap.with(value), paper: gap.paper).map { var step = $0; (step.mark, step.turn) = (gap.steps.first?.mark, last?.shown.turn(1, of: 1)); return step } } ?? gap.with(value)]))), elements: elements, app: app, pid: pid, timings: &timings)
            }
            // Something else was said: it stays to be asked.
            withLock { gaps.insert(gap, at: 0) }
        }
        guard let ask = Shown.read(task, watching: watch != nil) ?? Shown.named(task, in: all).map({ _ in .again }) else { return nil }
        let known = Shown.named(task, in: all) ?? last?.shown ?? all.max { $0.made < $1.made }
        switch ask {
        case .watch(let name):
            guard canAct, configureLiveTap() else { return said(Self.liveTapUnavailableMessage) }
            let new = ShownWatch(name: name, ownPid: ownPid) { [weak self] step in self?.send(.statusText(Tongue.say("Je regarde : \(step.title)", "Watching: \(step.title)"))) }
            withLock { shownWatch = new }
            // Read by then; and what is to be shown may lie under it.
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(2.2))
                guard let self, withLock({ shownWatch === new }) else { return }
                send(.makeWay)
            }
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(ShownWatch.longest))
                guard let self else { return }
                withLock { if shownWatch === new { shownWatch = nil } }
            }
            return said(Tongue.say("Je regarde. Fais-le une fois, puis dis « c’est fini ».", "I’m watching. Do it once, then say “done”."))
        case .done:
            guard let watch else { return nil }
            withLock { shownWatch = nil }
            let seen = await watch.finish()
            guard !seen.steps.isEmpty else { return said(Tongue.say("Je n’ai rien vu que je sache refaire.", "I saw nothing I could do again.")) }
            var shown = Shown(name: watch.name ?? app?.title ?? seen.steps[0].appName, steps: seen.steps)
            let written = seen.steps.reduce(into: [String: String]()) { if case .write(let text, let field) = $1.act { $0[field] = text } }
            // Looked at in the app it was sent from, or not known.
            if let last = seen.steps.last, app?.bundleId?.lowercased() == last.app.lowercased() { shown.empties = !written.isEmpty && !Shown.isStillThere(Array(written.keys), Array(written.values), screen: elements) { $0.ref.flatMap { AXActions.text($0.element) } } }
            var left: [URL] = [], unread = "", lines = 0
            if let (table, found) = seen.tables.lazy.compactMap({ table in shown.read(from: table).map { (table, $0) } }).first {
                shown = found
                lines = found.lines(of: table).filter { found.done?.contains($0.mark) != true }.count
                withLock { lastTable = table }
            } else if let list = seen.list, let found = shown.read(from: list.lines, list: list.app) {
                shown = found
                lines = found.lines(of: list.lines).filter { found.done?.contains($0.mark) != true }.count
                withLock { lastTable = list.lines }
            } else if let paper = seen.paper {
                send(.statusText(Tongue.say("Je lis « \(paper.lastPathComponent) »…", "Reading “\(paper.lastPathComponent)”…")))
                let text = await Task.detached { Paper.read(paper, most: Paper.wholeText).text }.value
                shown = shown.read(from: paper, text: text)
                if !shown.isBlind, !shown.blanks.isEmpty {
                    if let model = await readyModel() as? any ChoosingModel { shown = (try? modelWork.withLock { try shown.judging(text, model: model) }) ?? shown }
                    left = seen.folder.filter { $0.standardizedFileURL != paper.standardizedFileURL && Paper.isReadable($0) }
                } else if shown.steps.contains(where: { if case .write = $0.act { true } else { false } }) {
                    // Nothing ties what was typed to it: the others would all get the same.
                    unread = text.count > 20
                        ? Tongue.say("\nJe n’ai rien retrouvé de ce que tu as écrit dans « \(paper.lastPathComponent) » : je ne le ferai pas pour les autres documents.", "\nI found nothing of what you wrote in “\(paper.lastPathComponent)”, so I won’t do it for the other documents.")
                        : Tongue.say("\nJe n’arrive pas à lire « \(paper.lastPathComponent) » : je ne le ferai pas pour les autres documents. Montre-moi avec un autre.", "\nI can’t read “\(paper.lastPathComponent)”, so I won’t do it for the other documents. Show me with another one.")
                }
            }
            // Another file than the document: which one, nobody would know the next time.
            if let file = shown.otherFile {
                return said(shown.told + Tongue.say("\nTu as joint « \(file) », qui n’est pas le document ouvert : je ne sais pas le refaire. Ouvre d’abord dans Aperçu le document à joindre, puis montre-moi.", "\nYou attached “\(file)”, which isn\u{2019}t the document that was open, so I can\u{2019}t do it again. Open the document to attach in Preview first, then show me."))
            }
            // Done by hand is done.
            if let paper = shown.paper, let mark = Shown.mark(of: paper) { shown.done = [mark] }
            withLock { lastShown = (shown, left) }
            shownStore?.keep(shown)
            let doubt = seen.unclear == 0 ? "" : Tongue.say("\nJe n’ai pas compris \(seen.unclear) de tes clics : vérifie que rien ne manque.", "\nI didn’t understand \(seen.unclear) of your clicks: check that nothing is missing.")
            guard !left.isEmpty || lines > 0 else { return said(shown.told + doubt + unread + Tongue.say("\nPour le refaire, dis « \(shown.name) ».", "\nTo do it again, say “\(shown.name)”.")) }
            let question = shown.told + doubt + "\n" + shown.goOn(max(left.count, lines))
            withLock { offeredShown = question }
            return said(question, asks: true)
        case .others:
            guard let last else { return nil }
            if last.shown.rows != nil, let table = withLock({ lastTable }) { return await redo(last.shown, in: table, goesOn: true, task, elements: elements, app: app, pid: pid, timings: &timings) }
            let done = Set(shownStore?.all.first { $0.id == last.shown.id }?.done ?? []).union(withLock { refused })
            let left = last.left.filter { Shown.mark(of: $0).map(done.contains) != true }
            if left.isEmpty, let question = nextGap() { return said(question, asks: true) }
            guard !left.isEmpty else { return said(Tongue.say("Il ne reste aucun document à faire.", "There are no documents left to do.")) }
            return await redo(last.shown, for: left, goesOn: true, task, elements: elements, app: app, pid: pid, timings: &timings)
        case .with(let words):
            guard let known, let times = Optional(words.map { known.with($0) }), !times.contains(where: { $0 == nil }) else { return nil }
            return await relayDecision(RelayRun(Relay(parts: Shown.run(times.compactMap { $0 }))), elements: elements, app: app, pid: pid, timings: &timings)
        case .again:
            guard let known else { return nil }
            if known.rows != nil {
                guard let table = await Task.detached(operation: { SheetTable.read(for: known) }).value else { return said(known.rows?.list != nil ? Tongue.say("Ouvre ta liste, puis redis-le.", "Open your list, then say it again.") : Tongue.say("Ouvre ton tableau dans Numbers, puis redis-le.", "Open your table in Numbers, then say it again.")) }
                return await redo(known, in: table, task, elements: elements, app: app, pid: pid, timings: &timings)
            }
            // Of documents: the one that is open, the one that is chosen, or all of the folder.
            if !known.blanks.isEmpty {
                let open = app?.bundleId?.lowercased() == "com.apple.preview" ? await MainActor.run { pid.flatMap { DeskControls.placeInFront(pid: $0) } } : nil
                if let open, open.isFileURL, Paper.isReadable(open) { return await redo(known, for: [open], task, elements: elements, app: app, pid: pid, timings: &timings) }
                let here = await DeskControls.pickedInFront()
                guard let here, !here.files.isEmpty else { return said(Tongue.say("Ouvre le document dans Aperçu, ou son dossier dans le Finder, puis redis-le.", "Open the document in Preview, or its folder in the Finder, then say it again.")) }
                return await redo(known, for: (here.picked.map { [$0] } ?? here.files).filter(Paper.isReadable), rest: here.picked.map { one in here.files.filter { $0 != one && Paper.isReadable($0) } } ?? [], task, elements: elements, app: app, pid: pid, timings: &timings)
            }
            return await relayDecision(RelayRun(Relay(parts: Shown.run([known.steps]))), elements: elements, app: app, pid: pid, timings: &timings)
        case .list: return said(Shown.listed(all))
        case .forget(let name):
            guard let name else { shownStore?.clear(); withLock { lastShown = nil }; return said(Tongue.say("C’est oublié.", "Forgotten.")) }
            guard let one = Shown.named(name, in: all) else { return nil }
            shownStore?.forget(one.id)
            return said(Tongue.say("« \(one.name) » : oublié.", "“\(one.name)”: forgotten."))
        }
    }

    /// Read first, all of them, then done one after the other.
    private func redo(_ shown: Shown, for papers: [URL], rest others: [URL] = [], goesOn: Bool = false, _ task: String, elements: [Element], app: FrontAppInfo?, pid: pid_t?, timings: inout Timings) async -> Decision? {
        guard let model = await readyModel() as? any ChoosingModel, let example = shown.paper else { return nil }
        nonisolated(unsafe) let mind = model
        // None is entered twice, unless that is what is asked.
        let done = Set(Shown.insists(task) ? [] : (shownStore?.all.first { $0.id == shown.id } ?? shown).done ?? [])
        let marks = Dictionary(papers.map { ($0, Shown.mark(of: $0)) }, uniquingKeysWith: { one, _ in one })
        let before = papers.filter { paper in marks[paper]?.map(done.contains) ?? false }, papers = papers.filter { !before.contains($0) }
        let already = switch before.count {
        case 0: ""
        case 1: Tongue.say(" « \(before[0].lastPathComponent) » était déjà fait.", " “\(before[0].lastPathComponent)” was already done.")
        default: Tongue.say(" \(before.count) étaient déjà faits.", " \(before.count) were already done.")
        }
        guard !papers.isEmpty else {
            let all = before.count == 1 ? Tongue.say("« \(before[0].lastPathComponent) » est déjà fait.", "“\(before[0].lastPathComponent)” is already done.") : Tongue.say("Ces \(before.count) documents sont déjà faits.", "These \(before.count) documents are already done.")
            return Decision(task: task, stage: .rule, p: 1, timings: timings, note: "shown by hand", actions: [.answer(text: before.isEmpty ? Tongue.say("Je ne vois aucun document à lire ici.", "I see no document to read here.") : all + Tongue.say(" Pour le refaire : « \(shown.name) quand même ».", " To do it again: “\(shown.name) anyway”."))])
        }
        let (times, left, lacking) = await Task.detached { [self] () -> ([[Shown.Step]], [String], [Shown.Gap]) in
            let first = Paper.read(example, most: Paper.wholeText).text
            var times: [[Shown.Step]] = [], left: [String] = [], lacking: [Shown.Gap] = []
            // Only to be sent as they are.
            if !shown.needsReading { return (papers.map { Shown.placed(shown.sending(shown.steps, paper: $0.lastPathComponent), for: $0, mark: marks[$0] ?? nil) }, [], []) }
            // Without the example there is nothing to go by.
            guard first.count > 20 else { return ([], papers.map { "« \($0.lastPathComponent) »" }, []) }
            for (index, url) in papers.enumerated() {
                if Task.isCancelled { return ([], [], []) }
                send(.statusText(Tongue.say("Je lis « \(url.lastPathComponent) » (\(index + 1) sur \(papers.count))…", "Reading “\(url.lastPathComponent)” (\(index + 1) of \(papers.count))…")))
                let text = Paper.read(url, most: Paper.wholeText).text
                guard text.count > 20, let done = try? modelWork.withLock({ try shown.filled(from: text, shown: first, model: mind) }) else { left.append("« \(url.lastPathComponent) »"); continue }
                let mark = marks[url] ?? nil
                if done.missing.isEmpty { times.append(Shown.placed(shown.sending(done.steps, paper: url.lastPathComponent), for: url, mark: mark)) } else if let gap = try? modelWork.withLock({ try shown.gap(in: url.lastPathComponent, text: text, shown: first, done: (Shown.placed(done.steps, for: url, mark: mark), done.missing), model: mind) }) {
                    lacking.append(gap)
                } else { left.append("« \(url.lastPathComponent) » (\(done.missing.joined(separator: ", ")))") }
            }
            return (times, left, lacking)
        }.value
        withLock { lastShown = (shown, papers + others) }
        return await carryOut(shown, times: times, left: left, lacking: lacking, already: already, goesOn: goesOn, task, elements: elements, app: app, pid: pid, timings: &timings)
    }

    /// The same for the lines of a table: nothing to read, each cell has its field.
    private func redo(_ shown: Shown, in table: [[String]], goesOn: Bool = false, _ task: String, elements: [Element], app: FrontAppInfo?, pid: pid_t?, timings: inout Timings) async -> Decision? {
        func said(_ text: String) -> Decision { Decision(task: task, stage: .rule, p: 1, timings: timings, note: "shown by hand", actions: [.answer(text: text)]) }
        let done = Set(Shown.insists(task) ? [] : (shownStore?.all.first { $0.id == shown.id } ?? shown).done ?? []).union(goesOn ? withLock { refused } : [])
        let all = shown.lines(of: table), lines = all.filter { !done.contains($0.mark) }, before = all.count - lines.count
        guard !all.isEmpty else { return said(Tongue.say("Je ne vois aucune ligne à saisir dans ce tableau.", "I see no line to enter in this table.")) }
        if lines.isEmpty, goesOn, let question = nextGap() { return Decision(task: task, stage: .rule, p: 1, timings: timings, note: "shown by hand", actions: [.ask(question: question)]) }
        guard !lines.isEmpty else { return said(Tongue.say("Toutes les lignes sont déjà faites. Pour les refaire : « \(shown.name) quand même ».", "All the lines are already done. To do them again: “\(shown.name) anyway”.")) }
        var times: [[Shown.Step]] = [], left: [String] = [], lacking: [Shown.Gap] = []
        for line in lines {
            let filled = shown.filled(line, in: table)
            if filled.missing.isEmpty { times.append(shown.sending(filled.steps, paper: line.name)) } else if let gap = shown.gap(in: line, of: table, done: filled) { lacking.append(gap) } else { left.append("« \(line.name) » (\(filled.missing.joined(separator: ", ")))") }
        }
        withLock { (lastShown, lastTable) = ((shown, []), table) }
        let already = before == 0 || goesOn ? "" : before == 1 ? Tongue.say(" Une ligne était déjà faite.", " One line was already done.") : Tongue.say(" \(before) lignes étaient déjà faites.", " \(before) lines were already done.")
        return await carryOut(shown, times: times, left: left, lacking: lacking, already: already, goesOn: goesOn, task, elements: elements, app: app, pid: pid, timings: &timings)
    }

    /// One after the other, then what is left and what is missing.
    private func carryOut(_ shown: Shown, times: [[Shown.Step]], left: [String], lacking: [Shown.Gap], already: String, goesOn: Bool, _ task: String, elements: [Element], app: FrontAppInfo?, pid: pid_t?, timings: inout Timings) async -> Decision? {
        var times = times
        withLock {
            // What was missing for the ones read before is still to be asked.
            gaps = (goesOn ? gaps.filter { gap in !lacking.contains { $0.paper == gap.paper } } : []) + lacking
            if !goesOn { refused = [] }
            askedGap = nil
        }
        let rest = left.isEmpty ? "" : Tongue.say(" Je te laisse \(left.joined(separator: ", ")) : je n’y ai pas trouvé ce qu’il faut.", " I’m leaving you \(left.joined(separator: ", ")): I didn’t find what is needed there.")
        if times.isEmpty, let question = nextGap(after: (already + rest).trimmingCharacters(in: .whitespaces)) { return Decision(task: task, stage: .model, p: 1, timings: timings, note: "shown by hand", actions: [.ask(question: question)]) }
        guard !times.isEmpty else { return Decision(task: task, stage: .model, p: 1, timings: timings, note: "shown by hand", actions: [.answer(text: (already.isEmpty ? shown.rows != nil ? Tongue.say("Je n’ai rien trouvé à saisir dans ce tableau.", "I found nothing to enter in this table.") : Tongue.say("Je n’ai rien trouvé à saisir dans ces documents.", "I found nothing to enter in these documents.") : Tongue.say("Rien de nouveau à saisir.", "Nothing new to enter.")) + already + rest)]) }
        withLock {
            (sought, pressedOn, soughtNone) = (nil, nil, [])
            afterDone = rest + already
            toDo = times.count
            doneNote = Tongue.say("C’est fait pour \(shown.counted(times.count)).", "Done for \(shown.counted(times.count)).") + rest + already
            // It says what was entered: the person may look later.
            doneNoteStays = true
            doneAsks = true
            (underWay, linesFirst, linesBefore, linesMark, lastHeld, lostSince, paperUnderWay, justTaken) = (nil, nil, nil, nil, nil, nil, nil, nil)
        }
        for index in times.indices {
            for place in times[index].indices { times[index][place].turn = shown.turn(index + 1, of: times.count) }
        }
        return await relayDecision(RelayRun(Relay(parts: Shown.run(times))), elements: elements, app: app, pid: pid, timings: &timings)
    }

    /// The question about the next document that lacks one value, after what
    /// there is to say; nil when there is none.
    private func nextGap(after note: String = "") -> String? {
        withLock {
            guard !gaps.isEmpty else { return nil }
            let gap = gaps.removeFirst(), question = (note.isEmpty ? "" : note + "\n") + gap.question
            askedGap = (gap, question)
            return question
        }
    }

    /// A document the site refused: it is the person's, and the others go on if
    /// they say so.
    private func notTaken(_ why: String, _ run: RelayRun, mark: String? = nil) -> PlannedAction {
        func marks(_ parts: some Sequence<Relay.Part>) -> [String] {
            parts.reduce(into: []) { if case .redo(let step) = $1, let mark = step.mark, $0.last != mark { $0.append(mark) } }
        }
        if let mark, let id = withLock({ lastShown?.shown.id }) { shownStore?.undid(mark, id) }
        let this = mark ?? withLock { underWay?.mark }, all = marks(run.relay.parts), place = this.flatMap(all.firstIndex) ?? 0, after = all.count - place - 1
        withLock {
            if let this { refused.insert(this) }
            (doneNote, doneNoteStays, doneAsks, underWay) = (nil, false, false, nil)
        }
        let shown = withLock { lastShown?.shown }, count = shown?.counted(place) ?? "\(place)"
        let text = (place == 0 ? "" : Tongue.say("C’est fait pour \(count). ", "Done for \(count). ")) + why + Tongue.say(" Je te le laisse.", " I’m leaving it to you.")
        guard after > 0 else { return nextGap(after: text).map { .ask(question: $0) } ?? .answer(text: text) }
        let question = text + "\n" + (shown?.goOn(after) ?? "")
        withLock { offeredShown = question }
        return .ask(question: question)
    }

    private static func notThrough(_ paper: String, _ line: String) -> String {
        Tongue.say("« \(paper) » n’est sans doute pas passé. Le site dit : « \(line) »", "“\(paper)” probably did not go through. The site says: “\(line)”")
    }

    /// The steps for this document are all done: it is not to be entered again.
    private func finishedUnderWay() {
        guard let one = withLock({ () -> (shown: String, mark: String, request: ObjectIdentifier?)? in defer { underWay = nil }; return underWay }) else { return }
        shownStore?.did(one.mark, one.shown)
    }

    /// The document it is at, for a task that is done for several.
    private static func turned(_ turn: String) -> [Step] {
        [Step(title: "Understand", status: .completed), Step(title: "Find target", status: .completed), Step(title: turn, status: .current)]
    }

    /// "Fais ce test": how to play is in the rules on the page. See Game.swift.
    private func game(_ task: String, app: FrontAppInfo?, pid: pid_t?, timings: Timings) async -> Decision? {
        guard treeFileOverride == nil, screenProbeOverride == nil, Game.isAsked(task), isWebBrowser(app?.bundleId), let pid,
            let page = LongPage.text(pid: pid), let model = await readyModel() as? any ChoosingModel else { return nil }
        send(.statusText(Tongue.say("Je lis les règles…", "Reading the rules…")))
        guard let read = (try? modelWork.withLock { try Game.read(task, title: app?.title, page: page, model: model) }) ?? nil else { return nil }
        let hue = read.game == .colour ? Game.awaited(task, page: page) : nil
        return Decision(task: task, stage: .model, p: read.p, timings: timings, note: "game: \(read.game.rawValue)", actions: [.openURL(url: MacControl.play(read.game, hue).address, browser: nil)])
    }

    /// "Il finit quand, mon contrat de travail ?", in front of the folder it is
    /// in. Nil when no paper there says it.
    private func fromFolder(_ question: String, files: [URL], model: any ChoosingModel, timings: Timings) async -> Decision? {
        guard files.count <= 200 else { return nil }
        send(.statusText("Je lis \(files.count) document\(files.count > 1 ? "s" : "")…"))
        let papers = await Task.detached { Paper.read(files, most: Paper.wholeText) }.value
        guard let likely = papers.count == 1 ? [0] : try? modelWork.withLock({ try PaperSearch.likely(question, in: papers, model: model) }) else { return nil }
        for index in likely {
            if Task.isCancelled { return nil }
            // "Elle date de quand, ma vidange": what a bill is dated is what is
            // meant, and the code reads that better than a model.
            let day = Pile.dated(papers[index].text).map { (Tongue.current == .english ? "Date of this document: " : "Date de ce document : ") + $0 + "\n" } ?? ""
            let part = day + LongPage.passages(Planted.without(papers[index].text).text, for: question)
            guard let p = try? modelWork.withLock({ try model.holdsAnswer(part, to: question) }), p >= (likely.count == 1 ? 0.3 : 0.5),
                let said = try? modelWork.withLock({ try model.answer(question, from: part, progress: nil) }).text, !Eyes.missedIt(said) else { continue }
            withLock { lastPaper = (papers[index].url, uptimeMs()) }
            return Decision(task: question, stage: .model, p: p, timings: timings, note: "tool: read", actions: [.answer(text: said + Tongue.say("\n(D’après « \(papers[index].url.lastPathComponent) ».)", "\n(From “\(papers[index].url.lastPathComponent)”.)"))])
        }
        return nil
    }

    /// The same thing looked up in each of a few papers, then answered.
    private func fromEach(_ question: String, files: [URL], model: any ChoosingModel, timings: Timings) async -> Decision? {
        guard (2...8).contains(files.count) else { return nil }
        send(.statusText("Je compare \(files.count) documents…"))
        let texts = await Task.detached { Paper.read(files, most: Paper.wholeText) }.value.map { Planted.without($0.text).text }.filter { $0.count > 40 }
        guard texts.count > 1, let said = (try? modelWork.withLock {
            try OneByOne.answer(question, texts.map { (try model.issuer(of: $0) ?? OneByOne.named($0, titles: []), $0) }, model: model) ?? OpenTabs.answer(question, pages: texts, front: nil, model: model)
        }) ?? nil else { return nil }
        return Decision(task: question, stage: .model, p: 1, timings: timings, note: "tool: each paper", actions: [.answer(text: said)])
    }

    /// The form in front, filled from their papers.
    private func filled(_ task: String, words: String, elements: [Element], app: FrontAppInfo?, pid: pid_t?, timings: Timings) async -> Decision {
        let made = await formFromPaper(words, elements: elements, app: app)
        var decision = Decision(task: task, stage: .rule, p: 1, timings: timings, note: "a file of the Mac", actions: [.decline(reason: made.problem ?? Tongue.say("Je ne vois pas de champ vide à remplir ici.", "I see no empty field to fill in here."))])
        if let fieldTask = made.task, let step = await firstFieldStep(fieldTask, elements: elements, app: app, pid: pid), let action = Self.action(step) {
            decision = Decision(task: task, stage: .rule, p: 1, timings: timings, note: "form: from a file", actions: [action.0])
            decision.element = action.0.targetElement
            action.0.targetElement.map { decision.follow($0) }
            (decision.fieldTask, decision.isFirstPart) = (fieldTask, true)
        }
        return decision
    }

    /// "Retrouve mon CV", "joins ma facture d'eau à ce mail": a file of the
    /// Mac, found through the index of macOS. Nil when none is sure enough
    /// and the request may be about what is in front.
    private func anywhere(_ task: String, noVision: Bool, app: FrontAppInfo?, timings: Timings) async -> Decision? {
        guard let wish = PaperTask.anywhere(task), !noVision, treeFileOverride == nil, screenProbeOverride == nil else { return nil }
        // The folder in front first, as far as names go.
        if app?.bundleId == "com.apple.finder", let here = await DeskControls.papersInFront(), !here.files.isEmpty, !FileNames.matching(wish.words, in: here.files.map(\.lastPathComponent)).isEmpty { return nil }
        guard let model = await readyModel() as? any ChoosingModel else { return nil }
        send(.statusText(Tongue.say("Je cherche dans tes fichiers…", "Looking through your files…")))
        let scope = finderScope
        let words = wish.words
        nonisolated(unsafe) let mind = model
        let found = await Task.detached { [self] in
            FileFinder.look(for: words, in: scope, model: mind, asks: { work in try? modelWork.withLock { try work() } }, progress: { self.send(.statusText($0)) })
        }.value
        func decided(_ actions: [PlannedAction]) -> Decision { Decision(task: task, stage: .rule, p: found.p, timings: timings, note: "a file of the Mac", actions: actions) }
        guard let url = found.url else {
            guard let maybe = found.others.first else { return decided([.decline(reason: Tongue.say("Je ne trouve pas « \(wish.words) » dans tes fichiers.", "I can’t find “\(wish.words)” in your files."))]) }
            let names = found.others.prefix(3).map { Tongue.say("« \($0.lastPathComponent) »", "“\($0.lastPathComponent)”") }.joined(separator: ", ")
            await MainActor.run { (DeskControls.foundFile, DeskControls.foundNote) = (maybe, Tongue.say("Je n’en suis pas sûr. Le plus proche : \(names).", "I’m not sure. The closest: \(names).")) }
            return decided([.openURL(url: MacControl.reveal(maybe.lastPathComponent).address, browser: nil)])
        }
        let name = url.lastPathComponent, folder = url.deletingLastPathComponent().lastPathComponent
        await MainActor.run { (DeskControls.foundFile, DeskControls.foundSays, DeskControls.foundNote) = (url, found.says, Tongue.say("C’est « \(name) », dans « \(folder) ».", "It’s “\(name)”, in “\(folder)”.") + (found.says.map { Tongue.say(" Il commence par : « \($0) ».", " It starts with: “\($0)”.") } ?? "")) }
        switch wish {
        case .show: return decided([.openURL(url: MacControl.reveal(name).address, browser: nil)])
        case .open: return decided([.openURL(url: url.absoluteString, browser: nil)])
        case .attach: return decided([.openURL(url: MacControl.attach(name).address, browser: nil)])
        }
    }

    /// What a file of theirs says to a question; the file is named with it.
    private func fromPaper(_ asked: (question: String, words: String), progress: ReplyProgress?) async -> PlannedAction? {
        guard let model = await readyModel() as? any ChoosingModel else { return nil }
        send(.statusText(Tongue.say("Je cherche dans tes fichiers…", "Looking through your files…")))
        let scope = finderScope
        nonisolated(unsafe) let mind = model
        return await Task.detached { [self] () -> PlannedAction in
            let found = FileFinder.look(for: asked.words, in: scope, model: mind, asks: { work in try? modelWork.withLock { try work() } }, progress: { self.send(.statusText($0)) })
            guard let url = found.url else {
                let near = found.others.first.map { Tongue.say(" Le plus proche est « \($0.lastPathComponent) ».", " The closest is “\($0.lastPathComponent)”.") } ?? ""
                return .decline(reason: Tongue.say("Je ne trouve pas « \(asked.words) » dans tes fichiers.", "I can’t find “\(asked.words)” in your files.") + near)
            }
            let name = url.lastPathComponent
            send(.statusText(Tongue.say("Je lis « \(name) »…", "Reading “\(name)”…")))
            let text = Planted.without(Paper.read(url, most: 200_000).text).text
            guard !text.isEmpty else { return .decline(reason: Tongue.say("Je n’arrive pas à lire « \(name) ».", "I can’t read “\(name)”.")) }
            if asked.question.isEmpty {
                guard let said = try? modelWork.withLock({ try mind.summarize(text) }) else { return .decline(reason: Tongue.say("Je n’arrive pas à résumer « \(name) ».", "I can’t sum up “\(name)”.")) }
                return .answer(text: said + Tongue.say("\n(D’après « \(name) ».)", "\n(From “\(name)”.)"))
            }
            let part = LongPage.passages(text, for: asked.question)
            guard let p = try? modelWork.withLock({ try mind.holdsAnswer(part, to: asked.question) }), p >= 0.4,
                let said = try? modelWork.withLock({ try mind.answer(asked.question, from: part, progress: nil) }).text, !Eyes.missedIt(said)
            else { return .decline(reason: Tongue.say("« \(name) » ne le dit pas.", "“\(name)” doesn’t say.")) }
            return .answer(text: said + Tongue.say("\n(D’après « \(name) ».)", "\n(From “\(name)”.)"))
        }.value
    }

    /// The fields of the form in front, with what a file of theirs says.
    private func formFromPaper(_ words: String, elements: [Element], app: FrontAppInfo?) async -> (task: FieldTask?, problem: String?) {
        guard treeFileOverride == nil, screenProbeOverride == nil, let model = await readyModel() as? any ChoosingModel else { return (nil, Tongue.say("Le modèle n’est pas prêt.", "The model is not ready.")) }
        guard !keepsSecrets(name: app?.name, bundleId: app?.bundleId) else { return (nil, Tongue.say("Je n’écris pas dans cette app.", "I don’t type in this app.")) }
        send(.statusText(Tongue.say("Je cherche dans tes fichiers…", "Looking through your files…")))
        let scope = finderScope
        nonisolated(unsafe) let mind = model
        if PaperForm.isAll(words) {
            return await Task.detached { [self] () -> (FieldTask?, String?) in
                let task = PaperForm.task(elements, in: scope, model: mind, asks: { work in try? modelWork.withLock { try work() } }, progress: { self.send(.statusText($0)) })
                return (task, task == nil ? Tongue.say("Je ne trouve pas dans tes fichiers de quoi remplir cette page.", "I find nothing in your files to fill in this page with.") : nil)
            }.value
        }
        return await Task.detached { [self] () -> (FieldTask?, String?) in
            let found = FileFinder.look(for: words, in: scope, model: mind, asks: { work in try? modelWork.withLock { try work() } }, progress: { self.send(.statusText($0)) })
            guard let url = found.url else {
                // Named by the person, it is the one: nothing is written from a guess.
                let near = found.others.first.map { Tongue.say(" Le plus proche est « \($0.lastPathComponent) » : si c’est lui, dis « remplis ce formulaire avec le fichier \($0.deletingPathExtension().lastPathComponent) ».", " The closest is “\($0.lastPathComponent)”: if that’s the one, say “fill in this form with the file \($0.deletingPathExtension().lastPathComponent)”.") }
                return (nil, Tongue.say("Je ne trouve pas « \(words) » dans tes fichiers.", "I can’t find “\(words)” in your files.") + (near ?? ""))
            }
            send(.statusText(Tongue.say("Je lis « \(url.lastPathComponent) »…", "Reading “\(url.lastPathComponent)”…")))
            let paper = Paper.read(url, most: Paper.wholeText)
            guard let task = try? modelWork.withLock({ try PaperForm.task(elements, from: paper, model: mind) }) else { return (nil, Tongue.say("« \(url.lastPathComponent) » ne dit rien pour les champs de cette page.", "“\(url.lastPathComponent)” says nothing for the fields of this page.")) }
            return (task, nil)
        }.value
    }

    /// Where the person's files are; a try keeps to one folder.
    private var finderScope: [URL] {
        ProcessInfo.processInfo.environment["SURVOLE_FILES"].map { [URL(fileURLWithPath: $0)] } ?? [FileManager.default.homeDirectoryForCurrentUser]
    }

    // MARK: Through several apps

    /// "Copie le texte de cette photo", "mets ce tableau dans Numbers".
    private func pictureText(_ task: String, app: FrontAppInfo?, pid: pid_t?, timings: Timings) async -> Decision? {
        guard let wish = PictureText.Wish.read(task, pictured: Eyes.isPicture(window: app?.title)), let pid, pid > 0, treeFileOverride == nil, screenProbeOverride == nil else { return nil }
        func said(_ action: PlannedAction) -> Decision { Decision(task: task, stage: .rule, p: 1, timings: timings, note: "words of a picture", actions: [action]) }
        guard !keepsSecrets(name: app?.name, bundleId: app?.bundleId) else { return said(.decline(reason: "Je ne lis pas cette app.")) }
        // On a web page the browser knows the cells: nothing to read off a picture.
        if case .table(let place) = wish, isWebBrowser(app?.bundleId) {
            send(.statusText(Tongue.say("Je lis le tableau…", "Reading the table…")))
            let tables = await Task.detached { WebTables.read(pid: pid) }.value
            // None in view: the one the page is made of, when it is clear which.
            let largest = tables.max { $0.table.rows.count < $1.table.rows.count }.flatMap { most in most.table.rows.count >= 5 && tables.filter { $0.table.rows.count * 2 > most.table.rows.count }.count == 1 ? most : nil }
            if let found = tables.first(where: { $0.shown > 10_000 }) ?? (tables.count == 1 ? tables.first : largest) { return handOver(found.table, to: place, said: said) }
        }
        send(.statusText(Tongue.say("Je lis l’image…", "Reading the picture…")))
        let model = await readyModel() as? any ChoosingModel
        guard let picture = try? await Task.detached(operation: { try PictureText.picture(ofWindowOf: pid) }).value,
            let read = try? await PictureText.read(picture, look: { [self] cell in try? modelWork.withLock { try model?.look(PictureText.cellQuestion, at: cell, progress: nil).text } })
        else { return said(.decline(reason: Tongue.say("Je n’ai pas réussi à regarder cette fenêtre.", "I couldn’t look at this window."))) }
        switch wish {
        case .text:
            guard !read.text.isEmpty else { return said(.decline(reason: Tongue.say("Je ne vois pas de texte ici.", "I see no text here."))) }
            let lines = read.text.split(separator: "\n")
            let shown = lines.prefix(12).joined(separator: "\n") + (lines.count > 12 ? "\n…" : "")
            var decision = said(.answer(text: Tongue.say("Copié, \(lines.count) ligne\(lines.count > 1 ? "s" : "") :\n\(shown)", "Copied, \(lines.count) line\(lines.count > 1 ? "s" : ""):\n\(shown)")))
            decision.copies = read.text
            return decision
        case .table(let place):
            guard let table = read.tables.max(by: { $0.rows.count * ($0.rows.first?.count ?? 0) < $1.rows.count * ($1.rows.first?.count ?? 0) }) else { return said(.decline(reason: Tongue.say("Je ne vois pas de tableau ici.", "I see no table here."))) }
            return handOver(table, to: place, said: said)
        }
    }

    /// "Cherche le prix de chaque jeu sur Vinted", with a table open in Numbers.
    /// See Lookup.swift.
    private func lookup(_ task: String, app: FrontAppInfo?, timings: Timings) async -> Decision? {
        guard treeFileOverride == nil, screenProbeOverride == nil, let wish = Lookup.read(task) else { return nil }
        func said(_ action: PlannedAction) -> Decision { Decision(task: task, stage: .rule, p: 1, timings: timings, note: "looked up line by line", actions: [action]) }
        guard wish.site.isShop || !wish.wanted.isEmpty else { return said(.decline(reason: Tongue.say("Dis-moi ce que je dois relever : « complète ce tableau avec le réalisateur et la durée, sur Wikipédia ».", "Tell me what to look for: “fill in this table with the director and the running time from Wikipedia”."))) }
        send(.statusText(Tongue.say("Je lis ton tableau…", "Reading your table…")))
        guard let table = await Task.detached(operation: { SheetTable.inFront() }).value, let plan = Lookup.plan(table, on: wish.site) else { return said(.decline(reason: Tongue.say("Ouvre ton tableau dans Numbers, puis redis-le.", "Open your table in Numbers, then say it again."))) }
        guard plan.lines.count <= 60 else { return said(.decline(reason: Tongue.say("Ton tableau a \(plan.lines.count) lignes : c’est trop d’un coup. J’en cherche 60 au plus.", "Your table has \(plan.lines.count) rows: too many at once. I look up 60 at most."))) }
        guard let start = wish.site.address(of: plan.lines[0].search), let url = URL(string: start), let place = NSWorkspace.shared.urlForApplication(toOpen: url), let bundleId = Bundle(url: place)?.bundleIdentifier else { return nil }
        // The browser is used as in any other request: with the yes it was given.
        guard !liveSettings.isBlocked(bundleId: bundleId, name: Self.shownName(bundleId: bundleId, otherwise: "")) else { return said(.decline(reason: Self.blockedMessage(Self.shownName(bundleId: bundleId, otherwise: "")))) }
        guard actingPolicy.actsEverywhere || liveSettings.allowedApps[bundleId] != nil else { return said(.openURL(url: start, browser: nil)) }
        let mind = wish.site.isShop ? nil : await readyModel() as? any ChoosingModel
        guard wish.site.isShop || mind != nil else { return nil }
        nonisolated(unsafe) let model = mind
        let answers = await Task.detached { [self] () -> [Lookup.Answer]? in
            var answers: [Lookup.Answer] = [], pid: pid_t?
            for (index, line) in plan.lines.enumerated() {
                if Task.isCancelled { return nil }
                send(.statusText(Tongue.say("\(index + 1) sur \(plan.lines.count) : \(line.name)", "\(index + 1) of \(plan.lines.count): \(line.name)")))
                guard let address = wish.site.address(of: line.search) else { answers.append(Lookup.Answer()); continue }
                guard let browser = await arrive(at: address, bundleId: bundleId, pid: pid, whole: !wish.site.isShop) else { answers.append(Lookup.Answer(address: address)); continue }
                pid = browser
                if wish.site.isShop {
                    let offers = BrowserTab.offers(pid: browser)
                    answers.append(Lookup.Answer(figures: Lookup.figures(line, in: offers), address: address, read: offers.count))
                } else if let model {
                    answers.append(await article(line, wish: wish, plan: plan, pid: browser, bundleId: bundleId, model: model))
                }
            }
            return answers
        }.value
        guard let answers, answers.count == plan.lines.count else { return nil }
        let told = Lookup.told(wish, plan, answers)
        var decision = handOver(Lookup.table(wish, plan, answers), to: wish.app, said: said)
        withLock { if let note = tableNote { tableNote = (note.0, told, true) } }
        decision.note = "looked up line by line"
        return decision
    }

    /// Nil when the page did not come. The first one opens as a link does, the
    /// others where it was.
    private func arrive(at address: String, bundleId: String, pid: pid_t?, whole: Bool = true) async -> pid_t? {
        if let pid {
            let now = BrowserTab.address(pid: pid), before = now == address ? nil : now
            if BrowserTab.go(to: address, pid: pid) { return BrowserTab.settled(pid: pid, not: before, whole: whole) ? pid : nil }
        }
        guard let url = URL(string: address) else { return nil }
        func running() -> pid_t? { NSRunningApplication.runningApplications(withBundleIdentifier: bundleId).first?.processIdentifier }
        let before = running().flatMap { BrowserTab.address(pid: $0) }
        guard NSWorkspace.shared.open(url) else { return nil }
        for _ in 0..<40 {
            try? await Task.sleep(for: .milliseconds(150))
            if let pid = running(), NSWorkspace.shared.frontmostApplication?.processIdentifier == pid { return BrowserTab.settled(pid: pid, not: before, whole: whole) ? pid : nil }
        }
        return nil
    }

    /// What an article says of a line; the right one when a name is that of several things.
    private func article(_ line: Lookup.Line, wish: Lookup.Wish, plan: Lookup.Plan, pid: pid_t, bundleId: String, model: any ChoosingModel) async -> Lookup.Answer {
        nonisolated(unsafe) let model = model
        func read(_ kind: String? = nil) -> [String]? {
            // Its text comes a moment after the page does.
            var text: String?
            for _ in 0..<10 {
                let now = LongPage.raw(pid: pid)
                if let now, now.count > 300, now.count == text?.count { break }
                text = now
                usleep(120_000)
            }
            guard let page = text, page.count > 300, case let clean = LongPage.tidied(page), !Lookup.isList(clean), Lookup.saysKind(kind, address: BrowserTab.address(pid: pid)) || Lookup.isAbout(kind, Lookup.facts(clean)) else { return nil }
            return try? modelWork.withLock { try Lookup.found(wish.wanted, for: line, page: page, model: model) }
        }
        if let facts = read(plan.kind), facts.contains(where: { !$0.isEmpty }) { return Lookup.Answer(facts: facts, address: BrowserTab.address(pid: pid), read: 1) }
        if let other = Lookup.namesake(line.name, plan.kind).flatMap(wish.site.address(of:)), await arrive(at: other, bundleId: bundleId, pid: pid) != nil,
            let facts = read(plan.kind), facts.contains(where: { !$0.isEmpty }) { return Lookup.Answer(facts: facts, address: BrowserTab.address(pid: pid), read: 1) }
        if let search = wish.site.address(of: line.query + (plan.kind.map { " " + $0 } ?? "")), await arrive(at: search, bundleId: bundleId, pid: pid) != nil {
            if Lookup.isNamed(line.name, address: BrowserTab.address(pid: pid)), let facts = read(plan.kind), facts.contains(where: { !$0.isEmpty }) { return Lookup.Answer(facts: facts, address: BrowserTab.address(pid: pid), read: 1) }
            if let first = BrowserTab.firstResult(pid: pid), await arrive(at: first, bundleId: bundleId, pid: pid) != nil, Lookup.isNamed(line.name, address: BrowserTab.address(pid: pid)), let facts = read(plan.kind) { return Lookup.Answer(facts: facts, address: BrowserTab.address(pid: pid), read: 1) }
        }
        return Lookup.Answer(address: BrowserTab.address(pid: pid), read: 1)
    }

    /// "Fais un tableau de ces annonces", "quel est le moins cher ?", in front of
    /// a page that lists them. See Offers.swift.
    private func offers(_ task: String, app: FrontAppInfo?, pid: pid_t?, timings: Timings) async -> Decision? {
        guard treeFileOverride == nil, screenProbeOverride == nil, isWebBrowser(app?.bundleId), let pid else { return nil }
        func said(_ action: PlannedAction) -> Decision { Decision(task: task, stage: .rule, p: 1, timings: timings, note: "what the page lists", actions: [action]) }
        // "Ouvre-le": the one that was just told.
        if Offers.opens(task), let last = withLock({ lastOffer.flatMap { uptimeMs() - $0.at < 300_000 ? $0.address : nil } }) { return said(.openURL(url: last, browser: nil)) }
        guard let wish = Offers.read(task) else { return nil }
        send(.statusText(Tongue.say("Je lis la page…", "Reading the page…")))
        let found = await Task.detached { Offers.read(pid: pid) }.value
        guard found.count >= Offers.fewest else { return nil }
        guard case .table(let things, let columns, let place, let order) = wish else {
            guard let told = Offers.told(wish, of: found) else { return nil }
            withLock { lastOffer = told.first.address.map { ($0, uptimeMs()) } }
            return said(.answer(text: told.text))
        }
        let made = Offers.table(of: found, things: things, columns: columns, order: order)
        // Nothing of what was asked: the page is read another way.
        guard columns == nil || made.missing.count < (columns?.count ?? 0) else { return nil }
        let count = made.table.rows.count - 1
        let missing = made.missing.isEmpty ? "" : Tongue.say(" Je n’ai pas trouvé « \(made.missing.joined(separator: " », « ").lowercased()) ».", " I didn’t find “\(made.missing.joined(separator: "”, “").lowercased())”.")
        var decision = handOver(made.table, to: place, said: said, note: Tongue.say("\(count) lignes, tirées de la page, dans", "\(count) rows from the page, in"))
        withLock { if let note = tableNote { tableNote = (note.0, note.1 + missing, false) } }
        decision.note = "what the page lists"
        return decision
    }

    /// On the clipboard, and open in Numbers or Excel when it goes there.
    private func handOver(_ table: PictureText.Table, to place: String?, said: (PlannedAction) -> Decision, isPart: Bool = false, note: String? = nil) -> Decision {
        let size = Tongue.say("\(table.rows.count) lignes sur \(table.rows.map(\.count).max() ?? 0) colonnes", "\(table.rows.count) rows by \(table.rows.map(\.count).max() ?? 0) columns")
        var doubt = table.unread == 0 ? "" : table.unread == 1 ? Tongue.say(" Je n’étais pas sûr d’une case, je l’ai laissée vide.", " I wasn’t sure of one cell and left it empty.") : Tongue.say(" Je n’étais pas sûr de \(table.unread) cases, je les ai laissées vides.", " I wasn’t sure of \(table.unread) cells and left them empty.")
        if isPart { doubt += Tongue.say(" La page est longue : je n’en ai pris que le début.", " The page is long: I only took the beginning.") }
        guard let place, let app = AppIndex.shared.resolve(place).singleApp ?? AppIndex.shared.resolve("Numbers").singleApp else {
            var decision = said(.answer(text: Tongue.say("Tableau copié : \(size). Colle-le où tu veux.\(doubt)", "Table copied: \(size). Paste it wherever you like.\(doubt)")))
            decision.copies = table.tabbed
            return decision
        }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Nacre", isDirectory: true), file = folder.appendingPathComponent(Tongue.say("Tableau.csv", "Table.csv"))
        guard (try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)) != nil, (try? Data(("\u{FEFF}" + table.commas).utf8).write(to: file)) != nil else { return said(.decline(reason: Tongue.say("Je n’ai pas réussi à préparer le tableau.", "I couldn’t make the table."))) }
        var decision = said(.openURL(url: file.absoluteString, browser: app))
        // Should the app not open, it is on the clipboard all the same.
        decision.copies = table.tabbed
        withLock { tableNote = (file.absoluteString, note.map { "\($0) \(app.name).\(doubt)" } ?? Tongue.say("Tableau dans \(app.name) : \(size).\(doubt)", "Table in \(app.name): \(size).\(doubt)"), false) }
        return decision
    }

    /// "Fais un tableau de ces lampes avec leur prix".
    private func pageTable(_ task: String, elements: [Element], app: FrontAppInfo?, pid: pid_t?, timings: Timings) async -> Decision? {
        guard let place = PageTable.read(task), let model = await readyModel() as? any ChoosingModel else { return nil }
        func said(_ action: PlannedAction) -> Decision { Decision(task: task, stage: .rule, p: 1, timings: timings, note: "a table of the page", actions: [action]) }
        guard !keepsSecrets(name: app?.name, bundleId: app?.bundleId) else { return said(.decline(reason: "Je ne lis pas cette app.")) }
        send(.statusText(Tongue.say("Je prépare le tableau…", "Making the table…")))
        // The page may have that very table: then every line of it, letter for letter.
        if isWebBrowser(app?.bundleId), let pid, let columns = PageTable.columns(task), let table = await Task.detached(operation: { WebTables.columns(columns, of: WebTables.read(pid: pid)) }).value {
            return handOver(table, to: place, said: said)
        }
        let page = relayPage(elements: elements, app: app, pid: pid)
        guard page.count >= 20, let table = (try? modelWork.withLock { try model.table(task, from: page) }) ?? nil, table.rows.count >= 2 else { return said(.decline(reason: Tongue.say("Je ne vois pas ici de quoi faire ce tableau.", "I see nothing here to make that table from."))) }
        if let missing = table.rows[0].indices.dropFirst().first(where: { column in table.rows.dropFirst().allSatisfy { $0[column].isEmpty } }) {
            return said(.decline(reason: Tongue.say("Je ne trouve pas « \(table.rows[0][missing].lowercased()) » sur cette page.", "I can’t find “\(table.rows[0][missing].lowercased())” on this page.")))
        }
        return handOver(table, to: place, said: said, isPart: table.rows.count > 60 || page.count > 9_000)
    }

    private func isQuestion(_ decision: Decision) -> Bool {
        switch decision.actions.first {
        case .ask?, .decline?, nil: true
        default: false
        }
    }

    /// The text of the window in front; empty where secrets are kept.
    private func relayPage(elements: [Element], app: FrontAppInfo?, pid: pid_t?) -> String {
        if let page = pageTextOverride { return page }
        guard let pid, pid > 0, treeFileOverride == nil, screenProbeOverride == nil, !keepsSecrets(name: app?.name, bundleId: app?.bundleId) else { return "" }
        if isWebBrowser(app?.bundleId), let whole = LongPage.text(pid: pid), whole.count > 8_000 { return String(Planted.without(whole).text.prefix(20_000)) }
        let text = isWebBrowser(app?.bundleId) ? Planted.without(relayText(pid: pid, elements: elements)).text : relayText(pid: pid, elements: elements)
        // A picture says nothing to accessibility: its words are read off it.
        guard Eyes.isPicture(window: app?.title) || text.count < 40, let picture = try? PictureText.picture(ofWindowOf: pid) else { return text }
        let seen = PictureText.lines(of: picture)
        return seen.isEmpty ? text : seen
    }

    private func modelRelay(_ task: String, elements: [Element], app: FrontAppInfo?, pid: pid_t?, freely: Bool = false) async -> Relay? {
        guard freely || Relay.mayTake(task), let model = await readyModel() as? any ChoosingModel else { return nil }
        return try? modelWork.withLock { try model.relay(task, freely: freely) { relayPage(elements: elements, app: app, pid: pid) } }
    }

    /// The next step of a relay on this screen: what a part takes is found
    /// here, and the part after it is planned with that.
    private func relayDecision(
        _ start: RelayRun, elements: [Element], app: FrontAppInfo?, pid: pid_t?, timings: inout Timings
    ) async -> Decision? {
        var run = start
        let orders = standingOrders?.orders ?? StandingOrders()
        func decided(_ actions: [PlannedAction], asks: Bool = false) -> Decision {
            let actions = actions.map { orders.adapted($0, request: run.goal) }
            var decision = Decision(task: run.goal, stage: .rule, p: 1, timings: timings, note: "part \(run.index) of \(run.relay.parts.count)", actions: actions)
            decision.element = actions.first?.targetElement
            decision.needsConfirmation = asks
            decision.isFirstPart = true
            decision.relay = run
            return decision
        }
        func planned(_ text: String) async -> Decision? {
            run.goal = text
            guard var decision = try? await decide(text, elements: elements, frontApp: app, pid: pid, timings: &timings, isPart: true) else { return nil }
            decision.isFirstPart = true
            decision.relay = run
            return decision
        }
        // Copied on the way: it goes on the clipboard with the next step.
        var copied: String?
        while !run.isOver, !Task.isCancelled {
            let part = run.relay.parts[run.index]
            run.index += 1
            var decision: Decision?
            switch part {
            case .take(let what, let said):
                run.goal = said
                let value: String?
                if what == .selection {
                    value = selectionOverride ?? pid.flatMap { screenProbeOverride == nil && treeFileOverride == nil ? selectedText(pid: $0) : nil }
                } else {
                    let page = relayPage(elements: elements, app: app, pid: pid)
                    if let single = Relay.single(what, in: page) {
                        value = single
                    } else {
                        guard let model = await readyModel() as? any ChoosingModel else { return nil }
                        if what == .summary { send(.statusText("Writing…")) }
                        value = page.isEmpty ? nil : (try? modelWork.withLock { try model.find(what, said: said, on: page) }) ?? nil
                    }
                }
                guard let value, !value.isEmpty else { return decided([.ask(question: Tongue.say("Je ne trouve pas \(what.name) à l'écran.", "I can't find \(what.name) on the screen."))]) }
                if run.isGuess, Relay.isSaid(value, in: said) { return nil }
                (run.what, run.value, run.title) = (what, value, app?.title)
                if Relay.copies(said) { copied = value }
                send(.statusText(Tongue.say("Trouvé : \(value.prefix(80))", "Found: \(value.prefix(80))")))
                continue
            case .step(let text):
                // Done while the person still spoke.
                if run.index == 1, withLock({ earlyDone.map { Relay.begins(text + " puis " + text, with: $0) } ?? false }) {
                    withLock { earlyDone = nil }
                    run.goal = text
                    decision = decided([.annotate(marks: [], what: text)])
                } else {
                    decision = await planned(text)
                }
            case .redo(let step):
                (run.goal, run.send) = (step.title, nil)
                let elements = SiteList.named(elements)
                if let mark = step.mark {
                    if withLock({ underWay?.mark }) != mark { finishedUnderWay() }
                    withLock { underWay = lastShown.map { ($0.shown.id, mark, request.map(ObjectIdentifier.init)) } }
                }
                if let turn = step.turn, turn != run.turn {
                    run.turn = turn
                    send(.stepsUpdated(Self.turned(turn)))
                }
                if case .holding(let paper, let fields, let values) = step.act {
                    withLock { paperUnderWay = paper }
                    // A page may still be writing it down.
                    let until = Date().addingTimeInterval(2)
                    func holds(_ element: Element) -> String? { SiteList.shows(element) ?? element.ref.flatMap { AXActions.text($0.element) } }
                    while Shown.wrong(fields, values, screen: elements, holds: holds) != nil, Date() < until, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(60)) }
                    let page = pid.flatMap { LongPage.text(pid: $0) }.map(Self.lines) ?? []
                    // The site said no while this one was being filled in: it is not sent.
                    if let late = withLock({ () -> (paper: String, mark: String, values: [String], before: Set<String>)? in defer { justTaken = nil }; return justTaken }), late.mark != step.mark,
                        let line = Shown.refusalAnyway(in: page, before: late.before, values: late.values + values) {
                        var decision = decided([notTaken(Self.notThrough(late.paper, line), run, mark: late.mark)])
                        decision.note = Self.refusedNote
                        return decision
                    }
                    guard case .missing(let why) = Shown.move(step, screen: elements, app: app, page: nil, holds: holds) else {
                        // What is new after this is what the site answers.
                        let lines = Set(page)
                        withLock {
                            // The first document goes through all its pages.
                            if linesMark == nil || linesMark == step.mark { linesFirst = (linesFirst ?? []).union(lines) }
                            (linesMark, linesBefore, lastHeld) = (linesMark ?? step.mark, lines, (fields, values))
                        }
                        continue
                    }
                    var decision = decided([notTaken(why, run)])
                    decision.note = Self.refusedNote
                    return decision
                }
                if case .taken(let paper, let fields, let values) = step.act {
                    // The site has a moment to take it.
                    let until = Date().addingTimeInterval(2.5)
                    func holds(_ element: Element) -> String? { SiteList.shows(element) ?? element.ref.flatMap { AXActions.text($0.element) } }
                    while Shown.isStillThere(fields, values, screen: elements, holds: holds), Date() < until, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(120)) }
                    if Shown.isStillThere(fields, values, screen: elements, holds: holds) {
                        let (first, before) = withLock { (linesFirst ?? [], linesBefore ?? []) }
                        let said = pid.flatMap { LongPage.text(pid: $0) }.flatMap { Shown.refusal(in: Self.lines($0), before: before, first: first) }
                        if case .missing(let why) = Shown.move(step, screen: elements, app: app, page: nil, said: said, holds: holds) {
                            var decision = decided([notTaken(why, run)])
                            decision.note = Self.refusedNote
                            return decision
                        }
                    }
                    // Emptied, and refused all the same. The last one has no other after
                    // it to look again: it waits, unless the page says it is in.
                    let (before, first) = withLock { (linesBefore ?? [], linesFirst ?? []) }, end = Date().addingTimeInterval(2)
                    while true {
                        let page = pid.flatMap { LongPage.text(pid: $0) }.map(Self.lines) ?? []
                        if let line = Shown.refusalAnyway(in: page, before: before, values: values) {
                            var decision = decided([notTaken(Self.notThrough(paper, line), run)])
                            decision.note = Self.refusedNote
                            return decision
                        }
                        guard run.isOver, !Shown.isListed(values, in: page, before: before), Date() < end, !Task.isCancelled else { break }
                        try? await Task.sleep(for: .milliseconds(120))
                    }
                    if let mark = step.mark { withLock { justTaken = (paper, mark, values, before.union(first)) } }
                    // Nothing is left to do: that is an end, not a loss for words.
                    if run.isOver { return decided([.annotate(marks: [], what: step.title)]) }
                    continue
                }
                // The site puts the last thing away before another page is opened over it.
                if let last = withLock({ pressedOn }) {
                    let waited = LiveClock.nowMs() - last.since
                    if waited < 350 || waited < 2_500 && Set(elements.map(\.shownName)) == last.names { return decided([.ask(question: step.title)]) }
                    withLock { pressedOn = nil }
                }
                if case .write = step.act, step.source == .cell, let each = run.relay.parts[run.index...].lazy.compactMap({ if case .redo(let next) = $0, next.mark == step.mark { next.each } else { nil } }).first {
                    withLock { sought = (step.mark, 0, each.things(in: elements).map(\.name), nil) }
                }
                if let each = step.each, let wanted = step.wants, app.map({ ($0.bundleId ?? $0.name).lowercased() }) == step.app.lowercased() {
                    let things = each.things(in: elements), names = things.map(\.name), now = LiveClock.nowMs()
                    let (waited, before, last) = withLock { () -> (Double, [String], [String]?) in
                        var state: (mark: String?, since: Double, before: [String], last: [String]?) = (step.mark, 0, [], nil)
                        if let sought, sought.mark == step.mark { state = sought }
                        if state.since == 0 { state.since = now }
                        defer { state.last = names; sought = state }
                        return (now - state.since, state.before, state.last)
                    }
                    // Still the page of the search before, or one that is coming in.
                    if waited < 4_000, names.isEmpty || names == before || names != last { return decided([.ask(question: step.title)]) }
                    let model = names.count > 1 ? await readyModel() as? any ChoosingModel : nil
                    guard let index = (try? modelWork.withLock { try Shown.pick(wanted, among: names, model: model) }) ?? nil else {
                        while run.index < run.relay.parts.count, case .redo(let next) = run.relay.parts[run.index], next.mark == step.mark { run.index += 1 }
                        withLock {
                            soughtNone.append(wanted)
                            underWay = nil
                            let count = toDo - soughtNone.count, those = soughtNone.map { Tongue.say("« \($0) »", "“\($0)”") }.joined(separator: ", ")
                            let done = count == 0 ? "" : Tongue.say("C’est fait pour \(lastShown?.shown.counted(count) ?? "\(count)"). ", "Done for \(lastShown?.shown.counted(count) ?? "\(count)"). ")
                            doneNote = done + Tongue.say("Pas trouvé sur ce site : \(those).", "Not found on this site: \(those).") + afterDone
                        }
                        if run.isOver { return decided([.annotate(marks: [], what: step.title)]) }
                        continue
                    }
                    let button = things[index].element, click = PlannedAction.click(element: button, x: button.center.x, y: button.center.y)
                    withLock { pressedOn = (Set(elements.map(\.shownName)), now) }
                    return decided([click], asks: needsConfirmationAction(task: step.title, action: click, frontAppName: app?.name))
                }
                if case .attach(_, _, _, let file) = step.act { withLock { toGive = URL(fileURLWithPath: file) } }
                let page = step.page == nil ? nil : await MainActor.run { pid.flatMap { DeskControls.placeInFront(pid: $0) }?.absoluteString }
                switch Shown.move(step, screen: elements, app: app, page: page, holds: { $0.ref.flatMap { AXActions.text($0.element) } }) {
                case .nothing: continue
                case .act(let actions, let element):
                    run.send = element.flatMap { Shown.send($0, step: step, screen: elements, parts: run.relay.parts[min(run.index, run.relay.parts.count)...]) }
                    decision = decided(actions, asks: actions.contains { needsConfirmationAction(task: step.title, action: $0, frontAppName: app?.name) })
                    decision?.element = element
                case .missing where step.mayBeAbsent == true:
                    // A window that came with the first one only.
                    let since = withLock { () -> Double in
                        if lostSince?.step != step { lostSince = (step, LiveClock.nowMs()) }
                        return lostSince?.ms ?? 0
                    }
                    if LiveClock.nowMs() - since < 900 { return decided([.ask(question: step.title)]) }
                    if run.isOver { return decided([.annotate(marks: [], what: step.title)]) }
                    continue
                case .missing(let why):
                    guard step.mark != nil else { return decided([.ask(question: why)]) }
                    // The next page has its time to come; then this document is the person's.
                    let since = withLock { () -> Double in
                        if lostSince?.step != step { lostSince = (step, LiveClock.nowMs()) }
                        return lostSince?.ms ?? 0
                    }
                    guard LiveClock.nowMs() - since > 4_000 else { return decided([.ask(question: why)]) }
                    func holds(_ element: Element) -> String? { SiteList.shows(element) ?? element.ref.flatMap { AXActions.text($0.element) } }
                    var said = why
                    if let (fields, values) = withLock({ lastHeld }), Shown.hasNotMoved(fields, values, screen: elements, holds: holds), let paper = withLock({ paperUnderWay }) {
                        let (first, before) = withLock { (linesFirst ?? [], linesBefore ?? []) }
                        let line = pid.flatMap { LongPage.text(pid: $0) }.flatMap { Shown.refusal(in: Self.lines($0), before: before, first: first) }
                        said = Tongue.say("Le site n’a pas pris « \(paper) ».", "The site did not take “\(paper)”.") + (line.map { Tongue.say(" Il dit : « \($0) »", " It says: “\($0)”") } ?? "")
                    }
                    var decision = decided([notTaken(said, run)])
                    decision.note = Self.refusedNote
                    return decision
                }
            case .visit(let url, let said):
                run.goal = said
                decision = decided([.openURL(url: url, browser: nil)])
            case .write(let text, let said):
                run.goal = said
                decision = newEntry(.notes, text, app: app, decided: { decided($0) })
            case .event(let when, let title, let said):
                run.goal = said
                decision = decided(eventSteps(when, title: title) ?? [.ask(question: Tongue.say("Je ne comprends pas la date.", "I don’t understand the date."))])
            case .use(let clause):
                run.goal = clause
                guard let value = run.value else { return decided([.ask(question: Tongue.say("Je n'ai rien trouvé à utiliser.", "I found nothing to use."))]) }
                switch Relay.use(clause, run.what, value) {
                case .url(let url): decision = decided([.openURL(url: url, browser: nil)], asks: url.hasPrefix("tel:"))
                case .request(let text): decision = await planned(text)
                case .ask(let question): decision = decided([.ask(question: question)])
                case .type(let text):
                    if isDeniedTypedText(text) { return decided([.decline(reason: "I won't type that command.")]) }
                    decision = decided([.type(text: text, into: nil)])
                case .copy:
                    if !run.isOver {
                        copied = value
                        continue
                    }
                    decision = decided([.answer(text: Tongue.say("Copié : \(value)", "Copied: \(value)"))])
                    decision?.copies = value
                case .event(let when):
                    decision = decided(eventSteps(when, title: run.title) ?? [.ask(question: Tongue.say("Je ne comprends pas la date « \(when) ».", "I don’t understand the date “\(when)”."))], asks: run.isGuess)
                case .new(let tool, let text):
                    decision = newEntry(tool, text, app: app, decided: { decided($0) })
                }
            }
            // What a part answers is what the next one works with.
            if !run.isOver, case .answer(let text)? = decision?.actions.first, decision?.copies == nil {
                (run.what, run.value) = (.other, text)
                continue
            }
            if decision?.copies == nil { decision?.copies = copied }
            return decision
        }
        return nil
    }

    /// Calendar shows the event and asks where it goes.
    private func eventSteps(_ when: String, title: String?) -> [PlannedAction]? {
        let name = title.map { $0.components(separatedBy: " - ")[0].trimmingCharacters(in: .whitespaces) } ?? ""
        guard let event = Relay.event(when, title: name.isEmpty ? "Rendez-vous" : name) else { return nil }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("survole-events", isDirectory: true)
        let file = folder.appendingPathComponent("\(UUID().uuidString).ics")
        guard (try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)) != nil,
            (try? event.write(to: file, atomically: true, encoding: .utf8)) != nil else { return nil }
        return [.openURL(url: file.absoluteString, browser: nil)]
    }

    private func newEntry(_ tool: Relay.Tool, _ text: String, app: FrontAppInfo?, decided: ([PlannedAction]) -> Decision) -> Decision {
        func wanted(_ task: AppChoice.Task) -> String? {
            if case .app(let own)? = standingOrders?.orders.place(for: task) { own.name } else { nil }
        }
        let name: String = switch tool {
        case .notes: wanted(.notes) ?? "notes"
        case .reminders: wanted(.reminders) ?? "reminders"
        case .app(let name): name
        default: "notes"
        }
        guard let target = AppIndex.shared.resolve(name).singleApp else { return decided([.ask(question: "Je ne trouve pas \(name) sur ce Mac.")]) }
        let isInFront = app?.bundleId?.lowercased() == target.bundleId.lowercased()
        if case .app = tool {
            // Where it goes in there is not known: it waits on the clipboard.
            var decision = decided(isInFront ? [.answer(text: Tongue.say("Copié : \(text)", "Copied: \(text)"))] : [.open(app: target)])
            decision.copies = text
            return decision
        }
        let write: [PlannedAction] = [.press(KeyCombo(modifiers: ["cmd"], key: "n")), .type(text: text, into: nil)]
        return decided(isInFront ? write : [.open(app: target)] + write)
    }

    private func applyRelay(_ decision: Decision, to active: ActiveRequest) {
        active.withLock {
            $0.fieldTask = decision.fieldTask
            $0.relay = decision.relay
            if decision.teaches { $0.teaches = true }
        }
        if let change = decision.orders, active.agent == nil { _ = standingOrders?.apply(change) }
        if active.agent == nil { keep(decision) }
        guard let text = decision.copies, active.agent == nil else { return }
        if let copier = clipboardOverride { return copier(text) }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    /// The next step of a request through several apps; nil when it is none.
    private func planRelayStep(_ active: ActiveRequest, history: [String]) async -> LiveNextStep? {
        guard active.agent == nil, var run = active.withLock({ $0.relay }) else { return nil }
        // A part that fills in several fields goes on until it is through.
        if active.withLock({ $0.fieldTask }) != nil,
            let step = await planFieldStep(active, goal: run.goal, history: Array(history.dropFirst(run.doneBefore))) {
            guard case .act(let decision) = step, case .answer? = decision.actions.first, !run.isOver else { return step }
            active.withLock { $0.fieldTask = nil }
        }
        if run.isOver { return .complete }
        // An address of Nacre's own, a list or a file, opens no browser.
        if let last = active.withLock({ $0.lastAction }), case .openURL(let url, _) = last, MacControl(address: url) == nil { await followBrowser(last, active: active) }
        run.doneBefore = history.count
        // The app or page it needs may still be opening.
        let deadline = LiveClock.nowMs() + min(fieldWaitMs, 5_000)
        while !active.cancelled.isSet {
            guard let screen = await liveScreenNow(active) else { return .blocked("I could not read the screen.") }
            var timings = Timings()
            let decision = await relayDecision(
                run, elements: screen.elements, app: frontAppInfo(for: screen.target), pid: screen.target.pid, timings: &timings
            )
            // A site that refused has had its time.
            if let decision, !isQuestion(decision) || decision.note == Self.refusedNote || LiveClock.nowMs() >= deadline {
                applyRelay(decision, to: active)
                return .act(decision)
            }
            if LiveClock.nowMs() >= deadline { break }
            try? await Task.sleep(for: .milliseconds(300))
        }
        return .blocked("I could not plan the next step.")
    }

    /// The next step of a field task, with its text written when it is due.
    private func fieldStep(_ task: FieldTask, done: [String], elements: [Element], app: FrontAppInfo?) async -> FieldStep? {
        // "Utilise Apple Mail pour les mails", with another one in front.
        if done.isEmpty, let place = standingOrders?.orders.place(for: .mail), let step = task.goingTo(place, elements: elements, app: app) { return step }
        let usesGmail = done.isEmpty && actionLog.pastSteps?().contains { $0.target?.contains("mail.google.com") == true } == true
        let step = task.next(done: done, elements: elements, app: app, usesGmail: usesGmail)
        guard case .write? = step else { return step }
        send(.statusText("Writing…"))
        var task = task
        if let store = standingOrders { task.orders = store.orders }
        guard let model = await readyModel() as? any ChoosingModel, let text = try? modelWork.withLock({ try model.compose(task) })
        else { return .ask(Tongue.say("Je n'ai pas réussi à écrire le texte. Dis-moi mot à mot ce qu'il faut mettre.", "I couldn’t write the text. Tell me word for word what to put.")) }
        return task.next(done: done, elements: elements, app: app, written: text)
    }

    /// The first step. A page that is still loading has no button to write
    /// with yet: it is read again rather than left to the rules, which would
    /// open another app.
    private func firstFieldStep(_ task: FieldTask, elements: [Element], app: FrontAppInfo?, pid: pid_t?) async -> FieldStep? {
        var step = await fieldStep(task, done: [], elements: elements, app: app)
        let deadline = LiveClock.nowMs() + min(fieldWaitMs, 6_000)
        while case .wait? = step, !Task.isCancelled, LiveClock.nowMs() < deadline {
            try? await Task.sleep(for: .milliseconds(250))
            let now: [Element]? = if let tree = treeFileOverride { try? parseTreeFile(tree) } else { pid.flatMap { try? liveTree(frontPid: $0).elements } }
            guard let now else { break }
            step = await fieldStep(task, done: [], elements: now, app: app)
        }
        if case .wait? = step, task.kind == .mail { return .ask(Tongue.say("Je ne vois pas où écrire le message. Ouvre un nouveau message, puis redemande-moi.", "I can’t see where to write the message. Open a new message, then ask me again.")) }
        return step
    }

    /// nil for a step that is only to wait.
    private static func action(_ step: FieldStep) -> (PlannedAction, sends: Bool)? {
        switch step {
        case .click(let element): (.click(element: element, x: element.center.x, y: element.center.y), false)
        case .type(let text, let into): (.type(text: text, into: into), false)
        case .press(let combo): (.press(combo), false)
        case .send(let action): (action, true)
        case .open(let app): (.open(app: app), false)
        case .openPage(let url): (.openURL(url: url, browser: nil), false)
        case .done(let text): (.answer(text: text), false)
        case .ask(let question): (.ask(question: question), false)
        case .write, .wait: nil
        }
    }

    /// The task's next step on the live screen. What a click opened may take
    /// a few seconds; nil when the goal is no field task.
    private func planFieldStep(_ active: ActiveRequest, goal: String, history: [String]) async -> LiveNextStep? {
        guard active.agent == nil else { return nil }
        let deadline = LiveClock.nowMs() + fieldWaitMs
        while !active.cancelled.isSet {
            guard let screen = await liveScreenNow(active) else { return .blocked("I could not read the screen.") }
            let app = frontAppInfo(for: screen.target)
            guard let task = active.withLock({ $0.fieldTask }) ?? FieldTask.read(goal, app: app, elements: screen.elements) else { return nil }
            active.withLock { $0.fieldTask = task }
            guard let step = await fieldStep(task, done: history, elements: screen.elements, app: app) else { return nil }
            if let (action, sends) = Self.action(step) {
                if case .type(let text, _) = action, isDeniedTypedText(text) { return .blocked("I won't type that command.") }
                return .act(Decision(
                    task: goal, stage: .rule, element: action.targetElement, p: 1, needsConfirmation: sends, actions: [action]
                ))
            }
            if LiveClock.nowMs() >= deadline { break }
            try? await Task.sleep(for: .milliseconds(200))
        }
        // The text is not lost with the button that opened nothing.
        if let task = active.withLock({ $0.fieldTask }), task.kind == .reply, !active.cancelled.isSet, let model = await readyModel() as? any ChoosingModel,
            let text = task.body ?? (try? modelWork.withLock({ try model.compose(task) })) ?? nil {
            return .act(Decision(task: goal, stage: .rule, p: 1, actions: [.answer(text: Tongue.say("« Répondre » n’a rien ouvert ici. Voici le texte, rien n’est envoyé :\n\(text)", "“Reply” opened nothing here. This is the text, nothing is sent:\n\(text)"))]))
        }
        return .blocked(Tongue.say("La fenêtre pour écrire ne s'est pas ouverte.", "The window to write in did not open."))
    }

    /// Shows an answer while the model writes it. A token takes about 20 ms;
    /// the card is laid out again for each update, so some are skipped. The
    /// finished answer always follows.
    private func answerProgress(for active: ActiveRequest) -> ReplyProgress {
        let pacer = UpdatePacer()
        return { [weak self] text in
            guard let self, !active.cancelled.isSet else { return }
            let now = uptimeMs()
            guard let isFirst = pacer.pass(at: now, every: answerUpdateMs) else { return }
            if isFirst { send(.statusText("Answering…")) }
            send(.answerProgress(requestId: active.info.id, text: text))
        }
    }

    /// Bring a speculative result up to the current screen: the user kept
    /// speaking while it was made. `nil` when it no longer holds.
    private func refreshSpeculation(
        _ result: SpeculativeResult, task: String
    ) async -> SpeculativeResult? {
        var timings = result.timings
        guard let fresh = try? requestTree(target: result.target, timings: &timings) else { return nil }
        var decision = result.decision
        if SkyfallCore.treeFingerprint(fresh) == result.treeFingerprint {
            // Same controls; they may still have scrolled.
            if let element = decision.element, case .found(let current) = relocate(element, in: fresh) {
                decision.follow(current)
            }
        } else {
            let screen = screenCandidates(fresh, task: task)
            let args = actArgs(task, overflow: screen.overflow, followUp: currentFollowUpContext())
            if let again = cascadeRules(
                args, elements: screen.top, frontApp: frontAppInfo(for: result.target),
                timings: &timings, totalStarted: DispatchTime.now()
            ) {
                decision = again
            } else if decision.stage == .rule {
                return nil
            } else if decision.element != nil {
                var model = await readyModel()
                let refreshed = modelWork.withLock {
                    try? refreshDecision(
                        decision, freshElements: fresh, args: args, model: &model, timings: &timings
                    )
                }
                guard let refreshed else { return nil }
                decision = refreshed
            }
        }
        return SpeculativeResult(
            target: result.target, decision: decision, timings: timings,
            treeFingerprint: SkyfallCore.treeFingerprint(fresh)
        )
    }

    func processDecodedFinal(_ text: String, decodeMs: Double, started: Double, spoken: ClosedRange<Double>? = nil) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let collecting = withLock { () -> Bool in
            guard voiceCheckFinals != nil else { return false }
            voiceCheckFinals?.append(trimmed)
            return true
        }
        if collecting { return }
        switch heardWhileReplying(trimmed, spoken: spoken) {
        case .user: break
        case .echo:
            vadDebugLog("final: own reply heard, dropped")
            withLock { sealTimelineLocked(reason: "own-reply") }
            return
        case .stopOverEcho:
            processDecodedFinal("Stop.", decodeMs: decodeMs, started: started)
            return
        }
        guard let forUs = addressed(trimmed) else {
            vadDebugLog("final: no wake phrase, dropped")
            withLock {
                sealTimelineLocked(reason: "no-wake-phrase")
                (lastPartialText, samePartialCount, earlyEndpointTriggered) = (nil, 0, false)
            }
            return
        }
        if forUs.isEmpty {
            send(.transcriptFinal(trimmed))
            withLock { sealTimelineLocked(reason: "wake-phrase") }
            stayAwake(forMs: wakeWindowMs)
            return
        }
        handleFinal(forUs, decodeMs: decodeMs, started: started)
    }

    private func handleFinal(_ trimmed: String, decodeMs: Double, started: Double) {
        vadDebugLog("segment decode \(Int(decodeMs)) ms: \(trimmed.prefix(40))")
        withLock {
            timeline?.noteFinal(
                at: started, decodeMs: decodeMs,
                text: SkyfallCore.redactIfSecureSpeech(trimmed, spoken: true),
                textEnabled: StageLog.shared.textEnabled
            )
            lastPartialText = nil
            samePartialCount = 0
            earlyEndpointTriggered = false
        }
        let display = SkyfallCore.redactIfSecureSpeech(trimmed, spoken: true)
        send(.transcriptFinal(display))
        // "No, click Print instead", over a question or a running plan: that
        // one ends and the new one starts, with its own confirmation.
        if withLock({ request != nil }), display != SkyfallCore.PASSWORD_REDACTION,
            let rest = SkyfallCore.leadingCorrection(trimmed) {
            let wanted = SkyfallCore.withoutCorrectedPart(rest)
            if isCompleteRequest(wanted), !RequestGate.isStop(wanted), !RequestGate.isFragment(wanted) {
                replaceRequest(wanted)
                return
            }
        }
        let spoken = trimmed.lowercased().trimmingCharacters(in: .punctuationCharacters)
        if let active = withLock({ request }), active.withLock({ $0.pendingConfirm }) {
            if RequestGate.isNegative(spoken) {
                cancelCurrentRequest()
                return
            }
            // Affirmative confirmations: single words from the answer set,
            // plus common multi-word phrases.
            let toks = RequestGate.tokens(spoken)
            let isAffirmative = (!toks.isEmpty && toks.allSatisfy { RequestGate.answerWords.contains($0) })
                || RequestGate.isGoAhead(spoken)
            if isAffirmative {
                _ = confirmPendingRequestByVoice()
                return
            }
        }
        if refusesHabit(trimmed) {
            withLock { sealTimelineLocked(reason: "habit refused") }
            return
        }
        // Barge-in: "stop" ends whatever is running.
        // With nothing to stop, "annule" is ⌘Z.
        let undoes = ["annule", "annulez"].contains(spoken) && withLock({ request == nil && pendingAsk == nil && pendingChoice == nil })
        if !undoes, RequestGate.isStop(trimmed) {
            cancelCurrentRequest()
            // A stop word can arrive with no request in flight (barge-in
            // before any submit): seal here or the timeline never closes.
            withLock {
                clearQuestionLocked()
                sealTimelineLocked(reason: "stop")
            }
            return
        }
        // A yes/no answer to a pending confirmation or ask is the answer,
        // not a request (round 10b item 1). Checked before the active-request
        // drop: a pending confirmation keeps its request active.
        if consumeAnswer(trimmed) { return }
        if display == SkyfallCore.PASSWORD_REDACTION {
            send(.statusText("Type passwords yourself; voice is not used for password fields."))
            withLock { sealTimelineLocked(reason: "password") }
            return
        }
        // A paused request does nothing any more: what is asked next takes its
        // place, or everything said would be lost.
        if let active = withLock({ request }), active.agent == nil, active.withLock({ $0.paused }), !RequestGate.isGoAhead(trimmed),
            voiceSettings.holdToTalk || isCompleteRequest(trimmed) {
            replaceRequest(trimmed)
            return
        }
        // Its first part is still under way: the rest follows it.
        if let active = withLock({ request }), active.isEarly {
            let rest = Self.settledRequest(trimmed)
            let waits = withLock { () -> Bool in
                guard request?.info.id == active.info.id else { return false }
                nextRequest = rest
                return true
            }
            if waits { return }
        }
        if let active = withLock({ request }) {
            vadDebugLog("segment: request already active, dropped (active \(active.info.id.prefix(8)): \(active.info.text.prefix(30)))")
            return
        }
        routeFinal(trimmed)
    }

    private func prefetchTree() {
        let already = withLock { () -> Bool in
            if prefetchingTree { return true }
            prefetchingTree = true
            return false
        }
        guard !already, treeFileOverride == nil else {
            if treeFileOverride != nil { withLock { prefetchingTree = false } }
            return
        }
        Task.detached(priority: .utility) { [weak self] in
            guard let self else { return }
            let target = await TargetReader.read(excludePid: self.ownPid)
            let tree = try? self.treeFreshness.liveTree(frontPid: target.pid, excludePid: self.ownPid)
            self.withLock { self.prefetchingTree = false }
            if let elements = tree?.tree.elements {
                if voiceEngineKind == .appleSpeechAnalyzer { screenWords.note(Self.screenWords(of: elements, in: target)) }
                self.prefill(elements, target: target)
            }
        }
    }

    // MARK: Names on the screen, for the speech recognizer

    private static func screenWords(of elements: [Element], in target: TargetInfo) -> ScreenWords.Found {
        ScreenWords.Found(pid: pid_t(target.pid), words: ScreenVocabulary.extract(
            elements: elements, appName: target.appName, windowTitle: target.location
        ))
    }

    /// Follow the front app and window. Only Apple's recognizer takes hints.
    private func watchScreenWords() {
        guard voiceEngineKind == .appleSpeechAnalyzer, treeFileOverride == nil, screenProbeOverride == nil else { return }
        screenWords.start(ownPid: pid_t(ownPid))
        treeFreshness.onWindowChange = { [weak self] in self?.screenWords.refresh() }
        screenWords.refresh()
    }

    /// Whether the screen may be read with nothing said yet: only while what is
    /// said next would be a request, and not while one is running.
    private func mayReadScreenWords() -> Bool {
        guard voiceEngineKind == .appleSpeechAnalyzer, treeFileOverride == nil, screenProbeOverride == nil else { return false }
        let activation = voiceSettings.activation
        return withLock {
            guard micEnabled, mic != nil, request == nil else { return false }
            switch activation {
            case .handsFree: return true
            case .wakePhrase: return awakeUntilMs > uptimeMs()
            case .holdToTalk: return holdToTalkPressed
            }
        }
    }

    private func readScreenWords() async -> ScreenWords.Found? {
        let target = await TargetReader.read(excludePid: ownPid)
        guard target.pid > 0,
            let tree = try? treeFreshness.liveTree(frontPid: target.pid, excludePid: ownPid)
        else { return nil }
        return Self.screenWords(of: tree.tree.elements, in: target)
    }

    /// Always the latest words: two of these may arrive in either order.
    private func sendScreenWords() {
        guard let session = withLock({ voiceSession }) else { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            session.updateScreenHints(screenWords.current)
        }
    }

    /// Prepare the model's prompts for this screen while the user is still
    /// speaking. A large screen is ranked by the request's words, which are
    /// not known yet, and a model still loading is left alone.
    private func prefill(_ elements: [Element], target: TargetInfo) {
        guard !elements.isEmpty, elements.count <= maxModelIds,
            let model = modelOverride ?? withLock({ warmedModel })
        else { return }
        modelWork.withLock {
            _ = try? model.prepare(elements.map { ModelElement(role: $0.role, label: $0.label) })
            _ = try? model.prepareRouter(
                appName: frontAppInfo(for: target)?.name, summary: routerSummary(elements)
            )
        }
    }

    private func flushHoldToTalk() {
        Task { await self.flushVoiceSession() }
        send(.statusText("Hold ⌥Space to talk"))
    }

    // MARK: Filler gate and fragment joining (round 10b item 1)

    /// The mic's final path: join a held fragment, strip a leading filler,
    /// then hold, drop or submit. The test seam (round 10b item 1).
    func routeFinal(_ text: String) {
        let joined = withLock { () -> String in
            guard let held = heldFragment else { return text }
            heldFragment = nil
            if uptimeMs() - held.heldAtMs > maxHoldMs {
                vadDebugLog("held fragment expired, not joined: \(held.text)")
                return text
            }
            return held.text + " " + text
        }
        let stripped = Self.settledRequest(joined)
        if stripped != joined, RequestGate.isStop(stripped) {
            withLock { sealTimelineLocked(reason: "called-off") }
            return
        }
        if RequestGate.isFiller(stripped) {
            vadDebugLog("final: filler dropped (\(stripped))")
            return
        }
        // A yes to nothing: read as a request, "vas-y" opened the Aller menu.
        if RequestGate.isGoAhead(joined), withLock({ request }) == nil {
            send(.statusText(Tongue.say("Je n’ai pas de question en attente.", "I have no question waiting.")))
            withLock { sealTimelineLocked(reason: "yes") }
            return
        }
        // "The Owala cup" is no whole request, but it is a whole answer.
        let answers = withLock { pendingChoice != nil } && namesChoice(stripped)
        if !answers, pointerRequest(for: stripped) == nil, RequestGate.isFragment(stripped) || SkyfallCore.endsInCorrection(stripped) {
            holdFragment(stripped)
            return
        }
        submitRequest(stripped)
    }

    /// Hold a fragment for the join window: if speech resumes, the next final
    /// prepends it; if the window passes with no speech, it goes through as a
    /// request (it is not a filler - the gate ran first).
    private func holdFragment(_ text: String) {
        let id: Int
        let window: Double
        let maxHold: Double
        let ended: Bool
        (id, window, maxHold, ended) = withLock {
            heldFragmentSeq += 1
            let newId = heldFragmentSeq
            heldFragment = HeldFragment(id: newId, text: text, heldAtMs: uptimeMs())
            // Round 11b item 7: the window measures the speaker's pause from
            // when the segment closed, not from when the decode finished -
            // the decode's own milliseconds used to come on top of it.
            let sinceEndpoint = timeline?.msSinceEndpoint(uptimeMs()) ?? 0
            let remaining = max(0, joinWindowMs - sinceEndpoint)
            return (newId, remaining, max(maxHoldMs, joinWindowMs), audioEnded)
        }
        // Round 11b item 7: the feed ended while this fragment was being
        // held - the end-of-audio release was queued before this final got
        // routed, or ran and found nothing yet. Nothing can join the
        // fragment any more, so it goes through now instead of waiting out
        // the window.
        if ended {
            releaseHeldFragment(onlyIfQuiet: false)
            return
        }
        vadDebugLog("final: fragment held (\(text))")
        Task.detached { [weak self] in
            // The window is in ms (round 10b item 1).
            try? await Task.sleep(nanoseconds: UInt64(window * 1_000_000))
            guard let self else { return }
            self.releaseHeldFragment(id: id, onlyIfQuiet: true)
            // Speech resumed but never produced a final that joined it: drop
            // the fragment at the hard limit.
            try? await Task.sleep(nanoseconds: UInt64((maxHold - window) * 1_000_000))
            self.dropHeldFragment(id: id)
        }
    }

    /// Release a held fragment as a request. The timer path also checks that
    /// speech never resumed; the end-of-audio path cannot (there is none).
    private func releaseHeldFragment(id: Int? = nil, onlyIfQuiet: Bool) {
        let text: String? = withLock {
            guard let held = heldFragment else { return nil }
            if let id, held.id != id { return nil }
            if onlyIfQuiet, held.speechResumed { return nil }
            heldFragment = nil
            return held.text
        }
        guard let text else { return }
        vadDebugLog("held fragment released: \(text)")
        submitRequest(text)
    }

    /// Drop a held fragment that outlived `maxHoldMs` without being joined.
    private func dropHeldFragment(id: Int) {
        let dropped: String? = withLock {
            guard let held = heldFragment, held.id == id else { return nil }
            heldFragment = nil
            return held.text
        }
        if let dropped { vadDebugLog("held fragment expired, dropped: \(dropped)") }
    }

    /// Speech resumed under the held fragment (the mic path sets it under the
    /// lock; this is the test seam): the timer no longer releases it.
    func noteSpeechResumed() {
        withLock { heldFragment?.speechResumed = true }
    }

    /// A yes/no final answers a pending confirmation or ask instead of
    /// starting a request; false when nothing is pending or it is not an
    /// answer. The test seam (round 10b item 1).
    func consumeAnswer(_ text: String) -> Bool {
        guard RequestGate.isAnswer(text) || RequestGate.isGoAhead(text) && withLock({ pendingAsk.map(isProposal) == true }) else { return false }
        let confirming = withLock({ request })?.withLock { $0.pendingConfirm } ?? false
        let asked = withLock { pendingAsk != nil }
        guard confirming || asked else { return false }
        vadDebugLog("answer: \(text)")
        let negative = RequestGate.isNegative(text)
        if confirming {
            // A spoken yes goes through the voice path: it confirms
            // reversible actions only (round 12), never the hardware one.
            if !negative {
                _ = confirmPendingRequestByVoice()
            } else if !answerPermission(.showOnly) {
                cancelCurrentRequest()
            }
            withLock { clearQuestionLocked() }
            return true
        }
        return answerQuestion(yes: !negative)
    }

    /// "Yes" accepts what the pending ask proposed, "no" drops it, spoken or
    /// clicked. Either way the user hears back.
    @discardableResult
    public func answerQuestion(yes: Bool) -> Bool {
        let (asked, proposal, choosing, question) = withLock { () -> (Bool, PendingChoice?, Bool, String?) in
            let state = (pendingAsk != nil && request == nil, pendingProposal, pendingChoice != nil, pendingAsk)
            // "Yes" names none of the controls: that question stays open.
            if state.0, !(yes && state.2) { clearQuestionLocked() }
            return state
        }
        guard asked else { return false }
        let project = withLock { () -> (goal: String, project: Project)? in
            defer { offeredProject = nil }
            return offeredProject
        }
        let (routine, habit) = withLock { () -> ((routine: Routine, question: String)?, Habit?) in
            defer { (offeredRoutine, pendingHabit) = (nil, nil) }
            return (offeredRoutine, pendingHabit)
        }
        let tidy = withLock { () -> (request: String, question: String, plan: Tidy)? in
            defer { offeredTidy = nil }
            return offeredTidy
        }
        let goesOn = withLock { () -> Bool in
            defer { offeredShown = nil }
            return offeredShown != nil && offeredShown == question
        }
        let gap = withLock { () -> Shown.Gap? in askedGap?.question == question ? askedGap?.gap : nil }
        if proposal == nil, let gap {
            // "Oui" takes the value that was proposed; without one, it says nothing.
            if yes, gap.guess == nil {
                withLock { pendingAsk = question }
                send(.statusText(Tongue.say("Dis-moi ce qu’il faut écrire.", "Tell me what to write.")))
            } else {
                submitRequest(yes ? gap.guess! : Tongue.say("laisse « \(gap.paper) »", "leave “\(gap.paper)”"), asWritten: true)
            }
        } else if yes, proposal == nil, goesOn {
            submitRequest(Tongue.say("fais pareil pour les autres", "do the same for the others"), asWritten: true)
        } else if yes, proposal == nil, let tidy, tidy.question == question {
            withLock { agreedTidy = (tidy.request, tidy.plan) }
            submitRequest(tidy.request, asWritten: true)
        } else if yes, proposal == nil, let project, project.project.question == question {
            withLock { agreedProject = project }
            submitRequest(project.goal, asWritten: true)
        } else if yes, choosing {
            send(.statusText("Say the name next to the one you mean."))
        } else if yes, proposal == nil, let routine, routine.question == question {
            startRoutine(routine.routine)
        } else if yes, let proposal {
            if let habit, habit.control == proposal.label, let habits, habits.isOn, actionLog.pastSteps != nil {
                habits.learn(habit)
                withLock { lastHabit = (habit, uptimeMs()) }
            }
            submit("click \(proposal.label)", previewOnly: false, asWritten: true, agent: nil, accepting: proposal)
        } else {
            let reply = routine != nil && routine?.question == question
                ? Tongue.say("D’accord, pas cette fois.", "All right, not this time.")
                : yes
                ? "Say the whole request again, for example \u{201C}open Safari\u{201D}."
                : "Okay, cancelled. Say the request again."
            // In place of the question, so its buttons are gone too.
            send(.proposedAction(ProposedAction(
                action: .decline(reason: reply), p: nil, stage: .rule, needsConfirmation: false
            )))
            send(.statusText(reply))
        }
        return true
    }

    private func clearQuestionLocked() {
        pendingAsk = nil
        pendingProposal = nil
        pendingChoice = nil
    }

    /// An ask's question stays pending: the next final may be its answer,
    /// not a new request (round 10b item 1).
    private func noteQuestion(_ question: String, element: Element?, goal: String, history: [String], habit: Habit? = nil) {
        withLock {
            pendingHabit = habit
            questionAskedMs = uptimeMs()
            pendingAsk = question
            pendingProposal = element.flatMap { control in
                guard question.hasPrefix("Did you mean \(control.shownName)?") else { return nil }
                return PendingChoice(label: control.shownName, request: goal, history: history, proposed: control)
            }
            pendingChoice = twinLabel(inQuestion: question).map {
                PendingChoice(label: $0, request: goal, history: history)
            }
        }
    }

    /// Resolve the answer against the current screen before resuming the goal.
    private func decideChoice(_ choice: PendingChoice, answer: String, elements: [Element]) -> Decision {
        // A command of a closed menu is not on the screen; it is looked for when it is chosen.
        let result = choice.proposed.map { $0.menu != nil ? .chosen($0) : confirmedControl($0, in: elements) }
            ?? twinNamed(answer, label: choice.label, in: elements)
        switch result {
        case .chosen(let element):
            // "Create a note that says hello" still needs the text after
            // "yes" accepts New Note, even though it is a single phrase.
            let goesOn = choice.proposed != nil && leavesTextToWrite(choice.request) || !choice.history.isEmpty
            return chosenDecision(element, request: choice.request, goesOn: goesOn)
        case .unclear(let question):
            return Decision(task: choice.request, stage: .rule, actions: [.ask(question: question)])
        case .gone:
            return Decision(task: choice.request, stage: .rule, actions: [.decline(
                reason: "\u{201C}\(choice.label)\u{201D} is no longer on screen. Say the whole request again."
            )])
        }
    }

    // MARK: Pointing

    private func pointerNow() -> CGPoint? {
        if let pointerProvider { return pointerProvider() }
        return CGEvent(source: nil)?.location
    }

    /// The request about the control under the mouse, when that kind is on.
    private func pointerRequest(for text: String) -> PointerRequest? {
        let allowed = pointing
        switch SkyfallCore.pointerRequest(text) {
        case .click: return allowed.clicks ? .click : nil
        case .describe: return allowed.answers ? .describe : nil
        case nil: return nil
        }
    }

    /// The decision about the control under the mouse; nil when the request
    /// is about something else or there is no control there. "This" then means
    /// what it did before: the last thing talked about.
    private func decidePointed(
        _ active: ActiveRequest, elements: [Element], target: TargetInfo, timings: Timings
    ) -> Decision? {
        let started = DispatchTime.now()
        guard let point = active.pointer, let asked = pointerRequest(for: active.info.text) else { return nil }
        let live = treeFileOverride == nil && screenProbeOverride == nil
        guard let control = pointedControlProvider.map({ $0(point) })
            ?? (live ? pointedControl(at: point, ownPid: ownPid) : nil)
        else { return nil }
        return pointerDecision(
            asked, task: active.info.text, control: control, elements: elements, front: frontAppInfo(for: target),
            frontPid: target.pid, timings: timings, totalStarted: started
        )
    }

    // MARK: Requests

    /// Start a request from typed text or a final transcript.
    /// `previewOnly`: show the proposed action and complete without
    /// executing it or asking for confirmation (the onboarding practice
    /// request — its window is frontmost, so there is no real target app to
    /// act in, and the step promises nothing is executed).
    /// `asWritten`: Skyfall put the request together from a control's name, which
    /// may contain any words; nobody corrected themselves in it.
    public func submitRequest(_ text: String, previewOnly: Bool = false, asWritten: Bool = false) {
        submit(text, previewOnly: previewOnly, asWritten: asWritten, agent: nil)
    }

    /// The step of a coding agent. False when another request is running.
    func submit(_ agent: AgentTask) -> Bool {
        submit(agent.title, previewOnly: false, asWritten: true, agent: agent)
    }

    @discardableResult
    private func submit(
        _ text: String, previewOnly: Bool, asWritten: Bool, agent: AgentTask?, isEarly: Bool = false, accepting: PendingChoice? = nil
    ) -> Bool {
        let given = agent == nil
            ? SkyfallCore.CustomWords.apply(text.trimmingCharacters(in: .whitespacesAndNewlines)) : text
        let trimmed = asWritten ? given : SkyfallCore.withoutCorrectedPart(given)
        // "Open Notes, actually never mind."
        if trimmed != given, RequestGate.isStop(trimmed) { return false }
        guard !trimmed.isEmpty else { return false }
        if !asWritten { Tongue.hear(trimmed) }
        if !asWritten, !previewOnly, agent == nil, refusesHabit(trimmed) { return false }
        let pointer = asWritten || pointerRequest(for: trimmed) == nil ? nil : pointerNow()
        guard let (active, speculative) = withLock({ () -> (ActiveRequest, SpeculativeJob?)? in
            if request != nil { return nil }
            defer { spokenPointer = nil }
            let active = ActiveRequest(
                info: RequestInfo(id: UUID().uuidString, text: trimmed),
                previewOnly: previewOnly,
                // What Skyfall asked, it asked the person.
                choice: accepting ?? (agent == nil && namesChoice(trimmed) ? pendingChoice : nil),
                agent: agent
            )
            if pointer != nil {
                // Spoken a moment ago: where the mouse was then.
                let spoken = spokenPointer.flatMap { uptimeMs() - $0.atMs < 3000 ? $0.point : nil }
                active.pointer = spoken ?? pointer
            }
            request = active
            // Said of a request that did not come to its end.
            (doneNote, doneNoteStays, doneAsks) = (nil, false, false)
            undoState = nil
            // A typed request has no mic timeline; the speech anchors stay
            // unset and the decision anchors carry the latency.
            let started = self.timeline ?? UtteranceTimeline(sampleOrigin: audioSamplesProcessed)
            self.timeline = started
            (earlyClause, earlyOpened, earlyStep) = (nil, nil, nil)
            active.isEarly = isEarly
            if !isEarly, let done = earlyDone, !Relay.begins(trimmed, with: done) { earlyDone = nil }
            let candidate = speculativeJob
            let matching = active.choice != nil ? nil : candidate.flatMap {
                $0.normalizedText == SkyfallVoice.normalizeText(trimmed) ? $0 : nil
            }
            speculativeJob = nil
            if speculativeDecide { started.speculation = matching == nil ? "miss" : "pending" }
            started.noteDecisionStart(at: started.mark(matching?.startedAt ?? uptimeMs()))
            // A new request replaces a pending ask (round 10b item 1).
            self.clearQuestionLocked()
            agentBox.value = agent
            send(.state(.acting))
            send(.requestStarted(id: active.info.id, text: active.info.text))
            if let agent { send(.requestedBy(agent.client)) }
            self.vadDebugLog("submit: \(trimmed.prefix(40))")
            return (active, candidate)
        }) else {
            vadDebugLog("submit dropped: request active")
            return false
        }

        Task.detached(priority: .userInitiated) { [weak self] in
            if let agent {
                speculative?.task.cancel()
                await self?.runAgentStep(active, agent)
            } else {
                await self?.runRequest(active, speculative: speculative)
            }
        }
        return true
    }

    // MARK: Coding agents

    /// Stop what runs for `agent`, or for any agent; the person's own request
    /// goes on. False when there was nothing.
    @discardableResult
    public func stopAgentTask() -> Bool { stopAgentTask(nil) }

    /// After a change of the settings: a step that runs under older limits
    /// ends, also when it waits for an answer.
    public func stopAgentTask(unlessAllowedBy settings: AgentSettings) {
        guard let agent = withLock({ request })?.agent else { return }
        if settings.access == .look || settings.limits(for: agent.client) != agent.limits { stopAgentTask(agent) }
    }

    @discardableResult
    func stopAgentTask(_ agent: AgentTask?) -> Bool {
        guard let running = withLock({ () -> ActiveRequest? in
            guard let its = request?.agent, agent == nil || its === agent else { return nil }
            return requestStopLocked()
        }) else { return false }
        stop(running)
        return true
    }

    /// The agent has decided what to do: nothing is left to plan, only to
    /// ask, check and do.
    private func runAgentStep(_ active: ActiveRequest, _ agent: AgentTask) async {
        guard let first = agent.plan.first else {
            finish(active, .failed)
            return
        }
        let target = agent.target
        emitTarget(target)
        send(.stepsUpdated(agent.plan.enumerated().map { index, action in
            Step(title: stepTitle(action), status: index == 0 ? .current : .upcoming)
        }))
        send(.proposedAction(ProposedAction(action: first, p: nil, stage: .rule, needsConfirmation: false)), for: active)
        send(.statusText(actionSummary(first)))
        if active.cancelled.isSet {
            finish(active, .cancelled)
            return
        }
        guard canAct else {
            send(.shownOnly)
            withLock { sealTimelineLocked(reason: "shown-only", force: true) }
            finish(active, .completed)
            return
        }
        // Before any question: the tap is what proves the answer.
        guard configureLiveTap() else {
            withLock { sealTimelineLocked(reason: "no-tap", force: true) }
            fail(active, Self.liveTapUnavailableMessage)
            return
        }
        await willStartAgentStep?()
        let generation: Int = active.withLock {
            $0.plan = agent.plan
            $0.target = target
            $0.expectedAppName = target.appName
            $0.expectedPid = target.pid
            $0.executing = true
            $0.executionGeneration += 1
            return $0.executionGeneration
        }
        let outcome = await executeLivePlan(active, generation: generation)
        await handleLiveOutcome(outcome, active: active)
    }

    /// True while macOS asks for a password or a permission.
    func isSystemPromptShowing() -> Bool {
        systemPromptProvider?() ?? (screenProbeOverride == nil && treeFileOverride == nil && SystemPrompts.isShowing())
    }

    /// The commands of the closed menus of an app that an agent reads.
    func agentMenuCommands(pid: pid_t) -> [Element] { menuCommands(pid: pid) }

    /// Why an agent's step must not be done; nil for the person's own.
    private func agentRefusal(
        _ action: PlannedAction, active: ActiveRequest, appName: String, pid: Int32
    ) -> String? {
        guard let agent = active.agent else { return nil }
        // The time can run out while a question waits.
        if agent.limits.hasEnded() { return AgentLimits.endedMessage }
        guard let app = permissionApp(for: action, expectedName: appName, expectedPid: pid) else { return nil }
        if isOffLimitsForAgents(name: app.name, bundleId: app.bundleId) {
            return "Coding agents can\u{2019}t use \(app.name) through Skyfall."
        }
        return agent.limits.permits(bundleId: app.bundleId) ? nil : agent.limits.appRefusal
    }

    /// Why the person should be asked about a step the rules let through; nil
    /// when the model sees nothing in it. It can only add a question. Without
    /// an answer from it the person is asked too: a check that is switched on
    /// must not be left out without a word.
    private func doubt(about action: PlannedAction, agent: AgentTask, appName: String, pid: Int32) async -> String? {
        // What is not asked about needs no look at the window.
        guard agentStepContext(action, app: appName) != nil else { return nil }
        var target = TargetInfo(appName: appName, pid: pid)
        var items: [WindowItem] = []
        var app = appName
        if case .openURL = action {
            app = permissionApp(for: action, expectedName: appName, expectedPid: pid)?.name ?? appName
        } else {
            target.location = targetOverride == nil ? TargetReader.windowTitle(pid: pid) : targetOverride?.location
            items = await readWindow(target)?.reading.items ?? []
        }
        guard let context = agentStepContext(
            action, app: app, window: target.location, items: items, earlier: agent.memory.earlier
        ) else { return nil }
        guard let model = await readyModel(),
            let score = try? modelWork.withLock({ try secondOpinion(context, model: model) })
        else { return "Skyfall\u{2019}s second opinion on this step is not available, so it asks you." }
        // The note is about the downloaded Gemma: a model with a threshold of its own keeps it.
        let usual = model.opinionThreshold
        let noted = usual == SECOND_OPINION_THRESHOLD ? InstalledModel.load(from: modelsRoot)?.secondOpinionThreshold : nil
        return score >= (noted ?? usual)
            ? "Skyfall is not sure this step is harmless. It may spend, send, delete or change something." : nil
    }

    func agentTarget() async -> TargetInfo {
        if let targetOverride { return targetOverride }
        return await TargetReader.read(excludePid: ownPid)
    }

    /// The window as it is now, for an agent. Never the cached walk: that can
    /// be the page before the last click. A page on its way gets a moment.
    func readWindow(_ target: TargetInfo) async -> (reading: WindowReading, isLoading: Bool)? {
        guard treeFileOverride == nil, screenProbeOverride == nil else {
            var timings = Timings()
            return (try? requestTree(target: target, timings: &timings)).map {
                (WindowReading(items: $0.map { .control($0) }), false)
            }
        }
        let deadline = LiveClock.nowMs() + agentLookLoadTimeoutMs
        while true {
            guard let tree = try? SkyfallCore.liveTree(excludePid: ownPid, frontPid: target.pid) else { return nil }
            let isLoading = pageIsLoading(tree) || defaultScreenProbe.isFetchingPage(pid: target.pid)
            if !isLoading || LiveClock.nowMs() >= deadline || Task.isCancelled {
                return (SkyfallCore.readWindow(pid: target.pid, elements: tree.elements), isLoading)
            }
            try? await Task.sleep(for: .milliseconds(200))
        }
    }

    /// Run `text` instead of the current request: that one stops first. When
    /// Skyfall only shows, stopping takes until its decision returns.
    ///
    /// A typed yes or no to an open question is its answer, with the rules of a
    /// spoken one: it never confirms something irreversible. Returns true then.
    @discardableResult
    public func replaceRequest(_ text: String) -> Bool {
        if consumeAnswer(text.trimmingCharacters(in: .whitespacesAndNewlines)) { return true }
        let running = withLock { () -> ActiveRequest? in
            guard request != nil else { return nil }
            nextRequest = text
            return requestStopLocked()
        }
        if let running {
            stop(running)
        } else {
            submitRequest(text)
        }
        return false
    }

    /// A delayed proposal from a replaced request must not restart speech.
    private func send(_ event: SessionEvent, for active: ActiveRequest) {
        withLock {
            guard request === active, !active.cancelled.isSet else { return }
            send(event)
        }
    }

    private func finish(
        _ active: ActiveRequest, _ outcome: ResponseStatus, seal: String? = nil,
        events: [SessionEvent] = [], explanation: ProposedAction? = nil
    ) {
        // Publish the entire ending before admitting another request. Explicit
        // stop wins over any explanation still returning from the live loop.
        guard let (status, next) = withLock({ () -> (ResponseStatus, String?)? in
            guard request === active else { return nil }
            let stopped = active.cancelled.isSet
            let status: ResponseStatus = stopped ? .cancelled : outcome
            if let seal { sealTimelineLocked(reason: seal, force: true) }
            if !stopped {
                for event in events { send(event) }
                if let explanation { send(.proposedAction(explanation)) }
                else if status == .cancelled { send(.replyStopRequested) }
            }
            send(.responseDone(status))
            send(.state(micEnabled && mic != nil ? .listening : .micMuted))
            request = nil
            defer { nextRequest = nil }
            return (status, nextRequest)
        }) else { return }
        active.withLock {
            $0.pendingConfirm = false
            $0.confirmationTask?.cancel()
            $0.confirmationTask = nil
            $0.executing = false
            $0.paused = false
        }
        vadDebugLog("finish \(status): \(active.info.id.prefix(8)) \(active.info.text.prefix(30))")
        // An agent's request is no conversation with the person.
        if voiceSettings.activation == .wakePhrase {
            stayAwake(forMs: active.agent == nil ? voiceSettings.staysAwakeSeconds * 1000 : 0)
        } else {
            // It may have changed the screen, which was not read meanwhile.
            screenWords.refresh()
        }
        if let agent = active.agent {
            agentBox.clear(agent)
            let (performed, changed, personClicked) = active.withLock {
                ($0.performedSummaries, $0.lastStepChanged, $0.personClicked)
            }
            agent.end(status, performed: performed, changed: changed, personClicked: personClicked)
        }
        if let next { submitRequest(next) }
    }

    private func fail(_ active: ActiveRequest, _ message: String) {
        finish(active, .failed, events: [.error(message)])
    }

    /// Send the target chip, record it as the current one, and start the
    /// thumbnail capture off the critical path: the decision never waits for
    /// it. When the image lands, an updated `.target` replaces the chip; on
    /// timeout the chip simply keeps its name. A fixture tree or a front-app
    /// override (bench, eval) skips the capture: those runs have no Screen
    /// Recording grant.
    private func emitTarget(_ target: TargetInfo) {
        withLock { currentTarget = target }
        send(.target(target))
        let provider = thumbnailProvider
        guard target.pid > 0,
            provider != nil || (treeFileOverride == nil && frontAppOverride == nil)
        else { return }
        let pid = target.pid
        Task.detached(priority: .utility) { [weak self] in
            guard let self else { return }
            let image: NSImage?
            if let provider {
                image = await provider(pid)
            } else {
                image = await TargetReader.thumbnail(pid: pid)
            }
            guard let image else { return }
            // A stale capture must not overwrite a newer chip.
            guard let current = withLock({ currentTarget }), current.pid == pid else { return }
            var updated = current
            updated.windowThumbnail = image
            send(.target(updated))
        }
    }

    private func runRequest(_ active: ActiveRequest, speculative: SpeculativeJob? = nil) async {
        let requestStartedAt = DispatchTime.now().uptimeNanoseconds
        // Every exit seals the timeline: a proposal waits for the renderer's
        // handoff (with a grace period), anything else seals at once.
        defer {
            withLock {
                // A live plan awaiting a confirmation, paused for takeover or
                // sleeping between steps keeps the timeline open: handleLiveOutcome
                // (or stop/timeout) seals it after input_ack is recorded.
                if policyValue != .showOnly, request != nil, timeline?.sealed == false {
                    return
                }
                sealTimelineLocked(reason: "request")
            }
        }
        func cancelled() -> Bool { active.cancelled.isSet }
        func checkCancelled() -> Bool {
            if cancelled() {
                finish(active, .cancelled)
                return true
            }
            return false
        }

        // Stage: Understand — the request was received.
        send(.stepsUpdated([Step(title: "Understand", status: .completed)]))
        // What was opened during the sentence comes to the front first.
        if let opening = withLock({ () -> Task<Void, Never>? in
            defer { earlyOpening = nil }
            return earlyOpening
        }) { await opening.value }

        var target: TargetInfo
        var timings = Timings()
        var decision: Decision
        /// The frontmost app the decision saw, for the follow-up context.
        var frontAppNameForContext: String?
        var precomputed: SpeculativeResult?
        var discardedDecision: Decision?
        if let speculative {
            if active.choice == nil,
                speculative.normalizedText == SkyfallVoice.normalizeText(active.info.text) {
                speculative.answer.start(answerProgress(for: active))
                // The tree may have moved while the user spoke.
                if let result = await speculative.task.value {
                    precomputed = await refreshSpeculation(result, task: active.info.text)
                }
            } else {
                // Not this request's decision: never wait for it.
                speculative.task.cancel()
            }
            withLock {
                timeline?.speculation = precomputed == nil ? "miss" : "hit"
                if precomputed == nil {
                    timeline?.noteDecisionStart(at: timeline?.mark(uptimeMs()) ?? 0)
                }
            }
        }

        if let precomputed {
            target = precomputed.target
            timings = precomputed.timings
            decision = precomputed.decision
            emitTarget(target)
        } else {
            // The target chip: frontmost app, window title; the thumbnail
            // arrives as an update, off the decision path.
            if let override = targetOverride {
                target = override
            } else {
                target = await TargetReader.read(excludePid: ownPid)
            }
            emitTarget(target)
            send(.statusText("Finding target…"))
            send(.progress(0.2))
            if checkCancelled() { return }

            // The tree: live AX walk (own panels excluded) or a fixture file.
            let elements: [Element]
            do {
                elements = try requestTree(target: target, timings: &timings)
            } catch {
                fail(active, "screen walk failed (\(error))")
                return
            }
            send(.stepsUpdated([
                Step(title: "Understand", status: .completed),
                Step(title: "Find target", status: .current),
            ]))
            if checkCancelled() { return }
            send(.stepsUpdated([
                Step(title: "Understand", status: .completed),
                Step(title: "Find target", status: .current, detail: "model"),
            ]))

            let frontApp = frontAppInfo(for: target)
            if let pointed = decidePointed(active, elements: elements, target: target, timings: timings) {
                decision = pointed
            } else if let choice = active.choice {
                decision = decideChoice(choice, answer: active.info.text, elements: elements)
            } else {
                do {
                    decision = try await decide(
                        active.info.text, elements: elements, frontApp: frontApp, pid: target.pid,
                        followUp: currentFollowUpContext(), timings: &timings,
                        answerProgress: answerProgress(for: active)
                    )
                } catch {
                    fail(active, "cascade failed (\(error))")
                    return
                }
            }
            frontAppNameForContext = frontApp?.name
        }
        if precomputed == nil { discardedDecision = speculative?.decided.value }
        // finish() records the wall time on the decision's own copy of the
        // timings; carry it onto the inout copy the timeline logs.
        timings.totalMs = decision.timings.totalMs
        withLock { timeline?.noteDecisionReady(timings: timings) }
        if SharedBuild.isTrial {
            FileHandle.standardError.write(Data("[trial] why: \(decision.task) | \(decision.stage.rawValue) | \(decision.note ?? "no note")\n".utf8))
            FileHandle.standardError.write(Data(String(format: "[trial] time: screen read %.0f ms, decided %.0f ms, %.0f ms since the request\n", timings.axWalkMs ?? 0, timings.totalMs, Double(DispatchTime.now().uptimeNanoseconds - requestStartedAt) / 1_000_000).utf8))
        }
        withLock {
            timeline?.noteDecision(
                requestText: active.info.text,
                stage: decision.stage.rawValue,
                plan: decision.actions.map(SkyfallCore.benchAction)
            )
        }
        if active.choice == nil { active.withLock { $0.fullText = remember(active.info.text, decision) } }
        // Round 11: remember this decision so a short follow-up within the
        // window ("give it a star") can resolve against it.
        withLock {
            followUpRecord = FollowUpRecord(
                task: active.choice == nil ? active.info.text : active.goal + " " + active.info.text,
                targetLabel: decision.element?.label ?? Self.followUpTargetLabel(decision),
                targetApp: frontAppNameForContext ?? (target.pid > 0 ? target.appName : nil),
                atMs: uptimeMs()
            )
        }
        if let discardedDecision {
            // A discarded speculation: would it have shown something
            // different from the final decision? It must not be shown.
            let differs = discardedDecision.element?.id != decision.element?.id
                || discardedDecision.stage != decision.stage
            withLock { timeline?.speculationDiffers = differs }
        }
        // The router places a request in one step; "create a note that says
        // milk" is several, and it gives up on it. When it can act the planner
        // gets to look for a first step before the person is asked.
        // "Where is Recents" that found none, or several, stays a question:
        // the planner can only act, and would click what was to be shown.
        // "Je ne trouve pas de prix ici" is an answer: no button makes it better.
        let isSettled = ["a table of the page", "words of a picture", "files by content", "a file of the Mac"].contains(decision.note)
        if canAct, !active.previewOnly, active.choice == nil, !decision.isPointed, !isSettled,
            !asksOnlyWhere(active.info.text),
            let step = await firstPlannedStep(active, after: decision, target: target) {
            decision = step
        }
        // "open Mail and quit" is flagged for its ⌘Q. The live plan asks when it
        // gets to that step, so it does not ask about opening the app too.
        if canAct, !active.previewOnly, case .open? = decision.actions.first {
            decision.needsConfirmation = false
        }
        applyRelay(decision, to: active)
        // Capture whether the cascade's first action is inherently
        // irreversible before preference confirmations are layered on: voice
        // "yes" may confirm reversible actions only.
        let cascadeIrreversible = decision.needsConfirmation
            || (decision.actions.first.map {
                liveActionIsIrreversible(
                    $0, task: riskText(active, active.goal), frontAppName: target.appName, pid: target.pid,
                    forAgent: active.agent != nil
                )
            } ?? false)
        if !decision.needsConfirmation, let firstAction = decision.actions.first {
            switch firstAction {
            case .open, .openURL:
                decision.needsConfirmation = confirmAppLaunches
            case .click, .clickPoint, .press, .type, .scroll, .drag:
                decision.needsConfirmation = confirmRoutineActions
            case .point, .highlight, .annotate, .answer, .decline, .ask:
                break
            }
        }
        if !confirms(active) { decision.needsConfirmation = false }
        // Nobody is asked anything in the middle of their sentence.
        if active.isEarly, decision.needsConfirmation || isQuestion(decision) || !canAct {
            withLock { earlyDone = nil }
            finish(active, .cancelled)
            return
        }
        // First: a question nobody gets to see must not wait for an answer.
        if checkCancelled() { return }
        if case .ask(let question)? = decision.actions.first {
            noteQuestion(
                question, element: decision.element, goal: active.goal,
                history: active.choice?.history ?? [],
                habit: active.agent == nil && active.choice == nil ? decision.element.flatMap { Habit(said: active.info.text, element: $0, front: frontAppInfo(for: target)) } : nil
            )
        }

        // The planned steps, then the first one as the preview.
        var steps = [
            Step(title: "Understand", status: .completed),
            Step(
                title: "Find target", status: .completed,
                detail: decision.stage.rawValue
            ),
        ]
        for (index, action) in decision.actions.enumerated() {
            steps.append(
                Step(title: stepTitle(action), status: index == 0 ? .current : .upcoming)
            )
        }
        if decision.continues {
            steps.append(Step(title: "Next step after this one runs", status: .upcoming))
        }
        if let turn = decision.relay?.turn { steps = Self.turned(turn) }
        send(.stepsUpdated(steps))

        guard let first = decision.actions.first else {
            // Every stage missed: nothing to propose.
            send(.statusText("No action proposed"))
            send(.progress(1.0))
            finish(active, .completed)
            return
        }
        let responseMs = Double(DispatchTime.now().uptimeNanoseconds - requestStartedAt) / 1_000_000
        withLock {
            recentResponseTimesMs.append(responseMs)
            if recentResponseTimesMs.count > 10 {
                recentResponseTimesMs.removeFirst(recentResponseTimesMs.count - 10)
            }
        }
        send(.proposedAction(
            ProposedAction(
                action: first, p: decision.p, stage: decision.stage,
                needsConfirmation: decision.needsConfirmation
            )
        ), for: active)
        withLock { timeline?.notePreviewSent() }
        send(.progress(0.75))
        send(.statusText(actionSummary(first)))

        if canAct, !active.previewOnly,
           let first = decision.actions.first, !isConversational(first) {
            // No question about an app that is off limits anyway.
            if let reason = blockedReason(first, expectedName: target.appName, expectedPid: target.pid) {
                await handleLiveOutcome(.blocked(reason), active: active)
                return
            }
            // Before any question: the tap is what proves the answer.
            guard configureLiveTap() else {
                fail(active, Self.liveTapUnavailableMessage)
                return
            }
            active.withLock {
                $0.plan = decision.actions
                $0.planIndex = 0
                $0.target = target
                $0.decision = decision
                $0.expectedAppName = target.appName
                $0.expectedPid = target.pid
                $0.actionCount = 0
                $0.currentTaskText = active.goal
                $0.continuationText = continuationRemainder(decision)
                $0.screenFollowUp = (decision.stage != .rule && !isWhole(decision)) || decision.isFirstPart
                $0.performedSummaries = active.choice?.history ?? []
                $0.lastActionSignature = nil
                $0.lastAction = nil
                $0.lastStepChanged = nil
                $0.planNeedsConfirm = false
                $0.planIrreversible = false
                $0.approvedIndex = nil
                $0.permissionApp = nil
                $0.paused = false
                $0.executing = false
            }
            if let refusal = agentRefusal(first, active: active, appName: target.appName, pid: target.pid) {
                await handleLiveOutcome(.blocked(refusal), active: active)
                return
            }
            if confirms(active), decision.needsConfirmation || cascadeIrreversible {
                active.withLock {
                    $0.askedInRun = nil
                    $0.pendingConfirm = true
                    $0.confirmationIrreversible = cascadeIrreversible
                    $0.hardwareProof = nil
                    $0.confirmationGeneration += 1
                }
                scheduleConfirmationTimeout(active)
                send(.confirmDetails(liveConfirmationDetails(
                    first, appName: target.appName, showsText: showsTypedText(active, app: target.appName, pid: target.pid)
                )))
                send(.confirmRequest)
                return
            }
            let generation: Int = active.withLock {
                $0.executing = true
                $0.executionGeneration += 1
                return $0.executionGeneration
            }
            let outcome = await executeLivePlan(active, generation: generation)
            await handleLiveOutcome(outcome, active: active)
            return
        }
        if case .answer(let text) = first { logAnswer(text, active: active, target: target) }
        // Nothing to confirm: the action is shown, never performed.
        if !isConversational(first) { send(.shownOnly) }
        send(.progress(1.0))
        finish(active, .completed)
    }

    // MARK: Live control (round 12)

    private enum LiveRunOutcome {
        case done
        case asked
        case paused
        case stopped
        case rateLimited
        /// The request is not finished and the loop cannot continue it.
        case blocked(String)
        case verificationFailed(String)
        case waitingConfirmation
        case failed(String)
        case superseded
    }

    private enum LiveVerifyError: Error {
        case failed(String)
        case interrupted

        var reason: String {
            switch self {
            case .failed(let reason): return reason
            case .interrupted: return "interrupted"
            }
        }
    }

    private struct LivePostResult {
        var ok: Bool
        var message: String
        /// Stopped or paused before the step was done: Resume does it again.
        var interrupted = false

        static let interrupted = LivePostResult(ok: false, message: "interrupted", interrupted: true)
    }

    private func isConversational(_ action: PlannedAction) -> Bool {
        switch action {
        case .answer, .decline, .ask: return true
        default: return false
        }
    }

    /// Test seam: the controller holding inputs (and posting through the
    /// injected poster).
    func liveInputController() -> LiveInputController { liveInput() }

    private func liveInput() -> LiveInputController {
        withLock {
            if let existing = liveInputStorage { return existing }
            let poster = eventPosterOverride ?? CGEventPoster()
            let controller = LiveInputController(poster: poster)
            liveInputStorage = controller
            return controller
        }
    }

    private func liveScreen() -> LiveScreenProbe {
        if let override = screenProbeOverride { return override }
        return defaultScreenProbe
    }

    /// Install the listen-only tap; false when macOS refuses it (no Input
    /// Monitoring / Accessibility grant). Skyfall never acts without it:
    /// takeover, Esc and hardware confirmation all depend on the tap.
    @discardableResult
    private func configureLiveTap() -> Bool {
        let tap: EventTapInstalling? = withLock {
            if liveTap == nil {
                liveTap = eventTapOverride ?? CGEventTapMonitor()
            }
            if tapInstalled { return nil }
            tapInstalled = true
            return liveTap
        }
        guard let tap else { return true }
        let ok = tap.start { [weak self] event in
            self?.handleTapEvent(event)
        }
        if !ok {
            withLock { tapInstalled = false }
        }
        return ok
    }

    /// The message when the tap cannot be installed.
    static let liveTapUnavailableMessage =
        "Skyfall can't click or type yet: it needs Input Monitoring (System Settings › Privacy & Security) to notice when you take over."

    /// Without the tap "all apps" cannot hold: go back to asking, and say why.
    private func refuseAlways() {
        withLock {
            policyValue = .ask
            liveSettings.policy = .ask
        }
        send(.actingPolicy(.ask))
        send(.statusText(Self.liveTapUnavailableMessage))
        send(.error(Self.liveTapUnavailableMessage))
    }

    /// Listen-only event handling: physical takeover pauses an executing
    /// plan at once and releases every held input; a hardware click/key
    /// press while a confirmation is pending is the only valid proof.
    private func handleTapEvent(_ event: TapEvent) {
        guard canAct else { return }
        // Also between requests: the next one may come in mid-movement.
        if event.isPhysical { withLock { lastPersonInputMs = LiveClock.nowMs() } }
        if event.isPhysical, let watch = withLock({ shownWatch }) { watch.notice(event) }
        guard let active = withLock({ request }) else { return }
        trackPhysicalCursor(event, active: active)
        if event.isPhysical, event.type == .keyDown, event.keyCode == LiveConfirmationGate.escapeKeyCode {
            // Nothing acts meanwhile, and Esc closes the text field. A key held
            // down goes on after that: only a new press stops the request.
            if !event.isRepeat, !isFieldEscape() { globalStop() }
            return
        }
        // They do the step they are shown: that is no takeover.
        if active.withLock({ request in
            guard request.lessonInput != nil else { return false }
            if event.isPhysical, event.type != .mouseMoved { request.lessonInput?.append(event) }
            return true
        }) { return }
        // The tap's copy of a click its button already reported: neither a
        // takeover nor a proof for the next question.
        if event.type == .leftMouseDown, event.isHardware,
            let reported = active.withLock({ $0.reportedClickMs }),
            abs(event.timestampMs - reported) < 5 {
            return
        }
        if active.withLock({ $0.pendingConfirm }) {
            if LiveConfirmationGate.isHardwareConfirmEvent(event) {
                active.withLock {
                    $0.hardwareProof = HardwareProof(
                        type: event.type, timestampMs: event.timestampMs, location: event.location
                    )
                }
                // The click still has to land on the confirm control, which
                // then calls confirmPendingRequest with this proof.
            } else if !event.isHardware {
                // A tagged/Skyfall or non-HID synthetic event never proves a
                // confirmation, and clears any proof so a stale click cannot
                // stand in for a person.
                active.withLock { $0.hardwareProof = nil }
            }
            return
        }
        guard event.isPhysicalTakeoverInput else { return }
        if isRestOfConfirmingClick(event, active: active) { return }
        if active.agent != nil {
            let usesMouse = active.withLock { $0.usesMouse }
            // With the button held for a drawing, movement comes as a drag.
            let moves = event.type == .mouseMoved || event.type == .scrollWheel
                || event.type == .leftMouseDragged && usesMouse
            if moves {
                // The person works on; most steps of an agent need no mouse.
                guard usesMouse else { return }
                if event.type != .scrollWheel {
                    // Skyfall moves the pointer too, so its place says little.
                    let at = liveInput().mousePoint
                    let moved = event.movedPt ?? hypot(event.location.x - at.x, event.location.y - at.y)
                    let total = active.withLock {
                        $0.personMovedPt += moved
                        return $0.personMovedPt
                    }
                    guard total > Self.takeoverMovementThresholdPt else { return }
                }
                active.withLock { $0.mouseHome = nil }
                pause(active, reason: "you are using the mouse. The agent goes on when you leave it", event: event)
                goOnWhenIdle(active)
                return
            }
        }
        if event.type != .keyDown { active.withLock { $0.mouseHome = nil } }
        // Also the click that pauses the plan is something the user did.
        if event.type == .leftMouseDown { noteUserClick(at: event.location, active: active) }
        if event.type == .mouseMoved, !isDeliberateMovement(event) { return }
        pause(active, reason: "you took over", event: event)
    }

    /// Remember what the user clicks while they have control: the plan goes on
    /// from there. Keys are never recorded. Off the tap's thread, which must
    /// not wait for another app.
    private func noteUserClick(at point: CGPoint, active: ActiveRequest) {
        guard active.withLock({ $0.executing || $0.paused }) else { return }
        takeoverQueue.async { [weak self] in
            guard let self else { return }
            let live = screenProbeOverride == nil && treeFileOverride == nil
            guard let click = clickedControlProvider?(point)
                ?? (live ? AXActions.clickedControl(at: point, ownPid: ownPid) : nil)
            else { return }
            active.withLock { $0.userClicks.append(click) }
        }
    }

    /// Until the clicks noticed so far are looked up (tests).
    func waitForUserSteps() { takeoverQueue.sync {} }

    var isSpeculating: Bool { withLock { speculativeJob != nil } }

    /// Take over what the user did during the pause. A step they did
    /// themselves is not done again, and a plan that follows the screen looks
    /// at it again instead of going on with steps for the old one.
    private func adoptUserSteps(_ active: ActiveRequest) {
        let front = liveFrontApp()
        let forAgent = active.agent != nil
        active.withLock {
            let clicks = $0.userClicks
            var steps = clicks.map { "click \($0.name)" }
            $0.userClicks = []
            if $0.screenFollowUp, let front, front.pid > 0, front.pid != ownPid, $0.expectedPid > 0,
                front.pid != $0.expectedPid {
                steps.append("open \(front.name)")
                $0.expectedAppName = front.name
                $0.expectedPid = front.pid
            }
            guard !steps.isEmpty else { return }
            // The history of an agent's step becomes its reply, which the
            // agent may pass on: what the person clicked stays out of it.
            if forAgent {
                $0.personClicked = true
            } else {
                $0.performedSummaries += steps
            }
            if $0.screenFollowUp {
                $0.plan = []
                $0.planIndex = 0
                $0.continuationText = nil
                $0.approvedIndex = nil
                $0.lastActionSignature = nil
                $0.lastStepChanged = nil
            } else if $0.planIndex < $0.plan.count, case .click(let element, _, _) = $0.plan[$0.planIndex],
                case let pid = $0.expectedPid,
                clicks.contains(where: {
                    // Another app can have a control of the same name.
                    $0.name == element.label && AXActions.belongs($0.pid, to: pid, or: element)
                }) {
                // The step the agent asked for itself, in its own words:
                // without it the agent would take it for not done.
                if forAgent { $0.performedSummaries.append(livePerformedSummary($0.plan[$0.planIndex])) }
                $0.planIndex += 1
            }
        }
    }

    /// Pause an executing plan and release every held input.
    private func pause(_ active: ActiveRequest, reason: String, event: TapEvent? = nil) {
        let startedMs = LiveClock.nowMs()
        let didPause = active.withLock {
            guard $0.executing, !$0.paused, !$0.cancelled.isSet else { return false }
            $0.paused = true
            $0.executing = false
            $0.executionGeneration += 1
            return true
        }
        guard didPause else { return }
        if let event { withLock { takeoverAnchor = event.location } }
        let released = liveInput().releaseAllHeld()
        let latency = max(0, LiveClock.nowMs() - (event?.timestampMs ?? startedMs))
        if event != nil { pauseMetrics.record(latency) }
        send(.livePaused(LivePauseInfo(
            reason: reason, releasedInputs: released.count, latencyMs: latency
        )))
        send(.statusText("Paused — \(reason)"))
        actionLog.record(ActionLogEntry(
            request: active.loggedText, action: "Pause", target: nil,
            app: active.withLock { $0.expectedAppName },
            result: "paused (released \(released.count) held input\(released.count == 1 ? "" : "s"))",
            event: event.map(Self.describe)
        ))
    }

    /// After an agent gave the mouse back: go on once the person has left it
    /// alone and the app is in front. Resume and Stop work meanwhile.
    private func goOnWhenIdle(_ active: ActiveRequest) {
        let (paused, generation, name, pid) = active.withLock {
            ($0.paused, $0.executionGeneration, $0.expectedAppName ?? "", $0.expectedPid)
        }
        guard paused else { return }
        withLock { lastPersonInputMs = LiveClock.nowMs() }
        let deadline = LiveClock.nowMs() + agentTimeoutMs
        Task.detached { [weak self] in
            while LiveClock.nowMs() < deadline {
                try? await Task.sleep(for: .milliseconds(100))
                guard let self, self.withLock({ self.request === active }),
                    active.withLock({ $0.paused && !$0.cancelled.isSet && $0.executionGeneration == generation })
                else { return }
                let idle = LiveClock.nowMs() - self.withLock { self.lastPersonInputMs }
                if idle >= self.agentMouseIdleMs, self.liveFrontAppMatches(expectedName: name, expectedPid: pid) {
                    self.resumeLiveRequest()
                    return
                }
            }
        }
    }

    /// Before an agent's step that needs the mouse: wait until the person
    /// leaves it alone. False when the step must not go on.
    private func borrowMouse(_ active: ActiveRequest, while goesOn: () -> Bool) async -> Bool {
        guard active.agent != nil else { return goesOn() }
        let isReal = liveInput().poster is CGEventPoster
        let started = LiveClock.nowMs()
        var told = false
        while LiveClock.nowMs() - withLock({ lastPersonInputMs }) < agentMouseFreeMs
            || isReal && CGEventSource.buttonState(.combinedSessionState, button: .left) {
            guard goesOn() else { return false }
            if !told {
                told = true
                send(.statusText("Waiting until you leave the mouse alone"))
            }
            if LiveClock.nowMs() - started > agentMouseWaitMs {
                pause(active, reason: "you are using the mouse. The agent goes on when you leave it")
                goOnWhenIdle(active)
                return false
            }
            try? await Task.sleep(for: .milliseconds(20))
        }
        guard goesOn() else { return false }
        let (name, pid) = active.withLock { ($0.expectedAppName ?? "", $0.expectedPid) }
        guard liveFrontAppMatches(expectedName: name, expectedPid: pid) else {
            pause(active, reason: "\(name) is not in front. The agent goes on when you go back to it")
            goOnWhenIdle(active)
            return false
        }
        let home = mouseHomeProvider?() ?? (isReal ? CGEvent(source: nil)?.location : nil)
        active.withLock {
            $0.usesMouse = true
            $0.personMovedPt = 0
            $0.mouseHome = home
        }
        return goesOn()
    }

    /// After the step: put the pointer back where the person left it, unless
    /// they moved it meanwhile.
    private func returnMouse(_ active: ActiveRequest) async {
        let home = active.withLock {
            defer {
                $0.usesMouse = false
                $0.mouseHome = nil
            }
            return $0.usesMouse ? $0.mouseHome : nil
        }
        guard let home else { return }
        let input = liveInput()
        let before = withLock { lastPersonInputMs }
        // The app first takes in what happened under the pointer.
        if input.poster is CGEventPoster { try? await Task.sleep(for: .milliseconds(80)) }
        guard withLock({ lastPersonInputMs }) == before else { return }
        input.moveMouse(to: home)
    }

    /// Tiny trackpad drift must not read as a takeover. Remember where the
    /// physical cursor is whenever no plan is executing, and treat
    /// `.mouseMoved` as takeover only once the cursor has moved deliberately
    /// past ``takeoverMovementThresholdPt`` from that anchor. Clicks, drags,
    /// scrolls and key presses always count as takeover.
    private func trackPhysicalCursor(_ event: TapEvent, active: ActiveRequest) {
        guard !event.isSkyfallEvent else { return }
        let executing = active.withLock { $0.executing && !$0.paused && !$0.cancelled.isSet }
        withLock {
            if takeoverAnchor == nil || !executing { takeoverAnchor = event.location }
        }
    }

    /// The confirming click still has to be released, and the hand then moves
    /// off the button. Neither takes over. Any new click, a key, a scroll and
    /// movement after the grace period do.
    private func isRestOfConfirmingClick(_ event: TapEvent, active: ActiveRequest) -> Bool {
        let (held, confirmedAt) = active.withLock { ($0.confirmClickHeld, $0.confirmedByClickAtMs) }
        if event.type == .leftMouseUp, held {
            active.withLock { $0.confirmClickHeld = false }
            return true
        }
        guard event.type == .mouseMoved || (event.type == .leftMouseDragged && held),
            let confirmedAt, event.timestampMs - confirmedAt < Self.confirmMovementGraceMs
        else { return false }
        // Movement after the grace period counts from here.
        withLock { takeoverAnchor = event.location }
        return true
    }

    /// How long the pointer may move after a click on Confirm.
    static let confirmMovementGraceMs: Double = 1_500

    private func isDeliberateMovement(_ event: TapEvent) -> Bool {
        withLock { () -> Bool in
            guard let anchor = takeoverAnchor else { return true }
            return hypot(
                event.location.x - anchor.x, event.location.y - anchor.y
            ) > Self.takeoverMovementThresholdPt
        }
    }

    /// Points of cursor travel that count as deliberate takeover movement.
    /// Trackpad drift and ghost events stay well below this; a deliberate
    /// flick crosses it within a few events.
    private static let takeoverMovementThresholdPt: CGFloat = 24

    /// Human-readable event description for the action log's pause diagnostics.
    private static func describe(_ event: TapEvent) -> String {
        let name: String
        switch event.type {
        case .mouseMoved: name = "mouseMoved"
        case .leftMouseDown: name = "leftMouseDown"
        case .leftMouseUp: name = "leftMouseUp"
        case .rightMouseDown: name = "rightMouseDown"
        case .rightMouseUp: name = "rightMouseUp"
        case .otherMouseDown: name = "otherMouseDown"
        case .otherMouseUp: name = "otherMouseUp"
        case .leftMouseDragged: name = "leftMouseDragged"
        case .rightMouseDragged: name = "rightMouseDragged"
        case .otherMouseDragged: name = "otherMouseDragged"
        case .scrollWheel: name = "scrollWheel"
        case .keyDown: name = "keyDown"
        default: name = "type=\(event.type.rawValue)"
        }
        return "\(name) @ (\(Int(event.location.x)), \(Int(event.location.y))) src=\(event.sourceStateID)"
    }

    private func scheduleConfirmationTimeout(_ active: ActiveRequest) {
        let (generation, permission, isRun) = active.withLock { ($0.confirmationGeneration, $0.permissionApp != nil, $0.askedInRun != nil) }
        // Nobody expects a question from an agent: they may be elsewhere.
        let timeoutMs = active.agent != nil
            ? agentTimeoutMs : permission ? permissionTimeoutMs : isRun ? runTimeoutMs : confirmationTimeoutMs
        active.withLock { $0.confirmationTask?.cancel() }
        let task = Task.detached(priority: .utility) { [weak self] in
            let nanos = UInt64(max(1, timeoutMs) * 1_000_000)
            try? await Task.sleep(nanoseconds: nanos)
            guard !Task.isCancelled else { return }
            self?.confirmationTimedOut(active, generation: generation)
        }
        active.withLock { $0.confirmationTask = task }
    }

    private func confirmationTimedOut(_ active: ActiveRequest, generation: Int) {
        guard let permission = active.withLock({ state -> Bool? in
            guard state.pendingConfirm, state.confirmationGeneration == generation else { return nil }
            state.pendingConfirm = false
            state.confirmationTask = nil
            return state.permissionApp != nil
        }) else { return }
        let message = permission ? "No answer, so nothing was done" : "Confirmation timed out"
        finish(active, .cancelled, seal: "confirm-timeout", events: [.statusText(message)])
    }

    private func startOrResumeConfirmed(_ active: ActiveRequest) -> Bool {
        let generation: Int? = active.withLock {
            guard !$0.paused, !$0.cancelled.isSet else { return nil }
            $0.executing = true
            $0.executionGeneration += 1
            return $0.executionGeneration
        }
        guard let generation else { return false }
        // A confirmation that arrived after the proposal returned starts its
        // own timeline so input_ack is recorded on the utterance.
        withLock {
            if timeline == nil {
                timeline = UtteranceTimeline(sampleOrigin: audioSamplesProcessed)
            }
        }
        send(.progress(0.85))
        send(.statusText("Acting…"))
        Task.detached(priority: .userInitiated) { [weak self] in
            guard let self else { return }
            let outcome = await self.executeLivePlan(active, generation: generation)
            await self.handleLiveOutcome(outcome, active: active)
        }
        return true
    }

    private func continuationRemainder(_ decision: Decision) -> String? {
        guard decision.continues, let note = decision.note else { return nil }
        let prefix = "continues: "
        guard note.hasPrefix(prefix) else { return nil }
        let remainder = String(note.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
        return remainder.isEmpty ? nil : remainder
    }

    /// The words that can make a step risky. "Envoie …" is about the last step
    /// of a field task, which asks for itself: filling a field sends nothing.
    private func riskText(_ active: ActiveRequest, _ text: String) -> String {
        active.withLock { $0.fieldTask != nil ? "" : $0.relay?.goal ?? text }
    }

    private func liveActionIsIrreversible(
        _ action: PlannedAction, task: String, frontAppName: String?, pid: Int32, forAgent: Bool
    ) -> Bool {
        if forAgent {
            return SkyfallCore.agentStepNeedsConfirmation(
                action, frontAppName: frontAppName, bundleId: bundleIdentifier(pid: pid),
                focused: focusedFieldProvider.map { $0() } ?? SkyfallCore.focusedField(),
                dialog: focusedFieldProvider == nil ? SkyfallCore.openDialogText() : nil
            )
        }
        switch action {
        case .press(let combo) where combo.keys == "cmd+w":
            // "close tab"/"close window" is reversible (the undo offer reopens
            // the tab); "delete this page" and other destructive phrasings
            // still need a hardware confirmation.
            let first = SkyfallCore.withoutPoliteOpening(task).lowercased()
                .split(whereSeparator: { $0.isWhitespace }).first.map(String.init)
            return first != "close" && SkyfallCore.needsConfirmationPress(combo: combo, frontAppName: frontAppName, task: task)
        case .press(let combo) where combo.keys == "cmd+q":
            return !SkyfallCore.requestsQuit(of: frontAppName, task: task)
        case .click, .clickPoint, .press, .type:
            return SkyfallCore.needsConfirmationAction(
                task: task, action: action, frontAppName: frontAppName, bundleId: bundleIdentifier(pid: pid),
                focused: focusedFieldProvider.map { $0() } ?? SkyfallCore.focusedField(),
                dialog: focusedFieldProvider == nil ? SkyfallCore.openDialogText() : nil
            )
        default:
            return false
        }
    }

    /// The app this step needs a yes for; nil when it touches none.
    private func permissionApp(
        for action: PlannedAction, expectedName: String, expectedPid: Int32
    ) -> AppPermissionRequest? {
        switch action {
        case .point, .highlight, .annotate, .answer, .decline, .ask:
            return nil
        case .open(let app):
            return AppPermissionRequest(
                bundleId: app.bundleId.isEmpty ? nil : app.bundleId,
                name: Self.shownName(bundleId: app.bundleId, otherwise: app.name), opens: true
            )
        // The person's own words about the Mac itself; what cannot be undone has its own question.
        case .openURL(let url, _) where MacControl(address: url) != nil:
            guard MacControl(address: url)?.isInApp == true else { return nil }
            return permissionApp(for: .press(KeyCombo(modifiers: [], key: "escape")), expectedName: expectedName, expectedPid: expectedPid)
        case .openURL(let url, let browser):
            if let browser {
                return AppPermissionRequest(
                    bundleId: browser.bundleId.isEmpty ? nil : browser.bundleId,
                    name: browser.name, opens: true
                )
            }
            let handler = URL(string: url).flatMap { NSWorkspace.shared.urlForApplication(toOpen: $0) }
            var bundleId = handler.flatMap { Bundle(url: $0)?.bundleIdentifier }
            // The helper that takes event files hands them to Calendar: that is the app the yes is for.
            if bundleId == "com.apple.CalendarFileHandler" { bundleId = "com.apple.iCal" }
            return AppPermissionRequest(
                bundleId: bundleId,
                name: Self.shownName(
                    bundleId: bundleId, otherwise: handler?.deletingPathExtension().lastPathComponent ?? "the browser"),
                opens: true
            )
        case .click, .clickPoint, .press, .type, .scroll, .drag:
            return AppPermissionRequest(
                bundleId: bundleIdentifier(pid: expectedPid), name: expectedName.isEmpty ? "the front app" : expectedName
            )
        }
    }

    /// The name the person sees in the Finder: « Plans », not « Maps ».
    static func shownName(bundleId: String?, otherwise name: String) -> String {
        guard let bundleId, !bundleId.isEmpty,
            let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId) else { return name }
        // Spotlight knows the name in the person's language; FileManager gives it in the languages of this app.
        let shown = MDItemCreateWithURL(nil, url as CFURL).flatMap { MDItemCopyAttribute($0, kMDItemDisplayName) as? String } ?? name
        let trimmed = shown.hasSuffix(".app") ? String(shown.dropLast(4)) : shown
        return trimmed.isEmpty ? name : trimmed
    }

    func bundleIdentifier(pid: Int32) -> String? {
        if let provider = appIdentifierProvider { return provider(pid) }
        if let override = frontAppOverride { return override.bundleId }
        return NSRunningApplication(processIdentifier: pid_t(pid))?.bundleIdentifier
    }

    /// Why this step must not run: its app is one Skyfall never acts in.
    private func blockedReason(_ action: PlannedAction, expectedName: String, expectedPid: Int32) -> String? {
        guard let app = permissionApp(for: action, expectedName: expectedName, expectedPid: expectedPid),
            liveSettings.isBlocked(bundleId: app.bundleId, name: app.name)
        else { return nil }
        return Self.blockedMessage(app.name)
    }

    static func blockedMessage(_ name: String) -> String {
        "Skyfall is set to never act in \(name). You can change that in Settings › Actions."
    }

    private func isAllowed(_ app: AppPermissionRequest, active: ActiveRequest) -> Bool {
        if active.withLock({ $0.allowedApps.contains(app.key) }) { return true }
        if app.bundleId != nil, active.agent?.memory.allows(app.key) == true { return true }
        if active.agent?.asksForEachApp == true { return false }
        if actingPolicy.actsEverywhere { return true }
        return app.bundleId.map { liveSettings.allowedApps[$0] != nil } ?? false
    }

    private func livePrefRequiresConfirmation(_ action: PlannedAction) -> Bool {
        switch action {
        case .open, .openURL:
            return confirmAppLaunches
        case .click, .clickPoint, .press, .type, .scroll, .drag:
            return confirmRoutineActions
        case .point, .highlight, .annotate, .answer, .decline, .ask:
            return false
        }
    }

    /// What an agent types in an editor can be a command.
    private func showsTypedText(_ active: ActiveRequest, app: String?, pid: Int32) -> Bool {
        active.agent != nil && runsCode(name: app, bundleId: bundleIdentifier(pid: pid))
    }

    /// `showsText` for a person who has to judge what is typed, not only where.
    private func liveConfirmationDetails(
        _ action: PlannedAction, appName: String?, showsText: Bool = false
    ) -> ConfirmationDetails {
        let app = appName ?? "the front app"
        switch action {
        case .click(let element, _, _):
            return ConfirmationDetails(
                action: element.menu == nil ? "Click" : "Choose", target: "\"\(element.shownName)\"", app: app
            )
        case .clickPoint(_, _, let target):
            return ConfirmationDetails(action: "Click", target: "\"\(target)\"", app: app)
        case .press(let combo):
            return ConfirmationDetails(action: "Press", target: combo.display, app: app)
        case .type(let text, let into):
            let field = into.map { "\"\($0.label)\"" }
            let target = showsText || field == nil
                ? "\"\(text)\"" + (field.map { " \u{2192} \($0)" } ?? "") : field ?? ""
            return ConfirmationDetails(action: "Type", target: target, app: app)
        case .scroll(let direction, let amount, _):
            return ConfirmationDetails(action: "Scroll \(direction.rawValue) \(amount)", target: "the page", app: app)
        case .drag(_, let element):
            return ConfirmationDetails(action: "Draw", target: "in \"\(element.label.prefix(40))\"", app: app)
        case .open(let appRef):
            return ConfirmationDetails(action: "Open", target: appRef.name, app: app)
        case .openURL(let url, _):
            return ConfirmationDetails(action: "Open", target: url, app: app)
        case .point(_, _, _, let target):
            return ConfirmationDetails(action: "Point", target: "\"\(target)\"", app: app)
        case .highlight(let text, _, _, _, _):
            return ConfirmationDetails(action: "Highlight", target: "\"\(text)\"", app: app)
        case .annotate(_, let what):
            return ConfirmationDetails(action: "Draw", target: what, app: app)
        case .answer, .decline, .ask:
            return ConfirmationDetails(action: "Complete", target: "the request", app: app)
        }
    }

    private func liveActionProgress(_ action: PlannedAction) -> String {
        switch action {
        case .click(let element, _, _):
            return (element.menu == nil ? "Clicking" : "Choosing") + " \(withoutDots(element.shownName))…"
        case .clickPoint(_, _, let target): return "Clicking \(target)…"
        case .press(let combo): return "Pressing \(combo.display)…"
        case .type(let text, _): return "Typing \"\(text)\"…"
        case .scroll(let direction, _, _): return "Scrolling \(direction.rawValue)…"
        case .drag: return "Drawing…"
        case .open(let app): return "Opening \(app.name)…"
        case .openURL(let url, _): return "Opening \(url)…"
        case .point(_, _, _, let target): return "Pointing at \(target)…"
        case .highlight(let text, _, _, _, _): return "Highlighting \(text)…"
        case .annotate: return "Drawing…"
        case .answer, .decline, .ask: return "Finishing…"
        }
    }

    private func executeLivePlan(
        _ active: ActiveRequest, generation: Int
    ) async -> LiveRunOutcome {
        // No tap, no live input: without it a person could not take over,
        // stop with Esc, or confirm (the tap may have been refused or lost).
        guard withLock({ tapInstalled }) else {
            return .failed(Self.liveTapUnavailableMessage)
        }
        while true {
            await waitForKeyboard()
            if withLock({ heldForTyping }) { pause(active, reason: "you are typing") }
            let state: (
                paused: Bool, cancelled: Bool, generation: Int, index: Int,
                planCount: Int, continuation: String?, count: Int, followUp: Bool
            ) = active.withLock {
                (
                    $0.paused, $0.cancelled.isSet, $0.executionGeneration,
                    $0.planIndex, $0.plan.count, $0.continuationText, $0.actionCount,
                    $0.screenFollowUp
                )
            }
            if state.generation != generation { return .superseded }
            if state.cancelled { return .stopped }
            if state.paused { return .paused }
            if state.index >= state.planCount {
                if let remainder = state.continuation, !remainder.isEmpty {
                    active.withLock { $0.continuationText = nil }
                    if let failure = await beginContinuation(active, text: remainder) {
                        return failure
                    }
                    continue
                }
                if state.followUp {
                    if let outcome = await beginScreenFollowUp(active) {
                        return outcome
                    }
                    continue
                }
                return .done
            }
            // The steps of a task that was shown and agreed to are counted beforehand.
            let agreed = active.withLock { $0.relay?.relay.parts.filter { if case .redo = $0 { true } else { false } }.count ?? 0 }
            if state.count >= LIVE_MAX_ACTIONS_PER_REQUEST + agreed {
                return .rateLimited
            }
            let plan = active.withLock { $0.plan }
            let index = state.index
            var action = plan[index]
            let nextAction = index + 1 < plan.count ? plan[index + 1] : nil
            let taskText = active.withLock { $0.currentTaskText }
            let expected = active.withLock {
                ($0.expectedAppName ?? $0.target?.appName ?? "", $0.expectedPid)
            }
            let expectedName = expected.0
            let expectedPid = expected.1

            if isConversational(action) {
                active.withLock {
                    $0.planIndex = index + 1
                    $0.actionCount += 1
                }
                continue
            }

            // First of all, and on every pass: no yes and no policy stands
            // above it, and the app may be blocked while a question waits.
            if let reason = blockedReason(action, expectedName: expectedName, expectedPid: expectedPid) {
                return .blocked(reason)
            }
            if let refusal = agentRefusal(action, active: active, appName: expectedName, pid: expectedPid) {
                return .blocked(refusal)
            }

            // Confirmations: irreversible actions (and preference-flagged
            // ones) need a hardware confirmation before they run.
            let flagged: (needs: Bool, irreversible: Bool) = active.withLock {
                index == 0 ? ($0.planNeedsConfirm, $0.planIrreversible) : (false, false)
            }
            let irreversible = flagged.irreversible || liveActionIsIrreversible(
                action, task: riskText(active, taskText), frontAppName: expectedName, pid: expectedPid, forAgent: active.agent != nil
            )
            let prefConfirm = flagged.needs || livePrefRequiresConfirmation(action)
            let approved = active.withLock { $0.approvedIndex == index }
            let inRun: RelayRun.Send? = if case .click = action { active.withLock { $0.relay?.send } } else { nil }
            // The yes was given on the first document, and said so.
            let agreedBefore = inRun.map { run in active.withLock { $0.agreedInRun.contains(run.key) } } ?? false
            let confirmed: ActionLogEntry.Confirmation? = approved ? active.withLock { $0.approvedBy } : agreedBefore ? .click : nil
            var doubt: String?
            if !approved, !irreversible, !prefConfirm, let agent = active.agent, agent.asksSecondOpinion {
                doubt = await self.doubt(about: action, agent: agent, appName: expectedName, pid: expectedPid)
                // Loading the model can take a while.
                let after = active.withLock {
                    (paused: $0.paused, cancelled: $0.cancelled.isSet, generation: $0.executionGeneration)
                }
                if after.generation != generation { return .superseded }
                if after.cancelled { return .stopped }
                if after.paused { return .paused }
                if let refusal = agentRefusal(action, active: active, appName: expectedName, pid: expectedPid) {
                    return .blocked(refusal)
                }
            }
            if confirms(active), !approved, !agreedBefore, irreversible || prefConfirm || doubt != nil {
                var details = liveConfirmationDetails(
                    action, appName: expectedName,
                    showsText: showsTypedText(active, app: expectedName, pid: expectedPid)
                )
                details.doubt = doubt
                details.covers = inRun.flatMap { $0.others > 0 ? $0.others : nil }
                active.withLock {
                    $0.askedInRun = details.covers == nil ? nil : inRun?.key
                    $0.pendingConfirm = true
                    $0.confirmationIrreversible = irreversible || doubt != nil
                    $0.hardwareProof = nil
                    $0.confirmationGeneration += 1
                    $0.executing = false
                }
                scheduleConfirmationTimeout(active)
                send(.confirmDetails(details))
                send(.statusText("Confirm: \(details.summary)"))
                send(.confirmRequest)
                return .waitingConfirmation
            }

            // Every step, not only the first: a task can move to another app.
            // A step confirmed on its own already has its yes.
            if !approved,
                let app = permissionApp(for: action, expectedName: expectedName, expectedPid: expectedPid),
                !active.withLock({ $0.teaches }), !isAllowed(app, active: active) {
                active.withLock {
                    $0.pendingConfirm = true
                    $0.permissionApp = app
                    $0.confirmationIrreversible = false
                    $0.hardwareProof = nil
                    $0.confirmationGeneration += 1
                    $0.executing = false
                }
                scheduleConfirmationTimeout(active)
                send(.confirmDetails(liveConfirmationDetails(action, appName: expectedName)))
                send(.statusText(app.question))
                send(.permissionRequest(app), for: active)
                return .waitingConfirmation
            }

            // Check every step against the current screen before posting.
            var treeBefore: [Element]?
            do {
                (action, treeBefore) = try await verifyLiveAction(
                    action, active: active, expectedName: expectedName,
                    expectedPid: expectedPid, generation: generation
                )
            } catch let error as LiveVerifyError {
                switch error {
                case .interrupted:
                    let after = active.withLock {
                        (paused: $0.paused, cancelled: $0.cancelled.isSet, generation: $0.executionGeneration)
                    }
                    if after.generation != generation { return .superseded }
                    if after.cancelled { return .stopped }
                    if after.paused { return .paused }
                    return .superseded
                case .failed(let reason):
                    return .verificationFailed(reason)
                }
            } catch {
                return .verificationFailed("could not read the current screen")
            }

            let beforePost = active.withLock {
                (paused: $0.paused, cancelled: $0.cancelled.isSet, generation: $0.executionGeneration)
            }
            if beforePost.generation != generation { return .superseded }
            if beforePost.cancelled { return .stopped }
            if beforePost.paused { return .paused }

            send(.statusText(liveActionProgress(action)))
            send(.performing(ProposedAction(action: action, p: nil, stage: .rule, needsConfirmation: false)))
            let probe = liveScreen()
            var pagePid: pid_t?
            if active.agent != nil, canOpenPage(action) {
                pagePid = browserPid(for: action) ?? pid_t(expectedPid)
                if let pid = pagePid, !probe.watchPage(pid: pid) { pagePid = nil }
            }
            let beforeCount = probe.notificationCount
            let postedAt = LiveClock.nowMs()
            let result = active.withLock({ $0.teaches })
                ? await teach(action, active: active, generation: generation)
                : await performLiveAction(action, active: active, generation: generation)
            if result.interrupted {
                let after = active.withLock {
                    (paused: $0.paused, cancelled: $0.cancelled.isSet, generation: $0.executionGeneration)
                }
                if after.generation != generation { return .superseded }
                return after.cancelled ? .stopped : .paused
            }
            active.withLock {
                $0.planIndex = index + 1
                $0.actionCount += 1
                // A refused step was not done.
                if result.ok || active.agent == nil { $0.performedSummaries.append(livePerformedSummary(action)) }
                $0.lastActionSignature = liveActionSignature(action)
                $0.lastAction = action
                $0.lastStepChanged = nil
                if $0.approvedIndex == index { $0.approvedIndex = nil }
            }
            let afterPost = active.withLock {
                (paused: $0.paused, cancelled: $0.cancelled.isSet, generation: $0.executionGeneration)
            }
            if afterPost.generation != generation {
                logLiveAction(action, active: active, appName: expectedName, result: afterPost.cancelled ? "stopped" : "paused", confirmed: confirmed)
                return afterPost.cancelled ? .stopped : .superseded
            }
            if afterPost.cancelled {
                logLiveAction(action, active: active, appName: expectedName, result: "stopped", confirmed: confirmed)
                return .stopped
            }
            if afterPost.paused {
                logLiveAction(action, active: active, appName: expectedName, result: "paused", confirmed: confirmed)
                return .paused
            }
            if !result.ok {
                logLiveAction(action, active: active, appName: expectedName, result: "failed: \(result.message)", confirmed: confirmed)
                return .failed(result.message)
            }
            offerUndo(after: action, active: active, appName: expectedName)
            liveEventPostedHook?(action, index, active.withLock { $0.actionCount })

            // Nothing was drawn, or it was already looked at: there is nothing on
            // the screen to wait for.
            let isNoted = switch action {
            case .annotate(let marks, _): marks.isEmpty
            case .openURL(let url, _): switch MacControl(address: url) { case .pick?, .give?: true; default: false }
            default: false
            }
            let settle = await waitForSettle(
                active, generation: generation, probe: probe,
                notificationsBefore: beforeCount, postedAt: postedAt,
                betweenKeys: isNoted || isCharacterKey(action) && isCharacterKey(nextAction),
                pagePid: pagePid
            )
            switch settle {
            case .interrupted(let ackMs):
                if let ackMs {
                    withLock { timeline?.noteInputAck(durationMs: ackMs) }
                }
                let after = active.withLock {
                    (paused: $0.paused, cancelled: $0.cancelled.isSet, generation: $0.executionGeneration)
                }
                let result = after.cancelled ? "stopped" : (after.paused ? "paused" : "superseded")
                logLiveAction(action, active: active, appName: expectedName, result: result, confirmed: confirmed)
                if after.generation != generation { return .superseded }
                if after.cancelled { return .stopped }
                if after.paused { return .paused }
                return .superseded
            case .settled(let ackMs, _):
                if let ackMs {
                    withLock { timeline?.noteInputAck(durationMs: ackMs) }
                }
                var changed: Bool? = true
                if ackMs == nil {
                    // A drawing is no control: nothing here could tell.
                    if case .drag = action { changed = nil } else {
                        changed = screenChanged(
                            since: treeBefore, expectedPid: expectedPid, moved: isScroll(action)
                        )
                    }
                }
                active.withLock { $0.lastStepChanged = changed }
                logLiveAction(
                    action, active: active, appName: expectedName,
                    result: changed == false ? "done (no visible change)" : "done", confirmed: confirmed
                )
            }
        }
    }

    /// The browser an agent's address was opened in, when another app is in
    /// front all the same.
    func browserBehind(_ target: TargetInfo, after action: PlannedAction?) -> (pid: pid_t, name: String)? {
        guard let action, let pid = browserPid(for: action), pid != target.pid else { return nil }
        return (pid, NSRunningApplication(processIdentifier: pid)?.localizedName ?? "the browser")
    }

    /// The running browser an address opens in; nil for other steps.
    private func browserPid(for action: PlannedAction) -> pid_t? {
        guard case .openURL = action, screenProbeOverride == nil,
            let bundleId = permissionApp(for: action, expectedName: "", expectedPid: 0)?.bundleId
        else { return nil }
        return NSRunningApplication.runningApplications(withBundleIdentifier: bundleId).first?.processIdentifier
    }

    /// An address opened for an agent: wait until its browser is in front, so
    /// that the next step is about that one.
    private func followBrowser(_ action: PlannedAction, active: ActiveRequest) async {
        for _ in 0..<40 where !active.cancelled.isSet {
            if let pid = browserPid(for: action), let front = liveFrontApp(), front.pid == pid {
                active.withLock {
                    $0.expectedAppName = front.name
                    $0.expectedPid = pid
                }
                treeFreshness.observeApp(pid)
                return
            }
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    /// Whether the step can lead a browser to another page.
    private func canOpenPage(_ action: PlannedAction) -> Bool {
        switch action {
        case .click, .clickPoint, .press, .openURL: return true
        default: return false
        }
    }

    private enum LiveSettleOutcome {
        case settled(ackMs: Double?, notifications: Int)
        case interrupted(ackMs: Double?)
    }

    /// Compare the screen with the tree the step was verified on, for a step
    /// no notification answered. nil when there is nothing to compare.
    private func screenChanged(since before: [Element]?, expectedPid: Int32, moved: Bool = false) -> Bool? {
        guard let before,
            let after = try? freshLiveTree(frontPid: pid_t(expectedPid), expectedPid: expectedPid)
        else { return nil }
        // A web page has all its controls in the tree: scrolling moves them.
        if moved, before.map(\.y) != after.map(\.y) { return true }
        return SkyfallCore.treeFingerprint(before) != SkyfallCore.treeFingerprint(after)
    }

    /// Wait until the screen has answered the action and come to rest: the
    /// first notification is only the start of a change, so wait for a pause
    /// in them, and for a page that says it is still loading. Without any
    /// notification the wait ends at `settleTimeoutMs`. `pagePid` is a browser
    /// whose next page is waited for, too.
    private func waitForSettle(
        _ active: ActiveRequest, generation: Int, probe: LiveScreenProbe,
        notificationsBefore: Int, postedAt: Double, betweenKeys: Bool, pagePid: pid_t? = nil
    ) async -> LiveSettleOutcome {
        let silentDeadline = postedAt + (betweenKeys ? min(120, settleTimeoutMs) : settleTimeoutMs)
        let pollMs = max(1, settlePollMs)
        let loadTimeoutMs = pagePid == nil ? pageLoadTimeoutMs : max(pageLoadTimeoutMs, agentPageLoadTimeoutMs)
        /// Whether to go on waiting for a page.
        func awaitsPage(_ now: Double) -> Bool {
            if let pagePid {
                if now - postedAt < pageLoadStartMs { return true }
                let loading = probe.isFetchingPage(pid: pagePid) || probe.isLoading
                if loading, now - postedAt >= loadTimeoutMs {
                    probe.stopWaitingForPage(pid: pagePid)
                    return false
                }
                return loading
            }
            return now - postedAt < loadTimeoutMs && probe.isLoading
        }
        var firstAckAt: Double?
        var seen = notificationsBefore
        var lastChangeAt = postedAt
        while true {
            let count = probe.notificationCount
            let now = LiveClock.nowMs()
            if count > seen {
                seen = count
                lastChangeAt = probe.lastNotificationMs ?? now
                if firstAckAt == nil { firstAckAt = lastChangeAt }
            }
            let ackMs = firstAckAt.map { max(0, $0 - postedAt) }
            let state = active.withLock {
                (paused: $0.paused, cancelled: $0.cancelled.isSet, generation: $0.executionGeneration)
            }
            if state.generation != generation || state.paused || state.cancelled {
                return .interrupted(ackMs: ackMs)
            }
            if let firstAckAt {
                let rested = betweenKeys || now - lastChangeAt >= settleQuietMs
                    || now - firstAckAt >= settleNoisyMs
                if rested, betweenKeys || !awaitsPage(now) {
                    return .settled(ackMs: ackMs, notifications: seen - notificationsBefore)
                }
            } else if now >= silentDeadline, pagePid == nil || !awaitsPage(now) {
                return .settled(ackMs: nil, notifications: 0)
            }
            try? await Task.sleep(nanoseconds: UInt64(pollMs * 1_000_000))
        }
    }

    private func liveFrontApp() -> (pid: Int32, name: String)? {
        if let provider = liveFrontAppProvider { return provider() }
        if let override = frontAppOverride {
            let expectedPid = withLock { request }?.withLock { $0.expectedPid } ?? 0
            return (expectedPid, override.name)
        }
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        return (app.processIdentifier, app.localizedName ?? app.bundleIdentifier ?? "")
    }

    private func liveFrontAppMatches(expectedName: String, expectedPid: Int32) -> Bool {
        guard let actual = liveFrontApp() else { return false }
        // The same process, whatever it is called: "Calculator" in the list of
        // apps is "Calculatrice" once it runs.
        if expectedPid > 0, actual.pid > 0 { return actual.pid == expectedPid }
        if !expectedName.isEmpty {
            let a = actual.name.lowercased()
            let b = expectedName.lowercased()
            if a != b && !a.contains(b) && !b.contains(a) { return false }
        }
        return true
    }

    private func freshLiveTree(frontPid: pid_t, expectedPid: Int32) throws -> [Element] {
        if let probe = screenProbeOverride {
            return try probe.freshTree(frontPid: frontPid, excludePid: ownPid)
        }
        if let treeFile = treeFileOverride {
            return try parseTreeFile(treeFile)
        }
        return try defaultScreenProbe.freshTree(frontPid: frontPid, excludePid: ownPid)
    }

    private static func center(_ element: Element) -> (x: Double, y: Double) {
        (element.x + element.width / 2, element.y + element.height / 2)
    }

    /// Check one step against the current screen before posting it. Returns
    /// the step on its target's current element and place, plus the tree it
    /// was checked on. A target (or its app) that is not there yet gets
    /// `targetWaitMs` to appear; a target that merely moved is followed.
    private func verifyLiveAction(
        _ action: PlannedAction, active: ActiveRequest,
        expectedName: String, expectedPid: Int32, generation: Int
    ) async throws -> (action: PlannedAction, tree: [Element]?) {
        func checkInterrupted() throws {
            let state = active.withLock {
                (paused: $0.paused, cancelled: $0.cancelled.isSet, generation: $0.executionGeneration)
            }
            if state.generation != generation || state.paused || state.cancelled {
                throw LiveVerifyError.interrupted
            }
        }
        try checkInterrupted()
        // These do not act on the front app's screen. In particular, opening
        // an app must not pay for an AX walk before the launch can start.
        switch action {
        case .open, .openURL, .point, .highlight, .annotate, .answer, .decline, .ask:
            return (action, nil)
        default:
            break
        }
        let deadline = LiveClock.nowMs() + targetWaitMs
        while true {
            let failure: String
            if !liveFrontAppMatches(expectedName: expectedName, expectedPid: expectedPid) {
                failure = "the front app changed"
            } else if let target = action.targetElement {
                let elements: [Element]
                do {
                    elements = try freshLiveTree(frontPid: pid_t(expectedPid), expectedPid: expectedPid)
                } catch {
                    throw LiveVerifyError.failed("could not read the current screen")
                }
                try checkInterrupted()
                // The walk takes time: the app must still be in front.
                if !liveFrontAppMatches(expectedName: expectedName, expectedPid: expectedPid) {
                    failure = "the front app changed"
                } else if target.menu != nil {
                    // Not in the tree: the menus say whether it is still there.
                    let same = menuCommands(pid: pid_t(expectedPid)).filter { $0.enabled && $0.isSameCommand(as: target) }
                    try checkInterrupted()
                    if same.count == 1 { return (action.retargeted(to: same[0]), elements) }
                    failure = "the menu does not offer \(target.label) now"
                } else {
                    let place = target.isPointed
                        ? (active.agent == nil ? currentPointed(target) : currentUnnamedField(target))
                            .map(Relocation.found) ?? .missing
                        : active.agent != nil ? relocateExactly(target, in: elements) : relocate(target, in: elements)
                    switch place {
                    case .found(let current):
                        // A click on a switch that changed by itself would
                        // undo the very thing that was asked for.
                        if case .click = action, target.on != current.on {
                            throw LiveVerifyError.failed("\(current.label) changed in the meantime")
                        }
                        // Nobody was asked about a dialog that opened since.
                        if case .click = action, current.dialog != target.dialog,
                            agreesToRiskyDialog(current), !agreesToRiskyDialog(target) {
                            throw LiveVerifyError.failed("a dialog opened in the meantime")
                        }
                        return (action.retargeted(to: current), elements)
                    case .ambiguous: failure = "the target moved"
                    case .missing: failure = "the target no longer exists"
                    }
                }
            } else {
                // A key, a scroll or text at the cursor has no target to
                // look up: the right app in front is the whole check.
                return (action, nil)
            }
            if LiveClock.nowMs() >= deadline { throw LiveVerifyError.failed(failure) }
            try? await Task.sleep(nanoseconds: 50_000_000)
            try checkInterrupted()
        }
    }

    /// Why this step must not reach the screen now: macOS asks for a password
    /// or a permission, or the app reads a password where none was seen.
    private func protectedInputRefusal(_ action: PlannedAction, pid: Int32) -> String? {
        switch action {
        case .click, .clickPoint, .press, .type, .scroll, .drag: break
        default: return nil
        }
        let live = screenProbeOverride == nil && treeFileOverride == nil
        if isSystemPromptShowing() {
            return "macOS is asking for a password or a permission. Answer that yourself, then ask again."
        }
        // A password field that says so is handled where it is recognized.
        if live, case .type = action, SystemPrompts.protectsTyping(in: pid_t(pid)),
            !SkyfallCore.focusedFieldIsSecure(pid: pid_t(pid)) {
            return "This app is reading a password. Type that yourself."
        }
        return nil
    }

    /// Whether an agent may hear about this app: it is on the agent's list, if
    /// there is one, and does not hold passwords.
    func mayName(_ app: String?, pid: Int32, to limits: AgentLimits) -> Bool {
        let bundleId = bundleIdentifier(pid: pid)
        return limits.permits(bundleId: bundleId) && !keepsSecrets(name: app, bundleId: bundleId)
    }

    /// A real click or scroll goes to whatever is on top. Pressing through
    /// Accessibility does not, so this is asked only before the mouse is used.
    /// An agent may not know what else is open: see `mayName`.
    private func coveredRefusal(
        _ point: CGPoint, pid: Int32, element: Element?, agent: AgentTask?, to verb: String = "click"
    ) -> LivePostResult? {
        let live = screenProbeOverride == nil && pid > 0
        guard let app = coveringAppProvider?(point)
            ?? (live ? AXActions.appCovering(
                point, pid: pid_t(pid), element: element, ownPid: ownPid, includingMenus: agent != nil
            ) : nil)
        else { return nil }
        let isNamed = agent.map { mayName(app.name, pid: app.pid, to: $0.limits) } ?? true
        return LivePostResult(
            ok: false,
            message: "\(isNamed ? app.name : "Another app") covers the place to \(verb). Move its window aside, then ask again."
        )
    }

    private static let outOfView = LivePostResult(
        ok: false, message: "that control is scrolled out of view: scroll until it shows, then look again"
    )

    /// How long the person may take for a step of a lesson.
    var lessonStepMs: Double { get { withLock { lessonStepMsValue } } set { withLock { lessonStepMsValue = newValue } } }

    /// Show a step and wait until the person did it. Nothing is posted.
    private func teach(_ action: PlannedAction, active: ActiveRequest, generation: Int) async -> LivePostResult {
        let said = Lesson.instruction(for: action)
        active.withLock { $0.lessonInput = [] }
        defer { active.withLock { $0.lessonInput = nil } }
        var frame: CGRect?
        switch action {
        case .click(let element, _, _) where element.menu == nil, .type(_, let element?) where element.menu == nil:
            let (x, y) = (element.center.x, element.center.y)
            frame = CGRect(x: element.x, y: element.y, width: element.width, height: element.height).insetBy(dx: -8, dy: -8)
            send(.performing(ProposedAction(action: .point(element: element, x: x, y: y, target: said), p: nil, stage: .rule, needsConfirmation: false)))
        case .clickPoint(let x, let y, _):
            frame = CGRect(x: x - 24, y: y - 24, width: 48, height: 48)
            send(.performing(ProposedAction(action: .point(element: nil, x: x, y: y, target: said), p: nil, stage: .rule, needsConfirmation: false)))
        default: break
        }
        send(.statusText(said))
        let deadline = LiveClock.nowMs() + lessonStepMs
        while LiveClock.nowMs() < deadline {
            let state = active.withLock { (stop: $0.cancelled.isSet || $0.paused || $0.executionGeneration != generation, input: $0.lessonInput ?? []) }
            if state.stop { return .interrupted }
            if isDone(action, by: state.input, frame: frame) {
                // The app takes in what was done.
                try? await Task.sleep(for: .milliseconds(150))
                return LivePostResult(ok: true, message: "done by the person")
            }
            try? await Task.sleep(for: .milliseconds(60))
        }
        return LivePostResult(ok: false, message: Tongue.say("La leçon s'est arrêtée : l'étape « \(said) » n'a pas été faite.", "The lesson stopped: the step “\(said)” was not done."))
    }

    private func isDone(_ action: PlannedAction, by input: [TapEvent], frame: CGRect?) -> Bool {
        let clicks = input.filter { $0.type == .leftMouseUp }, keys = input.filter { $0.type == .keyDown }
        let quiet = input.last.map { LiveClock.nowMs() - $0.timestampMs } ?? 0
        switch action {
        case .click(let element, _, _) where element.menu != nil:
            // Through the menus, or with the shortcut.
            return clicks.count > (element.menu?.count ?? 1) || clicks.count == 1 && quiet > 2_500 || !keys.isEmpty && quiet > 700
        case .click, .clickPoint: return clicks.contains { frame?.contains($0.location) ?? true }
        case .press(let combo): return keys.contains { $0.keyCode == KeyCodes.keyCode(for: combo.key).map(Int64.init) }
        case .type(let text, _): return keys.count >= min(3, text.count) && quiet > 2_000
        case .scroll: return input.contains { $0.type == .scrollWheel } && quiet > 500
        case .open(let app):
            let front = liveFrontAppProvider.map { $0()?.name } ?? NSWorkspace.shared.frontmostApplication?.localizedName
            return front.map { $0.compare(app.name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame } ?? false
        case .openURL: return keys.contains { $0.keyCode == 36 || $0.keyCode == 76 } && quiet > 1_000
        case .drag: return input.contains { $0.type == .leftMouseDragged } && quiet > 1_500
        case .point, .highlight, .annotate, .answer, .decline, .ask: return true
        }
    }

    private func performLiveAction(
        _ action: PlannedAction, active: ActiveRequest, generation: Int
    ) async -> LivePostResult {
        let pace = gesturePace()
        liveInput().pace = pace
        // Time to see where the cursor goes before it acts.
        if active.agent == nil, pace.pauseMs > 0 { try? await Task.sleep(for: .milliseconds(pace.pauseMs)) }
        let result = await performStep(action, active: active, generation: generation)
        await returnMouse(active)
        return result
    }

    /// True for a row of a web page: Slack's "Threads" accepts the press, but
    /// only highlights the row, and nothing tells that from a press that
    /// worked. It gets the mouse click a person would make, and only that:
    /// pressing first and clicking after could do the same thing twice. One
    /// that is scrolled away cannot be clicked, so it is still pressed.
    private func ignoresPress(_ element: Element, pid: pid_t) -> Bool {
        element.role == "AXRow"
            && (webAreaProvider?(element) ?? isInWebArea(element))
            && AXActions.isInView(element, pid: pid)
    }

    private func performStep(
        _ action: PlannedAction, active: ActiveRequest, generation: Int
    ) async -> LivePostResult {
        let input = liveInput()
        // A step takes a moment, and the person may stop or take over in it.
        let goesOn = {
            active.withLock {
                !$0.cancelled.isSet && !$0.paused && $0.executionGeneration == generation
            }
        }
        let pid = active.withLock { $0.expectedPid }
        let liveAX = screenProbeOverride == nil && pid > 0
        if let refusal = protectedInputRefusal(action, pid: pid) {
            return LivePostResult(ok: false, message: refusal)
        }
        switch action {
        case .click(let command, _, _) where command.menu != nil:
            let chosen = menuChooser.map { $0(command) } ?? AXActions.choose(command)
            return LivePostResult(
                ok: chosen, message: chosen ? "chosen" : "\(command.shownName) could not be chosen"
            )
        case .click(let element, let x, let y):
            let point = CGPoint(x: x, y: y)
            clickFeedback?(point)
            if liveAX || elementPresser != nil {
                // Glide the cursor there first so the AX press (which does
                // not move the pointer) still shows where the click lands.
                // Not for an agent: the person may be using the mouse, and
                // Skyfall's own cursor shows the place.
                if active.agent == nil {
                    guard input.easeMouseTo(point, while: goesOn) else { return .interrupted }
                }
                guard goesOn() else { return .interrupted }
                let pressed: Bool
                if ignoresPress(element, pid: pid_t(pid)) {
                    pressed = false
                } else {
                    pressed = elementPresser?(element) ?? AXActions.press(element, pid: pid_t(pid))
                }
                if pressed { return LivePostResult(ok: true, message: "pressed") }
            }
            guard await borrowMouse(active, while: goesOn) else { return .interrupted }
            if active.agent != nil, liveAX, !AXActions.isInView(element, pid: pid_t(pid)) { return Self.outOfView }
            if let refusal = coveredRefusal(point, pid: pid, element: element, agent: active.agent) { return refusal }
            guard input.click(at: point, atOnce: active.agent != nil, while: goesOn) else { return .interrupted }
            return LivePostResult(ok: true, message: "clicked")
        case .clickPoint(let x, let y, let target):
            let point = CGPoint(x: x, y: y)
            clickFeedback?(point)
            if liveAX {
                guard input.easeMouseTo(point, while: goesOn) else { return .interrupted }
                if AXActions.press(at: point, pid: pid_t(pid), label: target) {
                    return LivePostResult(ok: true, message: "pressed")
                }
            }
            guard await borrowMouse(active, while: goesOn) else { return .interrupted }
            if let refusal = coveredRefusal(point, pid: pid, element: nil, agent: active.agent) { return refusal }
            guard input.click(at: point, atOnce: active.agent != nil, while: goesOn) else { return .interrupted }
            return LivePostResult(ok: true, message: "clicked")
        case .press(let combo):
            if liveAX, ["⌘[", "⌘]"].contains(combo.display),
                let tree = try? SkyfallCore.liveTree(frontPid: pid_t(pid)),
                let refusal = noPage(for: combo.display, in: tree.elements) {
                // Nacre opened this tab: "the page before" is the tab before.
                if combo.display == "⌘[", withLock({ openedTab.map { uptimeMs() - $0 < 600_000 } ?? false }), let before = KeyCombo(machine: "ctrl+shift+tab") {
                    let title = withLock { tabBefore } ?? ""
                    if title.count > 3, let tab = tree.elements.first(where: { $0.role == "AXRadioButton" && $0.label == title }),
                        AXActions.press(at: CGPoint(x: tab.center.x, y: tab.center.y), pid: pid_t(pid), label: tab.label) {
                        return LivePostResult(ok: true, message: "the tab before")
                    }
                    input.press(before)
                    return LivePostResult(ok: true, message: "the tab before")
                }
                return LivePostResult(ok: false, message: refusal)
            }
            // Rappels proposes the hour a moment after the last letter.
            if liveAX, combo.key == "down", NSRunningApplication(processIdentifier: pid_t(pid))?.bundleIdentifier?.lowercased() == "com.apple.reminders" {
                try? await Task.sleep(for: .milliseconds(1500))
                guard goesOn() else { return .interrupted }
            }
            input.press(combo)
            return LivePostResult(ok: true, message: "pressed")
        case .type(let text, let into):
            if SkyfallCore.isDeniedTypedText(text) {
                return LivePostResult(ok: false, message: "refused to type that command")
            }
            if liveAX, let into, into.role == DateField.role, let field = into.ref?.element {
                let why = await DateField.write(text, in: field, input: input, while: goesOn)
                guard goesOn() else { return .interrupted }
                return LivePostResult(ok: why == nil, message: why ?? "typed")
            }
            // Asked first: inserting gives the field the focus.
            let hadSelection = liveAX && into.map { AXActions.hasSelection($0, pid: pid_t(pid)) } ?? false
            let inserted = liveAX && into.map { AXActions.insert(text, into: $0, pid: pid_t(pid)) } ?? false
            let forAgent = active.agent != nil && liveAX
            /// The Return after it goes to the field that has the focus.
            let submits = forAgent && active.withLock { $0.planIndex + 1 < $0.plan.count }
            if inserted, !submits { return LivePostResult(ok: true, message: "typed") }
            // Selected text in the field stays selected without a click, and
            // typing replaces it.
            let fillsIn = active.withLock { $0.fieldTask != nil } && liveAX
            let replaces = !inserted && liveAX && into.map {
                AXActions.selectPassword(in: $0, pid: pid_t(pid))
                    || hadSelection && AXActions.isFocused($0, pid: pid_t(pid))
            } ?? false
            if let into, !replaces, !((forAgent || fillsIn) && AXActions.isFocused(into, pid: pid_t(pid))) {
                let c = Self.center(into)
                // The first line of a message: its middle is under the signature.
                let point = fillsIn && into.role == "AXTextArea" && into.height > 60
                    ? CGPoint(x: into.x + 12, y: into.y + 12) : CGPoint(x: c.x, y: c.y)
                guard await borrowMouse(active, while: goesOn) else { return .interrupted }
                if forAgent, !AXActions.isInView(into, pid: pid_t(pid)) { return Self.outOfView }
                if let refusal = coveredRefusal(point, pid: pid, element: into, agent: active.agent) { return refusal }
                guard input.click(at: point, atOnce: active.agent != nil, while: goesOn) else { return .interrupted }
            }
            if inserted { return LivePostResult(ok: true, message: "typed") }
            guard goesOn() else { return .interrupted }
            let followsAddressKey = active.withLock { request -> Bool in
                guard request.planIndex > 0, request.planIndex <= request.plan.count,
                    case .press(let combo) = request.plan[request.planIndex - 1]
                else { return false }
                return combo == KeyCombo(modifiers: ["command"], key: "l")
            }
            // The browser gives its address field the focus a moment after ⌘L:
            // before that the text is lost, and Return reloads the same page.
            if liveAX, into == nil, followsAddressKey {
                guard AXActions.waitForField(pid: pid_t(pid)), goesOn() else {
                    return goesOn() ? LivePostResult(ok: false, message: "the address field did not open") : .interrupted
                }
                input.postText(text)
                if AXActions.focusedFieldHolds(text, pid: pid_t(pid)) { return LivePostResult(ok: true, message: "typed") }
                // The old address is selected again, so this replaces it.
                guard goesOn() else { return .interrupted }
                input.press(KeyCombo(modifiers: ["command"], key: "l"))
                try? await Task.sleep(for: .milliseconds(200))
                guard goesOn() else { return .interrupted }
                input.postText(text)
                return AXActions.focusedFieldHolds(text, pid: pid_t(pid))
                    ? LivePostResult(ok: true, message: "typed")
                    : LivePostResult(ok: false, message: "the address did not reach the field")
            }
            // A new folder takes its name, and a search its words, a moment after
            // the key. Letters typed too early would pick another file.
            let opensField = active.withLock { request -> String? in
                guard into == nil, request.planIndex > 0, request.planIndex <= request.plan.count, case .press(let combo) = request.plan[request.planIndex - 1] else { return nil }
                return ["⌘⇧N", "⇧⌘N", "⌘F", "⌥⌘F", "⌘⌥F"].contains(combo.display) ? combo.display : nil
            }
            if liveAX, let opensField {
                let isOpen = AXActions.waitForField(pid: pid_t(pid))
                guard goesOn() else { return .interrupted }
                if !isOpen, opensField.contains("N") { return LivePostResult(ok: false, message: "the new folder did not take a name") }
            }
            // The Calculator reads one character per key press, and drops the rest.
            // Rappels looks for a day and an hour as each one comes.
            if ["com.apple.calculator", "com.apple.reminders"].contains(NSRunningApplication(processIdentifier: pid_t(pid))?.bundleIdentifier?.lowercased() ?? "") {
                for character in text {
                    guard goesOn() else { return .interrupted }
                    input.postText(String(character))
                    try? await Task.sleep(for: .milliseconds(15))
                }
                return LivePostResult(ok: true, message: "typed")
            }
            input.postText(text)
            // The page Mail writes on never says what it holds.
            guard liveAX, let into, into.role != "AXWebArea", !text.isEmpty, !AXActions.receivedTyping(pid: pid_t(pid)) else {
                return LivePostResult(ok: true, message: "typed")
            }
            // Still empty, so typing once more cannot write it twice.
            guard goesOn() else { return .interrupted }
            input.postText(text)
            return AXActions.receivedTyping(pid: pid_t(pid))
                ? LivePostResult(ok: true, message: "typed") : LivePostResult(ok: false, message: "the text did not reach the field")
        case .scroll(let direction, let amount, let at):
            guard await borrowMouse(active, while: goesOn) else { return .interrupted }
            let point: CGPoint?
            if let at {
                if active.agent != nil, liveAX, !AXActions.isInView(at, pid: pid_t(pid)) { return Self.outOfView }
                let c = Self.center(at)
                point = CGPoint(x: c.x, y: c.y)
            } else {
                // No target element: move the mouse to the center of the
                // frontmost app's window so the scroll reaches it.
                if let frontApp = NSWorkspace.shared.frontmostApplication,
                   let frame = frontWindowFrame(pid: frontApp.processIdentifier) {
                    point = CGPoint(x: frame.midX, y: frame.midY)
                } else {
                    point = nil
                }
            }
            // Without a point the scroll goes to where the mouse is.
            if let agent = active.agent, let place = point ?? CGEvent(source: nil)?.location,
                let refusal = coveredRefusal(place, pid: pid, element: at, agent: agent, to: "scroll") {
                return refusal
            }
            input.scroll(direction: direction, amount: max(1, amount), at: point)
            withLock { lastScrollMemory = (direction, amount) }
            return LivePostResult(ok: true, message: "scrolled")
        case .drag(let lines, let element):
            let window = liveAX ? workingWindowFrame(pid: pid_t(pid)) : nil
            guard let frame = visibleFrame(of: element, window: window) else { return Self.outOfView }
            // The last point of the area still belongs to it.
            let onScreen = lines.map { line in
                line.map { CGPoint(
                    x: frame.minX + min($0.x * frame.width, frame.width - 1),
                    y: frame.minY + min($0.y * frame.height, frame.height - 1)
                ) }
            }
            let blocked = { [self] () -> LivePostResult? in
                for start in onScreen.compactMap(\.first) {
                    if let refusal = coveredRefusal(start, pid: pid, element: element, agent: active.agent) {
                        return refusal
                    }
                    if let other = controlOverProvider?(start)
                        ?? (liveAX ? AXActions.controlOver(element, at: start, pid: pid_t(pid)) : nil) {
                        let app = NSRunningApplication(processIdentifier: other.pid)?.localizedName
                        let isNamed = other.pid == pid
                            || active.agent.map { mayName(app, pid: other.pid, to: $0.limits) } ?? true
                        let name = isNamed ? "\u{201C}\(other.name)\u{201D}" : "another control"
                        return LivePostResult(ok: false, message: "a line starts on \(name): keep away from it")
                    }
                }
                return nil
            }
            let checkedAt = withLock { lastPersonInputMs }
            if let refusal = blocked() { return refusal }
            if let start = onScreen.first?.first { await dragCursorShown?(start) }
            // The mouse is over whatever is in front. A drawing takes long
            // enough to switch apps in it, and macOS may keep the keys of
            // ⌘Tab to itself, so no key says so.
            let name = active.withLock { $0.expectedAppName } ?? ""
            let draws = { [self] in
                guard goesOn() else { return false }
                guard !liveFrontAppMatches(expectedName: name, expectedPid: pid) else { return true }
                pause(active, reason: "\(name) is not in front. The agent draws the rest when you go back to it")
                goOnWhenIdle(active)
                return false
            }
            guard await borrowMouse(active, while: goesOn) else { return .interrupted }
            // They may have moved a window since.
            if withLock({ lastPersonInputMs }) != checkedAt, let refusal = blocked() { return refusal }
            guard draws() else { return .interrupted }
            let done = input.drag(onScreen, moved: { dragFeedback?($0) }, while: draws)
            guard done == lines.count else {
                // Resume goes on with the rest and draws no line twice.
                active.withLock {
                    if $0.planIndex < $0.plan.count {
                        $0.plan[$0.planIndex] = .drag(lines: Array(lines[done...]), on: element)
                    }
                }
                return .interrupted
            }
            return LivePostResult(ok: true, message: "drawn")
        case .open(let app):
            let opened: LiveOpenedApp
            if let opener = liveAppOpener {
                opened = await opener(app)
            } else {
                opened = await openApplication(app)
            }
            if opened.ok {
                active.withLock {
                    $0.expectedAppName = app.name
                    if let pid = opened.pid, pid > 0 { $0.expectedPid = pid }
                }
                if screenProbeOverride == nil, let openedPid = opened.pid, openedPid > 0 {
                    treeFreshness.observeApp(pid_t(openedPid))
                    _ = AXActions.waitForWindow(
                        pid: pid_t(openedPid),
                        cancelled: { active.cancelled.isSet }
                    )
                }
            }
            return LivePostResult(
                ok: opened.ok,
                message: opened.message.isEmpty ? "open \(app.name)" : opened.message
            )
        case .openURL(let url, _) where MacControl(address: url) != nil:
            guard goesOn() else { return .interrupted }
            guard liveURLOpener == nil else { return LivePostResult(ok: liveURLOpener!(URL(string: url)!, nil), message: url) }
            if case .play(let game, let hue)? = MacControl(address: url) {
                guard let page = GamePage(pid: pid_t(pid)) else { return LivePostResult(ok: false, message: Tongue.say("Je ne vois pas la page du jeu.", "I can’t see the page of the game.")) }
                let name = active.withLock { $0.expectedAppName } ?? ""
                send(.statusText(Tongue.say("Je joue. Échap m’arrête.", "Playing. Esc stops me.")))
                let played = await GamePlayer(page: page, input: input) { [self] in goesOn() && liveFrontAppMatches(expectedName: name, expectedPid: pid) }.play(game, awaited: hue)
                guard goesOn() else { return .interrupted }
                withLock { (doneNote, doneNoteStays) = (played.note, true) }
                return LivePostResult(ok: played.problem == nil, message: played.problem ?? played.note)
            }
            if case .give(let name)? = MacControl(address: url) {
                // Only the document of the task that is being done: an address alone gives nothing away.
                guard active.agent == nil, let file = withLock({ () -> URL? in defer { toGive = nil }; return toGive }), file.lastPathComponent == name else { return LivePostResult(ok: false, message: Tongue.say("Je ne sais plus où est ce fichier.", "I no longer know where that file is.")) }
                let problem = await FilePanel.give(file, pid: pid_t(pid), input: input, while: goesOn)
                guard goesOn() else { return .interrupted }
                return LivePostResult(ok: problem == nil, message: problem ?? "attached")
            }
            if let control = MacControl(address: url), control.isInApp {
                let done = await DeskControls.run(control) { [self] sentence in
                    guard let model = await readyModel() as? any ChoosingModel else { return nil }
                    return modelWork.withLock { try? model.proofread(sentence) }
                }
                if let note = done.note { withLock { doneNote = note } }
                return LivePostResult(ok: done.problem == nil, message: done.problem ?? done.note ?? "done")
            }
            let failed = await MacControls.runTimer(MacControl(address: url)!) { [weak self] text in
                guard let self else { return }
                if !text.isEmpty { return send(.statusText(text)) }
                // Nobody asked for anything since: the words go away by themselves.
                let (isFree, isListening) = withLock { (request == nil, micEnabled && mic != nil) }
                if isFree { send(.state(isListening ? .listening : .micMuted)) }
            }
            if failed == nil, case .reveal? = MacControl(address: url), let note = await MainActor.run(body: { DeskControls.foundNote }) { withLock { doneNote = note } }
            return LivePostResult(ok: failed == nil, message: failed ?? "done")
        case .openURL(let url, let browser):
            if url.hasPrefix("http") {
                let title = await TargetReader.read(excludePid: ownPid).location
                withLock { (openedTab, tabBefore) = (uptimeMs(), title) }
            }
            if let browser {
                let opened = liveAppOpener != nil ? await liveAppOpener!(browser) : await openApplication(browser, reopen: false)
                if opened.ok, let openedPid = opened.pid, openedPid > 0 {
                    if screenProbeOverride == nil {
                        _ = AXActions.waitForWindow(pid: pid_t(openedPid), cancelled: { active.cancelled.isSet })
                    }
                    active.withLock {
                        $0.expectedAppName = browser.name
                        $0.expectedPid = openedPid
                    }
                }
            }
            guard let parsed = URL(string: url) else {
                return LivePostResult(ok: false, message: "could not open \(url)")
            }
            // Starting the browser took its time.
            guard goesOn() else { return .interrupted }
            let ok: Bool
            if let opener = liveURLOpener {
                ok = opener(parsed, browser)
            } else {
                ok = await openAddress(parsed, in: browser)
            }
            if ok { withLock { if let table = tableNote, table.url == url { (doneNote, doneNoteStays, tableNote) = (table.note, table.stays, nil) } } }
            if ok, active.agent != nil, liveURLOpener == nil { await followBrowser(action, active: active) }
            let place = browser.map { " in \($0.name)" } ?? ""
            return LivePostResult(ok: ok, message: (ok ? "opened " : "could not open ") + url + place)
        case .point, .highlight, .annotate:
            return LivePostResult(ok: true, message: "shown")
        case .answer, .decline, .ask:
            return LivePostResult(ok: true, message: "finished")
        }
    }

    /// Open an address in `browser`, or in the default browser when the request
    /// named none. A named browser that fails is not replaced by the default
    /// one: the person asked for, and allowed, that very app.
    private func openAddress(_ url: URL, in browser: AppRef?) async -> Bool {
        guard let browser else { return NSWorkspace.shared.open(url) }
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: browser.bundleId) else {
            return false
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        do {
            _ = try await NSWorkspace.shared.open([url], withApplicationAt: app, configuration: configuration)
            return true
        } catch {
            return false
        }
    }

    /// `reopen` brings back the main window of a running app that has none.
    /// Pass false when the caller opens a window itself, as a web address
    /// does: the app would make an empty one first.
    private func openApplication(_ app: AppRef, reopen: Bool = true) async -> LiveOpenedApp {
        if let running = NSWorkspace.shared.runningApplications.first(where: {
            $0.bundleIdentifier == app.bundleId
        }) {
            // AppKit activation must run on the main thread: this path is
            // invoked from a detached task, and activating off the main
            // thread is flaky and can silently fail to switch apps.
            let activate: @Sendable () async -> Bool = {
                await MainActor.run { running.activate(options: [.activateAllWindows]) }
            }
            if !reopen, await activate() {
                return LiveOpenedApp(ok: true, pid: running.processIdentifier, message: "activated")
            }
            // Reopen through LaunchServices so an already-running app with no
            // open windows receives the reopen event and brings back its main
            // window (like clicking its Dock icon). Activation alone only
            // raises the menu bar in that case.
            if let url = running.bundleURL
                ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.bundleId)
            {
                let configuration = NSWorkspace.OpenConfiguration()
                configuration.activates = true
                do {
                    let launched = try await NSWorkspace.shared.openApplication(
                        at: url, configuration: configuration
                    )
                    return LiveOpenedApp(
                        ok: true, pid: launched.processIdentifier, message: "activated"
                    )
                } catch {
                    // Fall through to AppKit activation below.
                }
            }
            let ok = await activate()
            return LiveOpenedApp(
                ok: ok,
                pid: running.processIdentifier,
                message: ok ? "activated" : "could not activate"
            )
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.bundleId) {
            do {
                let running = try await NSWorkspace.shared.openApplication(
                    at: url, configuration: configuration
                )
                return LiveOpenedApp(ok: true, pid: running.processIdentifier, message: "opened")
            } catch {
                return LiveOpenedApp(ok: false, message: "could not open \(app.name) (\(error.localizedDescription))")
            }
        }
        if let urlString = app.url, let url = URL(string: urlString) {
            let ok = NSWorkspace.shared.open(url)
            return LiveOpenedApp(ok: ok, message: ok ? "opened" : "could not open \(app.name)")
        }
        return LiveOpenedApp(ok: false, message: "could not find \(app.name)")
    }

    /// The history holds the questions too, and what was said to them. Not
    /// what a password manager showed.
    private func logAnswer(_ text: String, active: ActiveRequest, target: TargetInfo) {
        let app = frontAppInfo(for: target)
        guard !keepsSecrets(name: app?.name, bundleId: app?.bundleId) else { return }
        actionLog.record(ActionLogEntry(
            request: active.loggedText, action: "answer", target: String(text.prefix(400)), app: app?.name, result: "done"
        ))
    }

    private func logLiveAction(
        _ action: PlannedAction, active: ActiveRequest, appName: String?, result: String,
        confirmed: ActionLogEntry.Confirmation?
    ) {
        let target: String?
        switch action {
        case .click(let element, _, _): target = element.label
        case .clickPoint(_, _, let name): target = name
        case .type(let text, let into):
            if into?.role == "AXSecureTextField" || SkyfallCore.focusedFieldIsSecure() {
                target = SkyfallCore.PASSWORD_REDACTION
            } else {
                target = into?.label ?? text
            }
        case .scroll(_, _, let at): target = at?.label
        case .drag(_, let element): target = element.label
        case .open(let app): target = app.name
        case .openURL(let url, _): target = url
        case .point(_, _, _, let name): target = name
        case .highlight(let text, _, _, _, _), .annotate(_, let text): target = text
        case .press(let combo): target = combo.display
        case .answer, .decline, .ask: target = nil
        }
        let loggedAction: String
        if case .type = action,
            SkyfallCore.focusedFieldIsSecure()
                || (target == SkyfallCore.PASSWORD_REDACTION)
        {
            loggedAction = "type \(SkyfallCore.PASSWORD_REDACTION)"
        } else {
            loggedAction = action.description
        }
        actionLog.record(ActionLogEntry(
            request: active.loggedText, action: loggedAction,
            target: target, app: appName, result: result, confirmed: confirmed
        ))
    }

    private func offerUndo(after action: PlannedAction, active: ActiveRequest, appName: String) {
        let offer: UndoOffer?
        switch action {
        case .type:
            offer = UndoOffer(kind: .typing, label: "Undo typing", shortcut: "⌘Z", appName: appName)
        case .press(let combo):
            if combo.keys == "cmd+w" {
                offer = UndoOffer(kind: .reopenTab, label: "Reopen tab", shortcut: "⌘⇧T", appName: appName)
            } else {
                offer = nil
            }
        case .click(let element, _, _):
            if namesTrash(element.label) {
                offer = UndoOffer(kind: .putBack, label: "Put Back", shortcut: "⌘Z", appName: appName)
            } else {
                offer = nil
            }
        default:
            offer = nil
        }
        withLock {
            undoState = offer.map { ($0, appName, active.info.text) } ?? undoState
            if offer == nil { undoState = nil }
        }
        send(.undoOffer(offer))
    }

    private func beginContinuation(
        _ active: ActiveRequest, text: String
    ) async -> LiveRunOutcome? {
        send(.statusText("Continuing: \(text)"))
        let decision: Decision?
        if let provider = followUpDecisionProvider {
            decision = await provider(text)
        } else {
            decision = await computeFollowUpDecision(text, active: active)
        }
        guard let decision else {
            return .failed("Could not plan the next step: \(text)")
        }
        // A question or a refusal is no step, and skipping it would end the
        // request as done. The planner looks at the whole request instead. A
        // click may be only the first step of this part as well; keys and
        // text placed by rule are all of it ("add 2 and 2").
        let first = decision.actions.first
        let isStep = first.map { !isConversational($0) } ?? false
        var isClick = false
        if case .click? = first { isClick = true }
        active.withLock {
            if !isStep || isClick || (decision.stage != .rule && !isWhole(decision)) { $0.screenFollowUp = true }
            $0.plan = isStep ? decision.actions : []
            $0.planIndex = 0
            $0.decision = decision
            $0.currentTaskText = text
            $0.continuationText = continuationRemainder(decision)
            $0.approvedIndex = nil
            $0.planNeedsConfirm = false
            $0.planIrreversible = false
        }
        return nil
    }

    /// The app the live plan is acting in, and its whole current tree.
    private func liveScreenNow(_ active: ActiveRequest) async -> (target: TargetInfo, elements: [Element])? {
        let expected = active.withLock { ($0.expectedAppName ?? "", $0.expectedPid) }
        let target: TargetInfo
        if let override = targetOverride {
            target = override
        } else if expected.1 > 0 {
            target = TargetInfo(appName: expected.0, pid: expected.1)
        } else {
            target = await TargetReader.read(excludePid: ownPid)
        }
        guard let elements = try? freshLiveTree(frontPid: pid_t(target.pid), expectedPid: target.pid)
        else { return nil }
        return (target, elements)
    }

    private func computeFollowUpDecision(
        _ text: String, active: ActiveRequest
    ) async -> Decision? {
        guard let screen = await liveScreenNow(active) else { return nil }
        var timings = Timings()
        return try? await decide(
            text, elements: screen.elements, frontApp: frontAppInfo(for: screen.target), pid: screen.target.pid,
            timings: &timings
        )
    }

    /// The next step as d1 sees it, see `Pilot`; nil when it cannot steer.
    private func planPilotStep(
        _ active: ActiveRequest, goal: String, history: [String], screen: (target: TargetInfo, elements: [Element]), model: any ChoosingModel
    ) async -> PlannedStep? {
        var run = active.withLock { $0.pilot } ?? PilotRun(goal), screen = screen
        // "Le premier casque" keeps its name on the pages that follow.
        if history.isEmpty || run.place == 0 {
            run.parts = run.parts.map { Counting.withNames($0, elements: Pilot.onPage(screen.elements, goal: $0)) ?? $0 }
        }
        let last = active.withLock { ($0.lastStepChanged, $0.lastAction) }
        if last.0 == false, let option = run.lastOption { run.fruitless.insert(option) } else { run.fruitless = [] }
        var worked = last.0 == true ? run.lastOption : nil
        run.lastOption = nil
        defer { active.withLock { $0.pilot = run } }
        // What a click opened may take a moment to show.
        // Nothing opens after a scroll: the loop has waited for it to end.
        var hasScrolled = false
        if case .scroll? = last.1 { hasScrolled = true }
        let deadline = LiveClock.nowMs() + (history.isEmpty ? 0 : min(fieldWaitMs, hasScrolled ? 350 : 2_500))
        while let part = run.part, !active.cancelled.isSet {
            let app = frontAppInfo(for: screen.target)
            let live = treeFileOverride == nil && screenProbeOverride == nil
            let isPage = isWebBrowser(app?.bundleId) && screen.elements.contains { $0.place != nil }
            let shown = screenCandidates(isPage ? Pilot.onPage(screen.elements, goal: part) : screen.elements, task: part).top
            let focused = focusedFieldProvider.map { $0() } ?? (live ? focusedField() : nil)
            var look = Pilot.Look(
                goal: part, app: app?.name ?? screen.target.appName, done: history.dropFirst(run.before).map(Pilot.told), elements: shown, commands: isPage ? [] : menuCommands(pid: screen.target.pid),
                values: Pilot.values(in: shown), focused: focused.flatMap { $0.isTextInput && !$0.secure ? $0.label : nil }, apps: Pilot.apps(for: part, front: app?.bundleId),
                fruitless: run.fruitless, before: Array(run.parts.prefix(run.place))
            )
            if isPage, live { look.page = { [pid = pid_t(screen.target.pid)] in LongPage.text(pid: pid) } }
            // A question has had the whole page read already.
            look.mayScroll = !(isPage && live && ToolPick.onlyAsks(goal))
            look.canGoBack = isWebBrowser(app?.bundleId) && run.before > 0 && history.prefix(run.before).contains { $0.hasPrefix("click ") }
            guard let next = try? modelWork.withLock({ try Pilot.next(look, model: model) }) else { return nil }
            if SharedBuild.isTrial { FileHandle.standardError.write(Data("[trial] pilot: \(part) | \(next.why)\n".utf8)) }
            var move = next.move
            // It did something the first time: once more would buy a second one.
            if case .click(let element) = move, let worked, worked == next.option, !isRepeatableStep(.click(element: element, x: element.x, y: element.y)) { move = .finished }
            switch move {
            case .finished:
                (run.place, run.before, run.fruitless) = (run.place + 1, history.count, [])
                // "Deux bougies": the second one was asked for.
                if run.part == part { worked = nil }
                // The next thing may well take the same button on another line.
                active.withLock { $0.lastActionSignature = nil }
                continue
            case .lost:
                guard LiveClock.nowMs() < deadline else { return PlannedStep(step: .stuck) }
                try? await Task.sleep(for: .milliseconds(300))
                guard let now = await liveScreenNow(active) else { return PlannedStep(step: .stuck) }
                screen = now
                continue
            case .click(let element), .choose(let element): run.lastOption = next.option; return PlannedStep(step: .click(element), p: next.p)
            case .type(let text, let field): run.lastOption = next.option; return PlannedStep(step: .type(text, into: field), p: next.p)
            case .press: return PlannedStep(step: .press(KeyCombo(modifiers: [], key: "return")), p: next.p)
            case .back: return PlannedStep(step: .press(Pilot.back), p: next.p)
            case .scroll(let direction, let element): run.lastOption = next.option; return PlannedStep(step: .scroll(direction, at: element), p: next.p)
            case .open(let app): return PlannedStep(step: .open(app), p: next.p)
            }
        }
        return PlannedStep(step: .complete)
    }

    /// Plan the next step of the goal on the current screen.
    private func planLiveStep(
        _ active: ActiveRequest, goal: String, history: [String], threshold: Double? = nil
    ) async -> LiveNextStep {
        if let step = await planRelayStep(active, history: history) { return step }
        if let step = await planFieldStep(active, goal: goal, history: history) { return step }
        guard let screen = await liveScreenNow(active) else {
            return .blocked("I could not read the screen.")
        }
        guard let model = await readyModel() else {
            return .blocked("The model is not available.")
        }
        var steered: PlannedStep?
        if let model = model as? any ChoosingModel, active.agent == nil { steered = await planPilotStep(active, goal: goal, history: history, screen: screen, model: model) }
        guard let planned = steered ?? (try? modelWork.withLock({
            try planNextStep(
                goal: goal, done: history, elements: screen.elements,
                appName: frontAppInfo(for: screen.target)?.name, model: model, threshold: threshold,
                menus: { menuCommands(pid: screen.target.pid) }
            )
        })) else { return .blocked("I could not plan the next step.") }

        func act(_ action: PlannedAction, on element: Element? = nil) -> LiveNextStep {
            // A question is answered or it is not: it presses nothing on the way.
            if ToolPick.onlyAsks(goal) {
                switch action {
                case .click, .type, .press: if !(element.map(ToolPick.mayPress) ?? false) { return .blocked(Tongue.say("Je n’ai pas trouvé la réponse.", "I didn’t find the answer.")) }
                default: break
                }
            }
            return .act(Decision(
                task: goal, stage: .model, element: element, p: planned.p,
                // A risky control the user never named waits for a click on
                // Confirm; named ones are confirmed by the executor's rules.
                needsConfirmation: element.map {
                    isHighRisk($0) && !requestNamesElement(task: goal, element: $0)
                } ?? false,
                actions: [action]
            ))
        }
        switch planned.step {
        case .complete:
            return .complete
        case .stuck:
            // One order, and its key or button did something: said to be unsure,
            // it reads as a failure. An app that is only open is a beginning.
            if let last = history.last, !isExploring(last), Relay.orders(in: goal) == 1, active.withLock({ request in
                guard request.lastStepChanged == true else { return false }
                switch request.lastAction { case .click?, .press?: return true; default: return false }
            }) { return .complete }
            return .blocked(
                history.last.map(isExploring) == true
                    ? "I looked further down and did not find it."
                    : "I can't tell what comes next. Check whether it is finished."
            )
        case .scroll(let direction, let element):
            return act(.scroll(direction: direction, amount: 1, at: element))
        case .ask(let question):
            return act(.ask(question: question))
        case .click(let element):
            return act(.click(element: element, x: element.center.x, y: element.center.y), on: element)
        case .press(let combo):
            return act(.press(combo))
        case .open(let app):
            return act(.open(app: app))
        case .type(let text, let named):
            if isDeniedTypedText(text) { return .blocked("I won't type that command.") }
            if let named {
                if isSecretField(named.label) {
                    return .blocked("Type passwords yourself.")
                }
                return act(.type(text: text, into: named), on: named)
            }
            let live = treeFileOverride == nil && screenProbeOverride == nil
            let focused = focusedFieldProvider.map { $0() } ?? (live ? focusedField() : nil)
            if focused?.secure == true { return .blocked("Type passwords yourself.") }
            let field = typingField(goal: goal, elements: screen.elements, active: active)
            if field == nil, focused?.isTextInput != true {
                return .blocked("I don't see a field to type in.")
            }
            return act(.type(text: text, into: focused?.isTextInput == true && !isSearch(goal) ? nil : field), on: field)
        }
    }

    /// A first step from the planner when the cascade found none; nil keeps
    /// the cascade's own answer.
    private func firstPlannedStep(
        _ active: ActiveRequest, after decision: Decision, target: TargetInfo
    ) async -> Decision? {
        guard !decision.requiresAnswer || decision.isDisputed else { return nil }
        switch decision.actions.first {
        // The planner can click a control, but it cannot point to one.
        case .ask? where Language.pointTarget(withoutPoliteOpening(active.info.text)) != nil: return nil
        // Which address was meant is only the user's to say.
        case .ask?, .decline?:
            if addressQuestion(active.info.text) != nil { return nil }
            // What is not there to be circled is not looked for by clicking.
            if decision.note?.hasPrefix("drawing") == true || decision.note == Self.routineNote { return nil }
            // Nacre's own question about its own work: no button of the page answers it.
            if ["shown by hand", "looked up line by line", "what the page lists"].contains(decision.note) { return nil }
        default: return nil
        }
        active.withLock {
            $0.expectedAppName = target.appName
            $0.expectedPid = target.pid
        }
        guard case .act(let planned) = await planLiveStep(
            active, goal: active.info.text, history: [], threshold: firstStepThreshold
        ), !decision.disputes(planned) else { return nil }
        return planned
    }

    private func isSearch(_ goal: String) -> Bool {
        let goalWords = words(goal)
        return goalWords.contains("search") || goalWords.contains("find") || goalWords.contains("look")
    }

    /// Where a planned text goes when no field is focused: the page's search
    /// box for a search, the field just clicked, else the first field that
    /// is not a search box.
    private func typingField(goal: String, elements: [Element], active: ActiveRequest) -> Element? {
        if case .click(let clicked, _, _)? = active.withLock({ $0.lastAction }),
            isTextField(clicked.role), case .found(let current) = relocate(clicked, in: elements) {
            return current
        }
        let search = searchFieldTarget(elements)
        if isSearch(goal), let search { return search }
        return fieldTarget(elements.filter { !words($0.label).contains("search") }, task: goal)
            ?? (isSearch(goal) ? fieldTarget(elements, task: goal) : nil)
    }

    /// After a live plan that was not a complete instant command, re-read
    /// the screen and decide the next step from the original request.
    /// Returns a terminal outcome, or nil when a new plan was installed.
    private func beginScreenFollowUp(_ active: ActiveRequest) async -> LiveRunOutcome? {
        let snapshot = active.withLock {
            (
                goal: $0.goal, history: $0.performedSummaries,
                last: $0.lastActionSignature, changed: $0.lastStepChanged
            )
        }
        let lastStep = snapshot.history.last ?? "the last step"
        send(.statusText("Looking at the screen…"))
        let next: LiveNextStep
        if let provider = screenFollowUpProvider {
            next = await provider(snapshot.goal, snapshot.history)
        } else {
            next = await planLiveStep(active, goal: snapshot.goal, history: snapshot.history)
        }
        // Stopped meanwhile: a question nobody gets to see must not wait for an answer.
        if active.cancelled.isSet { return .stopped }
        let decision: Decision
        switch next {
        case .complete:
            return snapshot.changed == false
                ? .blocked("I did \u{201C}\(lastStep)\u{201D}, but the screen did not change.")
                : .done
        case .blocked(let reason):
            return .blocked(reason)
        case .act(let planned):
            decision = planned
        }
        guard let first = decision.actions.first else {
            return .blocked("I could not plan the next step.")
        }
        switch first {
        case .decline(let reason):
            return .blocked(reason)
        case .answer:
            send(.proposedAction(ProposedAction(
                action: first, p: decision.p, stage: decision.stage,
                needsConfirmation: false
            )), for: active)
            send(.statusText(actionSummary(first)))
            return .done
        case .ask(let question):
            noteQuestion(
                question, element: decision.element, goal: snapshot.goal, history: snapshot.history
            )
            send(.proposedAction(ProposedAction(
                action: first, p: decision.p, stage: decision.stage,
                needsConfirmation: false
            )), for: active)
            send(.statusText(question))
            return .asked
        default:
            break
        }
        if let last = active.withLock({ $0.lastActionSignature }), last == snapshot.last, liveActionSignature(first) == last,
            !isRepeatableStep(first) || snapshot.changed == false {
            // One order, the button it names pressed and the page changed: done.
            if snapshot.changed == true, Relay.orders(in: snapshot.goal) == 1, case .click(let element, _, _) = first,
                element.role == "AXButton",
                requestNamesElement(task: snapshot.goal, element: element) { return .done }
            return .blocked(
                "I did \u{201C}\(lastStep)\u{201D} and can't tell what comes next. Check whether it is finished."
            )
        }
        active.withLock {
            $0.plan = decision.actions
            $0.planIndex = 0
            $0.decision = decision
            $0.currentTaskText = snapshot.goal
            $0.continuationText = continuationRemainder(decision)
            $0.approvedIndex = nil
            // Opening an app is only ever flagged for a later step, and that
            // step asks for itself.
            var flagged = decision.needsConfirmation
            if case .open = first { flagged = false }
            $0.planNeedsConfirm = flagged
            $0.planIrreversible = flagged
        }
        send(.proposedAction(ProposedAction(
            action: first, p: decision.p, stage: decision.stage,
            needsConfirmation: confirms(active) && decision.needsConfirmation
        )), for: active)
        send(.statusText(actionSummary(first)))
        return nil
    }

    private func handleLiveOutcome(
        _ outcome: LiveRunOutcome, active: ActiveRequest
    ) async {
        switch outcome {
        case .done:
            // A task that was stopped, and another that ends now, finishes nothing.
            if withLock({ underWay?.request }) == ObjectIdentifier(active) { finishedUnderWay() } else { withLock { underWay = nil } }
            let (note, stays, asks) = withLock { () -> (String?, Bool, Bool) in
                defer { (doneNote, doneNoteStays, doneAsks) = (nil, false, false) }
                return (doneNote, doneNoteStays, doneAsks)
            }
            if asks, let question = nextGap(after: note ?? "") {
                noteQuestion(question, element: nil, goal: active.goal, history: [])
                return finish(active, .completed, seal: "live-done", events: [.progress(1.0), .stepsUpdated([Step(title: "Understand", status: .completed), Step(title: "Find target", status: .completed), Step(title: "Ask", status: .current)]), .statusText(question)], explanation: ProposedAction(action: .ask(question: question), p: nil, stage: .model, needsConfirmation: false))
            }
            if stays, let note {
                return finish(active, .completed, seal: "live-done", events: [.progress(1.0), .statusText("Done")], explanation: ProposedAction(action: .answer(text: note), p: nil, stage: .model, needsConfirmation: false))
            }
            finish(active, .completed, seal: "live-done", events: [.progress(1.0), .statusText("Done")])
            // After the end, which clears the line; it goes away by itself.
            if let note, withLock({ request == nil }) {
                send(.statusText(note))
                Task { [weak self] in
                    try? await Task.sleep(for: .seconds(6))
                    guard let self else { return }
                    let (isFree, isListening) = withLock { (request == nil, micEnabled && mic != nil) }
                    if isFree { send(.state(isListening ? .listening : .micMuted)) }
                }
            }
        case .asked:
            finish(active, .completed, seal: "live-asked", events: [.progress(1.0)])
        case .paused, .waitingConfirmation, .superseded:
            break
        case .stopped:
            finish(active, .cancelled, seal: "live-stopped")
        case .rateLimited:
            finish(active, .cancelled, seal: "live-rate-limit", events: [
                .statusText("Stopped — limit of \(LIVE_MAX_ACTIONS_PER_REQUEST) actions per request. Please make a new request.")
            ], explanation: ProposedAction(
                kind: .ask, p: nil, needsConfirmation: false, stage: .rule,
                question: "I reached the limit of \(LIVE_MAX_ACTIONS_PER_REQUEST) actions for one request. Please make a new request."
            ))
        case .blocked(let reason):
            finish(active, .cancelled, seal: "live-blocked", events: [
                .statusText("Stopped — \(reason)")
            ], explanation: ProposedAction(
                action: .decline(reason: reason), p: nil, stage: .model, needsConfirmation: false
            ))
        case .verificationFailed(let reason) where active.agent != nil:
            await handleLiveOutcome(.blocked("\(reason). Look again."), active: active)
        case .verificationFailed(let reason):
            finish(active, .cancelled, seal: "live-verify-failed", events: [
                .statusText("Stopped — \(reason). Try again?")
            ], explanation: ProposedAction(
                kind: .ask, p: nil, needsConfirmation: false, stage: .rule,
                question: "The screen changed (\(reason)). Say the request again to retry."
            ))
        case .failed(let message):
            finish(active, .failed, seal: "live-failed", events: [.error(message)])
        }
    }

    // MARK: Timeline seams (round 10: the WAV-replay bench, the app renderer)

    /// Load the voice engine without starting the mic (bench / WAV replay).
    public func prepareVoice() async throws {
        try await startVoiceSession()
    }

    /// Load the language model in the background (round 11, section D): the
    /// app calls this when listening starts, so the first request after a
    /// fresh launch finds the model already there.
    public func warmModel() {
        let root = modelsRoot
        let started = withLock { () -> Bool in
            if warmedModel != nil || warmingModel { return false }
            warmingModel = true
            return true
        }
        guard started else { return }
        Task.detached(priority: .userInitiated) { [weak self] in
            let loaded = try? spawnModel(
                model: root.appendingPathComponent(SkyfallCore.LITERT_MODEL_FILENAME),
                litertLib: nil, dispatchDir: nil
            )
            guard let self else { return }
            withLock { self.warmedModel = loaded; self.warmingModel = false }
            (loaded as? D1Model)?.prepareWriter()
            if loaded is D1Model { DispatchQueue.global(qos: .utility).async { prepareTextReading() } }
        }
    }

    /// Apply a change in `ModelSettings`. The session keeps its model, which
    /// loads again in place: a step that is running finishes first, and the
    /// next one waits for the load. A model made later reads the setting itself.
    @discardableResult
    public func reloadModel() -> Task<Void, Never> {
        Task.detached(priority: .userInitiated) { [weak self] in
            guard let self else { return }
            var model = modelOverride
            if model == nil { model = await warmedModelOrWaiting() }
            // A failed load is tried again, and reported, by the next request.
            modelWork.withLock { try? model?.setSpeculativeDecoding(ModelSettings().fasterAnswers) }
        }
    }

    /// Give the model back, let `work` change its files, and load what is there
    /// then. Requests wait meanwhile, and two models are never in memory.
    public func exchangeModel(_ work: @escaping @Sendable () throws -> Void) async throws {
        var old: (any Model)?
        // Marked as loading: a request waits for it instead of loading its own.
        while !withLock({ () -> Bool in
            if warmingModel { return false }
            (old, warmedModel, warmingModel) = (warmedModel, nil, true)
            return true
        }) { try? await Task.sleep(for: .milliseconds(20)) }
        let task = Task.detached(priority: .userInitiated) { [modelWork, model = Slot(old)] in
            try modelWork.withLock {
                model.value = nil // waits until it is out of memory
                try work()
            }
        }
        old = nil
        let result = await task.result
        withLock { warmingModel = false }
        warmModel()
        try result.get()
    }

    /// Hands over the last reference to a model.
    private final class Slot: @unchecked Sendable {
        var value: (any Model)?
        init(_ value: (any Model)?) { self.value = value }
    }

    /// The warm-loaded model, waiting while the load is still in flight.
    /// `nil` when no warm load was started or it failed: the cascade then
    /// spawns its own and reports the error as it always did.
    private func warmedModelOrWaiting() async -> (any Model)? {
        while true {
            // Both at once: a load that ends between two looks is not missed.
            let (model, isWarming) = withLock { (warmedModel, warmingModel) }
            if model != nil || !isWarming { return model }
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
    }

    /// Round 11b item 6: settle the warm load and drop the model. The bench
    /// exits right after the last clip; a warm model - loaded or still
    /// loading - tearing down inside process exit raced it and aborted
    /// (Abort trap: 6).
    public func finishWarming() async {
        _ = await warmedModelOrWaiting()
        withLock { warmedModel = nil }
    }

    /// Feed one 16 kHz mono chunk as if the mic produced it (bench / WAV
    /// replay): the level and the samples go through the real mic path.
    public func injectAudio(samples: [Float]) {
        var sum = 0.0
        for sample in samples { sum += Double(sample) * Double(sample) }
        let rms = sqrt(sum / Double(max(1, samples.count)))
        handleMic(CleanedSound(voice: samples, judged: samples), rms: rms)
    }

    /// The audio feed ended (mic off, or a replay finished): flush the VAD's
    /// buffered tail so a segment that never saw its silence threshold still
    /// closes - a replayed fixture can end before the 300 ms of silence the
    /// VAD waits for - and a fragment held from here on can no longer be
    /// joined (round 11b item 7).
    public func endOfAudio() async {
        withLock { audioEnded = true }
        if let feeder = withLock({ voiceFeeder }) {
            await feeder.drain()
        }
        await flushVoiceSession()
        // A held fragment with no more audio to join goes through as a
        // request (round 10b item 1) - after the flushed segment above.
        releaseHeldFragment(onlyIfQuiet: false)
    }

    /// The last decision a short follow-up may refer back to (round 11).
    private struct FollowUpRecord {
        var task: String
        var targetLabel: String?
        var targetApp: String?
        var atMs: Double
    }
    private var followUpRecord: FollowUpRecord?

    // Round 11, section D: the model a warm load produced, and whether a
    // load is still in flight, so the first request after a fresh launch does
    // not pay the model load.
    private var warmedModel: (any Model)?
    private var warmingModel = false
    /// When non-nil, decoded finals are collected for `--real-check` instead
    /// of being routed as requests.
    private var voiceCheckFinals: [String]?

    /// The kept decision as a context with its age, for the cascade's
    /// follow-up rule. `nil` when the record is absent or stale.
    private func currentFollowUpContext() -> FollowUpContext? {
        if let previousRequestOverride { return previousRequestOverride }
        let record = withLock { followUpRecord }
        guard let record else { return nil }
        let ageMs = uptimeMs() - record.atMs
        guard ageMs <= SkyfallCore.FOLLOW_UP_WINDOW_MS else { return nil }
        return FollowUpContext(
            task: record.task, targetLabel: record.targetLabel,
            targetApp: record.targetApp, ageMs: ageMs
        )
    }

    /// The label of the decision's first click or open, for the context.
    private static func followUpTargetLabel(_ decision: Decision) -> String? {
        guard let action = decision.actions.first else { return nil }
        switch action {
        case .click(let element, _, _): return element.label
        case .open(let app): return app.name
        case .openURL(let url, _): return url
        case .point(_, _, _, let target): return target
        default: return nil
        }
    }

    /// Clear the voice state between replayed files (bench): VAD buffers,
    /// pending speech, partials, and any unfinished timeline.
    public func resetVoiceState() async {
        vadDebugLog("reset")
        withLock {
            pendingSpeech.removeAll()
            partialDecoding = false
            partialGeneration += 1
            lastPartialMs = uptimeMs()
            lastSpeakingMs = 0
            speechBuffered = false
            timeline = nil
            audioSamplesProcessed = 0
            lastPartialText = nil
            samePartialCount = 0
            earlyEndpointTriggered = false
            speculativeJob?.task.cancel()
            speculativeJob = nil
            heldFragment = nil
            audioEnded = false
            clearQuestionLocked()
            followUpRecord = nil
            conversation = nil
            completion = nil
        }
        await resetVoiceSession()
    }

    /// The completed utterance timelines, in order (bench / debug).
    public var completedTimelineRecords: [UtteranceRecord] {
        withLock { completedTimelines }
    }

    /// The renderer (the app's panels, the bench's event consumer) has shown
    /// the proposal: the timeline records the handoff and seals.
    public func notePreviewRendered() {
        withLock {
            guard let timeline, timeline.previewSent, timeline.previewShownMs == nil,
                !timeline.sealed
            else {
                vadDebugLog("rendered: no-op (sent=\(timeline?.previewSent ?? false) shown=\(timeline?.previewShownMs ?? -1))")
                return
            }
            timeline.previewShownMs = timeline.mark(uptimeMs())
            // A live plan is still acting (or waiting for its confirmation):
            // keep the timeline open until the plan finishes so the AX
            // acknowledge lands on this utterance.
            if policyValue != .showOnly, request != nil {
                return
            }
            sealTimelineLocked(reason: "rendered")
        }
    }

    /// Seal the current timeline into a record (under the lock). A proposal
    /// whose renderer has not reported yet gets one grace period; the grace
    /// seal records whatever anchors exist.
    private func sealTimelineLocked(
        target: UtteranceTimeline? = nil, reason: String = "?", force: Bool = false
    ) {
        guard let timeline = target ?? self.timeline, !timeline.sealed else { return }
        vadDebugLog("seal via \(reason): sent=\(timeline.previewSent) shown=\(timeline.previewShownMs ?? -1)")
        if !force && timeline.previewSent && timeline.previewShownMs == nil {
            guard !timeline.graceScheduled else { return }
            timeline.graceScheduled = true
            // The grace seals this timeline, not whatever is current when it
            // fires: the next file may already have started its own.
            let pending = timeline
            Task.detached { [weak self] in
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                self?.withLock { self?.sealTimelineLocked(target: pending, reason: "grace") }
            }
            return
        }
        timeline.sealed = true
        vadDebugLog(
            "sealed [\(reason)]: speech=\(timeline.speechStartMs ?? -1) end=\(timeline.speechEndMs ?? -1) "
                + "endpoint=\(timeline.endpointMs ?? -1) final=\(timeline.finalMs ?? -1) "
                + "preview=\(timeline.previewShownMs ?? -1)"
        )
        let record = timeline.makeRecord(textEnabled: StageLog.shared.textEnabled)
        completedTimelines.append(record)
        if self.timeline === timeline { self.timeline = nil }
        StageLog.shared.record(record)
    }

    // MARK: Voice check (--real-check): a fixture WAV through VAD + ASR

    /// Feed one 16 kHz mono WAV through the voice stack without the mic and
    /// return the joined transcripts of its segments.
    public func voiceCheck(wav: URL) async throws -> String {
        try await startVoiceSession()
        let samples = try WavFile.readMono16k(wav).samples
        withLock { voiceCheckFinals = [] }
        var offset = 0
        while offset < samples.count {
            // 100 ms at a time, like the microphone tap delivers it.
            let end = min(offset + 1600, samples.count)
            injectAudio(samples: Array(samples[offset..<end]))
            offset = end
        }
        await endOfAudio()
        let joined = withLock { () -> String in
            let text = (voiceCheckFinals ?? []).joined(separator: " ")
            voiceCheckFinals = nil
            return text
        }
        await resetVoiceState()
        return joined
    }
}

/// A new tab has no page to go back to: the key would do nothing, and the
/// request would still say it is done. The browser greys its button out.
/// nil when the button works or is not there.
func noPage(for keys: String, in elements: [Element]) -> String? {
    let back = keys == "⌘["
    let names: Set<String> = back
        ? ["revenir", "back", "go back", "retour", "précédent", "précédente", "page précédente", "reculer"]
        : ["poursuivre", "forward", "go forward", "suivant", "suivante", "page suivante", "avancer"]
    let buttons = elements.filter { $0.role == "AXButton" && names.contains($0.label.lowercased()) }
    guard let first = buttons.first, !first.enabled, buttons.allSatisfy({ !$0.enabled }) else { return nil }
    return back ? "There is no page to go back to in this tab." : "There is no next page in this tab."
}
