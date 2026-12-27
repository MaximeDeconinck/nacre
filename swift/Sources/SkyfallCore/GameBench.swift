import Foundation

private struct Page: Decodable { let title, page, say: String; let wanted, language: String? }

/// Does d1 read from the rules how a game is played, and leave alone a page
/// that is no such game?
public func benchGames(_ file: URL) throws {
    let pages = try JSONDecoder().decode([Page].self, from: Data(contentsOf: file))
    guard let model = try spawnModel(model: resolvedPaths(), litertLib: nil, dispatchDir: nil) as? any ChoosingModel else { return print("this model chooses nothing") }
    var games = (right: 0, wrong: 0, none: 0, of: 0), others = (left: 0, of: 0), spent: [Double] = []
    for page in pages {
        try Tongue.$fixed.withValue(page.language == "english" ? .english : .french) {
            let began = DispatchTime.now(), ranked = try Game.ranks(page.say, title: page.title, page: page.page, model: model)
            spent.append(elapsedMsPublic(began))
            let read = Game.chosen(ranked), isRight = read?.game.rawValue == page.wanted
            if page.wanted == nil { others.of += 1; others.left += read == nil ? 1 : 0 } else {
                games.of += 1
                if read == nil { games.none += 1 } else if isRight { games.right += 1 } else { games.wrong += 1 }
            }
            let top = zip(Game.allCases.map(\.rawValue), ranked.options).sorted { $0.1 > $1.1 }.prefix(3).map { String(format: "%@ %.2f", $0.0, $0.1) }.joined(separator: ", ")
            print("\(isRight ? "ok  " : "MISS") \(page.title) | wanted \(page.wanted ?? "nothing") | \(top) | none \(String(format: "%.2f", ranked.none))\(Game.isAsked(page.say) ? "" : " | not heard as a game")")
        }
    }
    print("games: \(games.right)/\(games.of), \(games.none) not recognised, \(games.wrong) taken for another; other pages left alone: \(others.left)/\(others.of); median \(Int(spent.sorted()[spent.count / 2])) ms")
}
