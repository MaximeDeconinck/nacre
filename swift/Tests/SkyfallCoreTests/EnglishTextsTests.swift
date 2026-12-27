import Foundation
import Testing
@testable import SkyfallCore

/// Requests of several fields, several apps, and what is said around them, in English.
@Suite struct EnglishTextsTests {
    private func english<T>(_ body: () throws -> T) rethrows -> T { try Tongue.$fixed.withValue(.english, operation: body) }
    private func task(_ said: String, _ place: FieldTask.Place = .other, labels: [String] = []) -> FieldTask? { english { FieldTask.read(said, place: place, labels: labels) } }

    // MARK: Fields

    @Test func aMailWithAllItsFields() throws {
        let mail = try #require(task("email paul at example dot com, subject Monday's meeting, tell him the room has changed"))
        #expect(mail.kind == .mail)
        #expect(mail.to == ["paul@example.com"])
        #expect(mail.subject == "Monday's meeting")
        #expect(mail.brief?.contains("room has changed") == true || mail.body?.contains("room has changed") == true)
    }
    @Test("Only a request that says so sends", arguments: [
        ("send an email to ana@example.com saying I'll be late", true), ("write an email to ana@example.com saying I'll be late", false), ("email ana@example.com that I'll be late but don't send it yet", false),
    ]) func sending(said: String, sends: Bool) {
        #expect(task(said)?.sends == sends, "\(said)")
    }
    @Test("What a request is", arguments: [
        ("reply that I'll be there at six", FieldTask.Kind.reply), ("remind me to call the plumber tomorrow at 9", .reminder), ("lunch with Ana next Thursday at 12:30 in my calendar", .event),
        ("note: buy matches", .note), ("put a haircut in for Friday at three", .event), ("don't let me forget the passports", .reminder), ("text Leah that I'm on my way", .chat),
    ]) func kinds(said: String, kind: FieldTask.Kind) {
        #expect(task(said, kind == .reply ? .mail : .other)?.kind == kind, "\(said)")
    }
    @Test func aReminderHasATitleAndAnHour() throws {
        let reminder = try #require(task("remind me to call the plumber tomorrow at 9"))
        #expect(reminder.title == "call the plumber" || reminder.title == "Call the plumber")
        #expect(reminder.when == "tomorrow at 9")
        #expect(task("put a haircut in for Friday at three")?.title?.lowercased() == "haircut")
    }
    @Test("What is there is opened or read, not written", arguments: ["open the email from Paul", "find my notes on Lisbon", "delete this message", "what's in my calendar tomorrow", "read me the last email"])
    func notWriting(said: String) { #expect(task(said, .mail) == nil, "\(said)") }

    // MARK: Several steps

    private func steps(_ said: String) -> [String] {
        english { Relay.read(said)?.parts.map { switch $0 { case .step(let text): text; case .take(_, let text): "take: " + text; case .use(let text): "use: " + text; default: "\($0)" } } ?? [] }
    }
    @Test func whatIsTakenHereAndUsedThere() {
        #expect(steps("take the address in this email and open it in Maps") == ["take: take the address in this email", "use: open it in Maps"])
        #expect(steps("open Notes, make a note and write buy bread") == ["open Notes", "make a note", "write buy bread"])
        #expect(steps("make me a note and afterwards go to Calculator") == ["make me a note", "go to Calculator"])
        #expect(steps("work out twelve times thirty-five and write the answer in the note").first == "work out twelve times thirty-five")
        #expect(steps("tell Paul the kids are fine and the car is mended").isEmpty)
        #expect(steps("remind me to buy milk and call Ana").isEmpty || steps("remind me to buy milk and call Ana").count == 1)
    }

    // MARK: Around the command

    @Test func theCommandInsideWhatIsSaid() {
        english {
            #expect(English.readings("oh damn, that's not what I wanted, undo that").first == "undo that")
            #expect(English.readings("I've got a talk on dinosaurs, find me a video about them").contains("cherche dinosaurs sur youtube") || !English.readings("I've got a talk on dinosaurs, find me a video about them").isEmpty)
            #expect(English.readings("open Safari, no, never mind").isEmpty)
        }
    }
    @Test("Words to type as they are", arguments: [
        ("write happy birthday mum with balloons around it", "happy birthday mum with balloons around it"), ("type see you on Monday please", "see you on Monday"), ("add the text thank you very much", "thank you very much"),
    ]) func typed(said: String, text: String) { #expect(english { English.typed(said) } == text) }
    @Test("Things to write, not words", arguments: ["write a poem about the sea", "write to Paul", "write an email to Ana", "write it down", "type my name in the search box", "write the answer in the note"])
    func notTyped(said: String) { #expect(english { English.typed(said) } == nil, "\(said)") }

    // MARK: A text that is there

    @Test("A day, an hour or a greeting in the text's own way of writing", arguments: [
        ("it's Saturday the 16th, change the date", "Would you be free on Sunday 17 January?", "Sunday 17 January", "Saturday 16 January"),
        ("actually it's Saturday the 21st", "Drinks at 7 pm on Friday, November 20, on the 3rd floor.", "Friday, November 20", "Saturday, November 21"),
        ("make it 6:30 instead", "Drinks are at 7 pm.", "7 pm", "6:30 pm"),
        ("make it noon instead", "Come before 5pm.", "5pm", "noon"),
        ("change it to half past eight", "The film is at 9.15 p.m.", "9.15 p.m", "8.30 p.m"),
    ]) func moved(said: String, text: String, old: String, new: String) {
        let found = english { ToolPick.moved(said, in: text) }
        #expect(found.map { text.replacingOccurrences(of: $0.old, with: $0.new) } == text.replacingOccurrences(of: old, with: new), "\(said): \(String(describing: found))")
    }
    @Test func aFrenchTextStaysFrench() {
        #expect(english { ToolPick.moved("it's Saturday the 16th, change the date", in: "Seriez-vous disponible le dimanche 17 janvier ?") }?.new == "samedi 16 janvier" || english { ToolPick.moved("it's Saturday the 16th, change the date", in: "Seriez-vous disponible le dimanche 17 janvier ?") }?.new == "samedi 16")
        #expect(!english { Proofread.isEnglish("Nous avons reçut votre courier la semaine derniere.") })
        #expect(english { Proofread.isEnglish("Drinks are at 7 pm.") })
    }
    @Test func aFloorIsNoDay() {
        #expect(english { ToolPick.moved("change it, we're on the 4th floor, not the 3rd", in: "Come on Friday, November 20, 3rd floor.") } == nil)
    }

    // MARK: Mistakes

    private let dictionary = Proofread.Lexicon(knows: { !["peice", "goed", "recieve", "avaliable", "didnt"].contains($0.lowercased()) }, near: { $0 == "peice" ? ["price", "piece", "peace"] : [] })
    private func corrected(_ text: String, _ model: String) -> String {
        english { Proofread.changes(in: text, from: model, dictionary: dictionary) }.reversed().reduce(text) { ($0 as NSString).replacingCharacters(in: $1.range, with: $1.new) }
    }
    @Test func mistakesAndNotTaste() {
        #expect(corrected("I didnt recieve the peice.", "I didn't receive the part.") == "I didn't receive the piece.")
        #expect(corrected("He goed home.", "He went home.") == "He went home.")
        #expect(corrected("She should of called.", "She should of called.") == "She should have called.")
        #expect(corrected("Its been a week, your going to love it.", "Its been a week, your going to love it.") == "It's been a week, you're going to love it.")
        // Other good words are not mistakes, British or American.
        #expect(corrected("My favourite colour is for everybody.", "My favorite color is for everyone.") == "My favourite colour is for everybody.")
        #expect(corrected("Order no. 48-2207 left on Monday.", "Order no. 48-2270 left on Monday.") == "Order no. 48-2207 left on Monday.")
        // Rewritten as a whole: only what is a mistake for sure.
        #expect(corrected("I payed him.", "I have already paid him in full, thank you very much for asking about it.") == "I paid him.")
    }
}
