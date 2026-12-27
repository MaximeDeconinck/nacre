import Foundation
import Testing
@testable import SkyfallCore

/// A yes that is remembered: what is learnt, known again, and never learnt.
@Suite struct HabitTests {
    private let front = FrontAppInfo(name: "Boutique", bundleId: "local.boutique")
    private func button(_ label: String, x: Double = 100) -> Element { Element(id: "b\(Int(x))", role: "AXButton", label: label, x: x, y: 100, width: 100, height: 30, enabled: true) }

    @Test("Paying, deleting, sending, emptying and what names a date are never learnt", arguments: [
        ("allez c'est parti", "Payer 84,20 €"), ("c'est bon", "Envoyer"), ("enlève ça", "Supprimer"), ("chuck all of that out", "Empty"), ("jette tout", "Vider"),
        ("prends le premier de l'après-midi", "Choisir le 13 h 12"), ("supprime le message", "Plus d’options"),
    ])
    func refused(said: String, label: String) { #expect(Habit(said: said, element: button(label), front: front) == nil) }

    @Test func secretsAreLeftAlone() {
        #expect(Habit(said: "ouvre-le", element: button("Afficher"), front: FrontAppInfo(name: "1Password", bundleId: "com.1password.1password")) == nil)
        #expect(Habit(said: "allez je le prends", element: button("Ajouter au panier"), front: front) != nil)
    }

    @Test("The same words press it, in that app only, when there is one such button")
    func known() throws {
        let habit = try #require(Habit(said: "bon allez je le prends", element: button("Ajouter au panier"), front: front))
        let screen = [button("Retour"), button("Ajouter au panier", x: 300)]
        let decision = try #require(Habits.decision("euh je le prends s'il te plaît", habits: [habit], elements: screen, frontApp: front))
        #expect(decision.element?.label == "Ajouter au panier")
        #expect(decision.habit == habit)
        #expect(!decision.needsConfirmation)
        #expect(Habits.decision("je le prends", habits: [habit], elements: screen, frontApp: FrontAppInfo(name: "Notes", bundleId: "com.apple.Notes")) == nil)
        #expect(Habits.decision("je le prends", habits: [habit], elements: screen + [button("Ajouter au panier", x: 500)], frontApp: front) == nil)
        #expect(Habits.decision("je le prends pas", habits: [habit], elements: screen, frontApp: front) == nil)
    }

    @Test func anotherNumberOrRefusalIsAnotherRequest() {
        #expect(!Habit.mayBeSame("prends celui de 10 heures", "prends celui de onze heures"))
        #expect(!Habit.mayBeSame("je le prends", "je le prends pas"))
        #expect(Habit.mayBeSame("grossis un peu", "grossis la page"))
    }

    @Test func refusing() {
        for said in ["non", "Non, pas ça.", "c'est pas ça", "no, not that one", "that's wrong"] { #expect(Habits.refuses(said), "\(said)") }
        for said in ["non lus", "note ça", "no idea what this is", "annule le rendez-vous de lundi"] { #expect(!Habits.refuses(said), "\(said)") }
    }

    @Test func storeKeepsTheNewestAndForgets() throws {
        let defaults = try #require(UserDefaults(suiteName: "habits-\(UUID().uuidString)")), store = HabitStore(defaults)
        store.learn(Habit(said: "je le prends", app: "a", appName: "A", control: "Panier"))
        store.learn(Habit(said: "Je le prends !", app: "a", appName: "A", control: "Achat"))
        #expect(store.all.map(\.control) == ["Achat"])
        store.forget(store.all[0])
        #expect(store.all.isEmpty)
        defaults.set(false, forKey: HabitStore.switchKey)
        store.learn(Habit(said: "je le prends", app: "a", appName: "A", control: "Panier"))
        #expect(store.all.isEmpty)
    }
}
