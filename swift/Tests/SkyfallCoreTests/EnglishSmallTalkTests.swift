import Testing
@testable import SkyfallCore

struct EnglishSmallTalkTests {
    private func reply(_ said: String) -> String? { Tongue.$fixed.withValue(.english) { SmallTalk.reply(said) } }

    @Test func theUsualWords() {
        #expect(reply("Hey Nacre, how are you today?")?.hasPrefix("I’m well") == true)
        #expect(reply("hello") == "Hello! What can I do for you?")
        #expect(reply("thanks a lot!") == "You’re welcome!")
        #expect(reply("never mind") == "All right.")
        #expect(reply("What’s your name?")?.contains("Nacre") == true)
        #expect(reply("what is Nacre?")?.contains("your assistant") == true)
        #expect(reply("what can you do")?.contains("open an app") == true)
        #expect(English.jokes.contains(reply("tell me a joke, please") ?? ""))
    }

    /// Said to a page, a person or a file.
    @Test func requestsAreNotSmallTalk() {
        for said in ["help me fill in this form", "say thanks to Paul", "open the jokes page", "what is this", "what time is it", "what can you see here", "forget it and open Mail", "good morning mail"] {
            #expect(reply(said) == nil, "\(said)")
        }
    }

    @Test func thePictureModelIsToldInEnglish() {
        Tongue.$fixed.withValue(.english) {
            #expect(Eyes.prompt.contains("in English"))
            #expect(Eyes.needsPermission.contains("System Settings"))
            #expect(Eyes.named("cat", in: "circle the cat") == "the cat")
            #expect(Eyes.wouldReckon("if I leave at 5 pm what time do I get there"))
            #expect(!Eyes.wouldReckon("how many people are in this picture"))
        }
        #expect(Tongue.$fixed.withValue(.french) { Eyes.prompt }.contains("en français"))
    }
}
