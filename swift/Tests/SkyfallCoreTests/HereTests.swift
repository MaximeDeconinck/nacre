import Foundation
import Testing
@testable import SkyfallCore

/// Requests that name neither the button nor the field.
@Suite struct HereTests {
    private func element(_ role: String, _ label: String, y: Double) -> Element {
        Element(id: label, role: role, label: label, x: 40, y: y, width: 150, height: 40, enabled: true)
    }
    private func first(_ task: String, _ elements: [Element], app: String, bundle: String) -> [PlannedAction] {
        Everyday.instant(task, elements: elements, front: FrontAppInfo(name: app, bundleId: bundle))?.steps ?? []
    }

    @Test("Forwarding is a button of the message, whoever it is for")
    func forwards() {
        let mail = [element("AXButton", "Répondre", y: 60), element("AXButton", "Transférer", y: 120)]
        for task in ["fais suivre à Marco", "transfère à Marco", "transfère ce mail à Marco", "fais-le suivre"] {
            guard case .click(let element, _, _)? = first(task, mail, app: "Mail", bundle: "com.apple.mail").first else { Issue.record("\(task)"); continue }
            #expect(element.label == "Transférer")
        }
        #expect(first("transfère 200 euros", mail, app: "Mail", bundle: "com.apple.mail").isEmpty)
    }

    @Test("A value said with the name of its field goes there")
    func values() {
        let form = [element("AXTextField", "Nom", y: 60), element("AXTextField", "Code postal", y: 120), element("AXButton", "Continuer", y: 180)]
        for (task, field, text) in [("mon code postal c'est 69003", "Code postal", "69003"), ("mon nom c'est Durand", "Nom", "Durand")] {
            guard case .type(let typed, let into)? = first(task, form, app: "Safari", bundle: "com.apple.Safari").first else { Issue.record("\(task)"); continue }
            #expect(typed == text && into?.label == field)
        }
        #expect(first("le prix c'est combien", form, app: "Safari", bundle: "com.apple.Safari").isEmpty)
    }

    @Test("The rest of a page is further down, unless it has a link to it")
    func rest() {
        let page = [element("AXTextField", "Adresse et recherche", y: 60), element("AXButton", "Page suivante", y: 60)]
        guard case .scroll(.down, _, _)? = first("montre-moi la suite de la recette", page, app: "Safari", bundle: "com.apple.Safari").first else {
            Issue.record("no scroll")
            return
        }
        #expect(first("la suite", page + [element("AXLink", "Lire la suite", y: 400)], app: "Safari", bundle: "com.apple.Safari").isEmpty)
    }

    @Test("The next field, a new folder here and the ends of a page are keys")
    func keys() {
        let safari = ("Safari", "com.apple.Safari"), finder = ("Finder", "com.apple.finder"), music = ("Musique", "com.apple.Music")
        for (task, app, keys) in [
            ("passe au champ suivant", safari, "tab"), ("va à la case d'avant", safari, "shift+tab"), ("passe à la case d'après", safari, "tab"), ("fais-moi un nouveau dossier ici", finder, "cmd+shift+n"),
            ("reviens au tout début de l'article", safari, "cmd+up"), ("va à la fin de la page", safari, "cmd+down"),
        ] {
            guard case .press(let combo)? = first(task, [], app: app.0, bundle: app.1).first else { Issue.record("\(task)"); continue }
            #expect(combo == KeyCombo(machine: keys), "\(task)")
        }
        #expect(first("reviens au début", [], app: music.0, bundle: music.1).isEmpty)
    }

    @Test("A reminder that is done has its own box, not the list of those done")
    func done() {
        let list = [element("AXButton", "Terminés", y: 20), element("AXCheckBox", "Descendre le verre", y: 60), element("AXCheckBox", "Appeler le dentiste", y: 90)]
        guard case .click(let box, _, _)? = first("le verre, c'est fait", list, app: "Rappels", bundle: "com.apple.reminders").first else { Issue.record("no box"); return }
        #expect(box.label == "Descendre le verre")
        #expect(first("le ménage, c'est fait", list, app: "Rappels", bundle: "com.apple.reminders").isEmpty)
    }

    @Test("The history answers only what names what one did")
    func past() {
        for task in ["qu'est-ce que j'ai fait hier", "rappelle-moi ma journée", "j'ai cherché quoi ce matin"] { #expect(SmallTalk.isAboutThePast(task), "\(task)") }
        for task in ["fais voir ce que j'ai déjà coché", "oups, défais ce que je viens de faire", "retrouve la note où je parlais du garagiste"] { #expect(!SmallTalk.isAboutThePast(task), "\(task)") }
    }
}
