import ApplicationServices
import Foundation
import NaturalLanguage

// ---------------------------------------------------------------------------
// LongPage: all of a web page, and the passages a question is about
//
// Read control by control, a long article takes 1.2 s for its first tenth.
// Browsers give the whole text in one call, 188,000 characters in 44 ms, as
// they do for VoiceOver; what is in fields is not part of it. That is too much
// for a small model, so the passages with the words of the question, or words
// near them, are picked first. On 23 questions about four long articles the
// answer was in what the model got 22 times and not 17, with half the text.
// ---------------------------------------------------------------------------

public enum LongPage {
    /// Above this a page is no longer read whole by the models.
    static let long = 8_000

    /// The text of the page in front, without its menus when the page says
    /// which part is its content; nil outside of a browser.
    public static func text(pid: pid_t) -> String? { read(pid: pid, tidied) }

    /// As the browser gives it: "Hauteur ⇥" on a line, its value on the next.
    public static func raw(pid: pid_t) -> String? { read(pid: pid) { $0 } }

    private static func read(pid: pid_t, _ shape: (String) -> String) -> String? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 1)
        guard let window = axCopyAttribute(app, "AXFocusedWindow").0.flatMap(axElement(of:)) ?? axCopyAttribute(app, "AXMainWindow").0.flatMap(axElement(of:)),
            let page = first(in: window, limit: 400, where: { role, _ in role == "AXWebArea" }), var whole = words(of: page, in: page, shape) else { return nil }
        if let counter = counter(in: page) { whole = counted(whole, counter) }
        if let main = first(in: page, limit: 500, where: { _, subrole in subrole == "AXLandmarkMain" }), let content = words(of: main, in: page, shape).map({ text in counter(in: page).map { counted(text, $0) } ?? text }), content.count * 2 > whole.count || content.count > long { return content }
        return whole
    }

    /// "- 6 + personnes": how many a recipe is for stands in a field, and what
    /// is in fields is not part of the text.
    private static func counter(in page: AXUIElement) -> Int? {
        for field in PageHeadings.found("AXTextFieldSearchKey", in: page, limit: 12) {
            guard let text = cfToString(axCopyAttribute(field, "AXValue").0)?.trimmingCharacters(in: .whitespaces), let number = Int(text), (1...60).contains(number) else { continue }
            return number
        }
        return nil
    }

    static func counted(_ text: String, _ number: Int) -> String {
        var lines = text.components(separatedBy: "\n")
        guard let at = lines.firstIndex(where: { $0.range(of: "^\\W*(?:personnes?|parts?|couverts?|convives?|servings?|people|portions?)\\W*$", options: [.regularExpression, .caseInsensitive]) != nil }) else { return text }
        // "6" on the line before: the page says it by itself.
        guard at == 0 || lines[at - 1].range(of: "\\d\\W*$", options: .regularExpression) == nil else { return text }
        lines[at] = "\(number) " + lines[at].trimmingCharacters(in: CharacterSet.letters.inverted)
        return lines.joined(separator: "\n")
    }

    private static func first(in root: AXUIElement, limit: Int, where fits: (String, String) -> Bool) -> AXUIElement? {
        var waiting = [root], seen = 0
        while seen < min(limit, waiting.count) {
            let element = waiting[seen]
            seen += 1
            let attributes = axCopyAttributes(element, ["AXRole", "AXSubrole", "AXChildren"])
            if fits(cfToString(attributes["AXRole"]) ?? "", cfToString(attributes["AXSubrole"]) ?? "") { return element }
            waiting += attributes["AXChildren"].map(cfArrayElements)?.compactMap(axElement(of:)) ?? []
        }
        return nil
    }

    static func words(of element: AXUIElement, in page: AXUIElement, _ shape: (String) -> String = tidied) -> String? {
        var range: CFTypeRef?, text: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(page, "AXTextMarkerRangeForUIElement" as CFString, element, &range) == .success, let range,
            AXUIElementCopyParameterizedAttributeValue(page, "AXStringForTextMarkerRange" as CFString, range, &text) == .success, let said = text as? String else { return nil }
        return shape(said)
    }

    /// Pictures and controls leave a mark; cells are a tab apart.
    public static func tidied(_ text: String) -> String {
        text.split(whereSeparator: \.isNewline).compactMap { raw in
            let cells = raw.replacingOccurrences(of: "\u{FFFC}", with: "").split(separator: "\t").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            return cells.isEmpty ? nil : cells.joined(separator: " | ")
        }.joined(separator: "\n")
    }

    // MARK: The passages

    /// The start of the page, which says what it is about and holds its table
    /// of facts, and the passages nearest to the question, in their order.
    public static func passages(_ page: String, for question: String, budget: Int = 9_000, start: Int = 4_000) -> String {
        guard page.count > budget else { return page }
        let all = pieces(page), wanted = wanted(question)
        let counts = all.map { Dictionary(French.plain($0).map { (stem($0), 1.0) }, uniquingKeysWith: +) }
        let rare = Dictionary(uniqueKeysWithValues: wanted.keys.map { word -> (String, Double) in
            let holding = Double(counts.filter { $0[word] != nil }.count)
            return (word, log(1 + (Double(all.count) - holding + 0.5) / (holding + 0.5)))
        })
        let usual = Double(page.count) / Double(max(all.count, 1))
        let scores = all.indices.map { index in
            wanted.reduce(0.0) { sum, word in
                let count = counts[index][word.key] ?? 0
                return sum + word.value * rare[word.key]! * count * 2.2 / (count + 1.2 * (0.25 + 0.75 * Double(all[index].count) / usual))
            }
        }
        var kept = Set<Int>(), used = 0
        for index in all.indices {
            guard used + all[index].count <= start else { break }
            kept.insert(index)
            used += all[index].count
        }
        for index in all.indices.sorted(by: { scores[$0] > scores[$1] }) where scores[index] > 0 && !kept.contains(index) {
            guard used + all[index].count <= budget else { break }
            kept.insert(index)
            used += all[index].count
        }
        var text = "", last = -1
        for index in kept.sorted() {
            text += (text.isEmpty ? "" : index == last + 1 ? "\n" : "\n[…]\n") + all[index]
            last = index
        }
        return text
    }

    static func pieces(_ page: String) -> [String] {
        var pieces: [String] = [], piece = ""
        func close() { if !piece.isEmpty { pieces.append(piece) }; piece = "" }
        for line in page.split(whereSeparator: \.isNewline) {
            var line = String(line)
            while line.count > 700 {
                let most = line.index(line.startIndex, offsetBy: 700)
                let cut = line[..<most].range(of: ". ", options: .backwards)?.upperBound ?? most
                close()
                pieces.append(String(line[..<cut]))
                line = String(line[cut...])
            }
            if piece.count + line.count > 600 { close() }
            piece += (piece.isEmpty ? "" : "\n") + line
        }
        close()
        return pieces
    }

    /// The words of the question and what weighs less: words near them in
    /// meaning, and those a page says instead.
    static func wanted(_ question: String) -> [String: Double] {
        var wanted: [String: Double] = [:]
        let words = French.plain(question).filter { $0.count > 1 && !small.contains($0) }
        for word in words { wanted[stem(word)] = 1 }
        for (asked, said) in instead where !words.filter({ $0.hasPrefix(asked) }).isEmpty {
            for word in said { wanted[stem(word)] = max(wanted[stem(word)] ?? 0, 0.8) }
        }
        if let near {
            for word in question.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init) where !small.contains(French.plain(word).first ?? "") {
                for (other, distance) in near.neighbors(for: word, maximumCount: 12) {
                    guard let plain = French.plain(other).first, plain.count > 2, wanted[stem(plain)] == nil else { continue }
                    wanted[stem(plain)] = max(0, 1.15 - distance) * 0.8
                }
            }
        }
        return wanted
    }

    static func stem(_ word: String) -> String { word.count <= 4 ? word : String(word.prefix(max(4, word.count - 3))) }
    private static var near: NLEmbedding? { Tongue.current == .english ? nearInEnglish : nearInFrench }
    nonisolated(unsafe) private static let nearInFrench = NLEmbedding.wordEmbedding(for: .french), nearInEnglish = NLEmbedding.wordEmbedding(for: .english)
    private static var small: Set<String> { Tongue.current == .english ? English.pageSmall : frenchSmall }
    private static let frenchSmall: Set<String> = Set("le la les l un une des de du d a au aux en et ou est es sont ce cet cette ces c s se sa son ses il elle ils elles on y t qu que qui quoi quel quelle quels quelles quand comment combien pourquoi dans par pour sur avec sans plus tres bien ete eu ont avait fait faire peut dont ne pas n m me mon ma mes".split(separator: " ").map(String.init))
    private static var instead: [(String, [String])] { Tongue.current == .english ? English.instead : frenchInstead }
    private static let frenchInstead: [(String, [String])] = [
        ("habitant", ["population", "hab"]), ("mort", ["meurt", "deces", "mourir", "decede"]), ("meurt", ["mort", "deces"]), ("ne", ["naissance", "nee", "nait"]), ("nee", ["naissance", "nait"]),
        ("cout", ["prix", "tarif", "euros"]), ("prix", ["tarif", "euros", "cout"]), ("cher", ["prix", "tarif"]), ("ferme", ["horaires", "ouvert", "ouverture"]), ("ouvre", ["horaires", "ouvert", "ouverture"]),
        ("appel", ["telephone", "tel", "contact"]), ("numero", ["telephone", "tel"]), ("mesure", ["hauteur", "altitude", "taille", "longueur"]), ("haut", ["hauteur", "altitude"]), ("pese", ["poids", "kg"]),
        ("dor", ["sommeil"]), ("gravi", ["ascension"]), ("durer", ["duree"]), ("dure", ["duree"]), ("marie", ["mariage", "epouse", "conjoint"]), ("enfant", ["fils", "fille"]), ("livr", ["livraison", "expedition"]), ("rembours", ["retour", "retours"]),
    ]
}
