import AppKit
import CoreGraphics
import Foundation
import SwiftUI
import SkyfallCore
import SkyfallL10n
import SkyfallOnboarding
import SkyfallSession

// ---------------------------------------------------------------------------
// Snapshot harness — ImageRenderer renders the views (no screen recording
// needed) into bench/gui/. One PNG per state, named by state.
//
// SkyfallApp --snapshots [dir]   (default: <repo>/bench/gui)
// SkyfallApp --onboarding-snapshots [dir]
//                                 (--dark after either: the night look)
//                                 (default: <repo>/bench/gui; writes
//                                 onboarding/<step>.png)
// ---------------------------------------------------------------------------

@MainActor
enum Snapshots {
    /// `--dark`: the same pictures at night.
    private static let dark = CommandLine.arguments.contains("--dark")

    @MainActor
    static func renderAll(to dir: URL, l10n: L10n = .app) throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let demo = DemoSession.mockSnapshot(elapsed: 28)

        try renderNacre(to: dir)
        try render(barAndCard(demo), to: dir, name: "demo")

        // Idle: the collapsed orb.
        try render(SkyfallOrbView(state: .micMuted).frame(width: 80, height: 80), to: dir, name: "idle-orb")

        // The live mark: the voice meter at rising levels (large and at the
        // bar's size), then the muted and idle states.
        try render(markSheet(), to: dir, name: "mark-levels")
        try render(drawingSheet(), to: dir, name: "drawings")

        // Listening: the mic is live, the bar is expanded, no request yet.
        var listening = SessionSnapshot()
        listening.state = .listening
        listening.micEnabled = true
        listening.inputLevel = 0.42
        listening.target = DemoSession.demoTarget()
        try render(SkyfallBarView(snapshot: listening), to: dir, name: "listening")

        // Model decision: the local model picked an element.
        let modelAction = ProposedAction(
            kind: .click, label: "Weather forecast",
            point: CGPoint(x: 960, y: 540), p: 0.97,
            needsConfirmation: false, stage: .model
        )
        var modelSnapshot = DemoSession.mockSnapshot(elapsed: 12)
        modelSnapshot.progress = 0.6
        modelSnapshot.steps = [
            Step(title: "Understand", status: .completed),
            Step(title: "Find target", status: .current, detail: "model"),
        ]
        modelSnapshot.proposedAction = modelAction
        try render(barAndCard(modelSnapshot), to: dir, name: "model-decision")

        // The pointer preview for that decision: ring + label, on the
        // click-through panel's canvas.
        try render(
            PointerPreviewView(action: modelAction, canvasPoint: CGPoint(x: 320, y: 120))
                .frame(width: 760, height: 240),
            to: dir, name: "model-decision-pointer"
        )

        // The cursor: every style over the phases of an action and at the
        // corner of the screen, then its Settings tab.
        try render(cursorSheet(), to: dir, name: "cursor-styles")
        for style in CursorStyle.allCases {
            var look = CursorLook()
            look.style = style
            try renderInWindow(
                settingsForm { CursorSections(look: .constant(look)) },
                size: NSSize(width: SettingsTab.width, height: SettingsTab.cursor.height),
                to: dir, name: "settings-cursor-\(style.rawValue)"
            )
        }
        try renderInWindow(
            settingsForm { PointingSections(pointing: .constant(PointingSettings(answers: true))) },
            size: NSSize(width: SettingsTab.width, height: SettingsTab.pointing.height), to: dir, name: "settings-pointing"
        )
        for mode in ListeningSections.modes {
            try renderInWindow(
                settingsForm {
                    Section { Toggle("Commande vocale", isOn: .constant(true)) }
                    ListeningSections(
                        activation: .constant(mode), nameAlone: .constant(false), staysAwakeSeconds: .constant(0)
                    )
                },
                size: NSSize(width: SettingsTab.width, height: 520), to: dir, name: "settings-listening-\(mode.rawValue)"
            )
        }

        for isOn in [false, true] {
            let agentsModel = AgentsModel(l10n: .app, connector: AgentConnector(
                installer: nil, executable: "/Applications/Nacre.app/Contents/MacOS/Skyfall",
                states: isOn ? [.claudeCode: .added, .codex: .found, .cursor: .added]
                    : [.claudeCode: .found, .codex: .missing, .cursor: .found]
            ))
            if isOn {
                agentsModel.connected = [
                    ConnectedAgent(client: "Claude Code", folder: "skyfall", requests: 9, lastRequest: Date()),
                    ConnectedAgent(client: "Claude Code", folder: "website"),
                ]
                agentsModel.activity = [
                    AgentActivity(client: "Claude Code", what: "Cliquer « Nouveau dossier »", state: .running),
                    AgentActivity(client: "Claude Code", what: "Read Finder", state: .done),
                ]
            }
            let limits = AgentLimits(
                readsOnly: true, apps: ["com.apple.Notes": "Notes", "com.apple.Safari": "Safari"],
                until: Date().addingTimeInterval(8 * 3600)
            )
            var agents = AgentSettings(isOn: isOn)
            if isOn { agents.setLimits(limits, for: "Claude Code") }
            try renderInWindow(
                AgentLimitsSheet(name: "Claude Code", limits: .constant(limits)),
                size: NSSize(width: 440, height: 440), to: dir, name: "agent-limits"
            )
            try renderInWindow(
                settingsForm {
                    AgentsSections(
                        agents: .constant(agents), model: agentsModel
                    )
                },
                size: NSSize(width: SettingsTab.width, height: isOn ? 1160 : SettingsTab.agents.height),
                to: dir, name: "settings-agents-\(isOn ? "on" : "off")"
            )
        }

        try renderInWindow(
            settingsForm { CursorSections(look: .constant(CursorLook(tint: .pink, size: CursorLook.sizes.upperBound))) },
            size: NSSize(width: SettingsTab.width, height: SettingsTab.cursor.height),
            to: dir, name: "settings-cursor-large"
        )

        // Routines and habits, with examples: nothing is read or written.
        try renderInWindow(
            settingsForm {
                ShownSection(shown: [
                    Shown(name: Display.say("déclarer mes soins", "log my receipts"), steps: [
                        Shown.Step(.open, app: "com.apple.Safari", appName: "Safari"),
                        Shown.Step(.write("Cabinet du Parc", field: Display.say("Praticien", "Doctor")), app: "com.apple.Safari", appName: "Safari", source: .paper),
                        Shown.Step(.write("12/03/2026", field: Display.say("Date des soins", "Date")), app: "com.apple.Safari", appName: "Safari", source: .paper),
                        Shown.Step(.press(role: "AXButton", name: Display.say("Ajouter", "Add"), rank: 0), app: "com.apple.Safari", appName: "Safari"),
                    ]),
                ])
                RoutinesSection(shown: [
                    Routine(what: Display.say("range mes factures", "sort my bills"), days: .monthly(1)),
                    Routine(what: Display.say("ouvre mes mails", "open my emails"), days: .weekly([2]), asks: false),
                ])
                HabitsSection(shown: [
                    Habit(said: Display.say("mets en gras", "make it bold"), app: "com.apple.Notes", appName: "Notes", control: Display.say("Format", "Format")),
                    Habit(said: Display.say("clique sur recherche", "click search"), app: "com.apple.Safari", appName: "Safari", control: Display.say("Rechercher", "Search")),
                ])
            },
            size: NSSize(width: SettingsTab.width, height: 840), to: dir, name: "settings-habits"
        )

        // The tabs with this Mac's own apps, voices and permissions.
        let settings = SettingsController(l10n: l10n)
        settings.models = try? OnboardingController(state: OnboardingState(), l10n: l10n)
        for tab in [SettingsTab.general, .actions, .voice, .privacy, .models, .about] {
            try renderInWindow(
                settings.snapshotView(tab), size: NSSize(width: SettingsTab.width, height: tab.height),
                to: dir, name: "settings-\(tab)"
            )
        }

        for playing in [false, true] {
            let sample = ReplySample()
            sample.isPlaying = playing
            try renderInWindow(
                settingsForm {
                    Section(l10n.string("voice.replies", table: .settings)) {
                        ReplyVoiceRows(speaks: true, sample: sample, playSample: {}, engineChanged: {}, showModels: {})
                    }
                },
                size: NSSize(width: SettingsTab.width, height: 270),
                to: dir, name: "settings-replies-\(playing ? "playing" : "still")"
            )
        }

        for (name, words) in [("empty", [:]), ("filled", ["get hub": "GitHub", "duck line": "Dockline"])] {
            try renderInWindow(
                settingsForm { SpeechCorrectionsSection(words: words) },
                size: NSSize(width: SettingsTab.width, height: 260),
                to: dir, name: "settings-corrections-\(name)"
            )
        }

        // The question about a new app, and the same action only shown.
        var permissionSnapshot = modelSnapshot
        permissionSnapshot.apply(.confirmDetails(ConfirmationDetails(
            action: "Click", target: "\"Weather forecast\"", app: "Safari")))
        permissionSnapshot.apply(.permissionRequest(
            AppPermissionRequest(bundleId: "com.apple.Safari", name: "Safari")))
        var agentSnapshot = permissionSnapshot
        agentSnapshot.apply(.requestedBy("Claude Code"))
        try renderInWindow(
            barAndCard(agentSnapshot), size: NSSize(width: 860, height: 400), to: dir,
            name: "permission-agent"
        )
        var doubtSnapshot = modelSnapshot
        doubtSnapshot.apply(.requestedBy("Claude Code"))
        var doubtful = ConfirmationDetails(action: "Click", target: "\u{201C}Proceed\u{201D}", app: "Safari")
        doubtful.doubt = "Skyfall is not sure this step is harmless. It may spend, send, delete or change something."
        doubtSnapshot.apply(.confirmDetails(doubtful))
        doubtSnapshot.apply(.confirmRequest)
        try renderInWindow(
            barAndCard(doubtSnapshot), size: NSSize(width: 860, height: 400), to: dir,
            name: "confirm-doubt"
        )
        var shownSnapshot = modelSnapshot
        shownSnapshot.apply(.shownOnly)
        shownSnapshot.apply(.responseDone(.completed))
        try renderInWindow(barAndCard(permissionSnapshot), size: NSSize(width: 860, height: 380), to: dir, name: "permission")
        try renderInWindow(barAndCard(shownSnapshot), size: NSSize(width: 860, height: 340), to: dir, name: "shown-only")

        // Vision fallback: the model missed, grounding proposed the point.
        let visionAction = ProposedAction(
            kind: .click, label: "weather forecast",
            point: CGPoint(x: 960, y: 540), p: nil,
            needsConfirmation: false, stage: .vision, visionTarget: "weather forecast"
        )
        var visionSnapshot = DemoSession.mockSnapshot(elapsed: 9)
        visionSnapshot.progress = 0.8
        visionSnapshot.steps = [
            Step(title: "Understand", status: .completed),
            Step(title: "Find target", status: .current, detail: "vision"),
        ]
        visionSnapshot.proposedAction = visionAction
        try render(barAndCard(visionSnapshot), to: dir, name: "vision-fallback")

        // The new action vocabulary: the pointer-borne kinds (keycap, type
        // bubble, scroll arrow, open icon) and the card-borne bodies (answer,
        // decline, ask).
        func pointerSnapshot(
            _ action: ProposedAction, steps: [Step], name: String
        ) throws {
            try render(
                PointerPreviewView(action: action, canvasPoint: CGPoint(x: 320, y: 120))
                    .frame(width: 760, height: 240),
                to: dir, name: name
            )
        }
        func cardSnapshot(
            _ action: ProposedAction, steps: [Step], name: String
        ) throws {
            var snapshot = DemoSession.mockSnapshot(elapsed: 10)
            snapshot.progress = 0.75
            snapshot.steps = steps
            snapshot.proposedAction = action
            try render(barAndCard(snapshot), to: dir, name: name)
        }

        let pressAction = ProposedAction(
            kind: .key, label: "⌘R", p: nil, needsConfirmation: false,
            stage: .rule, keys: "⌘R"
        )
        try pointerSnapshot(
            pressAction,
            steps: [
                Step(title: "Understand", status: .completed),
                Step(title: "Find target", status: .completed, detail: "rule"),
                Step(title: "⌘R", status: .current),
            ],
            name: "press-pointer"
        )

        let typeAction = ProposedAction(
            kind: .type, label: "Address", point: CGPoint(x: 320, y: 120), p: nil,
            needsConfirmation: false, stage: .rule, text: "pizza"
        )
        try pointerSnapshot(
            typeAction,
            steps: [
                Step(title: "Understand", status: .completed),
                Step(title: "Find target", status: .completed, detail: "rule"),
                Step(title: "Type \"pizza\"", status: .current),
            ],
            name: "type-pointer"
        )

        let scrollAction = ProposedAction(
            kind: .scroll, point: CGPoint(x: 320, y: 120), p: nil,
            needsConfirmation: false, stage: .rule,
            direction: .down, amount: 3
        )
        try pointerSnapshot(
            scrollAction,
            steps: [
                Step(title: "Understand", status: .completed),
                Step(title: "Find target", status: .completed, detail: "rule"),
                Step(title: "Scroll down", status: .current),
            ],
            name: "scroll-pointer"
        )

        // A plain "scroll down" carries no target element, so it has no
        // screen point and renders as the Skyfall notification banner.
        let scrollNoTargetAction = ProposedAction(
            kind: .scroll, p: nil, needsConfirmation: false, stage: .rule,
            direction: .down, amount: 1
        )
        try pointerSnapshot(
            scrollNoTargetAction,
            steps: [
                Step(title: "Understand", status: .completed),
                Step(title: "Find target", status: .completed, detail: "rule"),
                Step(title: "Scroll down", status: .current),
            ],
            name: "scroll-banner"
        )

        let openAction = ProposedAction(
            kind: .open, label: "Calculator", p: nil,
            needsConfirmation: false, stage: .rule, app: "Calculator",
            appBundleId: "com.apple.calculator"
        )
        try pointerSnapshot(
            openAction,
            steps: [
                Step(title: "Understand", status: .completed),
                Step(title: "Find target", status: .completed, detail: "rule"),
                Step(title: "Open Calculator", status: .current),
            ],
            name: "open-pointer"
        )

        try cardSnapshot(
            ProposedAction(
                kind: .answer, p: nil, needsConfirmation: false, stage: .model,
                text: "The page shows a search for pizza."
            ),
            steps: [
                Step(title: "Understand", status: .completed),
                Step(title: "Find target", status: .completed, detail: "model"),
                Step(title: "Answer", status: .current),
            ],
            name: "answer-card"
        )

        try cardSnapshot(
            ProposedAction(
                kind: .decline, p: nil, needsConfirmation: false, stage: .rule,
                text: "TextEdit has nothing to reload."
            ),
            steps: [
                Step(title: "Understand", status: .completed),
                Step(title: "Find target", status: .completed, detail: "rule"),
                Step(title: "Decline", status: .current),
            ],
            name: "decline-card"
        )

        try cardSnapshot(
            ProposedAction(
                kind: .ask, p: nil, needsConfirmation: false, stage: .model,
                question: "Did you mean Search the web? Reply yes or no."
            ),
            steps: [
                Step(title: "Understand", status: .completed),
                Step(title: "Find target", status: .completed, detail: "model"),
                Step(title: "Ask", status: .current),
            ],
            name: "ask-card"
        )

        // Needs confirmation: the proposed action waits for an explicit yes.
        var confirmSnapshot = demo
        var confirmAction = demo.proposedAction!
        confirmAction.needsConfirmation = true
        confirmSnapshot.proposedAction = confirmAction
        confirmSnapshot.confirming = true
        try render(barAndCard(confirmSnapshot), to: dir, name: "needs-confirmation")

        // Error: inline in the status line, red, never a modal alert.
        var errorSnapshot = DemoSession.mockSnapshot(elapsed: 6)
        errorSnapshot.steps = [
            Step(title: "Understand", status: .completed),
            Step(title: "Find target", status: .current, detail: "vision"),
        ]
        errorSnapshot.proposedAction = nil
        errorSnapshot.statusText = "Screen capture failed"
        errorSnapshot.statusIsError = true
        try render(barAndCard(errorSnapshot), to: dir, name: "error")

        // Reduce Transparency: solid window background instead of material.
        try renderInWindow(
            barAndCard(demo).environment(\.skyfallReduceTransparency, true), size: NSSize(width: 860, height: 380),
            to: dir, name: "reduce-transparency"
        )

        // The 1440-wide composite: card above bar.
        try render(
            barAndCard(demo).frame(width: 1440, alignment: .center),
            to: dir, name: "composite-1440"
        )
    }

    /// The states a person sees in French, with what the session really says.
    @MainActor
    private static func renderNacre(to dir: URL) throws {
        func snapshot(
            _ request: String, status: String, elapsed: TimeInterval = 4, progress: Double? = nil,
            steps: [(String, StepStatus, String?)] = [], action: ProposedAction? = nil
        ) -> SessionSnapshot {
            var snapshot = DemoSession.mockSnapshot(elapsed: elapsed)
            snapshot.request = RequestInfo(id: "1", text: request)
            snapshot.statusText = status
            snapshot.progress = progress
            snapshot.steps = steps.map { Step(title: $0.0, status: $0.1, detail: $0.2) }
            snapshot.proposedAction = action
            return snapshot
        }
        func says(_ kind: ActionKind, _ text: String) -> ProposedAction {
            ProposedAction(
                kind: kind, p: nil, needsConfirmation: false, stage: .model,
                text: kind == .ask ? nil : text, question: kind == .ask ? text : nil
            )
        }
        let size = NSSize(width: 860, height: 380)
        /// The island as it rests in a state, below a menu bar.
        func island(_ snapshot: SessionSnapshot, _ phase: IslandStage.Phase, _ name: String, height: CGFloat = 260, steps: Bool = false, room: NotchRoom = NotchRoom()) throws {
            var card = SkyfallCardView(snapshot: snapshot), bar = SkyfallBarView(snapshot: snapshot)
            card.underNotch = true
            card.showsSteps = steps
            bar.typing = false
            let model = IslandModel(bar: bar, card: card)
            model.stage = IslandStage(notch: CGSize(width: 185, height: 32), phase: phase, cardSize: NSHostingView(rootView: card).fittingSize, rowWidth: NSHostingView(rootView: bar.islandRow.fixedSize()).fittingSize.width)
            model.stage.room = room
            try renderInWindow(
                IslandView(model: model).environment(\.colorScheme, .dark), size: NSSize(width: 760, height: height), to: dir, name: name,
                appearance: NSAppearance(named: .darkAqua)
            )
        }

        if CommandLine.arguments.contains("--film") { return try film(DemoSession.mockSnapshot(elapsed: 4), to: dir) }

        try renderInWindow(
            HStack(spacing: 16) {
                Image(nsImage: AppDelegate.menuBarIcon()); Image(nsImage: AppDelegate.menuBarIcon()).scaleEffect(3).frame(width: 60)
            },
            size: NSSize(width: 160, height: 80), to: dir, name: "nacre-0-barre-des-menus"
        )
        try renderInWindow(SkyfallOrbView().padding(18), size: NSSize(width: 120, height: 120), to: dir, name: "nacre-1-repos")
        // The thread from silence to a full voice, by day and by night.
        for (look, name) in [(ColorScheme.light, "jour"), (.dark, "nuit")] {
            try renderInWindow(
                VStack(spacing: 10) {
                    ForEach([0.02, 0.15, 0.4, 0.7, 1.0], id: \.self) { swing in
                        Canvas { context, size in PearlThread.draw(.init(swing: swing, phase: 1.2 + swing * 3), in: &context, size: size) }.frame(width: 150, height: 34)
                    }
                }
                .padding(16).background(look == .dark ? Color.black : .white).environment(\.colorScheme, look),
                size: NSSize(width: 190, height: 250), to: dir, name: "nacre-1-fil-\(name)", appearance: NSAppearance(named: look == .dark ? .darkAqua : .aqua)
            )
        }
        var listening = SessionSnapshot()
        listening.state = .listening
        listening.micEnabled = true
        listening.inputLevel = 0.12
        listening.target = DemoSession.demoTarget()
        try renderInWindow(SkyfallBarView(snapshot: listening), size: NSSize(width: 640, height: 130), to: dir, name: "nacre-2-ecoute")
        var typing = SessionSnapshot()
        typing.target = DemoSession.demoTarget()
        typing.statusText = "Hold ⌥Space to talk"
        typing.micEnabled = true
        try renderInWindow(SkyfallBarView(snapshot: typing), size: NSSize(width: 640, height: 130), to: dir, name: "nacre-2-touche")

        try renderInWindow(barAndCard(snapshot(
            Display.say("Va sur YouTube", "Go to YouTube"), status: "Typing \"https://youtube.com\"\u{2026}", progress: 0.7,
            steps: [
                ("Understand", .completed, nil), ("Find target", .completed, "rule"), ("⌘L", .completed, nil),
                ("Type \"https://youtube.com\"", .current, nil), ("↩", .upcoming, nil),
            ]
        )), size: size, to: dir, name: "nacre-3-action")
        var answered = snapshot(
            Display.say("Combien coûte l’abonnement annuel ?", "How much is the yearly plan?"), status: "Done",
            steps: [("Understand", .completed, nil), ("Find target", .completed, "model"), ("Answer", .completed, nil)],
            action: says(.answer, Display.say("L’abonnement annuel coûte 59,99 €, soit 5 € par mois. L’offre mensuelle est à 7,99 €.", "The yearly plan is £59.99, which is £5 a month. The monthly plan is £7.99."))
        )
        answered.apply(.responseDone(.completed))
        answered.state = .listening
        answered.progress = nil
        try renderInWindow(barAndCard(answered), size: size, to: dir, name: "nacre-4-reponse")
        try island(listening, .rest, "ile-0-repos", height: 120)
        try island(listening, .strip, "ile-1-ecoute", height: 120)
        // Next to an icon; then with menus up to the notch, icons up to it, and both.
        try island(listening, .strip, "ile-1-serre", height: 120, room: NotchRoom(left: 100, right: 31.5))
        try island(listening, .strip, "ile-1-droite", height: 120, room: NotchRoom(left: 14, right: 67))
        try island(listening, .strip, "ile-1-droite-serre", height: 120, room: NotchRoom(left: 14, right: 31.5))
        try island(listening, .strip, "ile-1-gauche", height: 120, room: NotchRoom(left: 101, right: 14))
        try island(listening, .strip, "ile-1-rien", height: 120, room: NotchRoom(left: 14, right: 14))
        try island(typing, .row, "ile-2-ligne", height: 140)
        try island(answered, .card, "ile-3-reponse")
        try island(answered, .card, "ile-3-reponse-etapes", steps: true)
        let acting = snapshot(
            Display.say("Va sur YouTube", "Go to YouTube"), status: "Opening https://www.youtube.com\u{2026}", progress: 0.7,
            steps: [("Understand", .completed, nil), ("Find target", .completed, "rule"), ("Open https://www.youtube.com", .current, nil)]
        )
        try island(acting, .row, "ile-2-action", height: 140)
        try renderInWindow(barAndCard(snapshot(
            Display.say("Clique sur recherche", "Click search"), status: "Did you mean \(Display.say("Rechercher sur le Web", "Search the Web"))? Reply yes or no.",
            steps: [("Understand", .completed, nil), ("Find target", .completed, "model"), ("Ask", .current, nil)],
            action: says(.ask, "Did you mean \(Display.say("Rechercher sur le Web", "Search the Web"))? Reply yes or no.")
        )), size: size, to: dir, name: "nacre-5-question")
        try renderInWindow(barAndCard(snapshot(
            Display.say("Occupe-toi du truc", "Sort the thing"), status: "I'm not sure what to do about \u{201C}\(Display.say("Occupe-toi du truc", "Sort the thing"))\u{201D}. Can you say it another way?",
            steps: [("Understand", .completed, nil), ("Find target", .completed, "model"), ("Ask", .current, nil)],
            action: says(.ask, "I'm not sure what to do about \u{201C}\(Display.say("Occupe-toi du truc", "Sort the thing"))\u{201D}. Can you say it another way?")
        )), size: size, to: dir, name: "nacre-5-question-ouverte")
        var failed = snapshot(
            Display.say("Va sur YouTube", "Go to YouTube"), status: "the address did not reach the field",
            steps: [
                ("Understand", .completed, nil), ("Find target", .completed, "rule"), ("⌘L", .completed, nil),
                ("Type \"https://youtube.com\"", .current, nil),
            ]
        )
        failed.statusIsError = true
        failed.apply(.responseDone(.failed))
        failed.state = .listening
        try renderInWindow(barAndCard(failed), size: size, to: dir, name: "nacre-6-erreur")
        var covered = SkyfallCardView(snapshot: failed)
        covered.typing = true
        try renderInWindow(covered, size: size, to: dir, name: "nacre-6-erreur-saisie")
        try renderInWindow(barAndCard(snapshot(
            "Peux-tu ouvrir la messagerie, chercher le dernier courriel de la bibliothèque municipale et me dire quand il faut rapporter les livres ?",
            status: "Clicking Réinitialiser les préférences d’affichage de la fenêtre\u{2026}", elapsed: 72, progress: 0.4,
            steps: [
                ("Understand", .completed, nil), ("Find target", .completed, "vision"), ("Open Mail", .completed, nil),
                ("Réinitialiser les préférences d’affichage de la fenêtre", .current, nil),
                ("Next step after this one runs", .upcoming, nil),
            ],
            action: says(.answer, String(repeating: "Le dernier courriel de la bibliothèque dit que les trois livres sont à rapporter avant le 14 janvier, à l’accueil ou dans la boîte extérieure. ", count: 3))
        )), size: NSSize(width: 860, height: 460), to: dir, name: "nacre-7-texte-long")

        var asks = snapshot(
            Display.say("Envoie le message", "Send the message"), status: "Confirm: Click \"\(Display.say("Envoyer", "Send"))\" in Mail",
            steps: [("Understand", .completed, nil), ("Find target", .completed, "rule"), (Display.say("Envoyer", "Send"), .current, nil)]
        )
        asks.apply(.confirmDetails(ConfirmationDetails(action: "Click", target: "\"\(Display.say("Envoyer", "Send"))\"", app: "Mail")))
        asks.apply(.confirmRequest)
        try renderInWindow(barAndCard(asks), size: size, to: dir, name: "nacre-8-confirmation")
        try island(asks, .card, "ile-4-confirmation")
        asks.confirming = false
        asks.apply(.permissionRequest(AppPermissionRequest(bundleId: "com.apple.Safari", name: "Safari")))
        try island(asks, .card, "ile-5-autorisation")
        asks.apply(.permissionRequest(AppPermissionRequest(bundleId: "com.apple.Safari", name: "Safari")))
        try renderInWindow(barAndCard(asks), size: NSSize(width: 860, height: 440), to: dir, name: "nacre-8-autorisation")
        var paused = snapshot(Display.say("Va sur YouTube", "Go to YouTube"), status: "")
        paused.apply(.livePaused(LivePauseInfo(reason: "you took over", releasedInputs: 0)))
        paused.apply(.undoOffer(UndoOffer(kind: .typing, label: "Undo typing", shortcut: "⌘Z", appName: "Notes")))
        try renderInWindow(barAndCard(paused), size: NSSize(width: 1000, height: 260), to: dir, name: "nacre-9-pause")
    }

    /// The island opening and closing, a picture every 1/30 s, as it moves.
    @MainActor
    private static func film(_ snapshot: SessionSnapshot, to dir: URL) throws {
        var card = SkyfallCardView(snapshot: snapshot)
        card.underNotch = true
        let bar = SkyfallBarView(snapshot: snapshot)
        let model = IslandModel(bar: bar, card: card)
        let size = NSSize(width: 700, height: 420)
        let window = NSWindow(contentRect: NSRect(x: -5000, y: -5000, width: size.width, height: size.height), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .darkAqua)
        let host = NSHostingView(rootView: IslandView(model: model).frame(width: size.width, height: size.height).background(Color(hex: 0x9CC9F0)))
        window.contentView = host
        window.orderFrontRegardless()
        func wait(_ seconds: Double) { RunLoop.main.run(until: Date(timeIntervalSinceNow: seconds)) }
        wait(0.3)
        var stage = model.stage
        stage.cardSize = NSHostingView(rootView: card).fittingSize
        var number = 0
        for (phase, frames) in [(IslandStage.Phase.strip, 8), (.row, 10), (.card, 16), (.rest, 14)] {
            stage.phase = phase
            let started = Date()
            model.change(to: stage, reduceMotion: false)
            for index in 0..<frames {
                let due = Double(index) / 30 - Date().timeIntervalSince(started)
                if due > 0 { wait(due) } else { wait(0.001) }
                guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { continue }
                host.cacheDisplay(in: host.bounds, to: rep)
                try rep.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent(String(format: "film-%03d-%@.png", number, "\(phase)")))
                number += 1
            }
            wait(0.4)
        }
        window.close()
    }

    /// Settings as its window shows them.
    private static func settingsForm(@ViewBuilder _ content: () -> some View) -> some View {
        Form { content() }.settingsLook()
    }

    @MainActor
    private static func cursorSheet() -> some View {
        let click = ProposedAction(
            kind: .click, label: "New Folder", point: .zero, p: nil, needsConfirmation: false, stage: .rule)
        let scroll = ProposedAction(
            kind: .scroll, point: .zero, p: nil, needsConfirmation: false, stage: .rule, direction: .down)
        let point = ProposedAction(
            kind: .point, label: "Share", point: .zero, p: nil, needsConfirmation: false, stage: .rule)
        let cells: [(ProposedAction, ActionPhase, CGPoint)] = [
            (click, .proposed, CGPoint(x: 60, y: 50)), (click, .performing, CGPoint(x: 60, y: 50)),
            (scroll, .performing, CGPoint(x: 60, y: 50)), (point, .proposed, CGPoint(x: 60, y: 50)),
            (click, .proposed, CGPoint(x: 290, y: 125)),
        ]
        return VStack(spacing: 8) {
            ForEach(CursorStyle.allCases, id: \.self) { style in
                HStack(spacing: 8) {
                    ForEach(cells.indices, id: \.self) { index in
                        PointerPreviewView(
                            action: cells[index].0, phase: cells[index].1, look: CursorLook(style: style),
                            canvasPoint: cells[index].2
                        )
                        .frame(width: 300, height: 140)
                        .border(.separator)
                    }
                }
            }
        }
        .padding(16)
    }

    /// Three deterministic beats from one request, rendered from the live
    /// SwiftUI panels with mock session data for the README animation.
    @MainActor
    private static func drawingSheet() -> some View {
        let words: [(String, CGRect, ScreenMark.Shape, String?)] = [
            ("Total à régler : 135 €", CGRect(x: 40, y: 40, width: 170, height: 20), .circle, nil), ("mardi 26 janvier", CGRect(x: 40, y: 100, width: 125, height: 20), .underline, nil),
            ("Commander", CGRect(x: 420, y: 40, width: 90, height: 24), .arrow, nil), ("48 21 07", CGRect(x: 420, y: 130, width: 70, height: 20), .box, "à noter"),
        ]
        let shapes: [ScreenMark.Shape] = [.star, .heart, .check, .cross]
        let marks = words.map { ScreenMark($0.2, x: $0.1.minX, y: $0.1.minY, width: $0.1.width, height: $0.1.height, text: $0.3) }
            + shapes.enumerated().map { ScreenMark($0.element, x: 40 + Double($0.offset) * 120, y: 220, width: 70, height: 70) }
            + [ScreenMark.Shape.smiley, .sad, .wink, .sun, .house, .flower].enumerated().map { ScreenMark($0.element, x: 20 + Double($0.offset) * 97, y: 330, width: 76, height: 76, color: ["jaune", nil, "rose", "orange", "rouge", "violet"][$0.offset]) }
            + [ScreenMark.Shape.cloud, .person, .triangle, .spiral].enumerated().map { ScreenMark($0.element, x: 20 + Double($0.offset) * 97, y: 430, width: 76, height: 76) }
            + [ScreenMark(.emoji, x: 420, y: 430, width: 76, height: 76, text: "🚀"), ScreenMark(.words, x: 250, y: 540, width: 150, height: 150, text: "Bravo !")]
        return ZStack(alignment: .topLeading) {
            Color.white
            ForEach(words, id: \.0) { Text($0.0).font(.system(size: 15)).foregroundStyle(.black).offset(x: $0.1.minX, y: $0.1.minY) }
            MarksView(marks: marks, color: CursorLook().tint.color, isDrawn: true)
        }
        .frame(width: 600, height: 700)
    }

    @MainActor
    private static func markSheet() -> some View {
        let levels = [0.0, 0.35, 0.65, 1.0]
        return VStack(spacing: 16) {
            HStack(spacing: 16) {
                ForEach(levels, id: \.self) { level in
                    Canvas { context, size in MarkRenderer.draw(MarkFrame(level: level), in: &context, size: size) }
                        .frame(width: 120, height: 120)
                }
            }
            HStack(spacing: 16) {
                ForEach(levels, id: \.self) { level in
                    Canvas { context, size in MarkRenderer.draw(MarkFrame(level: level), in: &context, size: size) }
                        .frame(width: 30, height: 30)
                }
                ForEach([0.0, 0.25, 0.5], id: \.self) { light in
                    Canvas { context, size in MarkRenderer.draw(MarkFrame(light: light), in: &context, size: size) }
                        .frame(width: 30, height: 30)
                }
                SkyfallMarkView(activity: .muted).frame(width: 30, height: 30)
                SkyfallMarkView(activity: .idle).frame(width: 30, height: 30)
                SkyfallMarkView(activity: .idle, disc: 1).frame(width: 44, height: 44)
            }
        }
        .padding(24)
    }

    static func renderReadmeFrames(to dir: URL) throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        var understanding = DemoSession.mockSnapshot(elapsed: 2)
        understanding.steps = [
            Step(title: "Understand", status: .current),
            Step(title: "Find files", status: .upcoming),
            Step(title: "Create folder", status: .upcoming),
        ]
        understanding.progress = 0.18
        understanding.statusText = "Understanding the request"
        understanding.proposedAction = nil

        let finding = DemoSession.mockSnapshot(elapsed: 8)

        var confirm = DemoSession.mockSnapshot(elapsed: 12)
        confirm.steps = [
            Step(title: "Understand", status: .completed),
            Step(title: "Find files", status: .completed),
            Step(title: "Create folder", status: .current),
        ]
        confirm.progress = 1
        confirm.statusText = "Ready for your review"
        confirm.proposedAction = ProposedAction(
            kind: .click,
            label: "New Folder",
            point: CGPoint(x: 960, y: 540),
            p: 0.98,
            needsConfirmation: true,
            stage: .model
        )
        confirm.confirming = true

        let beats = [understanding, finding, confirm]
        for (index, snapshot) in beats.enumerated() {
            // In a window: ImageRenderer cannot draw the Confirm button.
            try renderInWindow(
                barAndCard(snapshot)
                    .frame(width: 860, height: 360, alignment: .bottom)
                    .padding(.bottom, 28),
                size: NSSize(width: 860, height: 388), to: dir,
                name: String(format: "frame-%02d", index + 1)
            )
        }
        try ReadmeDemo.render(to: dir)
    }

    /// Onboarding: every step, each on its own scratch
    /// defaults suite so the record never touches the real one. The steps
    /// before the rendered one are marked complete (the rail shows them
    /// done). The download step also renders mid-download and at the
    /// window's minimum size, where its button must still be visible.
    @MainActor
    static func renderOnboarding(to dir: URL, l10n: L10n = .app) async throws {
        let onboarding = dir.appendingPathComponent("onboarding")
        try FileManager.default.createDirectory(at: onboarding, withIntermediateDirectories: true)
        // The download step's scan hashes whatever the model root holds;
        // point it at an empty scratch root so the snapshots show the
        // fresh-user state without hashing the real multi-GB model.
        let scratchModels = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("skyfall.snapshot-models")
        try FileManager.default.createDirectory(
            at: scratchModels, withIntermediateDirectories: true)
        setenv("SKYFALL_MODEL_PATH", scratchModels.path, 1)
        let regular = NSSize(width: 720, height: 600)
        let minimum = NSSize(width: 640, height: 500)
        for step in OnboardingStep.allCases {
            let stepName: String
            switch step {
            case .welcome: stepName = "welcome"
            case .download: stepName = "download"
            case .prepare: stepName = "prepare"
            case .permissions: stepName = "permissions"
            case .tryIt: stepName = "try-it"
            case .done: stepName = "done"
            }
            try await renderOnboardingStep(step, name: stepName, size: regular, to: onboarding)
        }
        try await renderOnboardingStep(
            .download, name: "download-minimum", size: minimum, parakeet: true, to: onboarding)
        try await renderOnboardingStep(
            .permissions, name: "permissions-needed", size: minimum, granted: false, to: onboarding)
        try await renderOnboardingStep(
            .download, name: "download-running", size: regular, downloading: true, to: onboarding)
    }

    @MainActor
    private static func renderOnboardingStep(
        _ step: OnboardingStep, name: String, size: NSSize,
        downloading: Bool = false, parakeet: Bool = false, granted: Bool = true, to dir: URL
    ) async throws {
        // A path, not a name: a named suite leaves a file in ~/Library/Preferences
        // even after its domain is removed.
        let suite = NSTemporaryDirectory() + "skyfall.onboarding.snapshot.\(name)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let state = OnboardingState(defaults: defaults)
        for prior in OnboardingStep.allCases where prior.rawValue < step.rawValue {
            state.markComplete(prior)
        }
        let controller = try OnboardingController(state: state, l10n: .app)
        if parakeet {
            state.setAcceptedTerms(true)
            // Not setVoiceEngine: that also writes the app's real setting.
            state.includeVoice = true
            state.voiceEngine = .parakeet
        }
        var seed: [String: DownloadProgress] = [:]
        if downloading, let model = controller.lock.model.first {
            state.setAcceptedTerms(true)
            state.setDownloadStatus(.running(progress: nil), for: model.id)
            seed[model.id] = DownloadProgress(
                artifactID: model.id, received: model.bytes * 43 / 100, total: model.bytes,
                bytesPerSecond: 24_000_000, timeRemaining: nil
            )
        }
        let view = OnboardingRootView(
            state: state, controller: controller, startingStep: step,
            initialPermissions: PermissionSnapshot(
                accessibility: granted, screenRecording: granted, microphone: false),
            seedProgress: seed
        )
        // An offscreen window, not ImageRenderer: that one leaves scroll
        // views blank, which hid the download step from these snapshots.
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.appearance = appearance
        let host = NSHostingView(rootView: view.skyfallLocalization(.app).environment(\.controlActiveState, .key))
        window.contentView = host
        window.setContentSize(size)
        host.layoutSubtreeIfNeeded()
        // Let onAppear's installed-model scan settle.
        try await Task.sleep(nanoseconds: 300_000_000)
        host.layoutSubtreeIfNeeded()
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width) * 2, pixelsHigh: Int(size.height) * 2,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ) else { throw SnapshotsError.renderFailed(name) }
        rep.size = size
        host.cacheDisplay(in: host.bounds, to: rep)
        window.close()
        let file = name
        guard let image = rep.cgImage,
              let composited = windowBackgroundComposited(under: image),
              let data = NSBitmapImageRep(cgImage: composited).representation(using: .png, properties: [:])
        else { throw SnapshotsError.renderFailed(file) }
        let url = dir.appendingPathComponent("\(file).png")
        try data.write(to: url)
        print("wrote \(url.path) (\(composited.width)×\(composited.height))")
    }

    /// For views holding AppKit controls, which ImageRenderer leaves blank.
    @MainActor
    static func renderInWindow(
        _ view: some View, size: NSSize, to dir: URL, name: String, appearance: NSAppearance? = nil
    ) throws {
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.appearance = appearance ?? NSAppearance(named: dark ? .darkAqua : .aqua)
        let host = NSHostingView(rootView: snapshotContent(
            view.frame(width: size.width, height: size.height)))
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        // Two pixels a point, also when the main display has fewer.
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ) else { throw SnapshotsError.renderFailed(name) }
        rep.size = size
        host.cacheDisplay(in: host.bounds, to: rep)
        window.close()
        guard let image = rep.cgImage, let composited = backdropComposited(under: image),
              let data = NSBitmapImageRep(cgImage: composited).representation(using: .png, properties: [:])
        else { throw SnapshotsError.renderFailed(name) }
        try data.write(to: dir.appendingPathComponent("\(name).png"))
        print("wrote \(name).png")
    }

    /// Card above bar, the live stacking (the card anchors above the bar).
    private static func barAndCard(_ snapshot: SessionSnapshot) -> some View {
        var bar = SkyfallBarView(snapshot: snapshot)
        bar.hasCard = true
        return VStack(spacing: CardShape.gap) {
            SkyfallCardView(snapshot: snapshot)
            bar
        }
    }

    /// What the rendered view composites over: ImageRenderer has no window
    /// and no desktop, so the snapshot would otherwise float on transparency.
    private enum SnapshotBackdrop {
        /// The desktop-like gradient the overlay panels float over.
        case desktop
        /// The standard window background the onboarding window's content
        /// sits on — the real onboarding window is a standard titled window,
        /// not a panel over the desktop.
        case window
    }

    /// The content the renderer sees: the snapshot-surface flag plus the
    /// appearance the Light/Dark snapshots render in.
    @MainActor
    private static func snapshotContent(
        _ view: some View
    ) -> AnyView {
        AnyView(
            view
                .skyfallLocalization(.app)
                .environment(\.skyfallSnapshotSurface, true)
                .environment(\.colorScheme, dark ? .dark : .light)
        )
    }

    @MainActor
    private static func render(
        _ view: some View, to dir: URL, name: String,
        scale: CGFloat = 2,
        backdrop: SnapshotBackdrop = .desktop
    ) throws {
        // Semantic colors resolve against the process appearance and
        // ImageRenderer has no window, so pin the appearance around the
        // render (the environment alone does not reach NSColor bridging).
        let previousAppearance = NSApplication.shared.appearance
        NSApplication.shared.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        defer { NSApplication.shared.appearance = previousAppearance }
        let renderer = ImageRenderer(content: snapshotContent(view))
        renderer.scale = scale
        renderer.isOpaque = false
        guard let cgImage = renderer.cgImage else {
            throw SnapshotsError.renderFailed(name)
        }
        let composited: CGImage
        switch backdrop {
        case .desktop: composited = backdropComposited(under: cgImage) ?? cgImage
        case .window: composited = windowBackgroundComposited(under: cgImage) ?? cgImage
        }
        let rep = NSBitmapImageRep(cgImage: composited)
        guard let data = rep.representation(using: .png, properties: [:]) else {
            throw SnapshotsError.renderFailed(name)
        }
        let url = dir.appendingPathComponent("\(name).png")
        try data.write(to: url)
        print("wrote \(url.path) (\(composited.width)×\(composited.height))")
    }

    /// A soft desktop-like gradient (a sky)
    /// composited under the rendered view, so the translucent snapshot fills
    /// read as frosted glass over a desktop, like the running app.
    private static func backdropComposited(under image: CGImage) -> CGImage? {
        let width = image.width, height = image.height
        let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8,
            bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        let colors = [
            CGColor(colorSpace: space, components: [0.31, 0.56, 0.86, 1])!,
            CGColor(colorSpace: space, components: [0.66, 0.84, 0.96, 1])!,
            CGColor(colorSpace: space, components: [0.90, 0.95, 0.99, 1])!,
        ] as CFArray
        guard let gradient = CGGradient(colorsSpace: space, colors: colors, locations: [0, 0.55, 1]) else { return nil }
        // CG origin is bottom-left.
        context.drawLinearGradient(
            gradient,
            start: CGPoint(x: 0, y: CGFloat(height)), end: CGPoint(x: 0, y: 0),
            options: []
        )
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }

    /// The standard window background, resolved per appearance: the
    /// onboarding window's content view is transparent, so its content reads
    /// over `NSColor.windowBackgroundColor` — the snapshot fills the same
    /// color first and looks like the real standard window.
    private static func windowBackgroundComposited(under image: CGImage) -> CGImage? {
        let width = image.width, height = image.height
        let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8,
            bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)!
        // Resolve inside the drawing appearance: .cgColor outside it drops
        // back to the catalog default (white) in every appearance.
        var cgColor: CGColor = NSColor.windowBackgroundColor.cgColor
        appearance.performAsCurrentDrawingAppearance {
            cgColor = NSColor.windowBackgroundColor.cgColor
        }
        context.setFillColor(cgColor)
        context.fill(CGRect(x: 0, y: 0, width: CGFloat(width), height: CGFloat(height)))
        context.draw(image, in: CGRect(x: 0, y: 0, width: CGFloat(width), height: CGFloat(height)))
        return context.makeImage()
    }
}

enum SnapshotsError: Error {
    case renderFailed(String)
}
