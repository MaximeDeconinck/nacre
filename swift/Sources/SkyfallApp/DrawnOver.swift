import AppKit
import ApplicationServices

/// What was drawn belongs to the page it was drawn over: once another page,
/// another window or another app is there, or the window has moved, the circle
/// is around nothing.
@MainActor
final class DrawnOver {
    private var request: AnyHashable?
    private var watch: Task<Void, Never>?
    /// The request whose drawings are over.
    private(set) var gone: AnyHashable?

    /// `request` is drawn on the screen now; nil when nothing is.
    func shows(_ request: AnyHashable?, onGone: @escaping @MainActor () -> Void) {
        guard request != self.request else { return }
        watch?.cancel()
        self.request = request
        guard let request, request != gone else { return }
        watch = Task { [weak self] in
            let first = await Self.place()
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(350))
                guard !Task.isCancelled else { return }
                let now = await Self.place()
                // An app that does not answer has not changed page.
                guard let first, let now, now != first else { continue }
                self?.gone = request
                return onGone()
            }
        }
    }

    /// The app in front, its window, where it is and what it is called.
    nonisolated static func place() async -> String? {
        guard let pid = await MainActor.run(body: { NSWorkspace.shared.frontmostApplication?.processIdentifier }), pid != ProcessInfo.processInfo.processIdentifier else { return nil }
        return await Task.detached {
            func read(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
                var value: CFTypeRef?
                return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
            }
            let app = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(app, 0.3)
            guard let window = read(app, kAXFocusedWindowAttribute), CFGetTypeID(window) == AXUIElementGetTypeID() else { return nil }
            var corner = CGPoint.zero
            if let value = read(window as! AXUIElement, kAXPositionAttribute), CFGetTypeID(value) == AXValueGetTypeID() { AXValueGetValue(value as! AXValue, .cgPoint, &corner) }
            guard let title = read(window as! AXUIElement, kAXTitleAttribute) as? String else { return nil }
            return "\(pid) \(Int(corner.x)),\(Int(corner.y)) \(title)"
        }.value
    }
}
