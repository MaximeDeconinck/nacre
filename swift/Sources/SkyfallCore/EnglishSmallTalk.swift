import Foundation

// ---------------------------------------------------------------------------
// Small talk in English: the usual words, answered at once
//
// The same list as SmallTalk's French one, said the way people say it.
// ---------------------------------------------------------------------------

extension English {
    static let jokes = [
        "Why did the scarecrow win a prize? He was outstanding in his field.",
        "I would tell you a joke about paper, but it’s tearable.",
        "What do you call a bear with no teeth? A gummy bear.",
        "Why don’t eggs tell jokes? They would crack each other up.",
        "What did the ocean say to the beach? Nothing, it just waved.",
    ]

    private static let hello = "(?:hello|hi|hey|yo|hiya|good (?:morning|afternoon|evening)|morning|evening)(?: there)?"
    private static let how = "(?:(?:how are|how re) (?:you|things)(?: doing| going)?|how is it going|how s it going|you (?:ok|okay|all right|alright)|are you (?:ok|okay|well)|what s up|how do you do)(?: today| tonight| this morning)?"

    private static let replies: [(pattern: String, reply: String)] = [
        ("(?:\(hello) )?(?:and )?\(how)", "I’m well, thank you! And you? Tell me what I can do."),
        ("\(hello)(?: \(hello))?", "Hello! What can I do for you?"),
        ("(?:ok |okay |great |perfect |cool |super |lovely |brilliant |awesome )?(?:thanks|thank you|cheers|ta)(?: a lot| so much| very much| a million| a bunch)?", "You’re welcome!"),
        ("(?:um |uh |oh |well |no |actually |ok |okay )*(?:nothing|never ?mind|forget it|leave it|don t worry|no worries|it s nothing|drop it|skip it)(?: actually| thanks| thank you)?", "All right."),
        ("(?:merry|happy) christmas|happy (?:holidays|new year)|season s greetings", "Thank you, and the same to you!"),
        ("how old are you|what (?:is|s) your age", "I’m a program, so I have no age."),
        ("good ?night|night night|sleep well", "Good night!"), ("have a (?:good|nice|great|lovely) (?:day|evening|night|weekend|one)", "Thank you, you too!"),
        ("(?:good ?)?bye(?: bye)?|see (?:you|ya)(?: later| soon| tomorrow)?|catch you later", "See you soon!"),
        (
            "who are you|what are you|what (?:is|s) your name|do you have a name|what(?: do)? (?:should )?i call you|(?:what|who) (?:is|s) (?:nacre|survole?)",
            "I’m Nacre, your assistant on this Mac. You talk to me, and I click, type, search or answer. Everything stays on your Mac."
        ),
        (
            "what (?:can|do) you do(?: for me)?|what else can you do|how can you help(?: me)?|what are you (?:for|good for)|help|help me|how (?:do you|does (?:this|it)) work|how do i use (?:you|this)",
            "I can open an app or a site, click, type, search the web, change the sound, do sums, and answer a question about the page. "
                + "Try this: “go to Marie Curie’s page”."
        ),
    ]

    static func smallTalk(_ task: String) -> String? {
        var said = plain(task)
        for name in ["nacre", "survole", "survol", "please"] where !said.hasSuffix(" is " + name) && !said.hasSuffix(" s " + name) && said.hasSuffix(" " + name) { said = String(said.dropLast(name.count + 1)) }
        for name in ["hey nacre ", "hey survole ", "ok nacre ", "ok survole ", "okay nacre ", "okay survole ", "hey survol ", "ok survol ", "nacre ", "survole ", "survol ", "so "] where said.hasPrefix(name) { said = String(said.dropFirst(name.count)) }
        func fits(_ pattern: String) -> Bool { said.range(of: "^(?:\(pattern))$", options: .regularExpression) != nil }
        if fits("(?:(?:tell|give)(?: me)? |(?:do you )?know |(?:have you )?got |can you tell(?: me)? )?(?:a |another |any |one more )?(?:good |bad |short |funny |dad |silly )?jokes?|make me laugh") { return jokes.randomElement() }
        return replies.first { fits($0.pattern) }?.reply
    }

    /// "If I leave at 5, what time do I get there": clock times are for the code.
    static func wouldReckon(_ task: String) -> Bool {
        has(task, "[0-9]{1,2} ?(?:am|pm|o clock|hours?)") && has(task, "what time|how long|when (?:will|do|does|should)")
    }
}
