import Foundation

/// Counting, comparing and multiplying on pages (bench/french/nombres.json).
/// `plain`: what the writer says without the code of Counting and Recipe.
public func benchNumbers(plain: Bool, verbose: Bool) throws {
    struct Item: Decodable { var ask: String, must: String }
    struct Page: Decodable { var id: String, split: String, text: String, items: [Item] }
    let pages = try JSONDecoder().decode([Page].self, from: Data(contentsOf: benchFolder().appendingPathComponent("nombres.json")))
    guard let model = try spawnModel(model: resolvedPaths(), litertLib: nil, dispatchDir: nil) as? any ChoosingModel else { throw SkyfallError("no model") }
    _ = try model.ensureReady()
    var tally: [String: (right: Int, count: Int)] = [:], times: [Double] = []
    for page in pages {
        // The names in the lists stand on lines of their own.
        let elements = page.text.split(separator: "\n").enumerated().map { Element(id: "\($0.offset)", role: "AXStaticText", label: String($0.element), x: 0, y: Double($0.offset) * 20, width: 100, height: 20, enabled: true) }
        for item in page.items {
            let started = DispatchTime.now()
            var said: String?, by = "code"
            if !plain {
                said = Counting.answer(item.ask, elements: elements, page: { page.text })
                if said == nil { said = try Recipe.answer(item.ask, page: { page.text }) { try model.table($0, from: $1) } }
                if said == nil { said = try Counting.extreme(item.ask, page: page.text) { try model.table($0, from: $1) } }
            }
            if said == nil { (said, by) = (try model.answer(item.ask, from: page.text, progress: nil).text, "writer") }
            times.append(elapsedMsPublic(started))
            let answer = (said ?? "").replacingOccurrences(of: "[\u{A0}\u{202F}]", with: " ", options: .regularExpression).replacingOccurrences(of: "\u{2019}", with: "'")
            let right = answer.range(of: item.must, options: [.regularExpression, .caseInsensitive]) != nil
            tally[page.split, default: (0, 0)].count += 1
            if right { tally[page.split]!.right += 1 }
            if verbose || !right { print("\(right ? "ok" : "WRONG") \(page.id), \(by): \(item.ask) -> \(answer.prefix(260))") }
        }
    }
    for (split, row) in tally.sorted(by: { $0.key < $1.key }) { print("\(split): \(row.right) of \(row.count)") }
    print("median \(Int(times.sorted()[times.count / 2])) ms, slowest \(Int(times.max() ?? 0)) ms")
}
