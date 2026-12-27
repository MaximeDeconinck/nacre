import Testing
@testable import SkyfallSession

/// Yes, no and stop in French, as answers to a question and to end a request.
@Suite struct FrenchGateTests {
    @Test("A no is never a yes", arguments: ["Non.", "non pas ça", "surtout pas", "Annule", "oui euh non", "n'envoie pas"])
    func refuses(_ text: String) {
        #expect(RequestGate.isNegative(text))
    }

    @Test("A yes", arguments: ["Oui.", "ouais", "vas-y", "D'accord", "c'est bon", "Oui, vas-y.", "ok vas-y", "Oui, s\u{2019}il te plaît.", "oui merci", "d\u{2019}accord, vas-y"])
    func agrees(_ text: String) {
        #expect(!RequestGate.isNegative(text))
        #expect(RequestGate.isAnswer(text) || RequestGate.isGoAhead(text))
    }

    @Test("A request that begins like a yes", arguments: ["vas-y sur Safari", "oui ouvre Safari", "merci", "s'il te plaît", "va dans les téléchargements", ""])
    func asks(_ text: String) {
        #expect(!RequestGate.isAnswer(text) && !RequestGate.isGoAhead(text))
    }

    @Test("Stop", arguments: ["Arrête !", "arrête tout", "non, arrête", "attends", "laisse tomber", "stop"])
    func stops(_ text: String) {
        #expect(RequestGate.isStop(text))
    }

    @Test("Not a stop", arguments: ["arrête la musique", "annule la réservation", "oui"])
    func goesOn(_ text: String) {
        #expect(!RequestGate.isStop(text))
    }
}
