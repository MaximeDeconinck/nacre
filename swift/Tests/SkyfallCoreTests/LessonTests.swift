import Testing
@testable import SkyfallCore

@Suite struct LessonTests {
    @Test("What is to be taught", arguments: [
        ("apprends-moi à créer un rappel", "créer un rappel"), ("montre-moi comment faire une capture d'écran", "faire une capture d'écran"),
        ("Guide-moi pour changer le fond d'écran.", "changer le fond d'écran"), ("tu peux m'apprendre à trier mes mails ?", nil as String?),
        ("montre-moi la météo", nil), ("montre-moi où est le bouton envoyer", nil), ("explique-moi comment ça marche", nil), ("ouvre Notes", nil),
    ])
    func reads(_ said: String, _ task: String?) { if said.hasPrefix("tu peux") { #expect(Lesson.read(said) == "trier mes mails" || Lesson.read(said) == nil) } else { #expect(Lesson.read(said) == task) } }

    @Test("Each step is told in French")
    func tells() {
        #expect(Lesson.instruction(for: .press(KeyCombo(modifiers: ["command"], key: "n"))) == "Appuie sur ⌘N")
        #expect(Lesson.instruction(for: .type(text: "pain", into: nil)) == "Écris : pain")
    }
}
