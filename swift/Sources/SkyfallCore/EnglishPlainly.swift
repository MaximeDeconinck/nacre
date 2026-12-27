import Foundation

// ---------------------------------------------------------------------------
// EnglishPlainly: "right then, close this tab, just this one"
//
// The words around the order go, and a few everyday turns become the request
// the rules know.
// ---------------------------------------------------------------------------

extension Plainly {
    private typealias W = Wording
    /// Their words are for someone else, down to the last one.
    private static let writesInEnglish = "\\b(?:write|type|note|send|reply|answer|tell|say|dictate|message|e-?mail|text|remind|add|paste|create|draft|jot|put|make)\\b"

    static func englishTidied(_ request: String) -> String {
        let asked = request.trimmingCharacters(in: .whitespaces).hasSuffix("?")
        var text = request.trimmingCharacters(in: .whitespacesAndNewlines)
        let before = "^(?:never ?mind|too bad|oh dear|great|perfect|brilliant|cool|nice one|thanks?(?: you)?(?: very much| so much| a lot)?|cheers|good (?:morning|afternoon|evening)|hello|hi|hey|right(?: then)?|ok(?:ay)?(?: then| so)?|so|well|oh well|oh|ah|anyway|listen|look|that's (?:good|great|fine|it))[,.!]+ +(?=\\S+ \\S)"
        while true {
            let next = W.cut(before, text, with: "")
            if next == text { break }
            text = next
        }
        if !W.has(writesInEnglish, text) {
            let after = "[,.;]+ (?:just (?:that|this)(?: one)?|if (?:you can|possible|you don't mind)|it's a (?:mess|tip)|this place is a mess|it looks? (?:good|nice|great)|just kidding|i can't remember where it is|would you|will you|quickly|real quick|thanks?(?: a lot| very much| you)?|cheers|please|that's (?:all|it))[ .!]*$|,? (?:please|thanks|thank you|cheers|if you can|for me)[ .!]*$"
            while true {
                let next = W.cut(after, text, with: "")
                if next == text || next.isEmpty { break }
                text = next
            }
            // "Skip ahead a bit, he talks too much": why it is wanted.
            text = W.cut("^((?:skip|go|rewind|turn|scroll|close|zoom|stop|mute|pause|make it|louder|quieter|again|more|less|read|enlarge|remove)\\b[^,]*), (?:he|she|it|they|this|that|there|i|we|my)(?:'\\w+)? .+$", text, with: "$1")
        }
        guard text != request, !text.isEmpty else { return request }
        return text.trimmingCharacters(in: CharacterSet(charactersIn: " ,;")) + (asked && !text.hasSuffix("?") ? "?" : "")
    }

    static func englishSaid(_ request: String, app: String?) -> String {
        let text = englishTidied(request), bare = W.bare(text).trimmingCharacters(in: CharacterSet(charactersIn: " .!?"))
        func fits(_ pattern: String) -> [String?]? { W.whole(pattern, bare) }
        if let app {
            // "What's this app for?", "how do I sign in here?"
            if fits("what(?:'s| is| does)? (?:this|that|the) (?:app|application|program|programme|software|thing) (?:for|do|used for)|what (?:does|can) (?:this|the) (?:app|application|program|programme|software) do") != nil { return "search Google for what \(app) does on a Mac" }
            if let how = fits("(how (?:do|can|would|should) (?:i|you|we) .+?) (?:in here|in this(?: (?:app|application|program|programme|software))?|here|with this(?: app)?)")?[1] { return "search Google for \(how) in \(app) on a Mac" }
        }
        // "What's this about in a nutshell": the page, never the history.
        if fits("(?:so |and )?what(?:'s| is| does)? (?:this|it|that|the (?:page|article|text|email|document)|this (?:page|article|text|email|document))(?: (?:all|say|saying|talk|talking|going on))* ?(?:about|say|saying)?(?: (?:in a (?:nutshell|few words|word|sentence|couple of words)|basically|roughly|in short))+|what(?:'s| is) (?:this|it|the (?:page|article|text)|this (?:page|article|text)) (?:all )?about|give me the (?:gist|short version|main points)(?: of (?:it|this|that|the page|this page|the article|this article))?") != nil { return "sum up the page" }
        if fits("who(?:'s| is) (?:this|that|the) (?:man|guy|bloke|woman|lady|girl|boy|person|gentleman|chap)(?: (?:in the (?:photo|picture))| here)?") != nil { return "sum up the page" }
        if fits("(?:(?:put|make|show|have|get|see) (?:it|this|that|the (?:video|film|movie)) )?(?:in )?(?:full ?screen|on the whole screen|bigger,? the whole screen|(?:as )?big(?: as (?:possible|it goes))?)") != nil, W.has("screen", bare) { return "full screen" }
        // "Translate the first paragraph into Spanish": of what is in front.
        if let hit = fits("translate(?: me)? (the (?:first|second|third|last) (?:sentence|paragraph|line)|the (?:title|headline|summary|introduction|intro))(?: (?:of|on|from) (?:the |this )?(?:page|text|article))? (?:in|into|to) (\\w+)"), let what = hit[1], let into = hit[2] { return "what is \(what) of the text on the screen, once translated into \(into)?" }
        let isClock = app.map { ["Clock", "Horloge"].contains($0) } == true
        if isClock, fits("(?:start|run|begin|launch|open)(?: me)? (?:the |a )?stopwatch|time (?:me|this)") != nil { return Tongue.say("clique sur Chronomètre puis clique sur Démarrer", "click Stopwatch then click Start") }
        if isClock, fits("stop(?: (?:it|the stopwatch|the clock|that))?") != nil { return "click Stop" }
        if app.map({ ["Calculator", "Calculatrice"].contains($0) }) == true {
            if let sum = fits("(?:type|enter|do|put(?: in)?)(?: me)? (.+)")?[1], Arithmetic(sum) != nil || Arithmetic("work out " + sum) != nil { return "work out \(sum)" }
            if fits("(?:clear|reset|start again|wipe)(?: (?:it|everything|the screen|that))?") != nil { return "press escape" }
            if fits(".*\\b(?:scientific|all the buttons)\\b.*") != nil { return "press command 2" }
        }
        // Small pictures, in Photos or a folder.
        if fits("(?:make|get) (?:the |these |those )?(?:little |small )?(?:pictures|thumbnails|photos|images|icons) (?:a (?:bit|little) )?(?:bigger|larger)|enlarge (?:the |these )?(?:pictures|thumbnails|photos|images|icons)") != nil { return "zoom in" }
        // "Click on the thing there, Gustave Eiffel".
        if text.contains(","), let name = fits("(?:click|tap|press|go)(?: on| to)? (?:the |that )(?:thing|thingy|link|button|bit|one)(?: there)?, (.+)")?[1] { return "click \(name)" }
        // "Read me the ingredients": a question to the page.
        if let what = fits("(?:read|tell|give|remind)(?: me)?(?: out)? (the (?!notes?|e-?mails?|messages?|photos?|headlines|news|page|article|text|time|date|weather)\\w+(?: (?:of|for|in) .+)?)")?[1], what.hasSuffix("s") || what.contains("s ") { return "what are \(what)?" }
        // "Take the first one, it looks good": a result, a recipe, a video.
        if let rank = W.whole("(?:take|open|choose|pick|click(?: on)?|go (?:to|for|with)|play|watch|try) the (first|second|third|last|top) (?:one|recipe|video|result|link|article|page)(?:, .+)?", bare)?[1] { return "open the \(rank == "top" ? "first" : rank) result" }
        if app == nil {
            if let which = fits("(?:and )?(?:what(?:'s| is)|tell me|read me|give me) the (first|second|third|fourth|last|next) step(?: (?:of|in) the recipe)?")?[1] { return "what is the \(which) step of the method on this page?" }
            if fits("(?:it's |that's |the (?:text|writing|print|letters?) (?:is|are) )?(?:much |way |far |a bit )?too small(?: to read|,? i can't (?:read|see)(?: (?:it|anything|a thing))?)?|i can't read (?:it|this|that|a thing)(?:,? it's too small)?") != nil { return "zoom in" }
        }
        // "I'd like a recipe for shepherd's pie".
        if let what = W.whole("(?:i(?:'d| would) like|i want|i need|i'm (?:after|looking for)|give me|have you got|got) (?:an? |the |some |a good )?(recipes? (?:for|with|of) .+)", text.trimmingCharacters(in: CharacterSet(charactersIn: " .!?")))?[1] ?? fits("(?:an? |the |some |a good )?(recipes? (?:for|with|of) .+)")?[1] { return "search for \(what)" }
        // "Search for the dogs instead, in the box at the top".
        if let what = fits("(?:search|look)(?: up| for)? (?:the |an? )?(.+?) instead(?:,? in the (?:search )?(?:box|bar|field)(?: .*)?)?")?[1] { return "search for \(what)" }
        return text
    }
}
