import AppKit
@testable import SkyfallApp

extension PanelController {
    /// Panels for a test, on the real screen but too faint to see: the person
    /// at this Mac takes the bar at the bottom for an old copy of the app.
    /// Clicks go through what is fainter than about 5 %.
    static func unseen(alpha: CGFloat = 0.01) -> PanelController {
        let panels = PanelController()
        let all: [NSWindow] = [
            panels.barPanel, panels.cardPanel, panels.barShadow, panels.cardShadow, panels.pointerPanel,
            panels.ripplePanel, panels.fieldPanel, panels.islandPanel,
        ]
        for panel in all { panel.alphaValue = alpha }
        return panels
    }
}
