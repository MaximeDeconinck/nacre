import AppKit
import ApplicationServices
import SkyfallCore
import SkyfallSession
import SkyfallVoice

/// `--trial <file>`: goes through a list of requests in the real apps, by
/// voice or text, with the same checks and questions as for a person. One step
/// a line:
///
///     front <bundle id> [<file or address>]   bring an app to the front
///     say <16 kHz WAV>                        hold the key while it plays
///     ask <text>                              a typed request
///     field                                   ⌃Space, and leave the field open
///     read                                    log the text of the window
///     controls [<bundle id>]                  log the controls found there, or in an app left where it is
///     shot <file.png>                         save the screen, with what is drawn on it
///     idle <seconds>                          wait until nobody uses the Mac for that long
///     hold                                    press the key and say nothing
///     hand click <name>                       as a person would: move there and click
///     hand pick <entry>                       an entry of the menu that is open
///     hand type <text>                        letter by letter
///     hand key <tab, return…>
///
/// It waits for the Accessibility permission, writes to stderr, and gives up a
/// request that still waits after `patience`.
@MainActor
final class TrialRun {
    static let patience: TimeInterval = ProcessInfo.processInfo.environment["SURVOLE_PATIENCE"].flatMap(TimeInterval.init) ?? 14
    private let steps: [String]
    private let app: AppDelegate

    init(file: String, app: AppDelegate) throws {
        steps = try String(contentsOfFile: file, encoding: .utf8).split(separator: "\n").map(String.init)
            .filter { !$0.hasPrefix("#") }
        self.app = app
    }

    func run() async {
        log("waits for Accessibility")
        while !AXIsProcessTrusted() { await pause(1) }
        await pause(4)
        log("may look at the screen: \(CGPreflightScreenCaptureAccess())")
        app.trialSession?.ignoresMicrophone = true
        for (index, step) in steps.enumerated() {
            let parts = step.split(separator: " ", maxSplits: 2).map(String.init)
            log("\(index + 1)/\(steps.count) \(step)")
            switch parts[0] {
            case "front": await front(parts[1], parts.count > 2 ? parts[2] : nil)
            case "say": await say(parts.dropFirst().joined(separator: " "))
            case "ask": app.trialSession?.submitRequest(parts.dropFirst().joined(separator: " ")); await settle()
            case "yes": app.trialSession?.answerQuestion(yes: true); await settle()
            #if DEBUG
            // The click a person makes on "Confirmer": never in what is installed.
            case "agree":
                app.trialSession?.agreeInTrial(); await settle()
            #endif
            case "field": app.typeOverAnything(); await pause(1)
            case "read": log("text: " + frontWindowText().replacingOccurrences(of: "\n", with: " ⏎ "))
            case "controls":
                let named = parts.count > 1 ? NSRunningApplication.runningApplications(withBundleIdentifier: parts[1]).first : nil
                let pid = (named ?? NSWorkspace.shared.frontmostApplication)?.processIdentifier ?? 0
                for item in (try? liveTree(frontPid: pid).elements) ?? [] {
                    log("control: \(item.role) | \(item.label) | \(Int(item.x)) \(Int(item.y)) \(Int(item.width)) \(Int(item.height)) | \(item.enabled)")
                }
            case "shot":
                let shot = Process()
                (shot.executableURL, shot.arguments) = (URL(fileURLWithPath: "/usr/sbin/screencapture"), ["-x", parts.dropFirst().joined(separator: " ")])
                try? shot.run()
                await pause(1)
            case "idle": await idle(Double(parts.dropFirst().first ?? "") ?? 10)
            case "hand": await hand(parts[1], parts.count > 2 ? parts[2] : "")
            case "hold": app.holdToTalk(true); await pause(0.5); app.holdToTalk(false); await pause(1)
            default: log("unknown step")
            }
        }
        app.trialSession?.ignoresMicrophone = false
        log("finished")
    }

    private func front(_ id: String, _ item: String?) async {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return log("no app \(id)") }
        let configuration = NSWorkspace.OpenConfiguration()
        if let item {
            let page = item.hasPrefix("/") ? URL(fileURLWithPath: item) : URL(string: item)!
            _ = try? await NSWorkspace.shared.open([page], withApplicationAt: url, configuration: configuration)
        } else {
            _ = try? await NSWorkspace.shared.openApplication(at: url, configuration: configuration)
        }
        await pause(item == nil ? 1.5 : 4)
    }

    /// Events without the mark of Nacre's own, so that they count as a person's.
    private func hand(_ what: String, _ words: String) async {
        let source = CGEventSource(stateID: .hidSystemState), pid = NSWorkspace.shared.frontmostApplication?.processIdentifier ?? 0
        func click(_ point: CGPoint) async {
            let from = CGEvent(source: nil)?.location ?? point
            for step in 1...24 {
                let t = Double(step) / 24, eased = t * t * (3 - 2 * t)
                CGEvent(mouseEventSource: source, mouseType: .mouseMoved, mouseCursorPosition: CGPoint(x: from.x + (point.x - from.x) * eased, y: from.y + (point.y - from.y) * eased), mouseButton: .left)?.post(tap: .cghidEventTap)
                await pause(0.014)
            }
            await pause(0.12)
            CGEvent(mouseEventSource: source, mouseType: .leftMouseDown, mouseCursorPosition: point, mouseButton: .left)?.post(tap: .cghidEventTap)
            await pause(0.09)
            CGEvent(mouseEventSource: source, mouseType: .leftMouseUp, mouseCursorPosition: point, mouseButton: .left)?.post(tap: .cghidEventTap)
            await pause(0.45)
        }
        switch what {
        case "click":
            func named() -> Element? { (try? liveTree(frontPid: pid).elements)?.first { $0.label == words && $0.enabled && !["AXStaticText", "AXHeading"].contains($0.role) } }
            guard var item = named() else { return log("no \(words) here") }
            // Under the edge of the window: the wheel, as a person would.
            if let window = (try? liveTree(frontPid: pid).elements)?.first(where: { $0.role == "AXWindow" }) {
                let low = window.y + window.height - 60
                for _ in 0..<40 where item.y + item.height > low {
                    CGEvent(mouseEventSource: source, mouseType: .mouseMoved, mouseCursorPosition: CGPoint(x: window.x + window.width / 2, y: window.y + window.height * 0.6), mouseButton: .left)?.post(tap: .cghidEventTap)
                    for _ in 0..<6 {
                        CGEvent(scrollWheelEvent2Source: source, units: .pixel, wheelCount: 1, wheel1: -20, wheel2: 0, wheel3: 0)?.post(tap: .cghidEventTap)
                        await pause(0.016)
                    }
                    await pause(0.05)
                    guard let now = named() else { return log("no \(words) here") }
                    item = now
                }
                await pause(0.3)
                item = named() ?? item
                guard item.y + item.height <= low + 40 else { return log("no \(words) in sight") }
            }
            await click(CGPoint(x: item.x + min(item.width / 2, 60), y: item.y + item.height / 2))
        case "words":
            guard let item = shownTexts(pid: pid).first(where: { $0.label == words }) else { return log("no words \(words)") }
            await click(CGPoint(x: item.x + 20, y: item.y + item.height / 2))
        case "option":
            guard let item = (try? liveTree(frontPid: pid).elements)?.last(where: { $0.role == "AXStaticText" && $0.label == words }) else { return log("no option \(words)") }
            await click(CGPoint(x: item.x + 40, y: item.y + item.height / 2))
        case "pick":
            guard let item = (try? liveTree(frontPid: pid).elements)?.first(where: { $0.role == "AXMenuItem" && $0.menu == nil && $0.label == words }) else { return log("no entry \(words)") }
            await click(CGPoint(x: item.x + 40, y: item.y + item.height / 2))
        case "type":
            for letter in words {
                for isDown in [true, false] {
                    let event = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: isDown)
                    event?.flags = []
                    event?.keyboardSetUnicodeString(stringLength: String(letter).utf16.count, unicodeString: Array(String(letter).utf16))
                    event?.post(tap: .cghidEventTap)
                }
                await pause(0.055)
            }
            await pause(0.2)
        case "key":
            guard let combo = KeyCombo(machine: words), let code = KeyCodes.keyCode(for: combo.key) else { return log("no key \(words)") }
            for isDown in [true, false] {
                let event = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: isDown)
                event?.flags = combo.modifiers.reduce(into: CGEventFlags()) { $0.insert(["command": .maskCommand, "shift": .maskShift, "option": .maskAlternate, "control": .maskControl][$1] ?? []) }
                event?.post(tap: .cghidEventTap)
            }
            await pause(0.3)
        default: log("unknown hand")
        }
    }

    private func say(_ path: String) async {
        guard let samples = try? WavFile.readMono16k(URL(fileURLWithPath: path)).samples else { return log("no sound \(path)") }
        // When the Mac first changes, counted from the last word.
        let sound = Double((samples.lastIndex { abs($0) > 0.01 } ?? samples.count) + 1) / 16_000, before = now(), began = Date()
        let watch = Task { @MainActor in
            while !Task.isCancelled, Date().timeIntervalSince(began) < sound + 12 {
                if now() != before { return log(String(format: "first change %+.1f s from the last word", Date().timeIntervalSince(began) - sound)) }
                await pause(0.05)
            }
        }
        defer { watch.cancel() }
        app.holdToTalk(true)
        for start in stride(from: 0, to: samples.count, by: 1600) {
            app.trialSession?.injectAudio(samples: Array(samples[start..<min(start + 1600, samples.count)]))
            await pause(0.1)
        }
        // A finger does not leave the key on the last sound.
        for _ in 0..<5 {
            app.trialSession?.injectAudio(samples: [Float](repeating: 0, count: 1600))
            await pause(0.1)
        }
        app.holdToTalk(false)
        // The words come a moment after the key.
        for _ in 0..<40 where app.store.snapshot.request == nil || app.store.snapshot.response != nil { await pause(0.1) }
        await settle()
    }

    /// The app in front and its title.
    private func now() -> String { (NSWorkspace.shared.frontmostApplication?.localizedName ?? "") + windowTitle() }

    private func settle() async {
        let began = Date()
        await pause(0.3)
        while app.store.snapshot.isActive(), app.store.snapshot.response == nil {
            if let details = app.store.snapshot.confirmDetails {
                log("asks before: \(details.summary)" + (details.covers.map { ", and for \($0) more" } ?? ""))
                break
            }
            if Date().timeIntervalSince(began) > Self.patience {
                log("given up: \(app.store.snapshot.statusText ?? "")")
                app.testClickStop()
                break
            }
            await pause(0.1)
        }
        let action = app.store.snapshot.performing ?? app.store.snapshot.proposedAction
        let drawn = action.map { "\($0.kind.rawValue): \($0.question ?? $0.text ?? $0.label ?? "")" + $0.marks.map { " [\($0.shape.rawValue) \(Int($0.x)),\(Int($0.y)) \(Int($0.width))x\(Int($0.height))]" }.joined() }
        let shown = [app.store.snapshot.statusText, drawn?.replacingOccurrences(of: "\n", with: " ⏎ "), app.store.snapshot.response.map { "answer: \($0)" }].compactMap { $0 }.joined(separator: " | ")
        log(String(format: "%.1f s, in front: %@, says: %@", Date().timeIntervalSince(began),
            NSWorkspace.shared.frontmostApplication?.localizedName ?? "?", shown))
        await pause(2.5)
        log("window: \(NSWorkspace.shared.frontmostApplication?.localizedName ?? "?") | \(windowTitle())")
    }

    /// The front window's title: what a request really did, whatever Nacre says.
    private func windowTitle() -> String {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return "" }
        var window: CFTypeRef?, title: CFTypeRef?
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 1)
        guard AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &window) == .success, let window,
            AXUIElementCopyAttributeValue(window as! AXUIElement, kAXTitleAttribute as CFString, &title) == .success else { return "" }
        return title as? String ?? ""
    }

    private func idle(_ seconds: Double) async {
        let any = CGEventType(rawValue: ~0)!
        while CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: any) < seconds { await pause(0.5) }
    }

    private func pause(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }

    private func log(_ text: String) { FileHandle.standardError.write(Data("[trial] \(text)\n".utf8)) }
}
