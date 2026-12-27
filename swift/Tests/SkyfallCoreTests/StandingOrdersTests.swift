import Foundation
import Testing
@testable import SkyfallCore

@Suite struct StandingOrdersTests {
    @Test("What is a standing order and what is not", arguments: [
        ("signe toujours Max", StandingOrders.Change.add("Signe toujours Max")),
        ("À partir de maintenant, vouvoie mes clients", .add("Vouvoie mes clients")),
        ("ne mets jamais d'emoji", .add("Ne mets jamais d'emoji")),
        ("désormais réponds en anglais", .add("Réponds en anglais")),
        ("quelles sont mes consignes ?", .list),
        ("oublie toutes mes consignes", .remove("")),
        ("oublie la consigne sur la signature", .remove("signature")),
        ("arrête de signer Max", .remove("sign")),
        ("mets toujours le volume à fond", .unsupported),
    ])
    func reads(_ said: String, _ change: StandingOrders.Change) { #expect(StandingOrders.read(said) == change) }

    @Test("Ordinary requests are none", arguments: [
        "envoie un mail au plombier, mon évier fuit toujours", "écris un mail à Paul et signe Max", "ouvre Safari", "est-ce que tu signes toujours mes mails",
        "réponds que je suis toujours d'accord", "mets une alarme", "oublie ça", "supprime les consignes de sécurité.pdf",
    ])
    func ordinary(_ said: String) {
        let read = StandingOrders.read(said)
        if case .remove(let about)? = read { #expect(StandingOrders(["Signe toujours Max"]).all == { var o = StandingOrders(["Signe toujours Max"]); _ = o.apply(.remove(about)); return o.all }()) } else { #expect(read == nil) }
    }

    @Test("The newest order on a subject holds, and one can be taken back")
    func changes() {
        var orders = StandingOrders()
        _ = orders.apply(.add("Signe toujours Max"))
        _ = orders.apply(.add("Ne mets jamais d'emoji"))
        _ = orders.apply(.add("Signe toujours Maxime D."))
        #expect(orders.all == ["Ne mets jamais d'emoji", "Signe toujours Maxime D."])
        #expect(orders.signature == "Maxime D.")
        _ = orders.apply(.remove("signature"))
        #expect(orders.all == ["Ne mets jamais d'emoji"])
    }

    @Test("Mails are signed once, messages are not, and the writer hears the rest")
    func writes() throws {
        let orders = StandingOrders(["Signe toujours Max", "Tutoie toujours", "Ne mets jamais d'emoji"])
        #expect(orders.signed("Bonjour,\n\nÀ lundi", kind: .mail) == "Bonjour,\n\nÀ lundi\n\nMax")
        #expect(orders.signed("À lundi\n\nMax", kind: .mail) == "À lundi\n\nMax")
        #expect(orders.signed("À lundi", kind: .chat) == "À lundi")
        var task = FieldTask(kind: .mail)
        task.orders = orders
        #expect(task.writingPrompt.contains("Tutoie") && !task.writingPrompt.contains("Vouvoie") && task.writingPrompt.contains("emoji") && !task.writingPrompt.contains("Max"))
    }

    @Test("They are kept between two launches")
    func kept() throws {
        let name = "survole-orders-tests", defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        #expect(StandingOrderStore(defaults).apply(.add("Signe toujours Max")) == "C'est retenu : Signe toujours Max.")
        #expect(StandingOrderStore(defaults).orders.signature == "Max")
        #expect(GesturePace.saved(in: defaults) == .balanced)
    }
}
