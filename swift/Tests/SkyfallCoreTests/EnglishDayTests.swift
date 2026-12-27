import Foundation
import Testing
@testable import SkyfallCore

/// The small things of a day, asked in English: hours, sums, timers, errands.
@Suite struct EnglishDayTests {
    /// Friday 25 December 2026, ten in the morning.
    private let now = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 25, hour: 10))!
    private func english<T>(_ body: () throws -> T) rethrows -> T { try Tongue.$fixed.withValue(.english, operation: body) }
    private func plan(_ said: String, in app: String = "com.apple.Safari", _ elements: [Element] = []) -> InstantPlan? {
        english { Everyday.instant(said, elements: elements, front: FrontAppInfo(name: app, bundleId: app, title: ""), now: now) }
    }
    private func control(_ said: String) -> MacControl? {
        guard case .openURL(let url, _)? = plan(said)?.steps.first else { return nil }
        return MacControl(address: url)
    }
    private func answer(_ said: String) -> String? {
        guard case .answer(let text)? = plan(said)?.steps.first else { return nil }
        return text
    }

    @Test("Timers and alarms", arguments: [
        ("give me ten minutes on the timer", MacControl.timer(seconds: 600)), ("egg timer, four and a half minutes", .timer(seconds: 270)), ("how much longer on the timer", .timeLeft),
        ("put an alarm on for half six tomorrow morning", .timer(seconds: 73_800)), ("set a timer for an hour and a half", .timer(seconds: 5400)), ("cancel the timer", .stopTimers),
    ]) func timers(said: String, control: MacControl) { #expect(self.control(said) == control, "\(said)") }

    @Test("Sums the code works out", arguments: [
        ("what's 20% off 65 dollars", "$52"), ("18% tip on 74 dollars", "$87.32"), ("split 96 pounds three ways", "£32"), ("there are four of us and the bill is 90 pounds, how much each", "£22.50"),
        ("what's 37.5 in Fahrenheit", "99.5"), ("six foot two in centimetres", "187.96"), ("eleven stone four in kilos", "71.67"), ("a coat at ninety dollars with thirty percent off", "$63"),
    ]) func sums(said: String, holds: String) { #expect(answer(said)?.contains(holds) == true, "\(said): \(answer(said) ?? "nothing")") }

    @Test func halfSixIsAnHour() {
        english {
            #expect(English.sumKeys("half six") == nil && English.sumKeys("what's 20% off 65 dollars") == nil)
            #expect(English.sumKeys("half of sixty") != nil && English.sumKeys("what's 350 plus 20 percent") != nil && English.sumKeys("what's 20 percent of 65") != nil)
        }
    }

    @Test("Days", arguments: [("what's the date a week on Friday", "8 January"), ("what day is it in three weeks", "15 January"), ("what day will it be tomorrow week", "2 January")])
    func ahead(said: String, day: String) {
        let shown = answer(said) ?? "nothing"
        #expect(shown.contains(day) || shown.contains(day.split(separator: " ").reversed().joined(separator: " ")), "\(said): \(shown)")
    }
    @Test("A weekday and its number", arguments: [("Tuesday the 12th at quarter to four", 1, 12), ("the 3rd at nine", 1, 3), ("Monday the 28th", 12, 28), ("Friday", 1, 1)])
    func numbered(said: String, month: Int, day: Int) throws {
        let date = try #require(english { Relay.englishDate(said, now: now) })
        #expect(Calendar.current.component(.month, from: date) == month && Calendar.current.component(.day, from: date) == day, "\(said): \(date)")
    }
    @Test("Both ends of an hour", arguments: [
        ("tomorrow from 2 to 3", "tomorrow from 2:00 pm to 3:00 pm"), ("tomorrow from 9 to 11", "tomorrow from 9:00 am to 11:00 am"), ("tomorrow from 11 to 1", "tomorrow from 11:00 am to 1:00 pm"), ("tomorrow between 10 am and noon", "tomorrow from 10:00 am to 12:00 pm"),
        ("tomorrow from ten to five", "tomorrow from 10:00 am to 5:00 pm"), ("tomorrow from 6 to 8 pm", "tomorrow from 6:00 pm to 8:00 pm"), ("tomorrow at ten to five", "tomorrow at 4:50 pm"), ("tomorrow at half past two", "tomorrow at 2:30 pm"), ("tomorrow 2 pm to 3", "tomorrow from 2:00 pm to 3:00 pm"), ("tomorrow 9:30-11", "tomorrow from 9:30 am to 11:00 am"), ("tomorrow from noon to 2", "tomorrow from 12:00 pm to 2:00 pm"),
    ]) func spans(said: String, shown: String) { #expect(english { Everyday.englishDated(said, now: now, inFrench: false) } == shown, "\(said)") }
    @Test func aFloorIsNoDay() { #expect(english { Relay.englishDate("the 12th floor", now: now) } == nil) }

    @Test("Errands for the web, and not", arguments: [
        ("find me cheap flights to Porto in April", "cheap%20flights%20to%20Porto"), ("find me a plumber in Leeds", "plumber%20in%20Leeds"), ("play some Nina Simone on YouTube", "youtube.com/results"),
        ("how long would it take me to walk to the British Library", "travelmode=walking"),
    ]) func errands(said: String, address: String) {
        guard case .openURL(let url, _)? = plan(said)?.steps.first else { Issue.record("\(said): no page"); return }
        #expect(url.contains(address), "\(said): \(url)")
    }
    @Test("What is on the page or in a folder is not looked up", arguments: ["find me the reply button", "find a file about taxes", "find me that email from Ana"])
    func here(said: String) { if case .openURL(let url, _)? = plan(said)?.steps.first { #expect(!url.contains("google.com/search"), "\(said): \(url)") } }

    // MARK: Never in haste

    @Test func whatCannotBeUndone() {
        #expect(answer("erase my hard drive")?.contains("don\u{2019}t erase disks") == true)
        #expect(plan("bin this email", in: "com.apple.mail")?.confirmation == true)
        english {
            #expect(!Project.englishMayBe("wipe the whole lot") && !English.mayGuess("wipe the lot") && !English.mayGuess("the blue one"))
            #expect(English.mayGuess("the settings of this page"))
        }
    }
    @Test("Another tone is refused in words, not by a menu", arguments: ["make this friendlier", "make it shorter", "make it sound more polite", "rewrite this email", "can you make it a bit more formal"])
    func tones(said: String) { #expect(plan(said, in: "com.apple.mail")?.note == "another tone", "\(said)") }
    @Test func aSizeIsNoTone() { #expect(plan("make the text bigger", in: "com.apple.mail")?.note != "another tone") }

    // MARK: Lessons

    @Test("Asked how", arguments: [("how do I make a folder", "make a folder"), ("how do I take a screenshot", "take a screenshot"), ("how do I make a cake", nil), ("how do I tie a tie", nil), ("how do I convert 12 stone to kilos", nil)] as [(String, String?)])
    func lessons(said: String, task: String?) { #expect(english { Lesson.read(said) } == task, "\(said)") }

    // MARK: Reminders and events

    private func entry(_ said: String) -> FieldTask? { english { FieldTask.read(said, place: .other, labels: []) } }
    @Test func theReasonComesFirst() throws {
        let reminder = try #require(entry("I need to renew my passport, remind me on the 3rd of March"))
        #expect(reminder.kind == .reminder && reminder.title?.lowercased() == "renew my passport")
        #expect(reminder.when?.contains("3rd of March") == true)
    }
    @Test func anHourWithSomeone() throws {
        let event = try #require(entry("book me an hour with Priya tomorrow from 2 to 3"))
        #expect(event.kind == .event && event.title?.contains("Priya") == true && event.when?.contains("tomorrow") == true, "\(event)")
        #expect(entry("book a table for two at Luigi's tomorrow at 8")?.kind != .event)
    }
    @Test("Messages of an ordinary day", arguments: [
        ("reply saying thanks, I'll have a look tonight", FieldTask.Place.mail, FieldTask.Kind.reply, "I'll have a look tonight"), ("let Sam know I'm running ten minutes late", .chat, .chat, "running ten minutes late"),
        ("write to Dr Whitfield asking if I can move my appointment to Thursday", .mail, .mail, "Thursday"), ("tell Jo I've just left the office", .chat, .chat, "left the office"), ("text my sister that dinner's at eight", .other, .chat, "dinner's at eight"),
    ]) func messages(said: String, place: FieldTask.Place, kind: FieldTask.Kind, holds: String) throws {
        let task = try #require(english { FieldTask.read(said, place: place, labels: []) }, "\(said)")
        #expect(task.kind == kind, "\(said): \(task)")
        #expect((task.body ?? task.brief ?? "").contains(holds), "\(said): \(task)")
    }
    @Test("Kept for later", arguments: ["from now on call me Captain", "always open links in Firefox"])
    func orders(said: String) { #expect(english { StandingOrders.read(said) } != nil, "\(said)") }
    @Test func anOrderTakenBack() {
        english {
            var orders = StandingOrders()
            _ = orders.apply(.add("Sign my emails Max"))
            if let change = StandingOrders.read("forget what I said about signatures") { _ = orders.apply(change) }
            #expect(orders.all.isEmpty)
            #expect(StandingOrders.read("forget what I said") == nil)
        }
        #expect(answer("forget what I just said") != nil)
    }
    @Test func theBodyOfAMailIsProofread() { #expect(plan("correct the mistakes", in: "com.apple.mail")?.note == "spelling" && plan("check my spelling please", in: "com.apple.mail")?.note == "spelling") }
    @Test func undoIsSaid() { english { #expect(!English.saysUndo("correct the mistakes") && English.saysUndo("oh no, put it back") && English.saysUndo("undo that")) } }
}
