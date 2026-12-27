import Foundation

/// The pictures of bench/french/tableaux.py against what they say.
public func benchPictures(folder: URL, verbose: Bool) async throws {
    struct Wanted: Decodable { var tables: [String: [[String]]], texts: [String: [String]] }
    let wanted = try JSONDecoder().decode(Wanted.self, from: Data(contentsOf: folder.appendingPathComponent("attendu.json")))
    let model = try spawnModel(model: resolvedPaths(), litertLib: nil, dispatchDir: nil) as? any ChoosingModel
    _ = try model?.ensureReady()
    func plain(_ text: String) -> String { text.filter { !$0.isWhitespace }.replacingOccurrences(of: "’", with: "'") }
    var cells = 0, right = 0, unread = 0, lines = 0, rightLines = 0
    for name in (Array(wanted.tables.keys) + Array(wanted.texts.keys)).sorted() {
        let picture = try Data(contentsOf: folder.appendingPathComponent(name + ".png")), started = DispatchTime.now()
        let read = try await PictureText.read(picture) { cell in try? model?.look(PictureText.cellQuestion, at: cell, progress: nil).text }
        let ms = elapsedMsPublic(started)
        if let rows = wanted.tables[name] {
            let found = read.tables.first?.rows ?? []
            unread += read.tables.first?.unread ?? 0
            for (r, row) in rows.enumerated() {
                for (c, cell) in row.enumerated() {
                    let said = found.indices.contains(r) && found[r].indices.contains(c) ? found[r][c] : ""
                    cells += 1
                    if plain(said) == plain(cell) { right += 1 } else { print("   \(name) \(r),\(c): \(cell) -> \(said)") }
                }
            }
        }
        for line in wanted.texts[name] ?? [] {
            lines += 1
            if plain(read.text).contains(plain(line)) { rightLines += 1 } else { print("   \(name): \(line)") }
        }
        print("\(name): \(Int(ms)) ms")
        if verbose { print(read.tables.first?.tabbed ?? read.text) }
    }
    print("cells: \(right) of \(cells), said to be unread \(unread); lines: \(rightLines) of \(lines)")
}
