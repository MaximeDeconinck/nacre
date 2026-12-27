import Foundation

/// Questions about long web pages (bench/french/articles.json). `folder` has
/// the text of each article as Safari gives it, one .txt each: they are not in
/// the repository. `old`: what was read before, the first 16,000 characters.
public func benchArticles(folder: URL, old: Bool, budget: Int = 9_000, start: Int = 4_000, verbose: Bool) throws {
    struct Item: Decodable { var split: String, article: String, ask: String, must: String }
    let items = try JSONDecoder().decode([Item].self, from: Data(contentsOf: benchFolder().appendingPathComponent("articles.json")))
    guard let model = try spawnModel(model: resolvedPaths(), litertLib: nil, dispatchDir: nil) as? any ChoosingModel else { throw SkyfallError("no model") }
    _ = try model.ensureReady()
    var tally: [String: (right: Int, unseen: Int, wrong: Int, count: Int)] = [:], times: [Double] = [], gates: [Double] = []
    for item in items {
        let text = try String(contentsOf: folder.appendingPathComponent(item.article + ".txt"), encoding: .utf8), whole = LongPage.tidied(text)
        let page = old ? String(whole.prefix(maxPageText)) : LongPage.passages(whole, for: item.ask, budget: budget, start: start)
        let started = DispatchTime.now(), p = try model.holdsAnswer(page, to: item.ask)
        gates.append(elapsedMsPublic(started))
        let said = p < ON_SCREEN_THRESHOLD ? "" : try model.answer(item.ask, from: page, progress: nil).text
        times.append(elapsedMsPublic(started))
        let plain = said.replacingOccurrences(of: "[\u{A0}\u{202F}]", with: " ", options: .regularExpression)
        let unseen = said.isEmpty || Eyes.missedIt(said) || said.contains("ne mentionne pas") || said.contains("ne précise pas") || said.contains("n'est pas mentionné")
        let right = item.must.isEmpty ? unseen : !unseen && plain.range(of: item.must, options: [.regularExpression, .caseInsensitive]) != nil
        var row = tally[item.split] ?? (0, 0, 0, 0)
        row.count += 1
        if right { row.right += 1 } else if unseen { row.unseen += 1 } else { row.wrong += 1 }
        tally[item.split] = row
        if verbose || !right { print("\(right ? "ok" : unseen ? "unseen" : "WRONG") \(item.split) \(item.article): \(item.ask) (\(String(format: "%.2f", p))) -> \(said.prefix(160))") }
    }
    for (split, row) in tally.sorted(by: { $0.key < $1.key }) { print("\(split): \(row.right) right, \(row.wrong) wrong, \(row.unseen) not found, of \(row.count)") }
    print("gate median \(Int(gates.sorted()[gates.count / 2])) ms")
    print("median \(Int(times.sorted()[times.count / 2])) ms, slowest \(Int(times.max() ?? 0)) ms")
}
