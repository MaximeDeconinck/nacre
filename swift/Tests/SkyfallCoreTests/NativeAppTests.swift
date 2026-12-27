import Foundation
import Testing
@testable import SkyfallCore

@Suite struct NativeAppTests {
    private func command(_ path: String, enabled: Bool = true) -> Element {
        var parts = path.components(separatedBy: " › ")
        var element = Element(id: "?", role: "AXMenuItem", label: parts.removeLast(), x: 0, y: 0, width: 10, height: 10, enabled: enabled)
        element.menu = parts
        return element
    }

    @Test("Quitting, hiding, services and help are not guessed") func offered() {
        let all = ["Notes › Quitter Notes", "Notes › Masquer Notes", "Notes › Réglages…", "Notes › Services › Activity Monitor", "Fichier › Nouvelle note", "Aide › Aide Notes", "Compte › paul@exemple.fr"].map { command($0) }
        #expect(MenuChoice.offered(all + [command("Fichier › Épingler", enabled: false)], for: "épingle ça").map(\.shownName) == ["Fichier › Nouvelle note"])
        #expect(MenuChoice.offered(all, for: "je veux changer les réglages").contains { $0.label == "Réglages…" })
        #expect(MenuChoice.offered(all, for: "ouvre l'aide").contains { $0.label == "Aide Notes" })
    }

    @Test("Every native app opens under the name the Finder shows", arguments: [
        ("ouvre le moniteur d'activité", "com.apple.ActivityMonitor"), ("lance l'éditeur de script", "com.apple.ScriptEditor2"), ("ouvre Configuration audio et MIDI", "com.apple.audio.AudioMIDISetup"),
        ("ouvre le partage d'écran", "com.apple.ScreenSharing"), ("ouvre Colorimètre numérique", "com.apple.DigitalColorMeter"), ("ouvre les échecs", "com.apple.Chess"),
    ])
    func opens(_ request: String, _ bundleId: String) {
        guard case .openList(let names)? = French.parse(request) else { return #expect(Bool(false), "\(String(describing: French.parse(request)))") }
        #expect(names.compactMap { AppIndex.shared.resolve($0).singleApp?.bundleId } == [bundleId])
    }

    @Test("One yes covers the ordinary apps, never the sensitive ones") func consent() {
        let ids = Set(NativeApps.offered().map(\.bundleId))
        #expect(ids.isSuperset(of: ["com.apple.Maps", "com.apple.iCal", "com.apple.Notes", "com.apple.weather"]))
        #expect(ids.isDisjoint(with: ["com.apple.Passwords", "com.apple.Terminal", "com.apple.DiskUtility", "com.apple.systempreferences", "com.apple.shortcuts"]))
        #expect(!ids.contains { !$0.hasPrefix("com.apple.") })
    }

    @Test("A choice of app is forgotten as people say it", arguments: ["oublie que j'utilise Google Maps pour les itinéraires", "n'utilise plus Google Maps", "arrête d'utiliser Google Maps pour les itinéraires"])
    func forgotten(_ said: String) throws {
        var orders = StandingOrders(["Utilise Google Maps pour les itinéraires", "Signe toujours Max"])
        _ = orders.apply(try #require(StandingOrders.read(said)))
        #expect(orders.all == ["Signe toujours Max"])
    }
}
