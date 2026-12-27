import Foundation

private struct Receipts: Decodable {
    struct One: Decodable { let file: String; let values: [String]? }
    let fields, list: [String]
    let papers: [One]
}

/// A form shown once with one document, then filled from the others: how many
/// values are right, how many are wrong, how many are left to the person.
/// Each of the first `lessons` documents is the one that is shown in turn.
public func benchShown(_ folder: URL, from start: Int = 0, lessons: Int, verbose: Bool) throws {
    setvbuf(stdout, nil, _IOLBF, 0)
    let set = try JSONDecoder().decode(Receipts.self, from: Data(contentsOf: folder.deletingPathExtension().appendingPathExtension("json")))
    guard let model = try spawnModel(model: resolvedPaths(), litertLib: nil, dispatchDir: nil) as? any ChoosingModel else { return print("this model chooses nothing") }
    let papers = set.papers.map { ($0, url: folder.appendingPathComponent($0.file), text: Paper.read(folder.appendingPathComponent($0.file), most: Paper.wholeText).text) }
    let labels = set.fields
    var right = 0, wrong = 0, left = 0, ignored = 0, toIgnore = 0, whole = 0, of = 0, judged = 0, unread = 0, spent: [Double] = []
    var asked = 0, guessed = 0, offered = 0, misled = 0, needless = 0
    for lesson in papers.filter({ $0.0.values != nil }).dropFirst(start).prefix(lessons) {
        let values = lesson.0.values!
        var steps = zip(labels, values).dropLast().map { Shown.Step(.write($1, field: $0), app: "com.apple.Safari", appName: "Safari") }
        steps.append(Shown.Step(.choose(values.last!, field: labels.last!, among: set.list), app: "com.apple.Safari", appName: "Safari"))
        let shown = try Shown(name: "déclarer mes soins", steps: steps).read(from: lesson.url, text: lesson.text).judging(lesson.text, model: model)
        if shown.steps.last?.source == .judged { judged += 1 }
        // As in the app: nothing ties the values to the document, so nothing is done for the others.
        guard !shown.blanks.isEmpty else { unread += 1; print("shown \(lesson.0.file): unread"); continue }
        print("shown \(lesson.0.file): \(shown.steps.map { "\($0.source)" }.joined(separator: " "))")
        for other in papers where other.url != lesson.url {
            let began = DispatchTime.now()
            let done = try shown.filled(from: other.text, shown: lesson.text, model: model)
            spent.append(elapsedMsPublic(began))
            // What the person is asked, and whether "oui" is the right answer.
            let gap = done.missing.isEmpty ? nil : try shown.gap(in: other.0.file, text: other.text, shown: lesson.text, done: done, model: model)
            if let gap {
                let truth = other.0.values.flatMap { values in labels.firstIndex(of: gap.field).map { values[$0] } }
                if truth == nil { needless += 1 } else { asked += 1 }
                if let guess = gap.guess, let truth { if guess == truth { guessed += 1 } else { misled += 1 } } else if let truth, gap.either.contains(truth) { offered += 1 }
                print("  asks \(gap.question)\(truth.map { gap.guess == $0 ? " yes" : gap.either.contains($0) ? " one of two" : " NO, \($0)" } ?? " (nothing to enter)")")
            }
            guard let wanted = other.0.values else {
                toIgnore += 1
                if done.missing.isEmpty { print("  MADE UP \(other.0.file)") } else { ignored += 1 }
                continue
            }
            var isWhole = done.missing.isEmpty
            if verbose { print("  \(other.0.file): \(try model.fill(Array(labels.dropLast()), from: other.text, like: (lesson.text, zip(labels, values).dropLast().map { ($0, $1) })).map { "\($0.label)=\($0.value)" })") }
            for step in done.steps {
                let (got, label) = switch step.act { case .write(let text, let field): (text, field); case .choose(let entry, let field, _): (entry, field); default: ("", "") }
                guard let index = labels.firstIndex(of: label) else { continue }
                if done.missing.contains(labels[index]) { left += 1; print("  left \(other.0.file) \(labels[index])"); continue }
                if got == wanted[index] { right += 1 } else { wrong += 1; isWhole = false; print("  WRONG \(other.0.file) \(labels[index]): \(got), not \(wanted[index])") }
            }
            of += 1
            whole += isWhole ? 1 : 0
        }
    }
    print("questions: \(asked) about documents to enter, the value proposed right \(guessed), wrong \(misled), one of two \(offered); \(needless) about documents with nothing to enter")
    print("values: \(right) right, \(wrong) wrong, \(left) left to the person; documents entirely right: \(whole)/\(of); documents with nothing to enter left alone: \(ignored)/\(toIgnore); list left to d1: \(judged)/\(lessons); documents shown that could not be read: \(unread); median \(Int(spent.sorted()[spent.count / 2])) ms a document")
}
