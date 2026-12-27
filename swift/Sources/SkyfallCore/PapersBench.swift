import Foundation

/// The two messy folders of bench/french/dossier.py.
public func benchPapers(folder: URL, split: String, verbose: Bool, namesOnly: Bool = false) throws {
    let data = try Data(contentsOf: folder.appendingPathComponent("attendu.json"))
    guard let items = (try JSONSerialization.jsonObject(with: data) as? [String: [[String: String]]])?[split],
        let model = try spawnModel(model: resolvedPaths(), litertLib: nil, dispatchDir: nil) as? any ChoosingModel else { throw SkyfallError("no list of files, or no model that chooses") }
    _ = try model.ensureReady()
    var started = DispatchTime.now()
    let papers = Paper.read(items.map { folder.appendingPathComponent(split).appendingPathComponent($0["name"] ?? "") })
    print(String(format: "read %d files in %.0f ms", papers.count, elapsedMsPublic(started)))
    started = .now()
    var right = 0, left = 0
    for (paper, item) in zip(papers, items) where !namesOnly {
        let picked = try Folders.pick(for: paper, model: model)
        if picked.folder == item["folder"] { right += 1 } else if picked.folder == nil { left += 1 }
        if verbose || picked.folder != item["folder"] {
            print(String(format: "%@ %.2f %@ -> %@ (%@) [%d signs]", picked.folder == item["folder"] ? "ok" : "NO", picked.p, item["name"] ?? "", picked.folder ?? "left there", item["folder"] ?? "", paper.text.count))
        }
    }
    print(String(format: "folders, %@: %d right, %d left where they are, of %d; %.0f ms", split, right, left, items.count, elapsedMsPublic(started)))
    // Names, then finding each one by what a person would say.
    started = .now()
    var named = 0, asked = 0, foundRight = 0, foundWrong = 0, taken: Set<String> = []
    func has(_ words: String, _ text: String) -> Bool { text.range(of: words, options: [.regularExpression, .caseInsensitive]) != nil }
    for (paper, item) in zip(papers, items) where item["words"]?.isEmpty == false {
        let name = try model.name(for: paper).map { PaperNames.free($0, ending: paper.url.pathExtension, taken: taken) }
        if let name { taken.insert(name.lowercased()) }
        let isRight = name.map { has(item["words"] ?? "", $0) } ?? false
        if isRight { named += 1 }
        asked += 1
        if verbose || !isRight { print("\(isRight ? "ok" : "NO") \(item["name"] ?? "") -> \(name ?? "no name")") }
    }
    print(String(format: "names, %@: %d right of %d; %.0f ms", split, named, asked, elapsedMsPublic(started)))
    if namesOnly { return }
    var maybe: [Bool: Int] = [:]
    started = .now()
    for item in items where item["ask"]?.isEmpty == false {
        let found = try PaperSearch.find(item["ask"] ?? "", in: papers, model: model)
        let name = found.index.map { papers[$0].url.lastPathComponent }
        if found.p < PaperSearch.threshold, name != nil { maybe[name == item["name"], default: 0] += 1; print(String(format: "?? %.2f %@ -> %@ (%@)", found.p, item["ask"] ?? "", name ?? "", item["name"] ?? "")); continue }
        if name == item["name"] { foundRight += 1 } else if name != nil { foundWrong += 1 }
        if verbose || name != item["name"] { print(String(format: "%@ %.2f %@ -> %@ (%@)", name == item["name"] ? "ok" : "NO", found.p, item["ask"] ?? "", name ?? "nothing", item["name"] ?? "")) }
    }
    var invented = 0
    print("maybe: \(maybe[true] ?? 0) right, \(maybe[false] ?? 0) wrong")
    let absent = Tongue.current == .english ? ["the marriage contract", "the photo of the dog", "the dentist's bill for the cat", "my passport", "the couscous recipe", "the floor plan of the basement", "the lyrics of the song", "the car registration", "the photo of the beach", "the swimming pool rules"] : ["le contrat de mariage", "la photo du chien", "la facture du dentiste pour le chat", "mon passeport", "la recette du couscous", "le plan de la cave", "les paroles de la chanson", "la carte grise", "la photo de la plage", "le règlement de la piscine"]
    for said in absent {
        let found = try PaperSearch.find(said, in: papers, model: model)
        if let index = found.index, found.p >= PaperSearch.threshold { invented += 1; print(String(format: "NO %.2f %@ -> %@ (not there)", found.p, said, papers[index].url.lastPathComponent)) } else if verbose { print(String(format: "ok %.2f %@ -> nothing", found.p, said)) }
    }
    print(String(format: "found, %@: %d right, %d wrong of %d, %d of %d that are not there; %.0f ms", split, foundRight, foundWrong, asked, invented, absent.count, elapsedMsPublic(started)))
}
