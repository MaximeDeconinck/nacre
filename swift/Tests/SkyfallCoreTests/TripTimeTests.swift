import Foundation
import Testing
@testable import SkyfallCore

@Suite("An hour and a length of time")
struct TripTimeTests {
    @Test("Added to the hour one leaves at", arguments: [
        ("Je pars à 14 h 20 et j’ai 2 h 55 de route, j’arrive vers quelle heure ?", "Vers 17 h 15."),
        ("je pars à 14h20 et j'ai 2h55 de route, j'arrive vers quelle heure", "Vers 17 h 15."),
        ("si je pars à quatorze heures vingt et que j'ai deux heures cinquante-cinq de route j'arrive à quelle heure", "Vers 17 h 15."),
        ("j'ai 45 minutes de vélo, je pars à 8 h et demie, j'arrive quand ?", "Vers 9 h 15."),
        ("on part à 22h, y a 3 heures de route, on arrive à quelle heure ?", "Vers 1 h, le lendemain."),
        ("le film commence à 20h50 et dure 2h15, il finit à quelle heure ?", "Vers 23 h 05."),
        ("il est 11h10, j'en ai pour 1 h 30, je finis à quelle heure ?", "Vers 12 h 40."),
    ])
    func leaving(task: String, answer: String) { #expect(TripTime.answer(task) == answer) }

    @Test("Taken from the hour one has to be there", arguments: [
        ("je dois être à Lyon à 9 h, j'ai 2 h 10 de train, je pars à quelle heure ?", "Vers 6 h 50."),
        ("à quelle heure je dois partir pour arriver à 14h30 si j'ai 50 minutes de trajet", "Vers 13 h 40."),
        ("mon rendez-vous est à 9h et j'ai 40 minutes de route, je pars quand ?", "Vers 8 h 20."),
        ("mon avion est à 1 h, il faut 2 h 30 de route, je dois partir quand ?", "Vers 22 h 30, la veille."),
    ])
    func arriving(task: String, answer: String) { #expect(TripTime.answer(task) == answer) }

    @Test("In English", arguments: [
        ("I leave at 2:20 pm and it’s a 2 h 55 drive, what time do I get there?", "At about 5:15 pm."),
        ("if I leave at 14:20 and it takes 2 hours 55 minutes, when do I arrive?", "At about 17:15."),
        ("I have to be there by 9 am and it's 40 minutes away, what time do I leave?", "At about 8:20 am."),
    ])
    func inEnglish(task: String, answer: String) { Tongue.$fixed.withValue(.english) { #expect(TripTime.answer(task) == answer) } }

    @Test("Anything else is not worked out", arguments: [
        "il est quelle heure ?", "mets un réveil à 7 h", "je pars à 14 h", "rappelle-moi de partir à 8 h dans 20 minutes", "à quelle heure ferme la piscine ?",
        "à quelle heure est mon train, je pars à 14 h et j'ai 30 minutes", "si je m'y mets à 19 heures, ça sort du four à quelle heure ?",
        "ajoute réunion de 14 h à 15 h 30 au calendrier", "mets un minuteur de 45 minutes", "j'arrive dans 10 minutes",
        "un film de 2 h 10, ça commence à quelle heure pour finir à 22 h ou à 23 h ?",
    ])
    func others(task: String) { #expect(TripTime.answer(task) == nil) }
}
