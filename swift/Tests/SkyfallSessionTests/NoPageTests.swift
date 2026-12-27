import SkyfallCore
import Testing

@testable import SkyfallSession

@Suite struct NoPageTests {
    private func button(_ label: String, _ enabled: Bool) -> Element {
        Element(id: label, role: "AXButton", label: label, x: 160, y: 42, width: 36, height: 36, enabled: enabled)
    }

    @Test func aGreyBackButtonMeansNoPage() {
        #expect(noPage(for: "⌘[", in: [button("Revenir", false), button("Poursuivre", true)]) != nil)
        #expect(noPage(for: "⌘[", in: [button("Revenir", true), button("Poursuivre", false)]) == nil)
        #expect(noPage(for: "⌘]", in: [button("Revenir", true), button("Poursuivre", false)]) != nil)
        #expect(noPage(for: "⌘[", in: []) == nil)
    }
}
