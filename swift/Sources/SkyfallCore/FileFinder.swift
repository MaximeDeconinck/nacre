import CoreServices
import Foundation

// ---------------------------------------------------------------------------
// FileFinder: "retrouve mon attestation d'assurance", from any app
//
// macOS has read every document of the Mac already: its index says which hold
// a word, in their name or inside, in a few hundredths of a second and without
// opening one. The files with the most of the words that were said, the rare
// ones first, are the likely ones; d1 says which it is.
// ---------------------------------------------------------------------------

public enum FileFinder {
    public struct Found: Equatable, Sendable {
        public var url: URL
        public var score: Double
        /// All that was said is in it.
        public var isWhole: Bool
        public var used: Date?
        /// The words said that are in its name or its text.
        public var matched: [String] = []
    }

    /// Papers, pictures and the like: no code, no part of an app.
    static let kinds: Set<String> = [
        "pdf", "doc", "docx", "odt", "rtf", "txt", "md", "pages", "xls", "xlsx", "ods", "csv", "numbers", "ppt", "pptx", "odp", "key", "jpg", "jpeg", "png", "heic", "tiff", "tif", "webp", "epub", "ics", "eml",
    ]
    static func isPaper(_ path: String) -> Bool {
        let url = URL(fileURLWithPath: path), parts = url.pathComponents
        guard kinds.contains(url.pathExtension.lowercased()), !parts.contains(where: { $0.hasPrefix(".") && $0.count > 1 || $0.hasSuffix(".app") || $0.hasSuffix(".bundle") || $0.hasSuffix(".photoslibrary") }) else { return false }
        return Set(parts).isDisjoint(with: ["Library", "System", "Applications", "node_modules", "site-packages", "vendor", "Pods", "DerivedData", "venv"])
    }

    /// The words to look for: those said, less what every request has.
    static func words(_ said: String) -> [String] {
        let small: Set<String> = Tongue.current == .english ? English.findSmall : ["le", "la", "les", "un", "une", "des", "de", "du", "au", "aux", "en", "et", "ou", "est", "mon", "ma", "mes", "ce", "cet", "cette", "ces", "que", "qui", "je", "ai", "dans", "sur", "pour", "avec", "par", "fichier", "document",
            "papier", "pdf", "truc", "dernier", "derniere", "ancien", "ancienne", "vieux", "vieille", "il", "elle", "son", "sa", "ses", "notre", "nos", "chez", "quand", "comment", "ou", "avait", "fait", "faire", "recu", "photo", "image"]
        var words: [String] = []
        for word in said.precomposedStringWithCanonicalMapping.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init) where word.count >= 3 || word == "cv" {
            guard let plain = French.plain(word).first, !small.contains(plain), !words.contains(word) else { continue }
            words.append(word)
        }
        return words
    }

    public static func find(_ said: String, near: [String] = [], in scope: [URL] = [FileManager.default.homeDirectoryForCurrentUser], most: Int = 12) -> [Found] {
        let asked = words(said), words = asked + near.filter { !asked.contains($0) }
        guard !words.isEmpty else { return [] }
        var scores: [String: (score: Double, words: [String], used: Date?)] = [:]
        // "assurances" for "assurance": its beginning, and in any accent.
        let starts = words.map { $0.count > 5 && $0.hasSuffix("s") ? String($0.dropLast()) : $0 }
        for (word, hits) in zip(words, all(starts, scope)) {
            let rare = log(1 + 3_000 / Double(1 + hits.count)), start = French.plain(word).first.map { $0.count > 5 && $0.hasSuffix("s") ? String($0.dropLast()) : $0 } ?? word
            for hit in hits where isPaper(hit.path) {
                var known = scores[hit.path] ?? (0, [], hit.used)
                let isNamed = French.plain(URL(fileURLWithPath: hit.path).lastPathComponent).contains { $0.hasPrefix(start) }
                known.score += rare * (isNamed ? 1.6 : 1) * (asked.contains(word) ? 1 : 0.5)
                known.words.append(word)
                scores[hit.path] = known
            }
        }
        return scores.map { Found(url: URL(fileURLWithPath: $0.key), score: $0.value.score, isWhole: asked.allSatisfy($0.value.words.contains), used: $0.value.used, matched: $0.value.words) }
            .sorted { ($0.score, $0.used ?? .distantPast) > ($1.score, $1.used ?? .distantPast) }.prefix(most * 5).filter { !isOfAProgram($0.url) }.prefix(most).map { $0 }
    }

    /// The scans and photos used last: the index knows nothing of what is on
    /// them, so they are looked at.
    public static func pictures(in scope: [URL] = [FileManager.default.homeDirectoryForCurrentUser], but known: [Found], most: Int = 40) -> [URL] {
        let others = Set(known.map(\.url.path)), kinds = ["public.image", "com.adobe.pdf"].map { "kMDItemContentTypeTree == \"\($0)\"" }.joined(separator: " || ")
        return paths(kinds, scope, most: 5_000).filter { isPaper($0.path) && !others.contains($0.path) }
            .sorted { $0.used ?? .distantPast > $1.used ?? .distantPast }.prefix(most * 4).map { URL(fileURLWithPath: $0.path) }.filter { !isOfAProgram($0) }.prefix(most).map { $0 }
    }

    /// In the folder of a program somebody writes: its files are no papers.
    private static func isOfAProgram(_ url: URL) -> Bool {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        var folder = url.deletingLastPathComponent()
        while folder.path.count > home.count, folder.path.hasPrefix(home) {
            if [".git", "package.json", "Package.swift", "pyproject.toml", "Cargo.toml", "go.mod"].contains(where: { FileManager.default.fileExists(atPath: folder.appendingPathComponent($0).path) }) { return true }
            folder.deleteLastPathComponent()
        }
        return false
    }

    /// The whole of it. `said`: "mon attestation d'assurance". `reads`: false
    /// leaves the files closed, for a try that must not make macOS ask.
    public static func look(for said: String, in scope: [URL] = [FileManager.default.homeDirectoryForCurrentUser], reads: Bool = true, model: any ChoosingModel, asks: (() throws -> (found: Found?, p: Double, all: [Double])) -> (found: Found?, p: Double, all: [Double])? = { try? $0() }, progress: (String) -> Void = { _ in }) -> (url: URL?, p: Double, others: [URL], says: String?) {
        var near: [String] = []
        _ = asks { near = try model.wordsIn(paper: said); return (nil, 0, []) }
        // "Le fichier resa": called by its name, there is nothing to guess.
        let asked = words(said), named = find(said, in: scope).filter { !asked.isEmpty && Set(French.plain($0.url.deletingPathExtension().lastPathComponent)) == Set(asked.flatMap(French.plain)) }
        if named.count == 1 { return (named[0].url, 1, [], read(reads ? named : [])[named[0].url].flatMap(opening)) }
        let found = find(said, near: near, in: scope), papers = reads ? read(found) : [:]
        let first = asks { try pick(said, of: found, papers: papers, near: near, model: model) }
        let others = first.map { ranked in ranked.all.indices.sorted { ranked.all[$0] > ranked.all[$1] }.prefix(3).filter { ranked.all[$0] > 0.08 }.map { found[$0].url } } ?? []
        // A scan the index cannot read may be the better one.
        if let url = first?.found?.url, first?.p ?? 0 >= 0.7 || !reads { return (url, first?.p ?? 0, others, papers[url].flatMap(opening)) }
        guard reads else { return (nil, first?.p ?? 0, others, nil) }
        let timer = DispatchTime.now()
        progress(Tongue.say("Je regarde tes photos et tes scans…", "Looking through your photos and scans…"))
        let more = pictures(in: scope, but: found).map { Found(url: $0, score: 0, isWhole: false) }, seen = read(more, waiting: 6)
        // A paper is no holiday picture: photos count when one is asked for.
        let wantsPhoto = said.range(of: "\\b(?:photos?|images?|selfies?|captures?|dessins?|pictures?|screenshots?|drawings?)\\b", options: [.regularExpression, .caseInsensitive]) != nil
        let list = more.compactMap { seen[$0.url] }.filter { wantsPhoto || $0.picture == nil }
        var best: (index: Int?, p: Double) = (nil, 0)
        _ = asks { best = try PaperSearch.find(said, near: near, in: list, model: model); return (nil, 0, []) }
        if ProcessInfo.processInfo.environment["FINDER_TIMES"] != nil { print("  second look", Int(elapsedMsPublic(timer)), "ms,", list.count, "files,", list.filter { $0.picture != nil }.count, "photos") }
        if let url = first?.found?.url, first?.p ?? 0 >= best.p { return (url, first?.p ?? 0, others, papers[url].flatMap(opening)) }
        if let index = best.index, best.p >= PaperSearch.threshold { return (list[index].url, best.p, others, opening(list[index])) }
        return (nil, max(best.p, first?.p ?? 0), others + (best.index.map { [list[$0].url] } ?? []), nil)
    }

    /// How a paper begins, for a person to know it by: "document(4).pdf"
    /// says nothing. Nil when its name says as much.
    static func opening(_ paper: Paper) -> String? {
        let name = Set(French.plain(paper.url.deletingPathExtension().lastPathComponent))
        guard let line = paper.text.split(separator: "\n").map(String.init).first(where: { $0.filter(\.isLetter).count >= 4 }), !Set(French.plain(line)).isSubset(of: name) else { return nil }
        return line.count > 48 ? line.prefix(46).trimmingCharacters(in: .whitespaces) + "…" : line
    }

    public static let threshold = 0.45, clear = 0.36

    /// Which one was meant, by its name, its folder and how it begins.
    public static func pick(_ said: String, of found: [Found], papers: [URL: Paper] = [:], near: [String] = [], model: any ChoosingModel) throws -> (found: Found?, p: Double, all: [Double]) {
        guard !found.isEmpty else { return (nil, 0, []) }
        let options = found.map { file in
            let text = papers[file.url]?.text ?? "", says = text.isEmpty ? file.matched.joined(separator: ", ") : String(text.prefix(220)).replacingOccurrences(of: "\n", with: ", ")
            return "\(file.url.lastPathComponent) (\(file.url.deletingLastPathComponent().lastPathComponent))" + (says.isEmpty ? "" : ": \(says)")
        }
        let ranked = try model.rank("Which file is the user looking for?", about: "The user of a Mac says in \(Tongue.current.name): \"\(PaperSearch.known(said))\"" + PaperSearch.hint(near, said), options: options, none: "None of these files")
        // Two leases, six bills of one company: one sort of paper, not six that
        // are each a sixth as likely. The best of them stands for all, or the
        // last one when that is what was said.
        var votes = ranked.options
        let heads = found.map { file in papers[file.url].flatMap { $0.text.count > 40 ? $0.text.split(separator: "\n").first.map { French.plain(String($0)).joined(separator: " ") } : nil } }
        let wantsLast = said.range(of: Tongue.say("\\b(?:derni(?:er|ère)|plus récente?)\\b", "\\b(?:last|latest|newest|most recent)\\b"), options: [.regularExpression, .caseInsensitive]) != nil
        for head in Set(heads.compactMap { $0 }) where head.count >= 4 {
            let same = found.indices.filter { heads[$0] == head && ranked.options[$0] > 0.02 }
            guard same.count > 1, var best = same.max(by: { votes[$0] < votes[$1] }) else { continue }
            if wantsLast {
                let all = found.indices.filter { heads[$0] == head }, dated = all.compactMap { index in papers[found[index].url].flatMap { Pile.day(in: $0.text) }.map { (index, $0) } }
                best = dated.max { $0.1 < $1.1 }?.0 ?? best
            }
            let sum = same.map { votes[$0] }.reduce(0, +)
            for index in same { votes[index] = 0 }
            votes[best] = sum
        }
        guard let top = votes.indices.max(by: { votes[$0] < votes[$1] }) else { return (nil, 0, []) }
        // Less sure, but nothing else comes near.
        let second = votes.indices.filter { $0 != top }.map { votes[$0] }.max() ?? 0, p = votes[top]
        return (p >= threshold || (p >= clear && p >= second * 3) ? found[top] : nil, p, votes)
    }

    /// How they begin. macOS may first ask the person whether this app can
    /// see their documents: those are left out when that takes too long.
    public static func read(_ found: [Found], waiting seconds: Double = 4) -> [URL: Paper] {
        // The same ones come back from one request to the next.
        let done = seen, group = DispatchGroup(), known = seen.all
        let unread = found.map(\.url).filter { known[$0] == nil }
        // As many at a time as there are cores: forty at once choke each other.
        DispatchQueue.global(qos: .userInitiated).async(group: group) {
            DispatchQueue.concurrentPerform(iterations: unread.count) { index in autoreleasepool { done.add(Paper.read(unread[index])) } }
        }
        _ = group.wait(timeout: .now() + seconds)
        let all = done.all
        return Dictionary(uniqueKeysWithValues: Set(found.map(\.url)).compactMap { url in all[url].map { (url, $0) } })
    }
    private static let seen = Papers()
    private final class Papers: @unchecked Sendable {
        private let lock = NSLock()
        private var papers: [URL: Paper] = [:]
        func add(_ paper: Paper) { lock.withLock { if papers.count > 300 { papers = [:] }; papers[paper.url] = paper } }
        var all: [URL: Paper] { lock.withLock { papers } }
    }

    /// One search a word, at the same time.
    private static func all(_ starts: [String], _ scope: [URL]) -> [[Hit]] {
        let box = Box(starts.count)
        DispatchQueue.concurrentPerform(iterations: starts.count) { index in
            box.set(index, paths("kMDItemTextContent == \"\(starts[index])*\"cdw || kMDItemFSName == \"\(starts[index])*\"cdw", scope, most: 1_500))
        }
        return box.all
    }
    private typealias Hit = (path: String, used: Date?)
    private final class Box: @unchecked Sendable {
        private let lock = NSLock()
        private(set) var all: [[Hit]]
        init(_ count: Int) { all = Array(repeating: [], count: count) }
        func set(_ index: Int, _ hits: [Hit]) { lock.withLock { all[index] = hits } }
    }

    static var nearSystem: String { Tongue.say(frenchNear, English.nearSystem) }
    static var nearExamples: [(String, String)] { Tongue.current == .english ? English.nearExamples : frenchNearExamples }
    private static let frenchNear = "Tu aides à retrouver un document sur un ordinateur. On te dit lequel. Tu réponds par 6 mots qui sont sûrement écrits dans ce document, séparés par des virgules, sans phrase."
    private static let frenchNearExamples = [("ma quittance de loyer", "loyer, quittance, locataire, bailleur, charges, propriétaire"), ("la facture du garagiste", "garage, facture, vidange, véhicule, pneus, réparation")]
    /// What is written in such a paper: "plombier" is seldom, "fuite" is.
    static func near(_ line: String) -> [String] { Array(words(line.components(separatedBy: "</think>").last ?? line).prefix(6)) }

    private static func paths(_ query: String, _ scope: [URL], most: Int) -> [(path: String, used: Date?)] {
        guard let search = MDQueryCreate(kCFAllocatorDefault, query as CFString, nil, nil) else { return [] }
        MDQuerySetSearchScope(search, scope.map(\.path) as CFArray, 0)
        MDQuerySetMaxCount(search, most)
        guard MDQueryExecute(search, CFOptionFlags(kMDQuerySynchronous.rawValue)) else { return [] }
        return (0..<MDQueryGetResultCount(search)).compactMap { index in
            guard let raw = MDQueryGetResultAtIndex(search, index) else { return nil }
            let item = Unmanaged<MDItem>.fromOpaque(raw).takeUnretainedValue()
            guard let path = MDItemCopyAttribute(item, kMDItemPath) as? String else { return nil }
            return (path, (MDItemCopyAttribute(item, kMDItemLastUsedDate) ?? MDItemCopyAttribute(item, kMDItemContentModificationDate)) as? Date)
        }
    }
}
