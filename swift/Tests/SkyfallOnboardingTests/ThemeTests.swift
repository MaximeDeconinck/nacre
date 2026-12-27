import AppKit
import SwiftUI
import Testing
@testable import SkyfallOnboarding

/// Text can be read on every surface it lies on, whatever is behind the panel.
struct ThemeTests {
    private func luminance(_ color: (Double, Double, Double)) -> Double {
        func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(color.0) + 0.7152 * linear(color.1) + 0.0722 * linear(color.2)
    }

    private func parts(_ color: NSColor, _ look: NSAppearance.Name) -> (Double, Double, Double) {
        var parts = (0.0, 0.0, 0.0)
        NSAppearance(named: look)!.performAsCurrentDrawingAppearance {
            let c = color.usingColorSpace(.sRGB)!
            parts = (c.redComponent, c.greenComponent, c.blueComponent)
        }
        return parts
    }

    private func contrast(_ a: (Double, Double, Double), _ b: (Double, Double, Double)) -> Double {
        let (x, y) = (luminance(a), luminance(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    @Test("Text keeps 4.5:1 on the panel over a black and a white page", arguments: [NSAppearance.Name.aqua, .darkAqua])
    func panel(look: NSAppearance.Name) {
        let surface = parts(Theme.NS.surface, look)
        for page in [0.0, 1.0] {
            func over(_ v: Double) -> Double { v * Theme.surfaceOpacity + page * (1 - Theme.surfaceOpacity) }
            let behind = (over(surface.0), over(surface.1), over(surface.2))
            for color in [Theme.NS.ink, Theme.NS.inkSoft, Theme.NS.electric, Theme.NS.error, NSColor(Theme.pinkInk)] {
                #expect(contrast(parts(color, look), behind) >= 4.5)
            }
        }
    }

    @Test("Text keeps 4.5:1 on the quiet fills and on the blue buttons", arguments: [NSAppearance.Name.aqua, .darkAqua])
    func fills(look: NSAppearance.Name) {
        for (text, fill) in [
            (Theme.ink, Theme.tray), (Theme.inkSoft, Theme.tray), (Theme.inkSoft, Theme.backdrop),
            (Theme.electric, Theme.tray), (Theme.ink, Theme.backdrop),
            (Theme.error, Theme.errorMist), (.white, Theme.electricFill),
            (.white, Color(nsColor: Theme.NS.electricPressed)),
        ] {
            #expect(contrast(parts(NSColor(text), look), parts(NSColor(fill), look)) >= 4.5, "\(text) on \(fill)")
        }
    }

    @Test("The look is kept, and follows the system by default")
    func look() {
        let defaults = UserDefaults(suiteName: "ThemeTests.look")!
        defaults.removePersistentDomain(forName: "ThemeTests.look")
        #expect(Look.saved(in: defaults) == .automatic)
        #expect(Look.automatic.appearance == nil)
        Look.dark.save(in: defaults)
        #expect(Look.saved(in: defaults) == .dark)
        defaults.removePersistentDomain(forName: "ThemeTests.look")
    }
}
