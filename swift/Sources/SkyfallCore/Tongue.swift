import Foundation
import NaturalLanguage

/// The language a request is said in, and the one it is answered in.
///
/// The gestures are the same in both: d1 says what is wanted, the request is
/// put into the words the rules know ("ferme l'onglet") and only the names in
/// it, the questions and the replies have rules of their own for English.
public enum Tongue: String, Sendable {
    case french, english

    /// As d1 is told.
    var name: String { self == .french ? "French" : "English" }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var chosen: Tongue = ProcessInfo.processInfo.environment["SURVOLE_TONGUE"].flatMap(Tongue.init) ?? .french
    nonisolated(unsafe) private static var heard: Tongue?

    /// What the person speaks to Nacre; it settles "zoom" and "stop".
    public static var preferred: Tongue {
        get { lock.withLock { chosen } }
        set { lock.withLock { chosen = newValue; heard = nil } }
    }
    /// For the tests, which run side by side.
    @TaskLocal static var fixed: Tongue?
    /// The language of the request at hand.
    public static var current: Tongue { fixed ?? lock.withLock { heard ?? chosen } }

    /// Everything said until the next request is in its language.
    @discardableResult
    public static func hear(_ request: String) -> Tongue {
        let tongue = of(request)
        lock.withLock { heard = tongue }
        return tongue
    }

    public static func of(_ text: String) -> Tongue {
        let said = French.plain(text), words = Set(said), preferred = preferred
        // One or two words say little to a recognizer; these say enough.
        let english = words.intersection(English.telling).count, french = words.intersection(telling).count
        if english != french { return english > french ? .english : .french }
        // "Daft Punk", "lance Plans": a name says nothing, a French verb does.
        if said.count <= 2 { return preferred }
        if preferred == .french, let first = said.first, French.infinitive(first) != nil { return .french }
        let recognizer = NLLanguageRecognizer()
        recognizer.languageConstraints = [.french, .english]
        recognizer.languageHints = preferred == .french ? [.french: 0.7, .english: 0.3] : [.french: 0.3, .english: 0.7]
        recognizer.processString(text)
        return recognizer.dominantLanguage.map { $0 == .french ? .french : .english } ?? preferred
    }

    private static let telling: Set<String> = [
        "le", "la", "les", "un", "une", "des", "du", "de", "je", "j", "tu", "il", "elle", "est", "et", "mon", "ma", "mes", "ce", "cette", "ca", "moi", "c", "qu", "que", "qui",
        "quel", "quelle", "combien", "quand", "comment", "pourquoi", "sur", "dans", "avec", "pour", "pas", "ouvre", "ferme", "clique", "mets", "va", "ecris", "cherche", "l", "au", "aux",
    ]

    /// A reply of the code, in the language of the request.
    public static func say(_ french: @autoclosure () -> String, _ english: @autoclosure () -> String) -> String {
        current == .french ? french() : english()
    }
}

/// Where the exams are, in the language the tool is set to:
/// `SURVOLE_TONGUE=english skyfall bench …` plays those of bench/english.
public func benchFolder() -> URL { repoRoot().appendingPathComponent("bench/" + Tongue.preferred.rawValue) }
