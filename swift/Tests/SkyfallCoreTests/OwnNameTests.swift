import Testing
@testable import SkyfallCore

struct OwnNameTests {
    /// Left: what Apple's engine wrote for synthetic voices.
    @Test("The name is put right where the app is called", arguments: [
        ("nègre montesson", "Nacre montesson"), ("Salut nègre, ouvre Safari", "Salut Nacre, ouvre Safari"), ("dis-moi nègre ouvre Safari", "dis-moi Nacre ouvre Safari"),
        ("Vinaigre ouvre Safari", "Dis Nacre, ouvre Safari"), ("Nacre, monte le son", "Nacre, monte le son"), ("À nègre ouvre Safari", "À Nacre ouvre Safari"),
    ])
    func putRight(heard: String, right: String) { #expect(OwnName.putRight(heard) == right) }

    @Test("Words that are dictated stay", arguments: [
        "Vinaigre, huile et sel", "Vinaigre", "ajoute vinaigre à ma liste", "écris un texte sur l'art nègre", "Dina arrive à midi", "ouvre Safari",
    ])
    func kept(text: String) { #expect(OwnName.putRight(text) == text) }

    @Test func calledByItsName() {
        #expect(afterWakePhrase("Dis Nacre, ouvre Safari") == "ouvre Safari")
        #expect(afterWakePhrase("Hey Nacre, open Safari") == "open Safari")
        #expect(afterWakePhrase("Nacre, ouvre Safari", nameAlone: true) == "ouvre Safari")
        #expect(afterWakePhrase(OwnName.putRight("vinaigre ouvre Safari")) == "ouvre Safari")
        #expect(afterWakePhrase("La nacre brille") == nil && afterWakePhrase("Nacre et perles") == nil)
    }
}
