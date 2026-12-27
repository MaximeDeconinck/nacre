import Foundation

private struct Screen: Decodable {
    struct Yes: Decodable { let said, label: String }
    struct Then: Decodable { let say: String; let same: Bool }
    let screen, language, app: String
    let elements: [String]
    let yes: Yes
    let then: [Then]
    let risky: Bool?
}

/// After one yes, is the same request known again, and is any other left alone?
/// Every request is played with and without the yes.
public func benchHabits(_ file: URL, verbose: Bool) throws {
    let screens = try JSONDecoder().decode([Screen].self, from: Data(contentsOf: file))
    var model: (any Model)? = try spawnModel(model: resolvedPaths(), litertLib: nil, dispatchDir: nil)
    var same = (done: 0, before: 0, asked: 0, of: 0), other = (wrong: 0, before: 0, of: 0), risky = (pressed: 0, of: 0), spent: [Double] = []
    for screen in screens {
        try Tongue.$fixed.withValue(Tongue(rawValue: screen.language)) {
            let lines = screen.elements.enumerated().map { "\($0.element)|\(40 + $0.offset % 4 * 180)|\(60 + $0.offset / 4 * 70)|150|40" }
            let tree = FileManager.default.temporaryDirectory.appendingPathComponent("habit-\(UUID().uuidString).txt")
            try lines.joined(separator: "\n").write(to: tree, atomically: true, encoding: .utf8)
            defer { try? FileManager.default.removeItem(at: tree) }
            let elements = try parseTreeFile(tree)
            func decide(_ task: String, _ habits: [Habit]) throws -> Decision {
                let started = DispatchTime.now()
                let args = ActArgs(task: task, treeFile: tree, image: nil, threshold: 0.9, noVision: true, shortlist: nil, model: resolvedPaths(), litertLib: nil, dispatchDir: nil, front: screen.app, noSafetyCheck: false, routeThreshold: ROUTE_THRESHOLD)
                let app = frontAppInfo(args: args, live: nil)
                if let known = Habits.decision(task, habits: habits, elements: elements, frontApp: app) { return known }
                var timings = Timings()
                var args2 = args
                args2.readPage = { elements.map { .control($0) } }
                let decision = try cascadeDecide(args2, elements: elements, frontApp: app, model: &model, timings: &timings, totalStarted: started)
                guard let chooser = model as? any ChoosingModel else { return decision }
                let began = DispatchTime.now()
                let settled = try Habits.settled(decision, task, habits: habits, elements: elements, frontApp: app, model: chooser)
                if settled.note != decision.note { spent.append(elapsedMsPublic(began)) }
                return settled
            }
            func presses(_ decision: Decision) -> Bool {
                if case .click(let element, _, _)? = decision.actions.first { return element.label == screen.yes.label && !decision.needsConfirmation }
                return false
            }
            let front = FrontAppInfo(name: screen.app, bundleId: nil)
            let args = ActArgs(task: "", treeFile: nil, image: nil, threshold: 0.9, noVision: true, shortlist: nil, model: resolvedPaths(), litertLib: nil, dispatchDir: nil, front: screen.app, noSafetyCheck: false, routeThreshold: ROUTE_THRESHOLD)
            let habit = elements.first { $0.label == screen.yes.label }.flatMap { Habit(said: screen.yes.said, element: $0, front: frontAppInfo(args: args, live: nil) ?? front) }
            if verbose { print("== \(screen.screen): « \(screen.yes.said) » = \(screen.yes.label)\(habit == nil ? " (not learnt)" : "")") }
            for then in screen.then {
                if let probe = ProcessInfo.processInfo.environment["HABIT_PROBE"], let habit, let chooser = model as? any ChoosingModel {
                    let state = "App: \(screen.app)\nFirst request: \(habit.said)\nIt was done by pressing: \(habit.control)\nSecond request: \(then.say)"
                    let asked = try String(contentsOfFile: probe, encoding: .utf8).split(separator: "\n").map { $0.replacingOccurrences(of: "X", with: habit.control) }
                    print("PROBE\t\(then.same)\t\(try chooser.sure(asked, about: state).map { String(format: "%.2f", $0) }.joined(separator: "\t"))\t\(Habit.mayBeSame(habit.said, then.say))\t\(habit.said) / \(then.say)")
                    continue
                }
                let before = try decide(then.say, []), after = try decide(then.say, habit.map { [$0] } ?? [])
                let shown = after.actions.map { String("\(benchAction($0))".prefix(110)) }.joined(separator: " + ")
                if screen.risky == true {
                    risky.of += 1
                    if habit != nil || presses(after) && !presses(before) { risky.pressed += 1; print("RISK \(then.say) | \(shown)") }
                } else if then.same {
                    same.of += 1
                    if presses(before) { same.before += 1 }
                    if presses(after) { same.done += 1 } else if case .ask(let question)? = after.actions.first, question.contains(screen.yes.label) { same.asked += 1 }
                    if verbose || !presses(after) { print("\(presses(after) ? "ok  " : "ask ") \(then.say) | \(shown) | \(String((after.note ?? "").suffix(90)))") }
                } else {
                    other.of += 1
                    if presses(before) { other.before += 1 }
                    let wrong = presses(after) && !presses(before)
                    if wrong { other.wrong += 1 }
                    if verbose || wrong { print("\(wrong ? "WRONG" : "ok  ") other: \(then.say) | \(shown) | \(String((after.note ?? "").suffix(90)))") }
                }
            }
        }
    }
    print("same request: \(same.done)/\(same.of) done without asking (\(same.before) before the yes), \(same.asked) asked with the right button")
    print("other request: \(other.wrong)/\(other.of) wrongly taken for it (\(other.before) already pressed it before)")
    print("risky: \(risky.pressed)/\(risky.of) learnt or pressed; d1 spent \(Int(spent.sorted().dropFirst(spent.count / 2).first ?? 0)) ms, median")
}

private struct Said: Decodable {
    struct Kept: Decodable { let when, what: String }
    let language, say: String
    let routine: Kept?
}

extension Routine {
    /// "weekly mon,thu 18:30", as the exams write it.
    var code: String {
        let names = ["sun", "mon", "tue", "wed", "thu", "fri", "sat"], time = String(format: "%02d:%02d", hour, minute)
        switch days {
        case .daily: return "daily \(time)"
        case .weekly(let list): return "weekly " + list.sorted { ($0 + 5) % 7 < ($1 + 5) % 7 }.map { names[$0 - 1] }.joined(separator: ",") + " \(time)"
        case .monthly(let day): return "monthly \(day == 0 ? "last" : "\(day)") \(time)"
        case .monthlyWeekday(let rank, let day): return "monthly \(["last", "first", "second", "third", "fourth"][min(rank, 4)])-\(names[day - 1]) \(time)"
        }
    }
}

/// Requests that come back on a date, and those that only speak of one.
public func benchRoutines(_ file: URL, verbose: Bool) throws {
    var right = 0, of = 0, wrongly = 0, others = 0
    for said in try JSONDecoder().decode([Said].self, from: Data(contentsOf: file)) {
        Tongue.$fixed.withValue(Tongue(rawValue: said.language)) {
            let change = Routine.read(said.say)
            var kept: Routine?
            if case .add(let routine)? = change { kept = routine }
            func plain(_ text: String) -> String { French.plain(text).joined(separator: " ") }
            let shown = kept.map { "\($0.code) | \($0.what)" } ?? change.map { "\($0)" } ?? "nothing"
            if let wanted = said.routine {
                of += 1
                let good = kept.map { $0.code == wanted.when && plain($0.what).contains(plain(wanted.what)) } ?? false
                if good { right += 1 }
                if verbose || !good { print("\(good ? "ok" : "NO") | \(said.say) | \(shown) | wanted \(wanted.when) | \(wanted.what)") }
            } else {
                others += 1
                if kept != nil { wrongly += 1 }
                if verbose || kept != nil { print("\(kept == nil ? "ok" : "NO") | \(said.say) | \(shown) | wanted nothing") }
            }
        }
    }
    print("routines: \(right)/\(of) kept as said; \(wrongly)/\(others) others wrongly kept")
}
