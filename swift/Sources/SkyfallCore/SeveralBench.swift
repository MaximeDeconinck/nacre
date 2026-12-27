import Foundation

/// Questions put to several pages or papers at once, as the tabs in front or
/// the quotes of a folder: bench/<language>/plusieurs.json. What the session
/// does with them once the tabs are read, without the tabs.
public func benchSeveral(verbose: Bool) throws {
    struct Page: Decodable { var name: String, text: String }
    struct Item: Decodable { var ask: String, must: String }
    struct Group: Decodable { var id: String, split: String, pages: [Page], items: [Item] }
    let groups = try JSONDecoder().decode([Group].self, from: Data(contentsOf: benchFolder().appendingPathComponent("plusieurs.json")))
    guard let model = try spawnModel(model: resolvedPaths(), litertLib: nil, dispatchDir: nil) as? any ChoosingModel else { throw SkyfallError("no model") }
    _ = try model.ensureReady()
    var tally: [String: (right: Int, count: Int)] = [:], times: [Double] = []
    for group in groups {
        let pages = group.pages.map(\.text)
        for item in group.items {
            let started = DispatchTime.now()
            var said: String?, by = "table"
            if ToolPick.asks(item.ask) || ToolPick.meansOneOfThem(item.ask) {
                (said, by) = (try OneByOne.answer(item.ask, group.pages.map { ($0.name, $0.text) }, model: model), "each")
                if said == nil { (said, by) = (try OpenTabs.answer(item.ask, pages: pages, front: nil, model: model), "read") }
            }
            if said == nil { (said, by) = (try OpenTabs.table(OpenTabs.read(item.ask) ?? OpenTabs.Wish(things: nil, columns: [], app: nil), pages: pages, model: model, front: pages[0]).map(OpenTabs.compared), "table") }
            times.append(elapsedMsPublic(started))
            let answer = (said ?? "").replacingOccurrences(of: "[\u{A0}\u{202F}]", with: " ", options: .regularExpression)
            let right = answer.range(of: "(?s)" + item.must, options: [.regularExpression, .caseInsensitive]) != nil
            tally[group.split, default: (0, 0)].count += 1
            if right { tally[group.split]!.right += 1 }
            if verbose || !right { print("\(right ? "ok" : "WRONG") \(group.id), \(by): \(item.ask) -> \(answer.replacingOccurrences(of: "\n", with: " / ").prefix(420))") }
        }
    }
    for (split, row) in tally.sorted(by: { $0.key < $1.key }) { print("\(split): \(row.right) of \(row.count)") }
    print("median \(Int(times.sorted()[times.count / 2])) ms, slowest \(Int(times.max() ?? 0)) ms")
}
