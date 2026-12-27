import Foundation
import SkyfallCore

/// What the speech engine makes of the phrases of bench/french/voix.json,
/// spoken by macOS into files: nothing is played aloud.
public func benchHeard(list: URL, sounds: URL, settles: Bool, verbose: Bool) async throws {
    struct Item: Decodable { var file: String, voice: String, said: String }
    let items = try JSONDecoder().decode([Item].self, from: Data(contentsOf: list)), given = ProcessInfo.processInfo.environment["SURVOLE_HINTS"]?.components(separatedBy: "|") ?? []
    // SURVOLE_HINTS="Nacre|Dis Nacre": words to expect, before the names of apps.
    let apps = Array((given + AppIndex.shared.spokenNames(limit: 100)).prefix(100))
    print("expecting first: \(apps.prefix(6).joined(separator: ", ")) (\(apps.count) in all)")
    func words(_ text: String) -> [String] { text.lowercased().replacingOccurrences(of: "\u{2019}", with: "'").split { !$0.isLetter && !$0.isNumber }.map(String.init) }
    func distance(_ a: [String], _ b: [String]) -> Int {
        var row = Array(0...b.count)
        for (i, x) in a.enumerated() {
            var last = row[0]
            row[0] = i + 1
            for (j, y) in b.enumerated() { (last, row[j + 1]) = (row[j + 1], min(row[j + 1] + 1, row[j] + 1, last + (x == y ? 0 : 1))) }
        }
        return row[b.count]
    }
    for voice in Set(items.map(\.voice)).sorted() {
        let items = items.filter { $0.voice == voice }
        var waits: [Double] = [], exact = 0, understood = 0, wrong = 0, count = 0
        for item in items {
            let engine = AppleSpeechEngine(language: "fr-FR", hints: apps)
            try await engine.start()
            let results = engine.results
            let reader = Task { () -> String in
                var done = "", partial = ""
                do { for try await result in results { if result.isFinal { done += " " + result.text; partial = "" } else { partial = result.text } } } catch {}
                return done + " " + partial
            }
            let samples = try WavFile.readMono16k(sounds.appendingPathComponent(item.file)).samples + [Float](repeating: 0, count: settles ? 8_000 : 24_000)
            for start in stride(from: 0, to: samples.count, by: 1600) {
                engine.analyze(samples: Array(samples[start..<min(start + 1600, samples.count)]))
                try await Task.sleep(for: .milliseconds(25))
            }
            if settles {
                let began = Date()
                await engine.settle()
                waits.append(Date().timeIntervalSince(began))
                try await Task.sleep(for: .milliseconds(20))
            } else { try await Task.sleep(for: .milliseconds(700)) }
            engine.stop()
            let text = await reader.value.trimmingCharacters(in: .whitespaces), heard = words(text), said = words(item.said), off = distance(said, heard)
            if off == 0 { exact += 1 }
            // As Nacre takes it: orders that sound alike, numbers as digits.
            let isUnderstood = words(CustomWords.apply(text, user: [:])) == said
            if isUnderstood { understood += 1 }
            (wrong, count) = (wrong + off, count + said.count)
            if verbose || !isUnderstood { print("\(isUnderstood ? "ok" : "NO") \(item.voice): \(item.said) -> \(heard.joined(separator: " "))") }
        }
        if let slowest = waits.max() { print(String(format: "final words after the key: median %.0f ms, slowest %.0f ms", waits.sorted()[waits.count / 2] * 1000, slowest * 1000)) }
        print(String(format: "== %@: %d of %d phrases heard word for word, %d once homophones are read, %.1f %% of the words wrong", voice, exact, items.count, understood, 100 * Double(wrong) / Double(count)))
    }
}
