import Foundation
import Testing

@testable import SkyfallCore

@Suite struct RecallTests {
    private static let calendar = Calendar.current
    /// 24 December 2026, 15:30.
    private static let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 24, hour: 15, minute: 30))!

    private static func ago(_ minutes: Double) -> Date { now.addingTimeInterval(-minutes * 60) }

    private static let steps = [
        PastStep(time: ago(60 * 20), request: "Ouvre Mail", action: "open \"Mail\"", target: "Mail", app: "Safari", result: "done"),
        PastStep(time: ago(50), request: "Ouvre le calendrier", action: "open \"Calendar\"", target: "Calendar", app: "Safari", result: "done"),
        PastStep(time: ago(40), request: "Cherche la météo à Lyon", action: "press \"⌘L\"", target: "⌘L", app: "Safari", result: "done"),
        PastStep(time: ago(40), request: "Cherche la météo à Lyon", action: "type \"https\"", target: "https://www.google.com/search?q=m%C3%A9t%C3%A9o%20Lyon", app: "Safari", result: "done"),
        PastStep(time: ago(40), request: "Cherche la météo à Lyon", action: "press \"↩\"", target: "↩", app: "Safari", result: "done"),
        PastStep(time: ago(30), request: "J'ai fait quoi ce matin ?", action: "answer", target: "Rien.", app: "Safari", result: "done"),
        PastStep(time: ago(20), request: "Il ferme quand, ce musée ?", action: "answer", target: "À 18 h.", app: "Safari", result: "done"),
        PastStep(time: ago(5), request: "Ouvre Slack", action: "open \"Slack\"", target: "Slack", app: "Safari", result: "done"),
    ]

    private func kind(_ task: String) -> Recall.Kind? { Recall.question(task, now: Self.now)?.kind }
    private func reply(_ task: String) throws -> String { Recall.reply(to: try #require(Recall.question(task, now: Self.now)), from: Self.steps, now: Self.now).text }

    @Test(arguments: [
        "J'ai fait quoi cette dernière heure ?", "j'ai fait quoi", "Qu'est-ce que j'ai fait aujourd'hui ?", "Résume ma journée", "Fais-moi un récap de la dernière heure",
        "Qu'est-ce qu'on a fait ensemble hier soir ?", "T'as fait quoi pour moi aujourd'hui ?", "Je faisais quoi tout à l'heure ?", "On en était où ?",
        "J'ai bossé sur quoi ce soir ?", "Nacre, qu'est-ce que j'ai fait depuis 14h ?", "Qu'est-ce que je t'ai demandé hier ?",
    ])
    func asksForAnOverview(_ task: String) { #expect(kind(task) == .overview) }

    @Test(arguments: [
        "Annule ce que je viens de faire", "Qu'est-ce que j'ai de prévu demain ?", "J'ai reçu quoi comme mails ?", "Qu'est-ce qu'il a fait en 2020 ?",
        "Où est mon historique ?", "Résume cette page", "J'ai fait une erreur", "Montre-moi la dernière heure de la vidéo", "Quand est-ce que ça ferme ?",
        "Ouvre l'historique", "Ferme ce que j'ai ouvert", "Fais-moi un résumé", "Je fais quoi maintenant ?", "Que faire ce soir ?",
    ])
    func leavesTheRest(_ task: String) { #expect(kind(task) == nil) }

    @Test func readsThePeriod() throws {
        func period(_ task: String) throws -> Recall.Period { try #require(Recall.question(task, now: Self.now)).period }
        #expect(try period("J'ai fait quoi ces 30 dernières minutes ?").start == Self.ago(30))
        #expect(try period("J'ai fait quoi ces deux dernières heures ?").start == Self.ago(120))
        #expect(try period("J'ai fait quoi depuis 14h ?").start == Self.ago(90))
        #expect(try period("J'ai fait quoi hier ?").end == Self.calendar.startOfDay(for: Self.now))
        #expect(try period("J'ai fait quoi ce matin ?").name == "ce matin")
        #expect(try period("J'ai fait quoi ?").name == "aujourd’hui")
    }

    /// At one in the morning, today is the evening that ends.
    @Test func goesBackOverMidnight() throws {
        let night = try #require(Self.calendar.date(bySettingHour: 1, minute: 0, second: 0, of: Self.now))
        #expect(Recall.question("J'ai fait quoi aujourd'hui ?", now: night)?.period.start == night.addingTimeInterval(-86_400))
    }

    @Test func answersWithoutAModel() throws {
        #expect(try reply("C'était quoi ma dernière demande ?") == "À 15 h 25, tu m’as demandé « Ouvre Slack ». J’ai ouvert Slack.")
        #expect(try reply("C'est quoi le dernier truc que j'ai cherché ?") == "À 14 h 50, tu as cherché « météo Lyon » sur Google.")
        #expect(try reply("Quand est-ce que j'ai ouvert Mail ?") == "La dernière fois, c’était hier à 19 h 30 : « Ouvre Mail ».")
        #expect(try reply("Qu'est-ce que j'ai cherché aujourd'hui ?") == "Aujourd’hui, tu as cherché « météo Lyon » sur Google.")
        #expect(try reply("J'ai fait quoi ces 10 dernières minutes ?") == "Ces 10 dernières minutes, tu as ouvert Slack.")
        #expect(try reply("J'ai fait quoi ces 2 dernières minutes ?").hasPrefix("Rien avec moi ces 2 dernières minutes. La dernière demande date de 15 h 25"))
    }

    /// A question about the history is not a part of it.
    @Test func overviewCountsRequestsOnce() throws {
        let question = try #require(Recall.question("J'ai fait quoi cette dernière heure ?", now: Self.now))
        let reply = Recall.reply(to: question, from: Self.steps, now: Self.now)
        #expect(reply.text.hasPrefix("Cette dernière heure, tu m’as fait 4 demandes."))
        #expect(reply.facts?.contains("Apps ouvertes : Slack, Calendrier") == true || reply.facts?.contains("Apps ouvertes : Calendrier, Slack") == true)
        #expect(Recall.reply(to: question, from: []).text.contains("vide"))
        #expect(Recall.reply(to: question, from: [], saves: false).text.contains("désactivé"))
    }

    @Test func keepsOnlyWhatTheFactsHold() {
        let facts = "Recherches : « météo Lyon » sur Google (2 fois)\nApps ouvertes : Slack"
        #expect(Recall.kept("Tu as cherché la météo Lyon sur Google et ouvert Slack. En résumé, tu as préparé un voyage.", facts: facts) == "Tu as cherché la météo Lyon sur Google et ouvert Slack.")
        #expect(Recall.kept("Tu as ouvert Slack et écrit un message à Paul dans la foulée.", facts: facts) == nil)
        #expect(Recall.kept("Tu as cherché la météo Lyon 14 fois sur Google aujourd'hui.", facts: facts) == nil)
    }
}
