import Foundation

/// "Nacre" as speech engines write it.
///
/// Apple's French engine does not know the word: of ten synthetic voices one
/// got it right, giving it the name beforehand changed nothing, and what it
/// writes instead can be an insult. It is put right at the start of a phrase
/// only, where the app is called: inside a sentence every word is kept as said.
public enum OwnName {
    public static let spoken = "Nacre"
    /// Names it answers to; "survole" is what it was called before.
    static let known: Set<String> = ["nacre", "nacres", "nakre", "naker", "nacker", "survole", "survol"]

    private static let greeting = "(?:(?:dis(?:[ -]moi)?|hey|hé|eh|ok|okay|salut|bonjour|allô|allo|alors|à|al)[ ,]+){0,2}"
    private static let misheard = try! NSRegularExpression(pattern: "^(\(greeting))(?:n[èe]gres?|nacres|nakre|n['’]acre)(?![\\p{L}'’-])", options: .caseInsensitive)
    /// "Vinaigre, ouvre Safari": "dis Nacre" in one breath.
    private static let oneBreath = try! NSRegularExpression(pattern: "^(?:vinaigre|dina)[ ,]+(?=(\\p{L}+))", options: .caseInsensitive)

    public static func putRight(_ heard: String) -> String {
        let whole = NSRange(heard.startIndex..., in: heard)
        if let hit = misheard.firstMatch(in: heard, range: whole), let all = Range(hit.range, in: heard), let before = Range(hit.range(at: 1), in: heard) {
            return heard.replacingCharacters(in: all, with: heard[before] + spoken)
        }
        // Vinegar can open a shopping list: only before something to do.
        if let hit = oneBreath.firstMatch(in: heard, range: whole), let all = Range(hit.range, in: heard), let next = Range(hit.range(at: 1), in: heard),
            French.infinitive(French.plain(String(heard[next])).first ?? "") != nil {
            return heard.replacingCharacters(in: all, with: "Dis \(spoken), ")
        }
        return heard
    }
}
