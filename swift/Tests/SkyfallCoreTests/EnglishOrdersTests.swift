import Foundation
import Testing
@testable import SkyfallCore

/// Standing orders, lessons, projects, drawings and the history, in English.
@Suite struct EnglishOrdersTests {
    @Test("What is a standing order and what is not", arguments: [
        ("always sign my emails Max", StandingOrders.Change.add("Always sign my emails Max")), ("from now on sign my emails Max", .add("Sign my emails Max")), ("From now on, be formal in my emails", .add("Be formal in my emails")),
        ("never use emojis", .add("Never use emojis")), ("from now on reply in French", .add("Reply in French")), ("what are my instructions?", .list), ("forget all my instructions", .remove("")), ("forget the instruction about the signature", .remove("signature")),
        ("stop signing my emails", .remove("sign")), ("always put the volume at full", .unsupported), ("use Gmail for my emails", .add("Use Gmail for my emails")),
    ])
    func reads(_ said: String, _ change: StandingOrders.Change) { #expect(Tongue.$fixed.withValue(.english) { StandingOrders.read(said) } == change) }

    @Test("Ordinary requests are none", arguments: [
        "send an email to the plumber, my sink always leaks", "write an email to Paul and sign it Max", "open Safari", "do you always sign my emails", "reply that I'm always happy to help", "set an alarm", "forget it", "use this photo for my email to Paul",
        "remember to answer Paul's email", "open Notes and make a note", "remind me to always lock the door",
    ])
    func ordinary(_ said: String) { #expect(Tongue.$fixed.withValue(.english) { StandingOrders.read(said) } == nil, "\(said)") }

    @Test func theSignatureHolds() {
        Tongue.$fixed.withValue(.english) {
            var orders = StandingOrders()
            #expect(orders.apply(.add("Sign my emails Max")) == "I’ll remember that: Sign my emails Max.")
            _ = orders.apply(.add("Never use emojis"))
            #expect(orders.signature == "Max" && orders.reminder == " (Never use emojis)")
            _ = orders.apply(.add("Always sign off as Max D"))
            #expect(orders.signature == "Max D" && orders.all.count == 2)
            _ = orders.apply(.remove("signature"))
            #expect(orders.all == ["Never use emojis"])
            #expect(StandingOrders(["Signe toujours Max"]).signature == "Max")
            #expect(AppChoice.read("use Ecosia for searches") == AppChoice(task: .search, name: "Ecosia") && AppChoice.read("use Chrome for this link") == nil)
        }
    }

    @Test("What is to be taught", arguments: [
        ("teach me how to make a reminder", "make a reminder"), ("show me how to take a screenshot", "take a screenshot"), ("Walk me through changing the wallpaper.", "change the wallpaper"), ("teach me to sort my emails", "sort my emails"), ("how do I open a new tab in Safari?", "open a new tab"),
        ("show me the weather", nil), ("show me where the send button is", nil), ("explain how it works", nil), ("open Notes", nil), ("how do I tie a tie", nil),
    ] as [(String, String?)])
    func teaches(_ said: String, _ task: String?) { #expect(Tongue.$fixed.withValue(.english) { Lesson.read(said) } == task) }

    @Test func eachStepIsTold() {
        Tongue.$fixed.withValue(.english) {
            #expect(Lesson.instruction(for: .press(KeyCombo(modifiers: ["command"], key: "n"))) == "Press ⌘N")
            #expect(Lesson.instruction(for: .type(text: "bread", into: nil)) == "Type: bread")
        }
    }

    @Test func aProjectIsSplitIntoSteps() {
        Tongue.$fixed.withValue(.english) {
            #expect(Project.mayBe("organise my weekend in Bath") && !Project.mayBe("open my calendar for the weekend") && !Project.mayBe("what is the best weekend in Bath?"))
            #expect(Project.subject("organise my weekend in Bath") == "weekend in Bath" && Project.query("sort out my picnic on Sunday in Leeds") == "picnic in Leeds" && Project.place("organise my weekend in Bath on Friday") == "Bath")
            let steps = Project.steps("organise my weekend in Bath", video: 0.1, goes: 0.9, list: 0.8, things: ["Book a hotel", "Check the weather"])
            #expect(steps.map(\.title) == ["Search Google for “weekend in Bath”", "Show Bath in Maps", "Write a note: book a hotel, check the weather"])
        }
    }

    // MARK: Drawings

    @Test(arguments: [
        ("draw a red circle around the total", "circle named(\"the total\") rouge"), ("put an arrow pointing at the reply button", "arrow named(\"the reply button\") "), ("underline the title in yellow", "underline named(\"the title\") jaune"), ("circle the prices", "circle all(SkyfallCore.Relay.What.amount) "),
        ("draw a red circle in the middle of the screen", "circle spot(x: 0.5, y: 0.5) rouge"), ("draw me a little man at the bottom right", "person spot(x: 0.8, y: 0.75) "), ("draw a cat", "emoji spot(x: 0.5, y: 0.5) "), ("do a Christmas tree with a star on top", "emoji spot(x: 0.5, y: 0.5) "),
        ("wipe everything you've drawn", "circle nothing "), ("write hello in big letters on the screen", "words spot(x: 0.5, y: 0.45) "), ("make me a coffee", nil), ("put a cross in the box", nil), ("draw", nil), ("circle back to this tomorrow", nil), ("write hello in the note", nil), ("clear the search field", nil),
    ] as [(String, String?)])
    func draws(_ said: String, _ drawn: String?) {
        let drawing = Tongue.$fixed.withValue(.english) { Drawing.read(said) }
        #expect(drawing.map { "\($0.shape) \($0.target) \($0.color ?? "")" } == drawn, "\(said)")
    }

    @Test func aDrawingChanges() throws {
        try Tongue.$fixed.withValue(.english) {
            let heart = try #require(Drawing.read("draw a heart"))
            let other = try #require(heart.changed(by: "do it again but bigger and in green"))
            #expect(other.size > heart.size && other.color == "vert")
            #expect(heart.changed(by: "higher up")?.target == .spot(x: 0.5, y: 0.3) && heart.changed(by: "open Safari") == nil && heart.changed(by: "make the text bigger") == nil)
        }
    }

    // MARK: The history

    private static let calendar = Calendar.current
    /// 24 December 2026, 15:30.
    private static let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 24, hour: 15, minute: 30))!
    private static func ago(_ minutes: Double) -> Date { now.addingTimeInterval(-minutes * 60) }
    private static let steps = [
        PastStep(time: ago(60 * 20), request: "Open Mail", action: "open \"Mail\"", target: "Mail", app: "Safari", result: "done"), PastStep(time: ago(50), request: "Open the calendar", action: "open \"Calendar\"", target: "Calendar", app: "Safari", result: "done"),
        PastStep(time: ago(40), request: "Look up the weather in Leeds", action: "type \"https\"", target: "https://www.google.com/search?q=weather%20Leeds", app: "Safari", result: "done"), PastStep(time: ago(30), request: "What did I do this morning?", action: "answer", target: "Nothing.", app: "Safari", result: "done"),
        PastStep(time: ago(20), request: "When does this museum close?", action: "answer", target: "At 6 pm.", app: "Safari", result: "done"), PastStep(time: ago(5), request: "Open Slack", action: "open \"Slack\"", target: "Slack", app: "Safari", result: "done"),
    ]
    private func kind(_ task: String) -> Recall.Kind? { Tongue.$fixed.withValue(.english) { Recall.question(task, now: Self.now)?.kind } }
    private func reply(_ task: String) throws -> String { try Tongue.$fixed.withValue(.english) { Recall.reply(to: try #require(Recall.question(task, now: Self.now)), from: Self.steps, now: Self.now).text } }

    @Test(arguments: [
        "What have I done in the last hour?", "what did I do", "What did I ask you this morning", "sum up my day", "Give me a recap of the last hour", "What did we do last night?", "What have you done for me today?", "What was I doing?", "Where were we?", "What have I been working on this evening?",
        "What have I done since 2 pm?", "what did I ask you yesterday",
    ])
    func asksForAnOverview(_ task: String) { #expect(kind(task) == .overview) }

    @Test(arguments: [
        "Undo what I just did", "What have I got on tomorrow?", "What emails have I had?", "What did he do in 2020?", "Where's my history?", "Sum up this page", "I did something wrong", "When does it close?", "Open the history", "Close what I opened", "What do I do now?", "What should I do tonight?", "what happened to the Titanic",
    ])
    func leavesTheRest(_ task: String) { #expect(kind(task) == nil) }

    @Test func answersWithoutAModel() throws {
        #expect(try reply("What was my last request?") == "At 3:25 pm, you asked me “Open Slack”. I opened Slack.")
        #expect(try reply("what's the last thing I searched for") == "At 2:50 pm, you searched for “weather Leeds” on Google.")
        #expect(try reply("When did I open Mail?") == "The last time was yesterday at 7:30 pm: “Open Mail”.")
        #expect(try reply("What did I search for today?") == "Today, you searched for “weather Leeds” on Google.")
        #expect(try reply("What have I done in the last 10 minutes?") == "In the last 10 minutes, you opened Slack.")
        #expect(try reply("What have I done in the last two minutes?") == "Nothing with me in the last 2 minutes. Your last request was at 3:25 pm: “Open Slack”.")
        #expect(try reply("What did I do in the last hour?").hasPrefix("In the last hour, you made 4 requests. You searched for “weather Leeds” on Google, asked “When does this museum close?”"))
        Tongue.$fixed.withValue(.english) {
            #expect(Recall.kept("You looked up weather Leeds on Google and opened Slack. In short, you planned a trip.", facts: "Searches: “weather Leeds” on Google (twice)\nApps opened: Slack") == "You looked up weather Leeds on Google and opened Slack.")
            #expect(Recall.kept("You opened Slack and wrote a message to Paul straight after.", facts: "Apps opened: Slack") == nil)
        }
    }
}
