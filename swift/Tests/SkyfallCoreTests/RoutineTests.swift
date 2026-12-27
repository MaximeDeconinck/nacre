import Foundation
import Testing
@testable import SkyfallCore

/// "Le 1er du mois, range mes factures": what comes back, and when.
@Suite struct RoutineTests {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
        return calendar
    }()
    private func at(_ text: String) -> Date {
        let parts = text.split { "- :".contains($0) }.compactMap { Int($0) }
        return Self.calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: parts[3], minute: parts[4]))!
    }
    private func read(_ said: String, _ tongue: Tongue = .french) -> Routine? {
        Tongue.$fixed.withValue(tongue) {
            if case .add(let routine)? = Routine.read(said, now: at("2026-12-26 10:00"), calendar: Self.calendar) { routine } else { nil }
        }
    }

    @Test("The moment is taken out, the request is kept as it was said", arguments: [
        ("le 1er du mois, range mes factures et fais le tableau", "monthly 1 09:00", "range mes factures et fais le tableau"),
        ("range mes téléchargements tous les vendredis à dix-huit heures trente", "weekly fri 18:30", "range mes téléchargements"),
        ("archive les newsletters tous les soirs à vingt et une heures", "daily 21:00", "archive les newsletters"),
        ("je voudrais que chaque mercredi à 14 h 15 tu ouvres le site du ciné", "weekly wed 14:15", "tu ouvres le site du ciné"),
        ("le premier lundi du mois, fais-moi le total des factures", "monthly first-mon 09:00", "fais-moi le total des factures"),
        ("vide la corbeille à la fin du mois", "monthly last 09:00", "vide la corbeille"),
    ])
    func french(said: String, code: String, what: String) {
        let routine = read(said)
        #expect(routine?.code == code)
        #expect(routine?.what == what)
        #expect(routine?.asks == true)
    }

    @Test(arguments: [
        ("on the first of the month, sort my bills and make the table", "monthly 1 09:00", "sort my bills and make the table"),
        ("every day at 5, close all the windows", "daily 17:00", "close all the windows"),
        ("every day around lunchtime, play the news podcast", "daily 12:00", "play the news podcast"),
    ])
    func english(said: String, code: String, what: String) {
        #expect(read(said, .english)?.code == code)
        #expect(read(said, .english)?.what == what)
    }

    @Test("Reminders, appointments, questions and texts are not routines", arguments: [
        "rappelle-moi tous les lundis de sortir les poubelles", "réveille-moi tous les jours à 7 h", "mets un rendez-vous tous les mardis à 10 h avec le kiné",
        "c'est ouvert tous les dimanches ?", "écris à Zoé que je viens tous les mardis", "lundi, range mes fichiers", "le lundi 12 mai, ouvre le dossier", "fais le total du mois",
    ])
    func others(said: String) { #expect(Tongue.$fixed.withValue(.french) { Routine.read(said) } == nil) }

    @Test func withoutAsking() {
        let routine = read("coupe les notifications tous les soirs à 8 h sans me demander")
        #expect(routine?.asks == false)
        #expect(routine?.what == "coupe les notifications")
        #expect(Tongue.$fixed.withValue(.french) { Routine.read("un lundi sur deux, range mes fichiers") } == .unsupported)
        #expect(Tongue.$fixed.withValue(.english) { Routine.read("every other Monday, tidy my downloads") } == .unsupported)
    }

    @Test("Due once, within reach of its hour, never before it was asked for")
    func due() {
        var routine = Routine(what: "range", days: .monthly(31), hour: 9, made: at("2027-02-01 08:00"))
        #expect(routine.due(at: at("2027-02-28 08:59"), calendar: Self.calendar) == nil)
        // February has no 31st; a Mac opened two days later still offers it.
        let moment = routine.due(at: at("2027-03-02 10:00"), calendar: Self.calendar)
        #expect(moment == at("2027-02-28 09:00"))
        routine.seen = moment
        #expect(routine.due(at: at("2027-03-02 10:01"), calendar: Self.calendar) == nil)
        #expect(routine.next(after: at("2027-03-02 10:01"), calendar: Self.calendar) == at("2027-03-31 09:00"))
        let daily = Routine(what: "ouvre", days: .daily, hour: 9, made: at("2027-03-01 10:00"))
        #expect(daily.due(at: at("2027-03-01 12:00"), calendar: Self.calendar) == nil)
        #expect(daily.due(at: at("2027-03-02 18:00"), calendar: Self.calendar) == nil)
        // The hour that does not exist on the last Sunday of March.
        let night = Routine(what: "range", days: .daily, hour: 2, minute: 30, made: at("2027-03-01 10:00"))
        #expect(night.next(after: at("2027-03-27 12:00"), calendar: Self.calendar) != nil)
    }

    @Test("Added, listed, moved, started and removed in words")
    func kept() throws {
        let defaults = try #require(UserDefaults(suiteName: "routines-\(UUID().uuidString)"))
        let store = RoutineStore(defaults)
        Tongue.$fixed.withValue(.french) {
            func say(_ said: String) -> String { Routine.read(said).map { store.apply($0) } ?? "nothing" }
            #expect(say("le 1er du mois, range mes factures").contains("le 1er de chaque mois à 9 h"))
            #expect(say("tous les lundis à 9 h, ouvre mes mails").contains("chaque lundi à 9 h"))
            #expect(say("quelles sont mes routines ?").contains("range mes factures"))
            #expect(say("mets la routine des mails à 8 h 30").contains("8 h 30"))
            #expect(store.all.first { $0.what.contains("mails") }?.hour == 8)
            #expect(Routine.read("lance la routine des factures") == .start("factures"))
            #expect(say("supprime ma routine").contains("Laquelle"))
            #expect(say("supprime la routine des factures").contains("oubliée"))
            #expect(store.all.count == 1)
            #expect(say("oublie toutes mes routines").contains("oubliée"))
            #expect(store.all.isEmpty)
        }
    }
}
