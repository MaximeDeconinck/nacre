import Foundation
import Testing
@testable import SkyfallCore
@testable import SkyfallSession

@Suite struct FieldTaskLoopTests {
    @Test("A mail is filled in by the live loop, and waits for a yes before it goes out")
    func mail() async throws {
        let elements = [
            Element(id: "1", role: "AXTextField", label: "À", x: 100, y: 100, width: 80, height: 20, enabled: true),
            Element(id: "2", role: "AXTextField", label: "Objet", x: 100, y: 140, width: 80, height: 20, enabled: true),
            Element(id: "3", role: "AXTextArea", label: "Message", x: 100, y: 180, width: 80, height: 200, enabled: true),
            Element(id: "4", role: "AXButton", label: "Envoyer", x: 100, y: 400, width: 80, height: 20, enabled: true),
        ]
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("skyfall-fields-\(UUID().uuidString).txt")
        try elements.map { "\($0.role)|\($0.label)|\($0.x)|\($0.y)|\($0.width)|\($0.height)" }
            .joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
        let harness = LiveHarness(tree: url, elements: elements, appName: "Mail", model: FakeModel())
        harness.driver.frontAppOverride = FrontAppInfo(name: "Mail", bundleId: "com.apple.mail")
        harness.driver.confirmationTimeoutMs = 400
        harness.enableLive()
        harness.driver.submitRequest("Envoie à paul@exemple.fr objet test texte à demain")
        try await harness.collector.waitUntil(timeout: 15) { $0.contains { if case .confirmRequest = $0 { true } else { false } } }
        #expect(harness.poster.events.filter { $0.hasPrefix("text ") } == ["text paul@exemple.fr", "text test", "text à demain"])
        try await harness.collector.waitUntil(timeout: 15) { $0.lastResponse() != nil }
        // Nobody said yes.
        #expect(!harness.poster.events.contains("mouseDown 140,410"))
    }

    @Test("A mail page that is still loading is waited for, and no other app is opened")
    func loading() async throws {
        let button = Element(id: "1", role: "AXButton", label: "Nouveau message", x: 100, y: 100, width: 80, height: 20, enabled: true)
        let logo = Element(id: "2", role: "AXHeading", label: "Menu principal Gmail", x: 0, y: 0, width: 80, height: 20, enabled: true)
        func text(_ elements: [Element]) -> String {
            elements.map { "\($0.role)|\($0.label)|\($0.x)|\($0.y)|\($0.width)|\($0.height)" }.joined(separator: "\n")
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("skyfall-loading-\(UUID().uuidString).txt")
        try text([logo]).write(to: url, atomically: true, encoding: .utf8)
        let harness = LiveHarness(tree: url, elements: [logo], appName: "Safari", model: FakeModel())
        harness.driver.frontAppOverride = FrontAppInfo(name: "Safari", bundleId: "com.apple.Safari", title: "moi@exemple.fr - Exemple SAS")
        harness.driver.fieldWaitMs = 4_000
        harness.enableLive()
        harness.driver.submitRequest("Envoie à paul@exemple.fr objet test texte à demain")
        try await Task.sleep(for: .milliseconds(700))
        #expect(harness.poster.events.isEmpty)
        harness.probe.setElements([logo, button])
        try text([logo, button]).write(to: url, atomically: true, encoding: .utf8)
        try await harness.collector.waitUntil(timeout: 10) { _ in harness.poster.events.contains { $0.hasPrefix("mouseDown") } }
        #expect(harness.poster.events.contains("mouseDown 140,110"))
    }
}
