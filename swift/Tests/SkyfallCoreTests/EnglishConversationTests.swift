import Foundation
import Testing
@testable import SkyfallCore

/// What people say after a request, and around one, in English.
@Suite struct EnglishConversationTests {
    private func after(_ before: String, _ said: String, answer: String? = nil, title: String? = nil) -> String? {
        Tongue.$fixed.withValue(.english) { Conversation(request: before, answer: answer, at: 0).complete(said, now: 5_000, title: title) }
    }

    @Test(arguments: [
        ("turn the volume up", "again, I'm a bit deaf", "turn the volume up"), ("turn it up, the volume", "whoa no that's too loud", "turn the volume down"),
        ("turn the volume down", "a bit less", "turn the volume up"), ("turn up the brightness", "a bit less though", "turn the brightness down"),
        ("switch to dark mode", "oh no I don't like it, put it back to white", "switch to light mode"), ("dark mode", "ugh, change it back", "switch to light mode"),
        ("set a timer for three minutes", "how long is left?", "how long is left on the timer"), ("set a timer for three minutes", "no, make it five minutes", "change the timer to five minutes"), ("set a timer for ten minutes", "cancel it", "cancel the timer"),
        ("what time is it?", "and in Tokyo?", "what time is it in Tokyo"), ("what time is it?", "what about New York", "what time is it in New York"),
        ("scroll down a bit", "a bit more", "scroll down a bit"), ("scroll down a bit", "no, too far", "scroll up a bit"), ("scroll down a bit", "it's too small, I can't read it", "zoom in"),
        ("will it rain in Leeds tomorrow?", "and Sunday?", "what's the weather like sunday in Leeds"), ("what's the weather like in Leeds", "and in Boston?", "what's the weather like in Boston"),
        ("directions from Bath to Bristol by car", "and by train?", "directions from Bath to Bristol by train"),
        ("pause the video for a second", "ok go on", "resume the video"), ("turn the volume up", "open Safari", nil), ("open Notes", "again", nil), ("switch to dark mode", "look up a pancake recipe", nil),
    ] as [(String, String, String?)])
    func aFollowUpIsSaidInFull(before: String, said: String, full: String?) { #expect(after(before, said) == full, "\(before) → \(said)") }

    @Test func aSumGoesOn() {
        #expect(after("seventeen times twenty-three", "and if I take away forty", answer: "17 × 23 = 391") == "work out 391 - 40")
        #expect(after("seventeen times twenty-three", "divided by two", answer: "17 × 23 = 391") == "work out 391 / 2")
        #expect(Tongue.$fixed.withValue(.english) { Arithmetic("work out 391 - 40")?.answer } == "391 − 40 = 351")
    }

    @Test(arguments: [
        ("what's the capital of Australia?", "and how many people live there?", "how many people live in the capital of Australia?"), ("how tall is the Eiffel Tower?", "and when was it built?", "when was the Eiffel Tower built?"),
        ("click Gustave Eiffel", "and when did he die?", "when did Gustave Eiffel die?"), ("look up the number of Bath town hall", "is it open on Saturday?", "is Bath town hall open on Saturday?"),
        ("look up the number of Bath town hall", "go to their website", "go to the website of Bath town hall"), ("find me a kettle under thirty pounds", "preferably a stainless steel one", "find me a kettle under thirty pounds stainless steel"),
        ("who is Victor Hugo?", "find his books on Amazon", "find Victor Hugo's books on Amazon"), ("who is Victor Hugo?", "look him up on YouTube", "look up Victor Hugo on YouTube"),
        ("make a folder on the desktop called holidays", "open it", "open the holidays folder"), ("set a timer for three minutes", "open it", nil), ("put some jazz on YouTube", "classical instead", "search for classical on youtube"),
        ("go to the BBC website", "put the window on the left", nil), ("switch to dark mode", "what's the biggest lake in France?", nil), ("open Notes", "write that we need bread", nil), ("who is Victor Hugo?", "is it raining?", nil), ("email Paul", "tell him I'm late", nil),
    ] as [(String, String, String?)])
    func pronounsTakeTheWordsOfThePerson(before: String, said: String, full: String?) { #expect(after(before, said) == full, "\(before) → \(said)") }

    @Test func theSubjectBelongsToThePage() {
        #expect(after("look for the dogs instead", "what did he write?", title: "Victor Hugo - Wikipedia") == "what did Victor Hugo write?")
        #expect(after("how tall is it", "show me where it says that", answer: "The Eiffel Tower is 330 metres tall.") == "circle 330" || after("how tall is it", "show me where it says that", answer: "The Eiffel Tower is 330 metres tall.") == "circle The Eiffel Tower")
        Tongue.$fixed.withValue(.english) {
            #expect(Conversation(request: "who is Rafael Nadal", answer: nil, at: 0).owned("his date of birth") == "Rafael Nadal's date of birth")
            let price = Conversation(request: "how much is it with the card?", answer: "£7.20.", at: 0)
            #expect(price.exchange(before: "and for two people without the card?", now: 1_000)?.answer == "£7.20.")
            #expect(price.exchange(before: "open Notes", now: 1_000) == nil && price.exchange(before: "and for two?", now: 10_000_000) == nil)
        }
    }

    @Test func anotherHour() {
        #expect(after("put the hairdresser in my calendar on Thursday at eleven", "oh no, it's half past four") == "replace with put the hairdresser in my calendar on Thursday at half past four")
        Tongue.$fixed.withValue(.english) {
            let steps = Everyday.instant("replace with put the hairdresser in my calendar on Thursday at half past four", elements: [], front: FrontAppInfo(name: "Calendar", bundleId: "com.apple.iCal"))?.steps ?? []
            #expect(steps.first.map { "\($0)".contains("\"z\"") } == true && steps.contains { if case .type(let text, _) = $0 { text.contains("airdresser") && (text.contains("4:30") || text.contains("16:30")) } else { false } })
        }
    }

    @Test(arguments: [
        ("um open open the settings", "open the settings"), ("a cheap hotel in in Leeds", "a cheap hotel in in Leeds"), ("can you can you close this", "can you close this"), ("go to, uh, YouTube", "go to, YouTube"), ("type um kind regards Julian", "type kind regards Julian"),
        ("search for Duran Duran", "search for Duran Duran"), ("uh", "uh"), ("umbrella", "umbrella"), ("open \"um um\"", "open \"um um\""), ("it was very very good", "it was very very good"),
        ("remind me on Monday, no wait, Tuesday to call the bank", "remind me on Tuesday to call the bank"), ("dentist tomorrow at five, sorry, six", "dentist tomorrow at six"), ("email Paul, no wait, Anna about the car", "email Anna about the car"),
        ("set it to forty, no, fifty percent", "set it to fifty percent"), ("set a timer for ten minutes, actually fifteen minutes", "set a timer for fifteen minutes"),
        ("right a note about the boiler", "write a note about the boiler"), ("clothes this window", "close this window"), ("what's the whether like in Leeds", "what's the weather like in Leeds"), ("remind me to by milk", "remind me to buy milk"),
        ("right, so, fill in this form", "fill in this form"), ("what was the total again?", "what was the total?"), ("click no", "click no"), ("is it on Monday or Tuesday", "is it on Monday or Tuesday"), ("write that it's not Monday, it's Tuesday", "write that it's not Monday, it's Tuesday"),
    ])
    func whatTheVoiceLeaves(heard: String, meant: String) { #expect(Tongue.$fixed.withValue(.english) { Heard.cleaned(heard) } == meant) }

    @Test(arguments: [
        ("oh well, go back and open the sport section", "go back and open the sport section"), ("close this tab, just this one", "close this tab"), ("what's this about in a nutshell", "sum up the page"), ("click the thing there, Gustave Eiffel", "click Gustave Eiffel"),
        ("hello, I'd like a recipe for shepherd's pie please", "search for recipe for shepherd's pie"), ("look for the dogs instead, in the box at the top", "search for dogs"), ("write see you tomorrow, thanks", "write see you tomorrow, thanks"), ("open Safari", "open Safari"), ("hello", "hello"),
        ("skip ahead a bit, he talks too much", "skip ahead a bit"), ("read me the ingredients", "what are the ingredients?"), ("take the first one, it looks good", "open the first result"), ("it's too small, I can't read it", "zoom in"), ("thanks a lot", "thanks a lot"),
        ("translate the first paragraph into Spanish", "what is the first paragraph of the text on the screen, once translated into Spanish?"),
    ])
    func whatIsSaidAroundItGoes(said: String, left: String) { #expect(Tongue.$fixed.withValue(.english) { Plainly.said(said) } == left) }

    @Test func whatThePageDoesNotSayIsOfferedToTheWeb() {
        Tongue.$fixed.withValue(.english) {
            let task = "how long does a cat live?"
            #expect(Project.lookUp(task, insteadOf: notOnScreen(task))?.question.hasSuffix(Project.ending) == true)
            #expect(Project.ending == "Shall I start?" && Project.lookUp(task, insteadOf: "Fifteen years.") == nil)
            #expect(Plainly.said("what's this app for?", app: "Preview") == "search Google for what Preview does on a Mac")
        }
    }
}
