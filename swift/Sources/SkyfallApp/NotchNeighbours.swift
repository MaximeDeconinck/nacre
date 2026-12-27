import AppKit
import ApplicationServices

// ---------------------------------------------------------------------------
// NotchNeighbours: how much of the menu bar is free beside the notch
//
// macOS lays menus from the left and icons from the right, up to the notch,
// and tells nobody. Accessibility knows where each of them is, so the island
// takes only what they leave.
// ---------------------------------------------------------------------------

/// What is free on each side, from the notch to the nearest menu or icon.
struct NotchRoom: Equatable, Sendable {
    var left = CGFloat.infinity
    var right = CGFloat.infinity
}

@MainActor
final class NotchNeighbours {
    private(set) var room = NotchRoom()
    var changed: () -> Void = {}

    /// The notch, from the top left corner of the first display, y down.
    private var notch: CGRect?
    private var closely = false
    /// The apps with an icon in the menu bar.
    private var owners: [pid_t] = []
    private var looked = Date.distantPast
    private var watch: Task<Void, Never>?
    private var tokens: [NSObjectProtocol] = []

    private static let every: Duration = .seconds(2)
    /// Asking every app takes longer, and icons rarely come and go.
    private static let everyApp: TimeInterval = 60

    /// Follows the menu bar until it is told `nil`: `closely` while something
    /// stands beside the notch, else only when another app comes to the front.
    func follow(_ notch: CGRect?, closely: Bool) {
        guard notch != self.notch || closely != self.closely else { return }
        (self.notch, self.closely) = (notch, closely)
        restart()
        guard tokens.isEmpty else { return }
        let center = NSWorkspace.shared.notificationCenter
        tokens = [
            NSWorkspace.didActivateApplicationNotification, NSWorkspace.didLaunchApplicationNotification,
            NSWorkspace.didTerminateApplicationNotification,
        ].map { name in
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    if name != NSWorkspace.didActivateApplicationNotification { self.looked = .distantPast }
                    self.restart()
                }
            }
        }
    }

    private func restart() {
        watch?.cancel()
        guard notch != nil else { return }
        watch = Task { [weak self] in
            // Menus are in place a moment after their app has come to the front.
            await self?.measure()
            try? await Task.sleep(for: .milliseconds(250))
            while !Task.isCancelled {
                await self?.measure()
                guard self?.closely == true else { return }
                try? await Task.sleep(for: Self.every)
            }
        }
    }

    private func measure() async {
        guard let notch, AXIsProcessTrusted() else { return }
        if Date().timeIntervalSince(looked) > Self.everyApp {
            looked = Date()
            let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy != .prohibited }.map(\.processIdentifier)
            owners = await Task.detached(priority: .utility) { apps.filter { !Self.icons(of: $0).isEmpty } }.value
        }
        let owners = owners, front = NSWorkspace.shared.menuBarOwningApplication?.processIdentifier
        let frames = await Task.detached(priority: .utility) {
            owners.flatMap(Self.icons) + (front.map(Self.menus) ?? [])
        }.value
        guard !Task.isCancelled else { return }
        let room = Self.room(beside: notch, among: frames)
        if room != self.room {
            self.room = room
            changed()
        }
    }

    /// What is under the notch itself is hidden: macOS had no place for it.
    nonisolated static func room(beside notch: CGRect, among frames: [CGRect]) -> NotchRoom {
        let shown = frames.filter { $0.width > 0 && $0.minY < notch.maxY && $0.maxY > notch.minY }
        let left = shown.filter { $0.midX < notch.minX }.map { notch.minX - $0.maxX }
        let right = shown.filter { $0.midX > notch.maxX }.map { $0.minX - notch.maxX }
        return NotchRoom(left: max(0, left.min() ?? .infinity), right: max(0, right.min() ?? .infinity))
    }

    private nonisolated static func icons(of app: pid_t) -> [CGRect] { frames(in: "AXExtrasMenuBar", of: app) }
    private nonisolated static func menus(of app: pid_t) -> [CGRect] { frames(in: "AXMenuBar", of: app) }

    private nonisolated static func frames(in bar: String, of app: pid_t) -> [CGRect] {
        let element = AXUIElementCreateApplication(app)
        // An app that hangs must not hold up the others.
        AXUIElementSetMessagingTimeout(element, 0.1)
        guard let bar = value(bar, of: element), CFGetTypeID(bar) == AXUIElementGetTypeID() else { return [] }
        let items = value("AXChildren", of: bar as! AXUIElement) as? [AXUIElement] ?? []
        return items.compactMap { item in
            guard let at = value("AXPosition", of: item), let size = value("AXSize", of: item),
                  CFGetTypeID(at) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID() else { return nil }
            var frame = CGRect.zero
            AXValueGetValue(at as! AXValue, .cgPoint, &frame.origin)
            AXValueGetValue(size as! AXValue, .cgSize, &frame.size)
            return frame
        }
    }

    private nonisolated static func value(_ name: String, of element: AXUIElement) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }
}
