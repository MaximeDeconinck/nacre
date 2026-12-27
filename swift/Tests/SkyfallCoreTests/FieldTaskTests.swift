import Foundation
import Testing
@testable import SkyfallCore

@Suite struct FieldTaskTests {
    private let mail = FrontAppInfo(name: "Safari", bundleId: "com.apple.Safari", title: "Boîte de réception (54) - Gmail")

    private func item(_ label: String, _ role: String = "AXButton", y: Double = 0) -> Element {
        Element(id: "", role: role, label: label, x: 0, y: y, width: 100, height: 26, enabled: true)
    }
    private var inbox: [Element] { [item("Demander à Gmail", "AXTextField"), item("Nouveau message"), item("Un mail de Paul", "AXLink")] }
    private var compose: [Element] {
        inbox + [
            item("Destinataires dans le champ « À »", "AXComboBox"), item("Objet", "AXTextField"), item("Corps du message", "AXTextArea"),
            item("Envoyer \u{202A}(⌘Entrée)\u{202C}"), item("Autres options d'envoi"),
        ]
    }
    /// Carries the task out on screens that answer; stops before sending.
    private func steps(_ request: String, app: FrontAppInfo, first: [Element], then: [Element], written: String = "Le texte.") throws -> [String] {
        let task = try #require(FieldTask.read(request, app: app, elements: first))
        var done: [String] = [], screen = first
        for _ in 0..<12 {
            var step = task.next(done: done, elements: screen, app: app)
            if case .write? = step { step = task.next(done: done, elements: screen, app: app, written: written) }
            switch step {
            case .click(let element)?: done.append("click \(element.label)"); screen = then
            case .type(let text, let into)?: done.append("type \"\(text)\" into \(into?.label ?? "")")
            case .press(let combo)?: done.append("press \(combo.display)")
            case .send(let action)?: return done + ["ASKS \(action.targetElement?.label ?? "return")"]
            case .done(let text)?: return done + [text]
            case .ask(let text)?: return done + ["? \(text)"]
            default: return done + ["\(String(describing: step))"]
            }
        }
        return done
    }

    @Test("A new mail is opened, its three fields are filled, and sending is asked for")
    func newMail() throws {
        let request = "Envoie à kais@exemple.com objet test et rédige un petit message de test"
        #expect(try steps(request, app: mail, first: inbox, then: compose) == [
            "click Nouveau message", "type \"kais@exemple.com\" into Destinataires dans le champ « À »", "type \"test\" into Objet",
            "type \"Le texte.\" into Corps du message", "ASKS Envoyer \u{202A}(⌘Entrée)\u{202C}",
        ])
        // The window is open already: no second one.
        #expect(try steps(request, app: mail, first: compose, then: compose).first?.hasPrefix("type \"kais") == true)
    }

    @Test("A company's Gmail, whose title does not say so, is a mail tool")
    func companyMail() throws {
        let page = FrontAppInfo(name: "Safari", bundleId: "com.apple.Safari", title: "Boîte de réception (54) - moi@exemple.fr - Messagerie Exemple SAS")
        let bare = FrontAppInfo(name: "Safari", bundleId: "com.apple.Safari", title: "moi@exemple.fr - Exemple SAS")
        for app in [page, bare] {
            #expect(try steps("envoie à kais@exemple.com objet test texte bonjour", app: app, first: inbox, then: compose).first == "click Nouveau message")
        }
    }

    @Test("Without the order to send, nothing is sent")
    func draft() throws {
        let done = try steps("Prépare un mail pour kais@exemple.com, texte à demain", app: mail, first: compose, then: compose)
        #expect(done.last == "C'est prêt. Je n'ai rien envoyé.")
        #expect(done.contains("type \"à demain\" into Corps du message"))
        #expect(try steps("envoie un mail objet test texte bonjour", app: mail, first: compose, then: compose).last?.contains("destinataire") == true)
    }

    @Test("A line goes to the person named, or nowhere")
    func conversation() throws {
        let field = item("Message", "AXTextArea", y: 700)
        func chat(_ title: String) -> FrontAppInfo { FrontAppInfo(name: "Messages", bundleId: "com.apple.MobileSMS", title: title) }
        #expect(try steps("envoie à Paul : j'arrive", app: chat("Paul"), first: [field], then: [field]) == ["type \"j'arrive\" into Message", "ASKS return"])
        #expect(try steps("envoie à Paul : j'arrive", app: chat("Julie"), first: [field], then: [field]).last?.hasPrefix("?") == true)
        let list = [item("Paul Martin", "AXStaticText"), field]
        #expect(try steps("envoie à Paul : j'arrive", app: chat("Julie"), first: list, then: list).first == "click Paul Martin")
    }

    @Test("The names on the screen part the values of a form")
    func form() throws {
        let page = FrontAppInfo(name: "Safari", bundleId: "com.apple.Safari", title: "Inscription")
        let fields = [item("Prénom *", "AXTextField"), item("Nom *", "AXTextField"), item("Numéro de client", "AXTextField"), item("Envoyer")]
        #expect(try steps("remplis nom Morel prénom Zoé numéro de client 55812", app: page, first: fields, then: fields) == [
            "type \"Morel\" into Nom *", "type \"Zoé\" into Prénom *", "type \"55812\" into Numéro de client", "C'est rempli. Je n'ai rien envoyé.",
        ])
    }

    @Test("What only sounds alike is no such task", arguments: [
        "ouvre le mail de Paul", "c'est quoi l'objet de ce mail", "clique sur nouveau message", "supprime ce mail", "ouvre Gmail", "cherche des recettes de gratin",
    ])
    func others(_ request: String) { #expect(FieldTask.read(request, app: mail, elements: inbox) == nil) }

    @Test("Only a text to send comes out of the writer's reply")
    func writing() {
        #expect(FieldTask.text(from: "Objet : test\nBonjour,\n\nÀ demain.\n\n[Votre nom]") == "Bonjour,\n\nÀ demain.")
        #expect(FieldTask.text(from: "") == nil)
    }
}
