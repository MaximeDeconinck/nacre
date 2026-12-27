import Foundation

// ---------------------------------------------------------------------------
// skyfall bench questions: French questions about recorded pages.
//
// The whole way: d1 has to see that it is a question and that the page holds
// the answer, then LFM3 writes it. An answer is right when it holds one
// spelling of every value it needs and none it must not name. "missing"
// questions are right when Nacre says that it does not see it.
// ---------------------------------------------------------------------------

private func plain(_ text: String) -> String {
    text.lowercased().folding(options: .diacriticInsensitive, locale: Locale(identifier: "fr"))
        .replacingOccurrences(of: "\u{2019}", with: "'").replacingOccurrences(of: "\u{A0}", with: " ")
        .replacingOccurrences(of: "\u{202F}", with: " ")
}

public func benchQuestions(split: String, out: URL?, verbose: Bool) throws {
    let root = benchFolder()
    let data = try Data(contentsOf: root.appendingPathComponent("questions.json"))
    guard let questions = (try JSONSerialization.jsonObject(with: data) as? [String: Any])?["questions"] as? [[String: Any]]
    else { throw SkyfallError("bench/french/questions.json is not what it should be") }
    var model: (any Model)? = try spawnModel(model: resolvedPaths(), litertLib: nil, dispatchDir: nil)
    _ = try model?.ensureReady()
    var tally: [String: [String: Int]] = [:], totals: [Double] = [], firsts: [Double] = [], lines: [String] = []
    for item in questions where item["split"] as? String == split {
        guard let text = item["text"] as? String, let screen = item["screen"] as? String, let kind = item["kind"] as? String,
            let must = item["must"] as? [[String]], let mustNot = item["must_not"] as? [String]
        else { throw SkyfallError("a French question lacks a field") }
        let tree = root.appendingPathComponent("screens/\(screen).txt")
        let elements = try parseTreeFile(tree)
        var args = ActArgs(
            task: text, treeFile: tree, image: nil, threshold: 0.9, noVision: true, shortlist: nil, model: resolvedPaths(),
            litertLib: nil, dispatchDir: nil, front: item["front"] as? String
        )
        args.readPage = { elements.map { .control($0) } }
        let started = DispatchTime.now()
        let decision = try cascadeRun(args, model: &model)
        let total = elapsedMsPublic(started)
        var said = "", outcome = "no answer"
        if case .answer(let answer)? = decision.actions.first {
            said = answer
            let words = plain(answer), unseen = plain(answer).contains(Tongue.say("ne le vois pas", "don't see that"))
            let isRight = must.allSatisfy { $0.contains { words.contains(plain($0)) } } && !mustNot.contains { words.contains(plain($0)) }
            outcome = kind == "missing" ? (unseen ? "right" : "wrong") : unseen ? "unseen" : isRight ? "right" : "wrong"
            totals.append(total)
            if let first = decision.timings.firstTextMs { firsts.append(first) }
        }
        tally[kind, default: [:]][outcome, default: 0] += 1
        if verbose, outcome != "right" { print("\(outcome) \(kind): \(text)\n    \(said) \(decision.actions.first.map { "\($0)".prefix(60) } ?? "") \(decision.note ?? "")") }
        let line: [String: Any] = ["id": item["id"] ?? "", "outcome": outcome, "answer": said, "ms": total]
        lines.append(String(decoding: try JSONSerialization.data(withJSONObject: line, options: .sortedKeys), as: UTF8.self))
    }
    print("questions, \(split): right / wrong / wrongly unseen / no answer")
    for kind in tally.keys.sorted() {
        let row = tally[kind] ?? [:]
        print("  \(kind): \(row["right"] ?? 0) / \(row["wrong"] ?? 0) / \(row["unseen"] ?? 0) / \(row["no answer"] ?? 0)")
    }
    let sorted = totals.sorted(), begun = firsts.sorted()
    if let slowest = sorted.last { print(String(format: "whole answer: median %.0f ms, slowest %.0f ms", sorted[sorted.count / 2], slowest)) }
    if !begun.isEmpty { print(String(format: "first words: median %.0f ms", begun[begun.count / 2])) }
    if let out { try (lines.joined(separator: "\n") + "\n").write(to: out, atomically: true, encoding: .utf8) }
}

/// Times in the file are moved so that its last line is a minute old.
public func benchHistory(history: URL, questions: URL) throws {
    let read = ISO8601DateFormatter()
    var steps = try String(contentsOf: history, encoding: .utf8).split(separator: "\n").compactMap { line -> PastStep? in
        guard let row = try JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any], let time = (row["timestamp"] as? String).flatMap(read.date(from:)) else { return nil }
        return PastStep(
            time: time, request: row["request"] as? String ?? "", action: row["action"] as? String ?? "", target: row["target"] as? String,
            app: row["app"] as? String, result: row["result"] as? String ?? ""
        )
    }
    let shift = Date().addingTimeInterval(-60).timeIntervalSince(steps.last?.time ?? Date())
    for index in steps.indices { steps[index].time += shift }
    var model: (any Model)? = try spawnModel(model: resolvedPaths(), litertLib: nil, dispatchDir: nil)
    _ = try model?.ensureReady()
    let tree = benchFolder().appendingPathComponent("screens/\(try FileManager.default.contentsOfDirectory(atPath: benchFolder().appendingPathComponent("screens").path).sorted()[0])")
    for question in try String(contentsOf: questions, encoding: .utf8).split(separator: "\n").map(String.init) {
        var args = ActArgs(
            task: question, treeFile: tree, image: nil, threshold: 0.9, noVision: true, shortlist: nil, model: resolvedPaths(),
            litertLib: nil, dispatchDir: nil, front: "Safari"
        )
        args.readHistory = { [steps] in steps }
        let started = DispatchTime.now(), decision: Decision
        var timings = Timings()
        let elements = try parseTreeFile(tree)
        if let quick = cascadeRules(args, elements: elements, frontApp: FrontAppInfo(name: "Safari", bundleId: "com.apple.Safari"), timings: &timings, totalStarted: started) {
            decision = quick
        } else { decision = try cascadeRun(args, model: &model) }
        let said = if case .answer(let text)? = decision.actions.first { text } else { "[\(decision.actions.first.map { "\($0)" } ?? "nothing")]" }
        print(String(format: "%@\n   %@\n   (%.0f ms, %@)", question, said, elapsedMsPublic(started), decision.note ?? ""))
        if let facts = recallFacts(args)?.facts, ProcessInfo.processInfo.environment["FACTS"] != nil { print(facts, (try? (model as? any ChoosingModel)?.recall(question, facts: facts).text) ?? "") }
    }
}
