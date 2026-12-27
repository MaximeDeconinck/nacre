import Foundation

/// Mistakes corrected in sentences (bench/french/fautes.json). `plain`: with
/// the model alone, without the dictionary.
public func benchSpelling(plain: Bool) throws {
    struct Item: Decodable { var split: String, text: String, right: String }
    let items = try JSONDecoder().decode([Item].self, from: Data(contentsOf: benchFolder().appendingPathComponent("fautes.json")))
    guard let model = try spawnModel(model: resolvedPaths(), litertLib: nil, dispatchDir: nil) as? D1Model else { throw SkyfallError("no model") }
    _ = try model.ensureReady()
    // A straight apostrophe is no mistake.
    func same(_ a: String, _ b: String) -> Bool { a.replacingOccurrences(of: "\u{2019}", with: "'") == b.replacingOccurrences(of: "\u{2019}", with: "'") }
    var tally: [String: (mistakes: Int, fixed: Int, harmed: Int)] = [:]
    for item in items {
        let dictionary = plain ? nil : Proofread.Lexicon.of(item.text)
        let wrote = try model.proofread(item.text) ?? item.text
        let said = Proofread.changes(in: item.text, from: wrote, dictionary: dictionary).reversed().reduce(item.text) { ($0 as NSString).replacingCharacters(in: $1.range, with: $1.new) }
        let (was, now, right) = (Proofread.words(item.text), Proofread.words(said), Proofread.words(item.right))
        var row = tally[item.split] ?? (0, 0, 0), notes: [String] = []
        // A word too many or too few: the sentence counts as one mistake.
        guard was.count == right.count, now.count == right.count else {
            row.mistakes += 1
            if same(said, item.right) { row.fixed += 1 } else { print("\(item.split): \(same(said, item.text) ? "left" : "HARM") | \(item.text) -> \(said)") }
            tally[item.split] = row
            continue
        }
        for index in was.indices {
            if !same(was[index].text, right[index].text) {
                row.mistakes += 1
                if same(now[index].text, right[index].text) { row.fixed += 1; continue }
            }
            // Changed to something that is not right: worse than left alone.
            if !same(now[index].text, was[index].text) { row.harmed += 1; notes.append("HARM \(was[index].text) -> \(now[index].text)") }
            else if !same(was[index].text, right[index].text) { notes.append("left \(was[index].text)") }
        }
        tally[item.split] = row
        if !notes.isEmpty { print("\(item.split): \(notes.joined(separator: ", ")) | \(item.text)") }
    }
    for (split, row) in tally.sorted(by: { $0.key < $1.key }) { print("\(split): \(row.fixed) of \(row.mistakes) mistakes corrected, \(row.harmed) words made wrong") }
}
