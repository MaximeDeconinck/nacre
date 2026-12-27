import Testing
@testable import SkyfallCore

struct EnglishPilotTests {
    private func english<T>(_ work: () -> T) -> T { Tongue.$fixed.withValue(.english, operation: work) }

    @Test("A request is cut into sentences of their own", arguments: [
        ("Turn off Wi-Fi and Bluetooth", ["Turn off Wi-Fi", "Turn off Bluetooth"]),
        ("Add the teapot and the lamp to my basket", ["Add the teapot to my basket", "Add the lamp to my basket"]),
        ("Type 12 Oak Road in the street field and Berlin in the city field", ["Type 12 Oak Road in the street field", "Type Berlin in the city field"]),
        ("Reply to the invoice email and say I will pay on Friday", ["Reply to the invoice email and say I will pay on Friday"]),
        ("Open Mail, then archive the first message", ["Open Mail", "archive the first message"]),
        ("Put two candles in my basket", ["Put 1 candle in my basket", "Put 1 candle in my basket"]),
    ])
    func parts(goal: String, parts: [String]) { #expect(english { Pilot.parts(goal) } == parts) }

    @Test("Words to write, where the request marks them", arguments: [
        ("Create a new folder called Taxes", "Taxes"), ("Rename the budget file to Budget 2027", "Budget 2027"), ("Remind me to water the lawn", "water the lawn"),
        ("Add buy oat milk to my reminders", "buy oat milk"), ("Reply to Priya and say sounds good to me", "sounds good to me"), ("Write to Tom with the subject Holiday photos", "Holiday photos"),
    ])
    func dictated(goal: String, text: String) { #expect(english { Pilot.dictated(goal)?.text } == text) }

    @Test("Who it goes to", arguments: [
        ("Forward the flight confirmation to Dana", "Dana"), ("Write a new email to Dana Smith with the subject Lunch", "Dana Smith"), ("send this to paul@example.com", "paul@example.com"),
        ("add Dana as an invitee", "Dana"), ("Reply to the invoice email", nil), ("Move it to the trash", nil),
    ])
    func recipient(goal: String, name: String?) { #expect(English.Steps.recipient(goal) == name) }

    @Test func whatIsCopiedLosesTheOrder() {
        #expect(english { Pilot.wording("Type 12 Oak Road", in: "Type 12 Oak Road in the street") } == "12 Oak Road")
        #expect(english { Pilot.wording("nothing", in: "Forward the ticket") } == nil)
    }

    @Test func headingsOfAPage() {
        let titles = ["Contents", "The history of the town", "Food and drink", "Getting there"]
        #expect(PageHeadings.best("the food and the drink", in: titles) == 2)
        #expect(PageHeadings.best("history", in: titles) == 1)
        #expect(PageHeadings.best("the climate", in: titles) == nil)
    }

    /// "New issue" shares a word with the request and wants none.
    @Test func seeingAndMaking() {
        english {
            #expect(Pilot.opens("Open the issue about the time zone") && !Pilot.creates("Open the issue about the time zone"))
            #expect(Pilot.creates("add a new event") && Pilot.creates("Remind me to call"))
            #expect(English.Steps.namesPlace("Add milk to my reminders") && !English.Steps.namesPlace("Open my reminders"))
            #expect(Pilot.apps(for: "Turn off Bluetooth", front: nil).map(\.name) == ["System Settings"])
        }
    }
}
