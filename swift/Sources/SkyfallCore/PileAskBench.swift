import Foundation

/// Questions about a folder of papers, answered in the order the app tries
/// things (`RealSession.pile`, `papers`, `picked`). `asks`: a list of
/// {"text", "says"}, where every expression of `says` must match the answer.
public func benchPileAsks(folder: URL, asks: URL, verbose: Bool) throws {
    struct Ask: Decodable { var text: String, says: [String] }
    let list = try JSONDecoder().decode([Ask].self, from: Data(contentsOf: asks))
    guard let model = try spawnModel(model: resolvedPaths(), litertLib: nil, dispatchDir: nil) as? any ChoosingModel else { throw SkyfallError("no model") }
    _ = try model.ensureReady()
    let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        .filter { !$0.lastPathComponent.hasPrefix(".") && !$0.hasDirectoryPath }.sorted { $0.path < $1.path }
    let papers = Paper.read(files, most: Paper.wholeText), title = folder.lastPathComponent
    var read: [String: Pile.Entry?] = [:]

    func pile(_ task: String, _ wish: Pile.Wish) throws -> String {
        var entries: [(entry: Pile.Entry, text: String)] = []
        for paper in papers {
            let key = "\(wish.kind) \(wish.about ?? "") \(paper.url.path)"
            if read[key] == nil { read[key] = .some(try Pile.entry(paper, wish.kind, about: wish.about, model: model)) }
            if let entry = read[key] ?? nil { entries.append((entry, paper.text)) }
        }
        let found = Pile.sorted(entries, when: wish.when)
        guard !found.entries.isEmpty else { return "nothing found" }
        switch wish {
        case .table(let kind, _, _, _): return Pile.table(found.entries, kind).rows.map { $0.joined(separator: " | ") }.joined(separator: "\n")
        case .total(let about, let when): return Pile.total(found.entries, about: about, when: when, twice: found.twice, undated: found.undated)
        case .compare: return Pile.compared(found.entries)
        case .extreme(let end, _, _): return Pile.extreme(found.entries, end) ?? "nothing to tell them apart by"
        }
    }
    func each(_ task: String) throws -> String? {
        guard (2...8).contains(papers.count) else { return nil }
        let texts = papers.map { Planted.without($0.text).text }.filter { $0.count > 40 }
        guard texts.count > 1 else { return nil }
        return try OneByOne.answer(task, texts.map { (try model.issuer(of: $0) ?? OneByOne.named($0, titles: []), $0) }, model: model) ?? OpenTabs.answer(task, pages: texts, front: nil, model: model)
    }
    func one(_ task: String) throws -> String? {
        let likely = try PaperSearch.likely(task, in: papers, model: model)
        for index in likely {
            let day = Pile.dated(papers[index].text).map { Tongue.say("Date de ce document : ", "Date of this document: ") + $0 + "\n" } ?? ""
            let part = day + LongPage.passages(Planted.without(papers[index].text).text, for: task)
            guard try model.holdsAnswer(part, to: task) >= (likely.count == 1 ? 0.3 : 0.5) else { continue }
            let said = try model.answer(task, from: part, progress: nil).text
            if !Eyes.missedIt(said) { return said + "\n(\(papers[index].url.lastPathComponent))" }
        }
        return nil
    }
    func answer(_ task: String) throws -> (by: String, said: String?) {
        if let wish = Pile.read(task) { return ("rule \(wish)", try pile(task, wish)) }
        if case .find(let words, _)? = PaperTask.read(task, loosely: false) {
            let found = try PaperSearch.find(words, in: papers, model: model)
            return ("find \(words)", found.index.map { papers[$0].url.lastPathComponent + "\n" + papers[$0].text })
        }
        let when = ToolPick.when(task)
        var tool = try ToolPick.pick(task, in: .folder, title: title, tabs: [], model: model)?.tool
        if tool == nil, ToolPick.asks(task) { tool = Pile.speaksOfQuotes(title) && Pile.compares(task) ? .quotes : .read }
        func words() throws -> String? { try ToolPick.about(task, model: model) }
        switch tool {
        case .total: return ("pick total", try pile(task, .total(about: ToolPick.spentOn(task) ?? words().flatMap { ToolPick.saysNothing($0) ? nil : $0 }, when: when)))
        case .extreme:
            if Pile.speaksOfQuotes(title + " " + task) { return ("pick quotes", try pile(task, .compare)) }
            return ("pick extreme", try pile(task, .extreme(ToolPick.end(task), about: ToolPick.billFor(task), when: when)))
        case .quotes:
            if ToolPick.asks(task), !Pile.compares(task), let told = try each(task) { return ("pick each", told) }
            return ("pick quotes", try pile(task, .compare))
        case .table: return ("pick table", try pile(task, .table(Pile.speaksOfQuotes(task) ? .quotes : .bills, about: nil, when: when, app: "Numbers")))
        case .read: return ("pick read", try one(task) ?? each(task))
        case .find:
            let found = try PaperSearch.find(words() ?? task, in: papers, model: model)
            return ("pick find", found.index.map { papers[$0].url.lastPathComponent + "\n" + papers[$0].text })
        default: return (tool.map { "pick \($0.rawValue)" } ?? "no tool", nil)
        }
    }

    var right = 0
    for ask in list {
        let began = DispatchTime.now(), (by, said) = try answer(ask.text)
        // The sum itself, not one of the bills listed under it.
        let judged = by.contains("total") ? said.map { String($0.prefix { $0 != "\n" }) } : said
        let good = judged.map { said in ask.says.allSatisfy { said.range(of: $0, options: [.regularExpression, .caseInsensitive]) != nil } } ?? false
        if good { right += 1 }
        if !good || verbose { print("\(good ? "ok" : "NO") | \(ask.text) | \(by) | \(String((said ?? "nothing").prefix(400))) | wanted \(ask.says) · \(Int(elapsedMsPublic(began))) ms") }
    }
    print("questions about the folder: \(right)/\(list.count)")
}
