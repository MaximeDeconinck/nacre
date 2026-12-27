import Foundation

/// The two messy folders of bench/french/dossier.py, looked for through the
/// index of macOS: `folder` has to be somewhere it reads. Only files of that
/// folder are ever printed.
public func benchFinder(folder: URL, answers: URL, everywhere: Bool, verbose: Bool) throws {
    guard let all = try JSONSerialization.jsonObject(with: Data(contentsOf: answers)) as? [String: [[String: String]]],
        let model = try spawnModel(model: resolvedPaths(), litertLib: nil, dispatchDir: nil) as? any ChoosingModel else { throw SkyfallError("no list of files, or no model that chooses") }
    _ = try model.ensureReady()
    setvbuf(stdout, nil, _IOLBF, 0)
    let scope = everywhere ? [FileManager.default.homeDirectoryForCurrentUser] : [folder]
    // The first text read in a picture takes macOS several seconds; the app
    // has done it long before a request.
    _ = Paper.read(FileFinder.pictures(in: [folder], but: []))
    func shown(_ url: URL?) -> String { url.map { $0.path.hasPrefix(folder.path) ? $0.lastPathComponent : "(another file)" } ?? "nothing" }
    for (split, items) in all.sorted(by: { $0.key < $1.key }) {
        var among = 0, picked = 0, wrong = 0, count = 0, whole: [Double] = []
        for item in items where item["ask"]?.isEmpty == false {
            let ask = item["ask"] ?? "", name = item["name"] ?? ""
            count += 1
            let started = DispatchTime.now(), result = FileFinder.look(for: ask, in: scope, reads: !everywhere, model: model)
            whole.append(elapsedMsPublic(started))
            func isIt(_ url: URL?) -> Bool { url?.path == folder.appendingPathComponent(split).appendingPathComponent(name).path }
            if result.others.contains(where: { isIt($0) }) { among += 1 }
            if isIt(result.url) { picked += 1 } else if result.url != nil { wrong += 1 }
            if verbose || !isIt(result.url) { print(String(format: "%@ %.2f %@ -> %@ (%@)", isIt(result.url) ? "ok" : "NO", result.p, ask, shown(result.url), name), result.others.map { shown($0) }.joined(separator: " | ")) }
        }
        print(String(format: "%@: %d right, %d wrong, of %d, %d in the three best; median %.0f ms, slowest %.0f ms", split, picked, wrong, count, among, whole.sorted()[whole.count / 2], whole.max() ?? 0))
    }
    let absent = ["le contrat de mariage", "la photo du chien", "la facture du dentiste pour le chat", "la recette du couscous", "le plan de la cave", "les paroles de la chanson", "mon passeport", "la facture du garage", "mon diplôme du bac", "le devis de la cuisine", "la notice du vélo", "le contrat de la nounou", "mes résultats d'anglais", "la recette du tiramisu", "mon relevé de points", "la garantie du téléphone"]
    var invented = 0
    for ask in absent where !everywhere {
        let result = FileFinder.look(for: ask, in: scope, model: model)
        if verbose { print(String(format: "   absent %.2f %@ (%@)", result.p, ask, shown(result.others.first))) }
        if let url = result.url { invented += 1; print(String(format: "NO %.2f %@ -> %@ (not there)", result.p, ask, shown(url))) }
    }
    if !everywhere { print("invented: \(invented) of \(absent.count)") }
}
