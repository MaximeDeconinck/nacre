import Testing

@testable import SkyfallCore

struct LongPageTests {
    private static let filler = (0..<120).map { "Paragraphe \($0) : la ville organise chaque année des marchés, des concerts et des expositions dans plusieurs quartiers, avec des associations." }

    @Test("The passage with the answer comes along, wherever it is", arguments: [
        ("combien y a-t-il d'habitants ?", "Population municipale | 132 308 hab."), ("de quoi est-elle morte ?", "Elle meurt d'une leucémie en 1934."), ("combien pèse un chat ?", "Un chat a un poids de 4 kg."),
    ])
    func far(_ question: String, _ answer: String) {
        var lines = Self.filler
        lines.insert(answer, at: 90)
        let page = lines.joined(separator: "\n"), kept = LongPage.passages(page, for: question)
        #expect(kept.contains(answer))
        #expect(kept.count <= 9_600)
        #expect(kept.hasPrefix("Paragraphe 0"))
    }

    @Test("A short page stays whole")
    func short() { #expect(LongPage.passages("Bonjour", for: "quoi ?") == "Bonjour") }

    @Test("Marks of pictures go, cells stay apart")
    func marks() { #expect(LongPage.tidied("\u{FFFC}\n\u{FFFC}Densité\t1 977 hab./km2\n\n\u{FFFC}\t\nFin") == "Densité | 1 977 hab./km2\nFin") }
}
