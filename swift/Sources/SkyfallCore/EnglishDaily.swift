import Foundation

// ---------------------------------------------------------------------------
// EnglishDaily: "set the volume to thirty percent", "wake me up at quarter past
// seven", "350 Fahrenheit in Celsius", "what time is it in Tokyo"
//
// The twin of Daily.swift: what is asked of the Mac itself, and the small sums
// of an ordinary day. The code works them out, never a model.
// ---------------------------------------------------------------------------

extension Daily {
    private typealias W = Wording

    /// Lower case, without apostrophes or commas, its numbers in digits:
    /// "It's seven, right?" is "it's seven right".
    static func englishPlain(_ text: String) -> String {
        let said = W.withDigits(W.cut("(?<=\\d),(?=\\d{3}\\b)", text, with: "").replacingOccurrences(of: "°", with: " degrees ").replacingOccurrences(of: "%", with: " percent ").replacingOccurrences(of: "per cent", with: "percent", options: .caseInsensitive))
        return W.cut("(?<!\\d)[.,:](?!\\d)|(?<=\\d)[.,:](?!\\d)|[?!;\u{201C}\u{201D}\"()]", said, with: " ").replacingOccurrences(of: "\u{2019}", with: "'").lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private static let why = "(?:,? (?:please|thanks|for (?:the|my|a|some) .+|(?:so|because|cos|as|since) .+|(?:i|i'm|i've|we|we're) .+|will you|now|right now|again|then|for me|too))*"

    static func readEnglish(_ task: String, now: Date) -> Found? {
        let bare = W.bare(task), plain = englishPlain(bare), full = englishPlain(task)
        if let time = alarm(plain, now: now) { return .steps([.openURL(url: MacControl.timer(seconds: time).address, browser: nil)], "the Mac itself", false) }
        if let control = englishControl(plain) { return .steps([.openURL(url: control.address, browser: nil)], "the Mac itself", control.needsYes) }
        if let keys = englishKeys(plain) ?? englishKeys(full) { return .steps(keys, "the Mac itself", false) }
        if let state = englishState(plain) { return .answer(state) }
        let result = englishConvert(plain) ?? englishTip(plain) ?? englishShare(plain) ?? englishReduced(plain) ?? englishDays(plain, now: now) ?? englishClockSum(plain) ?? englishWorldClock(plain, now: now) ?? englishSpelling(bare)
        return result.map { .answer($0) }
    }

    // MARK: The Mac

    /// Seconds until the hour that is said.
    private static func alarm(_ plain: String, now: Date) -> Int? {
        let hour = "(\(W.hour)(?: (?:tomorrow|today|tonight)(?: (?:morning|evening|afternoon))?)?)"
        let day = "(?:(?:tomorrow|today|tonight|the morning)(?: (?:morning|evening|afternoon))? )?"
        guard let hit = W.whole("(?:wake me(?: up)?|get me up) \(day)(?:at |for |by )?\(hour)(?: (?:tomorrow|in the morning))*\(why)|(?:set|put|make|create|add|i need|give me|schedule)(?: me)? (?:an?|the|my|another) (?:alarm(?: clock)?|wake ?up call)(?: on)? (?:for |at |on )?\(day)(?:at |for )?\(hour)(?: (?:tomorrow|in the morning))*\(why)|alarm (?:for |at )\(hour)", plain),
            let said = hit[1] ?? hit[2] ?? hit[3], let time = W.time(said) else { return nil }
        let isWaking = plain.contains("wake") || plain.contains("morning") || plain.contains("get me up")
        func next(_ hour: Int) -> Date? { Calendar.current.nextDate(after: now, matching: DateComponents(hour: hour, minute: time.minute, second: 0), matchingPolicy: .nextTime) }
        // Nobody named the half of the day: a waking is in the morning, another
        // alarm is the first of the two to come.
        guard let first = next(time.hour) else { return nil }
        var at = first
        if !time.isSure, !isWaking, time.hour < 12, let later = next(time.hour + 12), later < first { at = later }
        return max(1, Int(at.timeIntervalSince(now)))
    }

    private static func englishControl(_ plain: String) -> MacControl? {
        func fits(_ pattern: String) -> Bool { W.whole("(?:\(pattern))\(why)", plain) != nil }
        let set = "(?:(?:put|turn|switch|set|go|change|make|get|flip|i want|i'd like|use|enable|activate)(?: (?:on|to|into|in|back to|back|over to|it|everything|the (?:mac|computer|screen|laptop)|my (?:mac|computer|screen|laptop)))*)"
        let off = "(?:(?:turn|switch|get|come)(?: (?:off|out of|rid of))|disable|deactivate|leave|exit|stop|remove|no more)"
        let look = "(?:mode|theme|appearance|look)"
        if fits("(?:\(set) )?(?:the )?(?:dark|night|black) \(look)(?: (?:on|back on))?|\(off) (?:the )?(?:light|day) \(look)|(?:turn|switch|make|go)(?: (?:it|everything|the screen))? (?:to )?(?:all )?(?:dark|black)") { return .dark(true) }
        if fits("(?:\(set) )?(?:the )?(?:light|day|white|normal|bright) \(look)(?: (?:on|back on))?|\(off) (?:the )?(?:dark|night|black) \(look)|(?:turn|switch) (?:the )?(?:dark|night) \(look) off|(?:turn|switch|make|go)(?: (?:it|everything))? (?:back )?(?:to )?(?:all )?(?:light|white)") { return .dark(false) }
        if fits("(?:change|switch|toggle|swap) (?:the )?(?:mode|theme|appearance|(?:dark|light) mode)") { return .dark(nil) }
        if let hit = W.whole("(?:(?:set|put|turn|bring|change|get|make|lower|raise|take|drop)(?: up| down)? )?(?:the |my )?(?:sound|volume|audio)(?: level)?(?: up| down)?(?: to| at| on)? (?:(\\d{1,3})(?: ?percent)?|(half(?: ?way)?|(?:the )?middle)|(full|max(?:imum)?|the max(?:imum)?))\(why)", plain) {
            return .volume(hit[1].flatMap { Int($0) } ?? (hit[2] != nil ? 50 : 100))
        }
        if fits("(?:volume|sound) (?:all the way|right) up|(?:turn|crank) (?:it|the (?:volume|sound)) (?:all the way|right) up") { return .volume(100) }
        let wifi = "(?:the |my )?(?:wi-?fi|wi fi|wireless|airport)(?: connection)?"
        if fits("(?:turn|switch) off \(wifi)|(?:turn|switch) \(wifi) off|(?:disable|deactivate|kill|cut|disconnect(?: from)?) \(wifi)") { return .wifi(false) }
        if fits("(?:turn|switch|put) (?:back )?on \(wifi)|(?:turn|switch|put) \(wifi) (?:back )?on|(?:enable|activate|reconnect(?: to)?) \(wifi)") { return .wifi(true) }
        let mac = "(?:the |my |this )?(?:mac(?:book)?|computer|laptop|machine|pc|imac)"
        if fits("(?:put|send) \(mac) to sleep|(?:go to )?sleep(?: mode)?|sleep \(mac)") { return .sleep }
        if fits("(?:restart|reboot)(?: \(mac))?|(?:do a )?(?:restart|reboot)|turn \(mac) off and on again") { return .restart }
        if fits("(?:shut ?down|power off|switch off|turn off)(?: \(mac))|(?:shut|power|turn|switch) \(mac) (?:down|off)|shut ?down") { return .shutDown }
        if fits("log ?(?:me )?(?:out|off)(?: of \(mac)| of my (?:session|account))?|sign me out(?: of \(mac))") { return .logOut }
        let timer = "(?:timer|countdown|egg timer|kitchen timer)"
        if fits("(?:stop|cancel|kill|delete|remove|clear|turn off|end|get rid of|forget)(?: (?:the|my|that|all|all the|all my|any))* \(timer)s?|(?:turn|switch) (?:the|my) \(timer) off") { return .stopTimers }
        if fits("how (?:long(?:er)?|much(?: time| longer)?)(?: (?:is|have i|do i have|has it|does it have))?(?: got)?(?: still)?(?: left| remaining| to go)?(?: (?:is|there is|i have|have i got|i've got))?(?: left)? (?:on|for|in) (?:the|my) (?:[a-z]+ )?\(timer)|how(?:'s| is) (?:the|my) \(timer)(?: doing| going)?|what's left on (?:the|my) \(timer)|(?:the )?\(timer) how (?:long|much) (?:is )?left") { return .timeLeft }
        if let hit = W.whole("(?:change|set|put|move|make|reset|extend) (?:the|my|that) \(timer) (?:to |for |at )(.+?)\(why)", plain), let seconds = englishSeconds(hit[1]) { return .changeTimer(seconds: seconds) }
        let length = "((?:\\d|an? |half|three quarters|a couple|quarter).*?)"
        for pattern in ["(?:set|put|start|make|run|do|give me|create|add|begin|launch|i need|i want|get)(?: me)?(?: on)?(?: up)? (?:an?|the|another|my) (?:new )?\(timer)(?: of| for| on)? \(length)\(why)", "(?:(?:set|put|start|make|run|do|give me|create|add|begin|launch|i need|i want|get)(?: me)?(?: on)? )?(?:an? )?\(length)[ -]\(timer)\(why)", "\(timer)(?: of| for)? \(length)\(why)", "(?:set|start) \(timer) (?:for|to) \(length)\(why)", "(?:(?:set|put|start|give me|do|run|stick|i need|i want)(?: me)? )?\(length) on (?:the|a|my) \(timer)\(why)",
            "(?:tell|warn|alert|ping|buzz|beep|let)(?: me)?(?: know)? (?:in|after|when it's been) \(length)\(why)", "(?:time|count down)(?: me)?(?: for)? \(length)\(why)"] {
            if let hit = W.whole(pattern, plain), let seconds = englishSeconds(hit[1]) { return .timer(seconds: seconds) }
        }
        return nil
    }

    /// "1 hour and 30 minutes", "half an hour", "a minute and a half", "90 secs".
    static func englishSeconds(_ said: String?) -> Int? {
        guard var text = said.map(englishPlain), !text.isEmpty else { return nil }
        if let part = ["half an hour": 1800, "a half hour": 1800, "half hour": 1800, "a quarter of an hour": 900, "quarter of an hour": 900, "three quarters of an hour": 2700, "3 quarters of an hour": 2700, "a couple of minutes": 120, "a couple of hours": 7200, "half a minute": 30][text] { return part }
        text = W.cut("\\ban? (?=(?:hour|minute|second)\\b)", text, with: "1 ")
        text = W.cut("(\\d+) and (?:a|1) half (?=hour|hr|minute|min|second)", text, with: "$1.5 ")
        var total = 0.0, rest = text, last = 1.0
        for (pattern, size) in [("(\\d+(?:\\.\\d+)?)[ -]?(?:hours?|hrs?|h)\\b", 3600.0), ("(\\d+(?:\\.\\d+)?)[ -]?(?:minutes?|mins?|m)\\b", 60), ("(\\d+(?:\\.\\d+)?)[ -]?(?:seconds?|secs?|s)\\b", 1)] {
            guard let hit = W.first(pattern, rest), let value = hit[1].flatMap({ Double($0) }) else { continue }
            (total, last) = (total + value * size, size)
            rest = W.cut(pattern, rest)
        }
        guard total > 0 else { return nil }
        if W.has("\\band a half\\b|\\band 1 half\\b", rest) { total += last / 2 } else if W.has("\\band a quarter\\b", rest) { total += last / 4 } else if let more = W.whole("(?: |and)*(\\d{1,2})(?: |and)*", rest)?[1].flatMap({ Double($0) }), last == 3600 { total += more * 60 } else if W.tidy(W.cut("\\band\\b", rest)) != "" { return nil }
        return total <= 86_400 ? Int(total) : nil
    }

    static func englishDuration(_ seconds: Int) -> String {
        let parts = [(seconds / 3600, "hour"), (seconds % 3600 / 60, "minute"), (seconds % 60, "second")].filter { $0.0 > 0 }.map { "\($0.0) \($0.1)\($0.0 > 1 ? "s" : "")" }
        return parts.count < 3 ? parts.joined(separator: " and ") : "\(parts[0]), \(parts[1]) and \(parts[2])"
    }

    private static func englishKeys(_ plain: String) -> [PlannedAction]? {
        func press(_ key: String, _ times: Int) -> [PlannedAction] { Array(repeating: .press(KeyCombo(modifiers: [], key: key)), count: times) }
        func fits(_ pattern: String) -> Bool { W.whole("(?:\(pattern))\(why)", plain) != nil }
        let much = W.has("\\b(?:a lot|all the way|max(?:imum)?|minimum|right (?:up|down)|full|loads|way)\\b", plain) ? 8 : 3
        let some = "(?: a (?:little|bit|lot|touch|tad|little bit|notch)| slightly| all the way| right| some| more| even more| loads)*"
        let light = "(?:the |my )?(?:screen |display )?brightness(?: of the screen)?", reason = "(?:it|that|(?:(?:the|my|this) )?(?:screen|display))(?:'s| is)"
        let tooBright = "\(reason) (?:a bit |way |far |much |really |a little )*(?:too )?(?:bright|dazzling|blinding)", tooDark = "\(reason) (?:a bit |way |far |much |really |a little )*(?:too )?(?:dark|dim)"
        let down = "(?:lower|reduce|decrease|dim)\(some) \(light)\(some)|(?:turn|bring|take|put)(?: down)?\(some) \(light)\(some)(?: down)\(some)|(?:turn|bring|take|put) down\(some) \(light)\(some)|dim (?:the|my) (?:screen|display)\(some)|(?:make )?(?:the|my) screen\(some) (?:darker|dimmer|less bright)|less bright(?:ness)?|brightness down\(some)"
        let up = "(?:raise|increase|boost)\(some) \(light)\(some)|(?:turn|bring|put)\(some) \(light)\(some) up\(some)|(?:turn|bring|put) up\(some) \(light)\(some)|brighten(?: up)? (?:the|my) (?:screen|display)\(some)|(?:make )?(?:the|my) screen\(some) (?:brighter|lighter)|more brightness|brightness (?:up|to the max|to max(?:imum)?|on full)\(some)|full brightness"
        if fits("(?:\(tooBright) (?:so |can you )?)?(?:\(down))|\(tooBright)") { return press("brightnessdown", much) }
        if fits("(?:\(tooDark) (?:so |can you )?)?(?:\(up))|\(tooDark)|i can't see (?:a thing|anything|the screen)") { return press("brightnessup", much) }
        let loud = "(?:the |my )?(?:sound|volume|music|audio|tv|video)", louder = much == 8 ? 8 : 3
        if fits("(?:turn|bring|put|pump|crank)\(some) (?:\(loud)|it)\(some) up\(some)|(?:turn|bring|pump|crank) up\(some) \(loud)\(some)|(?:raise|increase|boost)\(some) \(loud)\(some)|(?:make (?:it|that|\(loud)) )?(?:a (?:bit|little|lot) )?louder\(some)|(?:it's |that's |the sound is )?(?:not loud enough|too quiet)|i can(?:'t| not|not)(?: really| even)? hear (?:a thing|anything|it|that|them|him|her|the .+)|volume up\(some)|speak up|more volume") { return press("volumeup", louder) }
        if fits("(?:turn|bring|put|take)\(some) (?:\(loud)|it)\(some) down\(some)|(?:turn|bring) down\(some) \(loud)\(some)|(?:lower|reduce|decrease)\(some) \(loud)\(some)|(?:make (?:it|that|\(loud)) )?(?:a (?:bit|little|lot) )?quieter\(some)|(?:(?:it's |that's |that is |it is )?(?:(?:way|far|much|a bit|really) )*too loud(?: can you)?(?: turn it down)?)|not so loud|less loud|volume down\(some)|keep it down|less volume") { return press("volumedown", much == 8 ? 8 : 2) }
        if fits("(?:un)?mute(?: \(loud)| it| that| the (?:mac|computer)| everything| my (?:mac|computer))?|(?:turn|switch|cut|kill|shut) off \(loud)|(?:turn|switch|cut|kill) \(loud)(?: off)?|(?:put|turn|switch) (?:it|the (?:mac|computer)|\(loud)) (?:on|to) (?:mute|silent)|silence(?: \(loud)| it)?|no (?:more )?(?:sound|volume)|sound off|turn (?:the )?sound (?:back )?on") { return press("mute", 1) }
        if fits("lock (?:the |my |this )?(?:screen|mac(?:book)?|computer|laptop|session|account|it|machine)(?: up)?|lock (?:up|me out)") { return [.press(KeyCombo(machine: "cmd+ctrl+q")!)] }
        if fits("(?:(?:turn|switch|put|set|go)(?: (?:on|off|into|in|to|it|my mac|the mac))*|enable|disable|activate|deactivate|stop|start)? ?(?:the )?(?:do not disturb|don't disturb|dnd|focus(?: mode)?)(?: mode)?(?: on| off)?|(?:stop|silence|mute|pause|block|hide|kill|hold|turn off|switch off|no more)(?: (?:all|the|my|these|those|any|showing|getting|sending|me))* notifications?(?: (?:for|until|till) .+)?|(?:turn|switch) (?:the |my |all )*notifications? off(?: (?:for|until|till) .+)?") {
            return [.openURL(url: "x-apple.systempreferences:com.apple.Focus-Settings.extension", browser: nil)]
        }
        return nil
    }

    private static func englishState(_ plain: String) -> String? {
        func fits(_ pattern: String) -> Bool { W.whole(pattern, plain) != nil }
        let mac = "(?:the |my |this )?(?:mac(?:book)?|computer|laptop|machine|battery)", left = "(?: (?:do i have|have i got|have i|is there|is|i have|i've got|there is|does \(mac) have|has \(mac) got))?(?: still)?(?: left| remaining)?"
        if fits("(?:tell me |check )?how much (?:battery|charge|power|juice)(?: life)?\(left)(?: (?:on|in) \(mac))?|(?:what's|what is|what|check|show me|tell me)(?: percent(?:age)?)?(?: of)? ?(?:the |my )?battery(?: (?:level|percentage|life|at|like|status))*(?: at)?|how(?:'s| is) (?:the |my )?battery(?: (?:doing|looking|holding up))?|is (?:the|my) (?:mac|laptop|computer|battery) (?:charging|plugged in|charged)|battery(?: (?:level|percentage|life|status))?|(?:is|how) (?:the|my) battery (?:low|full)|have i got enough battery(?: left)?|how charged is \(mac)") { return battery() }
        if fits("(?:tell me |check )?how much (?:free |disk |storage |hard drive |more |available )*(?:space|room|storage|memory)\(left)(?: free| available)?(?: (?:on|in) (?:the |my |this )?(?:hard |main )?(?:disk|disc|drive|mac(?:book)?|computer|laptop|machine|ssd))?(?: drive)?(?: (?:do i have|have i got)(?: left)?)?|is (?:my|the) (?:hard )?(?:disk|disc|drive|mac|computer|laptop) (?:nearly |almost )?full|(?:free|disk) space|am i (?:running )?(?:low|out) (?:on|of) (?:space|storage)|how full is (?:my|the) (?:hard )?(?:disk|disc|drive|mac)") { return disk() }
        if fits("(?:which|what)(?: is the| is my|'s the|'s my)? (?:version|macos|mac os|os|system)(?: version)?(?: of)?(?: (?:macos|mac os|the system|the os|system))?(?: (?:do i have|am i on|am i running|have i got|is this|is it|is on this mac|(?:is )?(?:my|this|the) (?:mac|computer)(?: (?:on|running|have|got|has))?|does (?:my|this) mac (?:have|run)))?(?: on)?|is (?:my|this|the) (?:mac|computer) up to date") {
            let version = ProcessInfo.processInfo.operatingSystemVersion
            return "This Mac has macOS \(version.majorVersion).\(version.minorVersion)" + (version.patchVersion > 0 ? ".\(version.patchVersion)." : ".")
        }
        return nil
    }

    // MARK: Small sums

    private static let englishUnits: [(names: String, kind: String, factor: Double, shown: String)] = [
        ("millimet(?:er|re)s?|mm", "length", 0.001, "millimetres"), ("centimet(?:er|re)s?|cms?", "length", 0.01, "centimetres"), ("met(?:er|re)s?|m", "length", 1, "metres"), ("kilomet(?:er|re)s?|kms?|k", "length", 1000, "kilometres"),
        ("miles?|mi", "length", 1609.344, "miles"), ("feet|foot|ft", "length", 0.3048, "feet"), ("inch(?:es)?|in", "length", 0.0254, "inches"), ("yards?|yds?", "length", 0.9144, "yards"),
        ("milligrams?|mg", "mass", 0.001, "milligrams"), ("gram(?:me)?s?|g", "mass", 1, "grams"), ("kilogram(?:me)?s?|kilos?|kgs?", "mass", 1000, "kilos"), ("(?:metric )?ton(?:ne)?s?", "mass", 1_000_000, "tonnes"),
        ("pounds?|lbs?", "mass", 453.59237, "pounds"), ("ounces?|oz", "mass", 28.349523, "ounces"), ("stones?|st", "mass", 6350.29318, "stone"),
        ("millilit(?:er|re)s?|mls?", "volume", 0.001, "millilitres"), ("centilit(?:er|re)s?|cl", "volume", 0.01, "centilitres"), ("lit(?:er|re)s?|l", "volume", 1, "litres"),
        ("teaspoon(?:ful)?s?|tsps?", "volume", 0.005, "teaspoons"), ("tablespoon(?:ful)?s?|tbsps?", "volume", 0.015, "tablespoons"),
        ("seconds?|secs?", "time", 1, "seconds"), ("minutes?|mins?", "time", 60, "minutes"), ("hours?|hrs?", "time", 3600, "hours"), ("days?", "time", 86_400, "days"), ("weeks?", "time", 604_800, "weeks"),
        ("degrees? (?:celsius|centigrade|c)|celsius|centigrade|degrees?|c", "heat", 1, "°C"), ("degrees? (?:fahrenheit|f)|fahrenheit|f", "heat", 2, "°F"),
    ]
    /// A cup, a pint and a gallon are not the same on both sides.
    private static func regional(isBritish: Bool) -> [(names: String, kind: String, factor: Double, shown: String)] {
        [("cups?", "volume", isBritish ? 0.25 : 0.2365882, "cups"), ("pints?|pt", "volume", isBritish ? 0.56826125 : 0.4731765, "pints"), ("quarts?|qt", "volume", isBritish ? 1.1365225 : 0.9463529, "quarts"),
         ("gallons?|gal", "volume", isBritish ? 4.54609 : 3.785412, "gallons"), ("(?:fluid|fl) (?:ounces?|oz)", "volume", isBritish ? 0.0284130625 : 0.0295735, "fluid ounces")]
    }

    private static func englishConvert(_ said: String) -> String? {
        let units = regional(isBritish: Locale.current.region?.identifier != "US") + englishUnits
        let names = units.map(\.names).joined(separator: "|")
        // "A pound and a half", "two and a half cups".
        var plain = W.cut("\\b(?:an?|one|1) (\(names)) and (?:a|1) half\\b", said, with: "1.5 $1")
        plain = W.cut("\\b(\\d+) (\(names)) and (?:a|1) half\\b", plain, with: "$1.5 $2")
        plain = W.cut("\\b(?:one|1) and (?:a|1) half (?=(?:\(names))\\b)", plain, with: "1.5 ")
        plain = W.cut("\\b(\\d+) and (?:a|1) half (?=(?:\(names))\\b)", plain, with: "$1.5 ")
        let amount = "(-?\\d+(?:\\.\\d+)?|an?|half an?)"
        let lead = "(?:(?:convert|what's|what is|what are|how much is|how much are|how many is|how long is|how far is|how hot is|how heavy is|tell me|i need) )?"
        var hit: [String?]?
        if let found = W.whole("\(lead)\(amount) ?(\(names)) (?:(?:is|are|equals?|makes?) (?:how (?:many|much)|what)(?: in)?|to|in|into|in to|is what in) (\(names))(?: (?:is|please|is that|is it|does that make))?", plain) { hit = [found[1], found[2], found[3]] }
        if hit == nil, let turned = W.whole("(?:so )?how (?:many|much) (\(names)) (?:are |is |do )?(?:there |you get |that |it |does it make )*(?:in|to|for|make|makes|equals?|are|is) \(amount) ?(\(names))", plain) { hit = [turned[2], turned[3], turned[1]] }
        // "The oven has to be at 350 Fahrenheit, what's that in Celsius".
        if hit == nil, let told = W.whole("(?:.* )?(-?\\d+(?:\\.\\d+)?) ?(\(names))\\b(?: .*)? (?:what's|what is|how much is|how (?:many|hot|far|long|heavy) is) (?:that|this|it) (?:in )?(\(names))", plain) { hit = [told[1], told[2], told[3]] }
        if hit == nil, let told = W.whole("(?:.* )?(-?\\d+(?:\\.\\d+)?) ?(\(names))\\b(?: .*)? how many (\(names)) is (?:that|this|it)", plain) { hit = [told[1], told[2], told[3]] }
        // "What's 37.5 in Fahrenheit": from the other one.
        if hit == nil, let bare = W.whole("\(lead)(-?\\d+(?:\\.\\d+)?) (?:in|to) (?:degrees )?(fahrenheit|celsius|centigrade)", plain) { hit = [bare[1], bare[2]?.hasPrefix("f") == true ? "celsius" : "fahrenheit", bare[2]] }
        // "Six foot two in centimetres", "eleven stone four in kilos".
        if hit == nil, let two = W.whole("\(lead)(?:i'm |i am |i weigh )?(\\d+) ?(foot|feet|ft|stone|st|pounds?|lbs?) (?:and )?(\\d{1,2}) ?(inch(?:es)?|in|pounds?|lbs?|ounces?|oz)? (?:in|to|into|is what in) (\(names))", plain), let large = two[1].flatMap({ Double($0) }), let small = two[3].flatMap({ Double($0) }),
            let first = units.first(where: { W.whole($0.names, two[2] ?? "") != nil }), let to = units.first(where: { W.whole($0.names, two[5] ?? "") != nil }), to.kind == first.kind {
            let (part, short, name) = first.shown == "feet" ? (0.0254, "ft", "in") : first.shown == "stone" ? (453.59237, "st", "lb") : (28.349523, "lb", "oz")
            let answer = "\(number(large)) \(short) \(number(small)) \(name) = \(number((large * first.factor + small * part) / to.factor)) \(to.shown)"
            return Locale.current.region?.identifier == "US" ? answer.replacingOccurrences(of: "metre", with: "meter") : answer
        }
        guard let hit, let said = hit[0], let value = said.first?.isNumber == true || said.hasPrefix("-") ? Double(said) : said.hasPrefix("half") ? 0.5 : 1 else { return nil }
        func found(_ name: String?) -> [(names: String, kind: String, factor: Double, shown: String)] { name.map { name in units.filter { W.whole($0.names, name) != nil } } ?? [] }
        guard let from = found(hit[1]).first, let to = found(hit[2]).first(where: { $0.kind == from.kind }) else { return nil }
        guard from.kind == "heat" ? from.factor != to.factor : from.shown != to.shown else { return nil }
        let result = from.kind != "heat" ? value * from.factor / to.factor : from.factor == 1 ? value * 9 / 5 + 32 : (value - 32) * 5 / 9
        let single = ["feet": "foot", "inches": "inch", "stone": "stone", "°C": "°C", "°F": "°F"]
        func named(_ shown: String, _ value: Double) -> String { value != 1 ? shown : single[shown] ?? String(shown.dropLast()) }
        let answer = "\(number(value)) \(named(from.shown, value)) = \(number(result)) \(named(to.shown, result))"
        return Locale.current.region?.identifier == "US" ? answer.replacingOccurrences(of: "metre", with: "meter").replacingOccurrences(of: "litre", with: "liter") : answer
    }

    private static let sum = "([£$€])? ?((?<![\\d.])\\d+(?:\\.\\d+)?(?![\\d.])) ?(pounds?|quid|dollars?|bucks?|euros?|£|\\$|€)?"
    /// In the money that was said.
    private static func money(_ value: Double, _ sign: String?, _ word: String?) -> String {
        let shown = NumberFormatter()
        (shown.locale, shown.numberStyle) = (Locale(identifier: "en_GB"), .decimal)
        (shown.minimumFractionDigits, shown.maximumFractionDigits) = (value.rounded() == value ? 0 : 2, 2)
        let mark = sign ?? ["pound": "£", "quid": "£", "dollar": "$", "buck": "$", "euro": "€"][word.map { $0.hasSuffix("s") ? String($0.dropLast()) : $0 } ?? ""] ?? word ?? ""
        return mark + (shown.string(from: value as NSNumber) ?? "")
    }

    /// "A coat at ninety dollars with thirty percent off".
    private static func englishReduced(_ plain: String) -> String? {
        let text = plain.replacingOccurrences(of: "£ ", with: "£")
        var found: (price: Double, off: Double, sign: String?, word: String?)?
        if let hit = W.whole("(?:.*?[^\\d.£$€])?\(sum)(?: .*?)? (?:with|minus|less|at|and|it's|reduced by|is|has|down|there's)? ?(?:a )?(\\d{1,2}) ?percent (?:off|discount|reduction|less|cheaper)(?: .*)?|(?:.* )?\(sum) (?:minus|less|reduced by) (\\d{1,2}) ?percent(?: .*)?", text) {
            if let price = (hit[2] ?? hit[6]).flatMap({ Double($0) }), let off = (hit[4] ?? hit[8]).flatMap({ Double($0) }) { found = (price, off, hit[1] ?? hit[5], hit[3] ?? hit[7]) }
        } else if let hit = W.whole("(?:.* )?(\\d{1,2}) ?percent off(?: of)?(?: .*?)? ?\(sum)(?: .*)?", text), let price = hit[3].flatMap({ Double($0) }), let off = hit[1].flatMap({ Double($0) }) { found = (price, off, hit[2], hit[4]) }
        guard let found, found.off > 0 else { return nil }
        return "That's \(money(found.price * (100 - found.off) / 100, found.sign, found.word)), so \(money(found.price * found.off / 100, found.sign, found.word)) off."
    }

    /// "Eighteen percent tip on 74 dollars": the tip, and what is paid.
    private static func englishTip(_ plain: String) -> String? {
        let part = "(\\d{1,2}(?:\\.\\d+)?) ?percent (?:tip|service)(?: charge)?"
        guard let hit = W.whole("(?:.* )?\(part) (?:on|for|of|to) (?:.*? )?\(sum)(?: .*)?", plain) ?? W.whole("(?:.* )?tip (?:of )?(\\d{1,2}(?:\\.\\d+)?) ?percent (?:on|for|of) (?:.*? )?\(sum)(?: .*)?", plain)
            ?? W.whole("(?:.* )?\(sum)(?: .*?)? (?:with|plus|and|add) (?:an? )?\(part)(?: .*)?", plain).map({ [$0[0], $0[4], $0[1], $0[2], $0[3]] }), let percent = hit[1].flatMap({ Double($0) }), let bill = hit[3].flatMap({ Double($0) }) else { return nil }
        let tip = bill * percent / 100
        return "The tip is \(money((tip * 100).rounded() / 100, hit[2], hit[4])), so \(money(((bill + tip) * 100).rounded() / 100, hit[2], hit[4])) in all."
    }

    /// "There are seven of us and the bill is 240, how much each".
    private static func englishShare(_ plain: String) -> String? {
        let bill = "(?:(?:the |a |our )?(?:bill|total|meal|dinner|lunch|check|tab|present|gift|taxi|rent|it|all|everything|that|cost)(?: (?:is|was|came to|comes to|costs?|cost us|'s))*|it's|that's|we owe|we have to pay|split|share|divide)"
        let each = "(?: .*?)?(?:how much|what|each|per person|a head|apiece|between|split)(?: .*)?", many = "(\\d{1,3})"
        var found: (total: [String?], people: String?)?
        if let hit = W.whole("(?:if |so )?(?:there(?:'s| are| were|'re)|we(?:'re| are| were)) \(many)(?: of us| people| friends)?(?: and| at the table)? \(bill) \(sum)\(each)", plain) { found = ([hit[2], hit[3], hit[4]], hit[1]) }
        if found == nil, let hit = W.whole("(?:if |so )?(?:we )?(?:the |a )?\(bill)(?: (?:the|a) (?:bill|total|cost|check)(?: of)?)? \(sum)(?: .*?)? (?:between|by|among|with|for|and (?:there(?:'s| are|'re)|we(?:'re| are))|there(?:'s| are|'re)|we(?:'re| are))(?: the)? \(many)(?: of us| people| friends| ways| persons)?(?:\(each))?", plain) { found = ([hit[1], hit[2], hit[3]], hit[4]) }
        // "Split 96 pounds three ways".
        if found == nil, let hit = W.whole("(?:.* )?(?:split|share|divide)(?: .*?)? \(sum)(?: equally| evenly)? \(many) ways(?: .*)?", plain) ?? W.whole("(?:.* )?\(sum) (?:split |divided |shared )?\(many) ways(?: .*)?", plain) { found = ([hit[1], hit[2], hit[3]], hit[4]) }
        guard let found, W.has("\\b(?:each|per person|a head|apiece|split|share|how much|between|divided?|shared|ways)\\b", plain), let total = found.total[1].flatMap({ Double($0) }), let many = found.people.flatMap({ Double($0) }), many > 1 else { return nil }
        return "That's \(money(total / many, found.total[0], found.total[2])) each."
    }

    /// "How many days until Christmas".
    private static func englishDays(_ plain: String, now: Date) -> String? {
        // "What day does Valentine's Day fall on next?"
        let asksDay = W.whole("(?:what|which) day(?: of the week)?(?: is|'s| does| will) (?:the )?(.+?)(?: day)?(?: (?:fall|land|be|come))?(?: on)?(?: (?:next|this year|next time|this time))?", plain).map { [$0[0], nil, nil, $0[1]] }
        guard let hit = asksDay ?? W.whole("(?:how (?:many (?:more )?(days|weeks|sleeps)|long|far)(?: are there| is it| is there| left| do we have| away is| off is| have i got)*(?: left)?(?: until| till| til| to| before)? |(days) (?:until|till|to) |when's |how far (?:away|off) is )(?:the )?(.+?)(?: day)?(?: from now)?", plain), let what = hit[3] else { return nil }
        guard !plain.hasPrefix("when") else { return nil }
        let isBritish = Locale.current.region?.identifier == "GB"
        let feasts: [String: (Int, Int, String)] = ["christmas": (25, 12, "Christmas"), "xmas": (25, 12, "Christmas"), "christmas eve": (24, 12, "Christmas Eve"), "boxing": (26, 12, "Boxing Day"), "new year": (1, 1, "New Year\u{2019}s Day"), "new year's": (1, 1, "New Year\u{2019}s Day"), "new year's eve": (31, 12, "New Year\u{2019}s Eve"), "valentine's": (14, 2, "Valentine\u{2019}s Day"), "valentines": (14, 2, "Valentine\u{2019}s Day"), "halloween": (31, 10, "Halloween"), "bonfire night": (5, 11, "Bonfire Night"), "guy fawkes": (5, 11, "Bonfire Night"), "st patrick's": (17, 3, "St Patrick\u{2019}s Day"), "independence": (4, 7, "Independence Day"), "4th of july": (4, 7, "the 4th of July"), "fourth of july": (4, 7, "the 4th of July"), "april fool's": (1, 4, "April Fool\u{2019}s Day"), "veterans": (11, 11, "Veterans Day")]
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let today = calendar.startOfDay(for: now)
        var next: Date?, name = ""
        if let feast = feasts[what] {
            next = calendar.date(byAdding: .day, value: -1, to: today).flatMap { calendar.nextDate(after: $0, matching: DateComponents(month: feast.1, day: feast.0), matchingPolicy: .nextTime) }
            name = feast.2
        } else if what == "thanksgiving", !isBritish {
            for year in [0, 1] where next == nil {
                let first = DateComponents(year: calendar.component(.year, from: now) + year, month: 11, weekday: 5, weekdayOrdinal: 4)
                if let date = calendar.date(from: first), date >= today { next = date }
            }
            name = "Thanksgiving"
        } else if W.has("\\d|\\b(?:\(W.month))\\b|(?:first|second|third|th)\\b", what), let date = Relay.englishDate(withOrdinals(what), now: now) {
            next = calendar.startOfDay(for: date)
            name = englishDay(date, isShort: true)
        } else if W.whole(W.weekday, what) != nil, let date = Relay.englishDate(what, now: now) { (next, name) = (calendar.startOfDay(for: date), what.prefix(1).uppercased() + what.dropFirst()) }
        guard let next, let count = calendar.dateComponents([.day], from: today, to: next).day, count >= 0 else { return nil }
        let start = name.prefix(1).uppercased() + name.dropFirst()
        if asksDay != nil { return feasts[what] == nil && what != "thanksgiving" ? nil : "\(start): \(englishDay(next))." }
        if count == 0 { return "\(start) is today!" }
        if count == 1 { return "\(start) is tomorrow!" }
        if hit[1] == "weeks", count >= 14 { return "\(start) is in \(count / 7) weeks" + (count % 7 == 0 ? "." : " and \(count % 7) day\(count % 7 > 1 ? "s" : "").") }
        return "\(start) is in \(count) days."
    }

    /// "The third of May": "the 3rd of May".
    static func withOrdinals(_ text: String) -> String {
        let ones = ["first", "second", "third", "fourth", "fifth", "sixth", "seventh", "eighth", "ninth", "tenth", "eleventh", "twelfth", "thirteenth", "fourteenth", "fifteenth", "sixteenth", "seventeenth", "eighteenth", "nineteenth", "twentieth"]
        var out = text
        for (word, base) in [("(?:twenty|20)", 20), ("(?:thirty|30)", 30)] { for (index, one) in ones.prefix(9).enumerated() { out = W.cut("\\b\(word)[ -]\(one)\\b", out, with: "\(base + index + 1)th") } }
        for (index, one) in ones.enumerated() { out = W.cut("\\b\(one)\\b", out, with: "\(index + 1)th") }
        return W.cut("\\bthirtieth\\b", out, with: "30th")
    }

    /// "Thursday 14 January 2027" or "Thursday, January 14, 2027".
    static func englishDay(_ date: Date, isShort: Bool = false) -> String {
        let format = DateFormatter()
        format.locale = Locale(identifier: Locale.current.region?.identifier == "US" ? "en_US" : "en_GB")
        format.dateFormat = Locale.current.region?.identifier == "US" ? (isShort ? "MMMM d" : "EEEE, MMMM d, yyyy") : (isShort ? "d MMMM" : "EEEE d MMMM yyyy")
        return format.string(from: date)
    }

    /// "9:05 pm".
    static func englishTime(_ date: Date, in zone: TimeZone = .current) -> String {
        let format = DateFormatter()
        (format.locale, format.timeZone, format.dateFormat) = (Locale(identifier: "en_US_POSIX"), zone, "h:mm a")
        return format.string(from: date).lowercased()
    }

    /// "Quarter past three plus fifty minutes".
    private static func englishClockSum(_ plain: String) -> String? {
        // "If I leave at quarter to eight and it takes an hour and fifty, when do I get there?"
        let trip = W.whole("(?:so )?(?:if |say |suppose )?(?:i|we) (?:leave|set off|go|start|head off|head out|get going|drive off|am leaving|'m leaving)(?: (?:here|home|now|work))?(?: at)? (\(W.hour))(?: and)? (?:it|the (?:drive|trip|journey|train|flight|film|movie|way|walk))(?:'s| is| takes| lasts| will take|'ll take)(?: me| us)?(?: about| around)? (.+?) (?:(?:what|at what) time|when) (?:do|will|would|'ll|am|are|does|should) .+", plain).map { [$0[0], $0[1], "plus", $0[2]] }
        guard let hit = trip ?? W.whole("(?:(?:if|say|so)(?: it's| we leave at| i leave at| it starts at| we start at)? |what(?:'s| is| time is)(?: it)? )?(?:at )?(\(W.hour)) (plus|and|minus|in|less|\\+) (\(W.length)(?: and \(W.length))?)(?: (?:what time (?:is (?:that|it)|does that make|will it be)|is what time|that's what time|later))?", plain) ?? {
            // "What's fifty minutes after quarter past three".
            W.whole("what(?:'s| is| time is(?: it)?) (\(W.length)(?: and \(W.length))?) (after|before) (\(W.hour))", plain).map { [$0[0], $0[3], $0[2], $0[1]] }
        }(), let time = hit[1].flatMap(W.time), let added = englishSeconds(hit[3]) else { return nil }
        // "18 and 24 minutes" is no hour.
        guard W.has("\\b(?:past|to|am|pm|o'?clock|noon|midnight|midday)\\b|\\d[:.]\\d", hit[1] ?? "") || W.has("time", plain) else { return nil }
        let isBack = ["minus", "less", "before"].contains(hit[2] ?? ""), total = ((time.hour * 60 + time.minute + (isBack ? -added : added) / 60) % 1440 + 1440) % 1440
        let half = time.isSure ? (total / 60 < 12 ? " am" : " pm") : ""
        return "That's \((total / 60 + 11) % 12 + 1):\(String(format: "%02d", total % 60))\(half)."
    }

    private static let englishZones: [String: (String, String)] = [
        "new york": ("America/New_York", "New York"), "boston": ("America/New_York", "Boston"), "washington": ("America/New_York", "Washington"), "miami": ("America/New_York", "Miami"), "atlanta": ("America/New_York", "Atlanta"), "toronto": ("America/Toronto", "Toronto"), "montreal": ("America/Toronto", "Montreal"),
        "chicago": ("America/Chicago", "Chicago"), "dallas": ("America/Chicago", "Dallas"), "houston": ("America/Chicago", "Houston"), "austin": ("America/Chicago", "Austin"), "denver": ("America/Denver", "Denver"), "phoenix": ("America/Phoenix", "Phoenix"),
        "los angeles": ("America/Los_Angeles", "Los Angeles"), "la": ("America/Los_Angeles", "Los Angeles"), "san francisco": ("America/Los_Angeles", "San Francisco"), "seattle": ("America/Los_Angeles", "Seattle"), "las vegas": ("America/Los_Angeles", "Las Vegas"), "vancouver": ("America/Vancouver", "Vancouver"), "california": ("America/Los_Angeles", "California"), "texas": ("America/Chicago", "Texas"), "florida": ("America/New_York", "Florida"),
        "honolulu": ("Pacific/Honolulu", "Honolulu"), "hawaii": ("Pacific/Honolulu", "Hawaii"), "mexico": ("America/Mexico_City", "Mexico"), "mexico city": ("America/Mexico_City", "Mexico City"), "rio": ("America/Sao_Paulo", "Rio"), "sao paulo": ("America/Sao_Paulo", "São Paulo"), "brazil": ("America/Sao_Paulo", "Brazil"), "buenos aires": ("America/Argentina/Buenos_Aires", "Buenos Aires"),
        "london": ("Europe/London", "London"), "england": ("Europe/London", "England"), "the uk": ("Europe/London", "the UK"), "uk": ("Europe/London", "the UK"), "scotland": ("Europe/London", "Scotland"), "edinburgh": ("Europe/London", "Edinburgh"), "dublin": ("Europe/Dublin", "Dublin"), "ireland": ("Europe/Dublin", "Ireland"),
        "paris": ("Europe/Paris", "Paris"), "france": ("Europe/Paris", "France"), "berlin": ("Europe/Berlin", "Berlin"), "germany": ("Europe/Berlin", "Germany"), "madrid": ("Europe/Madrid", "Madrid"), "spain": ("Europe/Madrid", "Spain"), "rome": ("Europe/Rome", "Rome"), "italy": ("Europe/Rome", "Italy"), "lisbon": ("Europe/Lisbon", "Lisbon"), "amsterdam": ("Europe/Amsterdam", "Amsterdam"), "athens": ("Europe/Athens", "Athens"), "stockholm": ("Europe/Stockholm", "Stockholm"), "istanbul": ("Europe/Istanbul", "Istanbul"), "moscow": ("Europe/Moscow", "Moscow"),
        "cairo": ("Africa/Cairo", "Cairo"), "nairobi": ("Africa/Nairobi", "Nairobi"), "lagos": ("Africa/Lagos", "Lagos"), "cape town": ("Africa/Johannesburg", "Cape Town"), "johannesburg": ("Africa/Johannesburg", "Johannesburg"), "south africa": ("Africa/Johannesburg", "South Africa"), "dubai": ("Asia/Dubai", "Dubai"), "tel aviv": ("Asia/Jerusalem", "Tel Aviv"),
        "delhi": ("Asia/Kolkata", "Delhi"), "mumbai": ("Asia/Kolkata", "Mumbai"), "india": ("Asia/Kolkata", "India"), "bangkok": ("Asia/Bangkok", "Bangkok"), "thailand": ("Asia/Bangkok", "Thailand"), "singapore": ("Asia/Singapore", "Singapore"), "hong kong": ("Asia/Hong_Kong", "Hong Kong"), "beijing": ("Asia/Shanghai", "Beijing"), "shanghai": ("Asia/Shanghai", "Shanghai"), "china": ("Asia/Shanghai", "China"),
        "tokyo": ("Asia/Tokyo", "Tokyo"), "japan": ("Asia/Tokyo", "Japan"), "seoul": ("Asia/Seoul", "Seoul"), "sydney": ("Australia/Sydney", "Sydney"), "melbourne": ("Australia/Melbourne", "Melbourne"), "brisbane": ("Australia/Brisbane", "Brisbane"), "perth": ("Australia/Perth", "Perth"), "auckland": ("Pacific/Auckland", "Auckland"), "new zealand": ("Pacific/Auckland", "New Zealand"),
    ]

    private static func englishWorldClock(_ plain: String, now: Date) -> String? {
        let place = "([a-z][a-z ]*?)", late = "(?: (?:right now|now|at the moment|currently|there|please|then))*"
        // "When it's 6 pm here what time is it in Tokyo".
        if let hit = W.whole("(?:(?:when|if) )?it's (\(W.hour)) (?:here|in \(place)|for me|my time|at home)(?: then)? what time (?:is it|is that|will it be|does that make it) (?:in|over in|for) \(place)\(late)", plain) ?? W.whole("what time (?:is it|will it be|is that) in \(place) (?:when|if) it's (\(W.hour)) (?:here|in \(place)|for me|my time|at home)", plain).map({ [$0[0], $0[2], $0[3], $0[1]] }),
            let time = hit[1].flatMap(W.time), let there = hit[3].flatMap({ englishZones[$0] }), let zone = TimeZone(identifier: there.0) {
            let home = hit[2].map { englishZones[$0].flatMap { TimeZone(identifier: $0.0) } } ?? .current
            guard let home else { return nil }
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = home
            guard let moment = calendar.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: now) else { return nil }
            let here = calendar.component(.day, from: moment)
            calendar.timeZone = zone
            let day = calendar.component(.day, from: moment) == here ? "" : zone.secondsFromGMT(for: moment) < home.secondsFromGMT(for: moment) ? " the day before" : " the next day"
            return "When it\u{2019}s \(englishTime(moment, in: home)) \(hit[2] == nil ? "here" : "there"), it\u{2019}s \(englishTime(moment, in: zone))\(day) in \(there.1)."
        }
        // "If it's 9 am in Los Angeles, what time is it here".
        let mine = "(?:here|for me|my time|in my time|at home|over here)"
        if let hit = W.whole("(?:(?:when|if) )?it's (\(W.hour)) (?:over )?in \(place)(?: then)? what time (?:is it|is that|will it be|does that make it) \(mine)", plain) ?? W.whole("what time (?:is it|will it be|is that) \(mine) (?:when|if) it's (\(W.hour)) (?:over )?in \(place)", plain) ?? W.whole("what(?:'s| is| time is) (\(W.hour)) (?:in )?\(place)(?: time)? \(mine)", plain),
            let time = hit[1].flatMap(W.time), let there = hit[2].flatMap({ englishZones[$0] }), let zone = TimeZone(identifier: there.0) {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = zone
            guard let moment = calendar.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: now) else { return nil }
            let day = calendar.component(.day, from: moment)
            calendar.timeZone = .current
            let shift = calendar.component(.day, from: moment) == day ? "" : TimeZone.current.secondsFromGMT(for: moment) < zone.secondsFromGMT(for: moment) ? " the day before" : " the next day"
            return "When it\u{2019}s \(englishTime(moment, in: zone)) in \(there.1), it\u{2019}s \(englishTime(moment))\(shift) here."
        }
        guard let city = (W.whole("(?:tell me )?(?:what(?:'s| is)? (?:the )?(?:current )?time(?: is it| it is| now)?|what hour is it|do you know the time) (?:over )?in \(place)\(late)", plain) ?? W.whole("(?:the )?(?:current )?time in \(place)\(late)", plain) ?? W.whole("(?:and )?what time do they have in \(place)\(late)", plain))?[1],
            let known = englishZones[city], let zone = TimeZone(identifier: known.0) else { return nil }
        return "It\u{2019}s \(englishTime(now, in: zone)) in \(known.1)."
    }

    static func englishZone(of place: String) -> TimeZone? { englishZones[place.lowercased()].flatMap { TimeZone(identifier: $0.0) } }

    /// "How do you spell accommodation": as it was heard, letter by letter.
    private static func englishSpelling(_ text: String) -> String? {
        guard let word = W.whole("(?:how (?:do (?:you|i|we)|is|would you|to) )?(?:spell|write|spelled|spelt)(?: out)?(?: the word)? \"?([\\p{L}'’-]+)\"?(?: (?:spelled|spelt|for me))?\\W*|how (?:is|are) (?:the word )?\"?([\\p{L}'’-]+)\"? (?:spelled|spelt|written)\\W*|how is \"?([\\p{L}'’-]+)\"? spel(?:t|led)\\W*", text)?.dropFirst().compactMap({ $0 }).first,
            word.count > 2, W.has("spel", text) || W.has("^how", text), !["that", "this", "it", "them", "back", "down", "him", "her"].contains(word.lowercased()) else { return nil }
        return "\u{201C}\(word)\u{201D}: " + word.lowercased().filter(\.isLetter).map(String.init).joined(separator: " - ")
    }

    // MARK: The time and the day

    /// "A week on Friday", "in three weeks", "a fortnight from tomorrow".
    static func englishAhead(_ said: String, now: Date) -> Date? {
        let text = W.withDigits(said.lowercased()), some = "(\\d{1,3}|an?|a couple of) (days?|weeks?|fortnights?|months?|years?)"
        guard let hit = W.first("\\bin (?:the next )?\(some)(?:'?s'? time)?$|^\(some)(?:'?s'? time| from now)$", text) ?? W.first("\\b\(some) (?:on|from|after) (.+)$", text).map({ [$0[0], $0[1], $0[2], nil, nil, $0[3]] }) ?? W.first("\\b(\(W.weekday)|tomorrow|today) week\\b", text).map({ [$0[0], "1", "week", nil, nil, $0[1]] }) else { return nil }
        let count = (hit[1] ?? hit[3]).map { Int($0) ?? ($0.hasPrefix("a couple") ? 2 : 1) } ?? 1, unit = hit[2] ?? hit[4] ?? "day"
        // "A week on Friday" starts from the Friday to come.
        var start = now
        if hit.count > 5, let from = hit[5], !["now", "today"].contains(from) {
            guard W.whole("(?:next |this )?(?:\(W.weekday)|tomorrow|the day after tomorrow)", from) != nil || W.has(W.month, from), let date = Relay.englishDate(from, now: now) else { return nil }
            start = date
        }
        let step: (Calendar.Component, Int) = unit.hasPrefix("day") ? (.day, 1) : unit.hasPrefix("week") ? (.day, 7) : unit.hasPrefix("fort") ? (.day, 14) : unit.hasPrefix("month") ? (.month, 1) : (.year, 1)
        return Calendar.current.date(byAdding: step.0, value: step.1 * count, to: start)
    }

    /// "What time is it", "what's the date", "what day is July 4th next year".
    static func englishClock(_ task: String, now: Date) -> String? {
        let plain = englishPlain(W.bare(task)), end = "(?: (?:now|right now|please|exactly|today|again|then|it is))*"
        if W.whole("(?:(?:tell me|do you know|have you got|got|give me) )?(?:what(?:'s| is)? (?:the )?(?:current )?time(?: is it| it is)?|the time|what hour is it)\(end)", plain) != nil { return "It\u{2019}s \(englishTime(now))." }
        if W.whole("(?:(?:tell me|do you know|give me) )?(?:what(?:'s| is)? (?:the )?(?:date|day)(?: (?:is it|it is|is today|are we|today|of the week|of the month|are we on|is this))*|(?:today's|the) date|what's today(?:'s date)?|which day is it)\(end)", plain) != nil { return "It\u{2019}s \(englishDay(now))." }
        if let said = W.whole("(?:what(?:'s| is| will)?|which)(?: the)? (?:date|day)(?: (?:is it|will it be|will be|is|be|are we))?(?: (?:on|for))? (.+?)", withOrdinals(plain))?[1], let date = englishAhead(said, now: now) ?? W.whole("(?:next |this |on )*(\(W.weekday))", said)?[1].flatMap({ Relay.englishDate($0, now: now) }) { return "It\u{2019}ll be \(englishDay(date))." }
        let year = "(?:,? (?:in )?(20\\d{2}|next year|this year))?"
        guard let hit = W.whole("(?:what|which) day(?: of the week)? (?:is|was|will|does|falls)(?: it)?(?: be)? (?:the |on )?(.+?)(?: (?:be|fall|on|falling))*\(year)(?: (?:be|fall|on))*", withOrdinals(plain)) ?? W.whole("(?:when|(?:what|which) day)(?: does| is| will)? (.+?) (?:fall|be|falling)(?: on)?\(year)", withOrdinals(plain)) ?? W.whole("is (?:the )?(.+?)\(year) (?:on )?(?:a |an |at the |during the )?(?:weekend|weekday|\(W.weekday))", withOrdinals(plain)), let what = hit[1] else { return nil }
        let feasts = ["christmas": "25 december", "christmas day": "25 december", "xmas": "25 december", "christmas eve": "24 december", "boxing day": "26 december", "new year's day": "1 january", "new year's": "1 january", "new year's eve": "31 december", "valentine's day": "14 february", "halloween": "31 october", "independence day": "4 july", "bonfire night": "5 november", "st patrick's day": "17 march"]
        guard let said = feasts[what] ?? (W.has(W.month, what) ? what : nil) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let this = calendar.component(.year, from: now), wanted = hit[2].map { Int($0) ?? ($0.hasPrefix("next") ? this + 1 : this) }
        guard let date = Relay.englishDate(said + (wanted.map { " \($0)" } ?? ""), now: now), let day = W.first("\\d{1,2}", said)?[0].flatMap({ Int($0) }), calendar.component(.day, from: date) == day else { return nil }
        let past = date < calendar.startOfDay(for: now) ? "was" : "is"
        return "\(englishDay(date, isShort: true).prefix(1).uppercased() + englishDay(date, isShort: true).dropFirst()) \(past) a \(englishDay(date).split(separator: " ")[0].replacingOccurrences(of: ",", with: "")): \(englishDay(date))."
    }
}

// MARK: - What it is called

extension MacControl {
    var englishName: String {
        switch self {
        case .dark(true): "dark mode"
        case .dark(false): "light mode"
        case .dark(nil): "the other appearance"
        case .volume(let level): "the volume at \(level)%"
        case .wifi(let on): on ? "Wi-Fi" : "turning Wi-Fi off"
        case .sleep: "sleep"
        case .restart: "restarting the Mac"
        case .shutDown: "shutting down the Mac"
        case .logOut: "logging out"
        case .timer(let seconds): "a timer for \(Daily.duration(seconds))"
        case .stopTimers: "stopping the timer"
        case .changeTimer(let seconds): "the timer at \(Daily.duration(seconds))"
        case .timeLeft: "the time left"
        case .select(let words, let which): which == .latest ? "the most recent one" : words
        case .rename(let name): "the new name: \(name)"
        case .group(let name): "the folder \(name)"
        case .menu(let titles): (titles.last ?? titles[0]).components(separatedBy: " › ").last ?? titles[0]
        case .arrange: "the windows"
        case .replace(let old, let new): "\(new) instead of \(old)"
        case .proofread: "the mistakes"
        case .countWords: "the word count"
        case .tidy(let rename): rename ? "the new names" : "tidying up"
        case .untidy: "the files as they were"
        case .heading(let name): "the part “\(name)”"
        case .reveal(let name), .attach(let name): "“\(name)”"
        case .pick(let entry, _): "“\(entry)”"
        case .give(let name): "“\(name)”"
        case .suggest(let entry, _): "“\(entry)”"
        case .play: "the test on this page"
        }
    }

    /// For a question or a step: "Put “letter” in the bin".
    var englishAct: String? {
        switch self {
        case .select(let words, .binned): "Put “\(words)” in the trash"
        case .select(_, .latest): "Pick the most recent one"
        case .select(let words, _): "Select “\(words)”"
        case .rename(let name): "Rename it “\(name)”"
        case .group(let name): "Put them in “\(name)”"
        case .menu: "Choose “\(name)”"
        case .arrange: "Arrange the windows"
        case .replace(let old, let new): "Replace “\(old)” with “\(new)”"
        case .proofread: "Correct the mistakes"
        case .countWords: "Count the words"
        case .tidy(let rename): rename ? "Rename the files" : "Tidy up the files"
        case .untidy: "Put the files back as they were"
        case .heading(let name): "Go to “\(name)”"
        case .reveal(let name): "Show “\(name)” in the Finder"
        case .attach(let name): "Attach “\(name)”"
        case .pick(let entry, let field): "Pick “\(entry)” from “\(field)”"
        case .give(let name): "Attach “\(name)”"
        case .suggest(let entry, let field): "Pick “\(entry)” under “\(field)”"
        case .play: "Take the test on this page"
        default: nil
        }
    }
}

// MARK: - Sums

extension English {
    /// "What's eighteen times twenty-four" as "18 * 24"; nil for anything that
    /// is not a sum.
    static func sumKeys(_ request: String) -> String? {
        // "Quarter past three plus fifty minutes" is an hour, and "… and write
        // the answer in the note" is one more thing to do.
        // "Half six" is an hour too, and money off or a tip is not that part of it.
        guard !Wording.has("\\b(?:past|o'?clock|[ap]\\.?m|time|minutes?|hours?|days?|weeks?)\\b|\\d[ap]m\\b|\\bhalf (?:[1-9]|1[0-2])\\b(?! ?[%\\d])|(?:%|\\bper ?cent) (?:off|tip|service)\\b", Wording.withDigits(request)), Relay.englishClauses(request).count == 1 else { return nil }
        var said = Wording.withDigits(Wording.cut("(?<=\\d),(?=\\d{3}\\b)", Wording.bare(request), with: "").replacingOccurrences(of: "\u{2212}", with: "-"))
        said = Wording.cut("[ ,?!.=:]+$", said, with: "")
        let opening = "^(?:and |so )?(?:what(?:'s| is| are| does)|how much(?: is| are| does)?|calculate|work ?out|compute|figure out|tell me|do|what do (?:i|you|we) get if (?:i|you|we)|give me)\\b(?: me)?(?: (?:what|how much)(?: is|'s| are)?)?[ :,]+"
        let ending = "(?:[ ,]+(?:equals?|makes?|comes? to|gives?|is|does(?: that| it)? (?:make|give|come to)|add up to)(?: what| how much)?|[ ,]+(?:what|how much)(?:'s| is| does)(?: that| it)?(?: make| come to| in all)?|[ ,]+in (?:total|all)|[ ,]+altogether)$"
        let isAsked = Wording.has(opening, said) || Wording.has(ending, said)
        said = Wording.cut(ending, Wording.cut(opening, said, with: ""), with: "")
        // "Seven" alone stays a word elsewhere; here it is a number.
        said = Wording.cut("\\bone\\b", said, with: "1")
        for (words, sign) in [("(?:times|multiplied by|x|×)", "*"), ("(?:divided by|over|÷)", "/"), ("(?:plus|and|added to)", "+"), ("(?:minus|less|take away|subtract)", "-"), ("(?:percent|per cent|%) of", "%")] {
            said = Wording.cut("(?<=[\\d.] ?|dollars |pounds |euros )(?<![\\p{L}])\(words)(?![\\p{L}])(?= ?[\\d£$€a])", said, with: " \(sign) ")
        }
        let money = "(?: ?(?:pounds?|quid|dollars?|bucks?|euros?|pence|cents))?", number = "[£$€]?(\\d+(?:\\.\\d+)?)\(money)"
        // "350 plus 20 percent".
        if let hit = Wording.whole("\(number)\\s*([+*/-])\\s*(\\d+(?:\\.\\d+)?) ?(?:percent|per cent|%)(?: (?:vat|tax|tip|service))?", said), hit[2] == "+" || hit[2] == "-", let part = hit[3].flatMap({ Decimal(string: $0) }) {
            return "\(hit[1] ?? "") * \(hit[2] == "+" ? 1 + part / 100 : 1 - part / 100)"
        }
        guard Wording.whole("\(number)(?:\\s*[+*/%-]\\s*\(number))+", said) != nil else { return isAsked || Wording.has("percent|half|third|quarter|double|triple|split|divide|multiply|add |take |subtract", request) ? sum(Wording.withDigits(request)).flatMap(plainKeys) : nil }
        // "24/12" is a date and "3-4" a range.
        guard isAsked || Wording.has("times|multipl|divided|plus|minus|percent|per cent|%|take away|[×÷+*]", request) else { return nil }
        return Wording.cut("[£$€]|(?:pounds?|quid|dollars?|bucks?|euros?|pence|cents)", said, with: "")
    }
    private static func plainKeys(_ said: String) -> String? { said.replacingOccurrences(of: "% de", with: "%") }
}
