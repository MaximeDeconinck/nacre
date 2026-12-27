import Testing
@testable import SkyfallCore

@Suite struct TitleTests {
    private func label(_ task: String, _ shown: [(String, String)], app: String = "com.apple.Safari") -> String? {
        let elements = shown.enumerated().map { index, item in
            Element(id: "\(index)", role: item.0, label: item.1, x: 100, y: 100 + Double(index) * 60, width: 300, height: 40, enabled: true)
        }
        guard case .click(let element, _, _)? = Everyday.instant(task, elements: elements, front: FrontAppInfo(name: "x", bundleId: app))?.steps.first else { return nil }
        return element.label
    }

    @Test func aTitleIsFoundByTheWordsThatMatter() {
        #expect(label("Lance la vidéo sur la pizza maison", [("AXLink", "Pizza maison comme en Italie"), ("AXLink", "Pain maison")]) == "Pizza maison comme en Italie")
        #expect(label("ouvre la recette de cuisine az", [("AXLink", "Recette crêpes faciles et rapides - Cuisine AZ"), ("AXLink", "Crêpes - Ricardo")]) == "Recette crêpes faciles et rapides - Cuisine AZ")
        #expect(label("Affiche la note de l'itinéraire en Islande", [("AXStaticText", "Itinéraire Islande"), ("AXStaticText", "Courses")], app: "com.apple.Notes") == "Itinéraire Islande")
        #expect(label("Choisis le message du garage", [("AXButton", "Message"), ("AXStaticText", "Garage Pélissou – Votre véhicule est prêt")], app: "com.apple.mail") == "Garage Pélissou – Votre véhicule est prêt")
        #expect(label("Ouvre l'article sur le pont", [("AXLink", "Le pont de Brévigny"), ("AXLink", "Un pont à refaire")]) == nil)
    }
}
import Foundation
@Suite struct ScreenTitleTests {
    @Test func onTheRealScreen() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../bench/french/screens/u_youtube_video.txt")
        let elements = try parseTreeFile(root)
        let plan = Everyday.instant("Lance la vidéo sur la pizza maison", elements: elements, front: FrontAppInfo(name: "Safari", bundleId: "com.apple.Safari"))
        #expect(plan != nil)
        for element in elements where element.label.contains("izza") || element.label.contains("maison") { print("DBG", element.role, element.label, element.enabled, element.menu ?? "nil", element.id) }
        guard case .click(let hit, _, _)? = plan?.steps.first else { return }
        #expect(hit.label == "Pizza maison comme en Italie")
    }
}
