import Foundation

/// The names a shop gave for each thing of a list, and which of them will do:
/// bench/habitudes/courses.json.
private struct Shelf: Decodable { var site: String, wanted: String, things: [String], good: [Int] }

public func benchEach(_ file: URL, verbose: Bool) throws {
    let shelves = try JSONDecoder().decode([Shelf].self, from: Data(contentsOf: file))
    guard let model = try spawnModel(model: resolvedPaths(), litertLib: nil, dispatchDir: nil) as? any ChoosingModel else { return print("this model chooses nothing") }
    var right = 0, wrong = 0, left = 0, first = 0, spent: [Double] = []
    for shelf in shelves {
        let began = DispatchTime.now(), pick = try Shown.pick(shelf.wanted, among: shelf.things, model: model)
        spent.append(elapsedMsPublic(began))
        let isRight = pick.map(shelf.good.contains) ?? shelf.good.isEmpty
        if isRight { right += 1 } else if pick == nil { left += 1 } else { wrong += 1 }
        first += (shelf.things.isEmpty ? shelf.good.isEmpty : shelf.good.contains(0)) ? 1 : 0
        print("\(isRight ? "ok  " : "MISS") \(shelf.site) | \(shelf.wanted) | \(pick.map { shelf.things[$0] } ?? "left to the person")")
        guard verbose else { continue }
        let list = Shown.fitting(shelf.wanted, among: shelf.things)
        guard !list.places.isEmpty else { continue }
        let ranked = try Shown.rank(shelf.wanted, among: list.places.map { shelf.things[$0] }, model: model)
        for (place, p) in zip(list.places, ranked) { print(String(format: "       %.2f %@ ", p, shelf.good.contains(place) ? "+" : "-") + shelf.things[place]) }
    }
    print("right \(right)/\(shelves.count), wrong \(wrong), left \(left); the first of the page would be right \(first)/\(shelves.count); median \(Int(spent.sorted()[spent.count / 2])) ms")
}
