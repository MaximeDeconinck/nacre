import AppKit
import ApplicationServices
import CoreAudio
import CoreWLAN
import Foundation
import SkyfallCore
import UserNotifications

/// Does what `MacControl` names. Nothing here needs a password.
@MainActor
enum MacControls {
    private static var timers: [Task<Void, Never>] = []
    private static var ends: Date?

    /// "Il reste combien ?"
    static func timeLeft() async -> String {
        if timers.isEmpty, let told = await ClockTimer.timeLeft() { return told }
        guard let left = ends?.timeIntervalSinceNow, left > 0, !timers.isEmpty else { return Tongue.say("Aucun minuteur n’est en route.", "No timer is running.") }
        let time = MacControl.duration(Int(left.rounded(.up)))
        return Tongue.say("Il reste \(time) au minuteur.", "\(time) left on the timer.")
    }

    /// Timers go to Horloge; Nacre only keeps the time when that fails.
    /// `finished` gets the words to show, then "" when they have been seen.
    static func runTimer(_ control: MacControl, finished: @escaping @Sendable (String) -> Void) async -> String? {
        switch control {
        case .timer(let seconds):
            return await ClockTimer.start(seconds) ? nil : keepTime(seconds, finished)
        case .changeTimer(let seconds):
            if timers.isEmpty { _ = await ClockTimer.stop() } else { _ = run(.stopTimers, finished: finished) }
            return await ClockTimer.start(seconds) ? nil : keepTime(seconds, finished)
        case .stopTimers where timers.isEmpty: return await ClockTimer.stop()
        default: return run(control, finished: finished)
        }
    }

    /// Said, since the person will look for it in Horloge.
    private static func keepTime(_ seconds: Int, _ finished: @escaping @Sendable (String) -> Void) -> String? {
        NSLog("Horloge did not start the timer; Nacre keeps the time")
        finished(Tongue.say("Horloge n’a pas répondu : je compte le temps moi-même.", "Clock didn’t answer, so I’m keeping the time myself."))
        return run(.timer(seconds: seconds), finished: finished)
    }

    /// Nil when done, else why not.
    static func run(_ control: MacControl, finished: @escaping @Sendable (String) -> Void) -> String? {
        switch control {
        case .dark(let on): return setDark(on)
        case .volume(let level): return setVolume(Float32(level) / 100) ? nil : Tongue.say("Je n’arrive pas à régler le volume de cette sortie audio.", "I can’t set the volume of this audio output.")
        case .wifi(let on):
            guard let wifi = CWWiFiClient.shared().interface() else { return Tongue.say("Je ne trouve pas de Wi-Fi sur ce Mac.", "I can’t find any Wi-Fi on this Mac.") }
            do { try wifi.setPower(on); return nil } catch { return Tongue.say("macOS ne me laisse pas changer le Wi-Fi.", "macOS won’t let me change the Wi-Fi.") }
        case .sleep:
            let task = Process()
            (task.executableURL, task.arguments) = (URL(fileURLWithPath: "/usr/bin/pmset"), ["sleepnow"])
            return (try? task.run()) != nil ? nil : Tongue.say("Je n’arrive pas à mettre le Mac en veille.", "I can’t put the Mac to sleep.")
        // macOS shows its own window, with a minute to change one's mind.
        case .restart: return appleMenu(["Redémarrer", "Restart"])
        case .shutDown: return appleMenu(["Éteindre", "Shut Down"])
        case .logOut: return appleMenu(["Fermer la session", "Log Out"])
        case .timer(let seconds): start(seconds, finished: finished); return nil
        case .timeLeft: return nil
        case .select, .rename, .group, .menu, .arrange, .replace, .proofread, .countWords, .tidy, .untidy, .heading, .attach, .pick, .give, .suggest, .play: return Tongue.say("Je ne sais pas faire ça ici.", "I don’t know how to do that here.")
        case .reveal(let name):
            guard let url = DeskControls.foundFile, url.lastPathComponent == name else { return Tongue.say("Je ne sais plus où est ce fichier.", "I no longer know where that file is.") }
            NSWorkspace.shared.activateFileViewerSelecting([url])
            return nil
        case .changeTimer(let seconds):
            _ = run(.stopTimers, finished: finished)
            start(seconds, finished: finished)
            return nil
        case .stopTimers:
            guard let left = ends?.timeIntervalSinceNow, left > 0 else { return Tongue.say("Aucun minuteur n’est en route.", "No timer is running.") }
            ends = nil
            timers.forEach { $0.cancel() }
            timers = []
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
            ids = []
            return nil
        }
    }

    // MARK: Timer

    private static var ids: [String] = []

    /// A notification of macOS, which also comes when Nacre is closed, and
    /// a sound for those who said no to notifications.
    private static func start(_ seconds: Int, finished: @escaping @Sendable (String) -> Void) {
        let id = "survole.timer.\(UUID().uuidString)", text = Tongue.say("C’est l’heure ! (\(MacControl.duration(seconds)))", "Time’s up! (\(MacControl.duration(seconds)))")
        ids.append(id)
        ends = Date().addingTimeInterval(Double(seconds))
        if Bundle.main.bundleIdentifier != nil {
            let center = UNUserNotificationCenter.current(), content = UNMutableNotificationContent()
            (content.title, content.body, content.sound) = (Tongue.say("Minuteur", "Timer"), text, .default)
            let request = UNNotificationRequest(identifier: id, content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: Double(seconds), repeats: false))
            center.requestAuthorization(options: [.alert, .sound]) { _, _ in UNUserNotificationCenter.current().add(request) }
        }
        timers.append(Task { @MainActor in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            finished(text)
            for _ in 0..<4 where !Task.isCancelled {
                NSSound(named: "Glass")?.play()
                try? await Task.sleep(for: .milliseconds(900))
            }
            try? await Task.sleep(for: .seconds(6))
            ids.removeAll { $0 == id }
            if ids.isEmpty { (timers, ends) = ([], nil) }
            finished("")
        })
    }

    // MARK: Appearance, volume, Apple menu

    /// The switch of System Settings. Private, so its absence is said.
    private static func setDark(_ on: Bool?) -> String? {
        let isDark = UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark"
        guard let library = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY), let symbol = dlsym(library, "SLSSetAppearanceThemeLegacy") else {
            return Tongue.say("Je n’arrive pas à changer l’apparence sur cette version de macOS.", "I can’t change the appearance on this version of macOS.")
        }
        unsafeBitCast(symbol, to: (@convention(c) (Bool) -> Void).self)(on ?? !isDark)
        return nil
    }

    private static func setVolume(_ level: Float32) -> Bool {
        var device = AudioDeviceID(0), size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var output = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &output, 0, nil, &size, &device) == noErr else { return false }
        // 'vmvc': the one volume of all the channels, as the menu bar sets it.
        var main = AudioObjectPropertyAddress(mSelector: 0x766D_7663, mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
        var wanted = level
        guard AudioObjectSetPropertyData(device, &main, 0, nil, UInt32(MemoryLayout<Float32>.size), &wanted) == noErr else { return false }
        var mute = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyMute, mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain), off = UInt32(level == 0 ? 1 : 0)
        AudioObjectSetPropertyData(device, &mute, 0, nil, UInt32(MemoryLayout<UInt32>.size), &off)
        return true
    }

    private static func appleMenu(_ names: [String]) -> String? {
        func children(_ element: AXUIElement) -> [AXUIElement] {
            var value: CFTypeRef?
            AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &value)
            return value as? [AXUIElement] ?? []
        }
        func title(_ element: AXUIElement) -> String {
            var value: CFTypeRef?
            AXUIElementCopyAttributeValue(element, kAXTitleAttribute as CFString, &value)
            return value as? String ?? ""
        }
        guard let app = NSWorkspace.shared.frontmostApplication else { return Tongue.say("Je ne trouve pas le menu Pomme.", "I can’t find the Apple menu.") }
        var bar: CFTypeRef?
        AXUIElementCopyAttributeValue(AXUIElementCreateApplication(app.processIdentifier), kAXMenuBarAttribute as CFString, &bar)
        guard let bar, CFGetTypeID(bar) == AXUIElementGetTypeID(), let apple = children(bar as! AXUIElement).first, let menu = children(apple).first else { return Tongue.say("Je ne trouve pas le menu Pomme.", "I can’t find the Apple menu.") }
        // "Redémarrer…" asks; the one without dots, on ⌥, does not.
        guard let item = children(menu).first(where: { item in title(item).hasSuffix("…") && names.contains { title(item).hasPrefix($0) } }),
            AXUIElementPerformAction(item, kAXPressAction as CFString) == .success else { return Tongue.say("Je ne trouve pas cette commande dans le menu Pomme.", "I can’t find that command in the Apple menu.") }
        return nil
    }
}
