import Foundation
import IOKit.ps

/// What a Mac does that no app has a button for. It travels as an address of
/// its own, `survole://dark/on`, so it is shown, allowed and logged like one.
public enum MacControl: Equatable, Sendable {
    case dark(Bool?), volume(Int), wifi(Bool), sleep, restart, shutDown, logOut, timer(seconds: Int), stopTimers, changeTimer(seconds: Int), timeLeft
    /// See Desk.swift.
    case select(String, FileNames.Which), rename(String), group(String), menu([String]), arrange([String: Place]), replace(String, String), proofread, countWords
    /// The plan the person just agreed to, and the way back. See Papers.swift.
    case tidy(rename: Bool), untidy
    /// The part of the page under this heading, else its first mention.
    case heading(String)
    /// The file just found, in the Finder or in what is being written: only
    /// its name, the place is kept by the app. See FileFinder.swift.
    case reveal(String), attach(String)
    /// An entry of a pop-up menu, and the menu it is in.
    case pick(String, String)
    /// The file of a task shown by hand, to the panel that is opening: only its
    /// name, the place is kept by the app. See FilePanel.swift.
    case give(String)
    /// What a page proposes under a field while it is filled in: the entry, and the field.
    case suggest(String, String)
    /// The test or game of the page in front. See Game.swift.
    case play(Game, Game.Hue?)

    static let scheme = "survole"

    public var address: String {
        let path = switch self {
        case .dark(let on): "dark/" + (on.map { $0 ? "on" : "off" } ?? "other")
        case .volume(let level): "volume/\(level)"
        case .wifi(let on): "wifi/" + (on ? "on" : "off")
        case .sleep: "sleep/now"
        case .restart: "restart/ask"
        case .shutDown: "shutdown/ask"
        case .logOut: "logout/ask"
        case .timer(let seconds): "timer/\(seconds)"
        case .stopTimers: "timer/stop"
        case .changeTimer(let seconds): "timer-change/\(seconds)"
        case .timeLeft: "timer-left/now"
        case .select(let words, let which): Self.pack("select/\(which.rawValue)", [words])
        case .rename(let name): Self.pack("rename/one", [name])
        case .group(let name): Self.pack("group/all", [name])
        case .menu(let titles): Self.pack("menu/one", titles)
        case .arrange(let places): Self.pack("arrange/windows", places.sorted { $0.key < $1.key }.flatMap { [$0.key, $0.value.rawValue] })
        case .replace(let old, let new): Self.pack("replace/all", [old, new])
        case .proofread: "proofread/text"
        case .countWords: "count/words"
        case .tidy(let rename): "tidy/" + (rename ? "names" : "folders")
        case .untidy: "untidy/now"
        case .heading(let name): Self.pack("heading/to", [name])
        case .reveal(let name): Self.pack("reveal/file", [name])
        case .attach(let name): Self.pack("attach/file", [name])
        case .pick(let entry, let field): Self.pack("pick/entry", [entry, field])
        case .give(let name): Self.pack("give/file", [name])
        case .suggest(let entry, let field): Self.pack("suggest/entry", [entry, field])
        case .play(let game, let hue): Self.pack("play/\(game.rawValue)", hue.map { [$0.rawValue] } ?? [])
        }
        return "\(Self.scheme)://\(path)"
    }

    /// Names travel as values of the address, whatever they contain.
    private static func pack(_ path: String, _ values: [String]) -> String {
        var parts = URLComponents()
        parts.queryItems = values.map { URLQueryItem(name: "v", value: $0) }
        return "\(path)?\(parts.percentEncodedQuery ?? "")"
    }

    public init?(address: String) {
        guard let url = URL(string: address), url.scheme == Self.scheme, let name = url.host else { return nil }
        let value = url.lastPathComponent
        let packed = URLComponents(string: address)?.queryItems?.compactMap(\.value) ?? []
        switch name {
        case "dark": self = .dark(value == "on" ? true : value == "off" ? false : nil)
        case "volume": guard let level = Int(value) else { return nil }; self = .volume(min(max(level, 0), 100))
        case "wifi": self = .wifi(value == "on")
        case "sleep": self = .sleep
        case "restart": self = .restart
        case "shutdown": self = .shutDown
        case "logout": self = .logOut
        case "timer":
            if value == "stop" { self = .stopTimers } else {
                guard let seconds = Int(value), seconds > 0, seconds <= 86_400 else { return nil }
                self = .timer(seconds: seconds)
            }
        case "timer-change":
            guard let seconds = Int(value), seconds > 0, seconds <= 86_400 else { return nil }
            self = .changeTimer(seconds: seconds)
        case "timer-left": self = .timeLeft
        case "select": guard let which = FileNames.Which(rawValue: value), packed.count == 1 else { return nil }; self = .select(packed[0], which)
        case "rename": guard packed.count == 1 else { return nil }; self = .rename(packed[0])
        case "group": guard packed.count == 1 else { return nil }; self = .group(packed[0])
        case "menu": guard !packed.isEmpty else { return nil }; self = .menu(packed)
        case "arrange":
            guard packed.count >= 2, packed.count % 2 == 0 else { return nil }
            var places: [String: Place] = [:]
            for index in stride(from: 0, to: packed.count, by: 2) { places[packed[index]] = Place(rawValue: packed[index + 1]) }
            self = .arrange(places)
        case "tidy": self = .tidy(rename: value == "names")
        case "untidy": self = .untidy
        case "heading": guard packed.count == 1 else { return nil }; self = .heading(packed[0])
        case "reveal": guard packed.count == 1 else { return nil }; self = .reveal(packed[0])
        case "attach": guard packed.count == 1 else { return nil }; self = .attach(packed[0])
        case "replace": guard packed.count == 2 else { return nil }; self = .replace(packed[0], packed[1])
        case "proofread": self = .proofread
        case "give": guard packed.count == 1 else { return nil }; self = .give(packed[0])
        case "suggest": guard packed.count == 2 else { return nil }; self = .suggest(packed[0], packed[1])
        case "pick": guard packed.count == 2 else { return nil }; self = .pick(packed[0], packed[1])
        case "play": guard let game = Game(rawValue: value) else { return nil }; self = .play(game, packed.first.flatMap(Game.Hue.init(rawValue:)))
        case "count": self = .countWords
        default: return nil
        }
    }

    /// "9 minutes et 43 secondes".
    public static func duration(_ seconds: Int) -> String { Daily.duration(seconds) }

    /// These close what is open or cut the connection.
    var needsYes: Bool {
        switch self {
        case .restart, .shutDown, .logOut, .wifi(false): true
        default: false
        }
    }

    /// "Mode sombre", as the bar shows it.
    public var name: String {
        if Tongue.current == .english { return englishName }
        return switch self {
        case .dark(true): "le mode sombre"
        case .dark(false): "le mode clair"
        case .dark(nil): "l’autre apparence"
        case .volume(let level): "le volume à \(level) %"
        case .wifi(let on): on ? "le Wi-Fi" : "la coupure du Wi-Fi"
        case .sleep: "la mise en veille"
        case .restart: "le redémarrage"
        case .shutDown: "l’extinction du Mac"
        case .logOut: "la fermeture de session"
        case .timer(let seconds): "un minuteur de \(Daily.duration(seconds))"
        case .stopTimers: "l’arrêt du minuteur"
        case .changeTimer(let seconds): "le minuteur à \(Daily.duration(seconds))"
        case .timeLeft: "le temps qui reste"
        case .select(let words, let which): which == .latest ? "le plus récent" : words
        case .rename(let name): "le nouveau nom : \(name)"
        case .group(let name): "le dossier \(name)"
        case .menu(let titles): titles[0].components(separatedBy: " › ").last ?? titles[0]
        case .arrange: "les fenêtres"
        case .replace(let old, let new): "\(new) à la place de \(old)"
        case .proofread: "les fautes"
        case .countWords: "le nombre de mots"
        case .tidy(let rename): rename ? "les nouveaux noms" : "le rangement"
        case .untidy: "les fichiers comme avant"
        case .heading(let name): "la partie « \(name) »"
        case .reveal(let name), .attach(let name): "« \(name) »"
        case .pick(let entry, _): "« \(entry) »"
        case .give(let name): "« \(name) »"
        case .suggest(let entry, _): "« \(entry) »"
        case .play: "le test de cette page"
        }
    }
}

/// "Passe en mode sombre", "mets le volume à trente pour cent", "il me reste
/// combien de batterie", "deux cents degrés en Fahrenheit": an ordinary day.
enum Daily {
    enum Found { case steps([PlannedAction], String, Bool), answer(String) }

    private static let set = "(?:mets|met|mettre|passe|passer|active|activer|allume|bascule|reviens|remets|reste|je veux|je voudrais)(?: moi| le mac| l ordi| l ecran| tout| toi)?"
    private static let unset = "(?:desactive|desactiver|enleve|enlever|coupe|couper|arrete|eteins|quitte|sors|retire)(?: moi)?"

    static func read(_ said: Everyday.Said, now: Date) -> Found? {
        read(said, plain: said.plain, now: now) ?? {
            // "Arrête le minuteur c'est bon", "bon mets-moi en mode sombre du coup".
            let short = Conversation.plain(said.text)
            return short == said.plain ? nil : read(said, plain: short, now: now)
        }()
    }

    /// "En trois fois, trente euros": "en 3 fois 30 euros".
    static func withDigits(_ text: String) -> String {
        SpokenNumber.digits(in: " " + French.plain(text.replacingOccurrences(of: "€", with: " euros ")).joined(separator: " ") + " ").trimmingCharacters(in: .whitespaces)
    }

    private static func read(_ said: Everyday.Said, plain: String, now: Date) -> Found? {
        // "Cinquante minutes" and "50 minutes" are one.
        let digits = SpokenNumber.digits(in: " " + plain.replacingOccurrences(of: "pour cent", with: "pourcent") + " ").trimmingCharacters(in: .whitespaces)
        // "Mets un réveil à sept heures et quart": a timer up to that hour.
        if let hit = groups("(?:mets|met|regle|programme|cree|ajoute)(?: moi)? (?:un |le |mon |1 )?(?:reveil|alarme) (?:pour |a |demain a |demain matin a )+([0-9]{1,2}) ?(?:h|heures?)(?: ?(?:et )?([0-9]{1,2}|quart|demie?|moins le quart|moins quart))?(?: (?:du matin|demain|demain matin))?(?: .*)?|reveille moi (?:demain )?a ([0-9]{1,2}) ?(?:h|heures?)(?: ?(?:et )?([0-9]{1,2}|quart|demie?))?(?: .*)?", digits),
            let hour = (hit[1] ?? hit[3]).flatMap({ Int($0) }), hour < 24 {
            let part = hit[2] ?? hit[4]
            let minute = switch part { case "quart": 15; case "demi", "demie": 30; case "moins le quart", "moins quart": -15; default: Int(part ?? "0") ?? 0 }
            let clock = (hour * 60 + minute + 1440) % 1440
            if let next = Calendar.current.nextDate(after: now, matching: DateComponents(hour: clock / 60, minute: clock % 60, second: 0), matchingPolicy: .nextTime) {
                return .steps([.openURL(url: MacControl.timer(seconds: max(1, Int(next.timeIntervalSince(now)))).address, browser: nil)], "the Mac itself", false)
            }
        }
        if let control = control(plain, digits, said: said) {
            return .steps([.openURL(url: control.address, browser: nil)], "the Mac itself", control.needsYes)
        }
        if let keys = keys(plain) { return .steps(keys, "the Mac itself", false) }
        if let state = state(plain) { return .answer(state) }
        if let result = convert(digits) ?? shared(digits) ?? reduced(digits) ?? days(plain, now: now) ?? hours(digits) ?? worldClock(plain, now: now) ?? spelling(said) { return .answer(result) }
        return nil
    }

    static func groups(_ pattern: String, _ text: String) -> [String?]? {
        guard let regex = try? NSRegularExpression(pattern: "^(?:\(pattern))$"), let hit = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (0..<hit.numberOfRanges).map { Range(hit.range(at: $0), in: text).map { String(text[$0]) } }
    }

    // MARK: The Mac

    private static func control(_ plain: String, _ digits: String, said: Everyday.Said) -> MacControl? {
        func fits(_ pattern: String) -> Bool { groups(pattern, plain) != nil }
        let look = "(?:mode|theme|apparence|affichage)"
        // "Mets le truc tout noir là, le mode nuit", "remets en blanc".
        if fits("\(set)(?: .*)? (?:tout |en )(?:noir|noire)(?: .*)?|\(set) .*(?:mode|theme) (?:nuit|sombre|noir)") { return .dark(true) }
        if fits("\(set)(?: .*)? (?:tout |en )(?:blanc|blanche)(?: .*)?") { return .dark(false) }
        if fits("(?:\(set) )?(?:en |le |au |l )?\(look) (?:sombre|nuit|noire?|dark)|\(set) en sombre|\(unset) (?:le |l )?\(look) (?:claire?|jour)") { return .dark(true) }
        if fits("(?:\(set) )?(?:en |le |au |l )?\(look) (?:claire?|jour|normal|light)|\(set) en clair|\(unset) (?:le |du |l )?\(look) (?:sombre|nuit|noire?|dark)") { return .dark(false) }
        if fits("change (?:de |le )?(?:mode|theme|apparence)(?: sombre| clair)?") { return .dark(nil) }
        if let level = groups("(?:mets|met|mettre|remets|remet|regle|passe|baisse|monte|remonte|descends|augmente)?(?: moi)? ?(?:le |du )?(?:son|volume) (?:a|sur|jusqu a) (?:([0-9]{1,3})(?: ?%| ?pourcent)?|la moitie|moitie|mi volume)", digits.replacingOccurrences(of: "%", with: " pourcent")) {
            return .volume(level[1].flatMap { Int($0) } ?? 50)
        }
        let wifi = "(?:wifi|wi fi|le reseau sans fil)"
        if fits("\(unset) (?:le |la connexion )?\(wifi)") { return .wifi(false) }
        if fits("(?:active|activer|allume|remets|reactive|rallume|mets|connecte)(?: moi)? (?:le |au )?\(wifi)") { return .wifi(true) }
        let mac = "(?:l ordinateur|l ordi|le mac|mon mac|mon ordi|mon ordinateur|la machine|le mac book|le macbook)"
        if fits("(?:mets|met|passe)(?: moi)? (?:\(mac) )?en veille|(?:endors|mets en veille) \(mac)|veille") { return .sleep }
        if fits("(?:redemarre|redemarrer|relance|reboote|restart) \(mac)|redemarre") { return .restart }
        if fits("(?:eteins|eteindre|arrete|arreter|coupe) (?:moi )?\(mac)") { return .shutDown }
        if fits("(?:ferme|fermer|deconnecte|quitte) (?:ma |la )?session|deconnecte moi(?: de ma session| du mac)") { return .logOut }
        if fits("(?:arrete|annule|stoppe|coupe|supprime|enleve)(?: moi)? (?:le |les |mon |mes |tous les )?(?:minuteurs?|timers?|comptes? a rebours|chrono)") { return .stopTimers }
        let clock = "(?:minuteurs?|timers?|comptes? a rebours|chrono)"
        if fits("(?:il )?(?:me )?reste (?:encore )?combien(?: de temps)?(?: (?:au|sur le|dans le) \(clock))?") && plain.contains("minuteur") || fits("combien (?:de temps )?(?:il )?(?:me )?reste(?: t il)? (?:au|sur le) \(clock)|(?:le )?\(clock) (?:il )?(?:en est ou|reste combien)") { return .timeLeft }
        if let hit = groups("(?:change|regle|passe|mets) (?:le|mon) \(clock) (?:pour|a|sur|de) (.+)", digits), let time = hit[1], let seconds = seconds(time) { return .changeTimer(seconds: seconds) }
        let timer = "(?:mets|met|lance|demarre|programme|regle|fais|cree|ajoute|previens|previens|alerte|sonne|je veux|il me faut)(?: moi)? (?:(?:un |le |1 )?(?:minuteur|minuterie|timer|compte a rebours|chrono)(?: de| d| pour| sur| a)?|dans|dans (?:genre|environ)) ([0-9].*?|une? (?:heure|minute|demie? heure|quart d heure).*?|trois quarts d heure)(?: pour .*| s il te plait| stp| je .*)?"
        if let hit = groups(timer, digits), let time = hit[1], let seconds = seconds(time) { return .timer(seconds: seconds) }
        if let hit = groups("(?:minuteur|timer) (?:de )?([0-9].*)", digits), let time = hit[1], let seconds = seconds(time) { return .timer(seconds: seconds) }
        return nil
    }

    /// "1 heure et 30 minutes", "12 minutes", "1 h 30", "1 minute et demie".
    static func seconds(_ said: String) -> Int? {
        // "Trois quarts d'heure", "une demi-heure", "un quart d'heure".
        if let part = ["(?:3|trois) quarts? d heure": 2700, "(?:1 |une? )?demie? heure": 1800, "(?:1 |une? )?quart d heure": 900].first(where: { groups($0.key, said) != nil }) { return part.value }
        let text = said.replacingOccurrences(of: "^une? (?=heure|minute)", with: "1 ", options: .regularExpression)
        guard let hit = groups("(?:([0-9]+) ?(?:h|heures?))?(?: ?(?:et )?([0-9]+)(?![0-9])(?: ?(?:min|minutes?|mn))?)?(?: ?(?:et )?([0-9]+)(?: ?(?:s|secondes?))?)?( et demie?| et quart)?", text) else { return nil }
        // "12" alone has no unit.
        guard text.range(of: "[a-z]", options: .regularExpression) != nil else { return nil }
        let hours = hit[1].flatMap { Int($0) }, minutes = hit[2].flatMap { Int($0) }, left = hit[3].flatMap { Int($0) }
        var total = (hours ?? 0) * 3600 + (minutes ?? 0) * 60 + (left ?? 0)
        if let part = hit[4] { total += (hours != nil && minutes == nil ? 3600 : 60) / (part.contains("demi") ? 2 : 4) }
        return total > 0 && total <= 86_400 ? total : nil
    }

    static func duration(_ seconds: Int) -> String {
        if Tongue.current == .english { return englishDuration(seconds) }
        let parts = [(seconds / 3600, "heure"), (seconds % 3600 / 60, "minute"), (seconds % 60, "seconde")].filter { $0.0 > 0 }
        let said = parts.map { "\($0.0) \($0.1)\($0.0 > 1 ? "s" : "")" }
        return said.count < 3 ? said.joined(separator: " et ") : "\(said[0]), \(said[1]) et \(said[2])"
    }

    private static func keys(_ plain: String) -> [PlannedAction]? {
        func press(_ key: String, _ times: Int) -> [PlannedAction] { Array(repeating: .press(KeyCombo(modifiers: [], key: key)), count: times) }
        let light = "(?:la |de la )?(?:luminosite|lumiere)(?: de l ecran| du mac)?", much = plain.contains("beaucoup") || plain.contains("fond") || plain.contains("max") || plain.contains("minimum") ? 8 : 3
        let some = "(?: un peu| beaucoup| encore| a fond| au max(?:imum)?| au minimum)?", why = "(?:(?:c est|il fait|l ecran est) (?:un peu |beaucoup |vraiment )?(?:trop )?(?:lumineux|sombre|clair|fort|brillant)(?: la)? )?"
        if groups("\(why)(?:baisse|baisser|diminue|diminuer|reduis|reduire)(?: moi)?\(some) \(light)\(some)|(?:c est |l ecran est )trop (?:lumineux|brillant)(?: la)?|(?:rends |mets )?l ecran (?:un peu )?(?:moins lumineux|plus sombre)", plain) != nil { return press("brightnessdown", much) }
        if groups("\(why)(?:monte|monter|augmente|augmenter|remonte)(?: moi)?\(some) \(light)\(some)|(?:l ecran est )trop sombre(?: la)?|(?:rends |mets )?l ecran (?:un peu )?plus (?:lumineux|clair)|(?:mets )?(?:la )?luminosite (?:a fond|au max(?:imum)?)", plain) != nil { return press("brightnessup", much) }
        // Nothing else on a Mac is too loud, or hard to hear.
        if groups("(?:c est |il est |le son est )?(?:beaucoup |vraiment |un peu )?trop fort|moins fort|ca hurle|baisse|(?:mets |mets ca )?moins fort", plain) != nil { return press("volumedown", 2) }
        if groups("(?:j )?entends? (?:rien|pas|pas bien|mal)|on entend rien|(?:mets |mets ca )?plus fort|c est pas assez fort|le son est trop (?:bas|faible)", plain) != nil { return press("volumeup", 3) }
        if groups("(?:coupe|enleve|mets)(?: moi)?(?: carrement| completement| tout)? (?:le )?(?:son|en muet|muet)", plain) != nil { return press("mute", 1) }
        if groups("(?:on (?:n )?y voit (?:rien|pas grand chose|mal)|j y vois rien|il fait sombre)(?: .*(?:clair|lumi|ecran).*)?|.*l ecran plus clair", plain) != nil { return press("brightnessup", much) }
        if groups("(?:verrouille|verrouiller|bloque|lock)(?: moi)? (?:l ecran|le mac|mon mac|l ordi|l ordinateur|mon ordi|la session|ma session)(?: (?:je|j ai|j y|s il).*)?", plain) != nil { return [.press(KeyCombo(machine: "cmd+ctrl+q")!)] }
        if groups("(?:active|activer|mets|met|passe|desactive|desactiver|enleve|coupe)(?: moi)?(?: en)?(?: mode)?(?: le| la)?(?: mode)? (?:ne pas deranger|concentration)", plain) != nil {
            return [.openURL(url: "x-apple.systempreferences:com.apple.Focus-Settings.extension", browser: nil)]
        }
        return nil
    }

    private static func state(_ plain: String) -> String? {
        let left = "(?:il (?:me |m en )?reste |j ai |il y a |on a )?", many = "combien (?:de |d )?"
        if groups("(?:\(left)\(many)(?:la )?(?:batterie|charge|autonomie)(?: (?:il )?(?:me )?reste(?: t il)?| j ai| sur le mac)?|(?:quel est |c est quoi |donne moi |dis moi )?(?:le |mon )?niveau de (?:la )?(?:batterie|charge)|(?:la |ma )?batterie(?: est)? a combien|\(left)(?:encore )?(?:de la|assez de) batterie|est ce que (?:le mac|mon mac|l ordi) (?:est )?(?:en )?charge)", plain) != nil { return battery() }
        if groups("\(left)\(many)(?:place|espace|stockage|memoire)(?: libre| disponible)?(?: (?:il |qui )?(?:me )?reste(?: t il)?)?(?: (?:sur|dans) (?:le |mon |l )?(?:disque|mac|ordi|ordinateur)(?: dur)?)?|(?:le |mon )?(?:disque|mac) est (?:plein|rempli)", plain) != nil { return disk() }
        if groups("(?:j ai |c est |on a |je suis sur |je suis en )?(?:quelle|quel|c est quoi la|quelle est la)(?: est)? version (?:du |de |d |de mon |du systeme )?(?:mac|macos|mac os|systeme|ordi|l ordinateur)(?: que j ai| j ai)?|(?:mon mac|le mac) est a jour", plain) != nil {
            let version = ProcessInfo.processInfo.operatingSystemVersion
            return "Ce Mac a macOS \(version.majorVersion).\(version.minorVersion)" + (version.patchVersion > 0 ? ".\(version.patchVersion)." : ".")
        }
        return nil
    }

    static func battery() -> String? {
        let info = IOPSCopyPowerSourcesInfo().takeRetainedValue()
        guard let sources = IOPSCopyPowerSourcesList(info).takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in sources {
            guard let about = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any], let level = about[kIOPSCurrentCapacityKey] as? Int else { continue }
            let isPlugged = about[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
            let minutes = about[kIOPSTimeToEmptyKey] as? Int ?? -1
            return Tongue.say("La batterie est à \(level) %", "The battery is at \(level)%") + (isPlugged ? Tongue.say(", et le Mac est branché.", ", and the Mac is plugged in.") : minutes > 0 ? Tongue.say(", soit environ ", ", about ") + "\(duration(minutes / 10 * 600 + 600))." : ".")
        }
        return Tongue.say("Ce Mac n’a pas de batterie.", "This Mac has no battery.")
    }

    static func disk() -> String? {
        let keys: Set<URLResourceKey> = [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey]
        guard let values = try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: keys), let free = values.volumeAvailableCapacityForImportantUsage, let all = values.volumeTotalCapacity else { return nil }
        return Tongue.say("Il reste \(free / 1_000_000_000) Go de libre sur \(all / 1_000_000_000) Go.", "There are \(free / 1_000_000_000) GB free out of \(all / 1_000_000_000) GB.")
    }

    // MARK: Small sums

    private static let units: [(names: String, kind: String, factor: Double, shown: String)] = [
        ("millimetres?|mm", "length", 0.001, "millimètres"), ("centimetres?|cm", "length", 0.01, "centimètres"), ("metres?|m", "length", 1, "mètres"), ("kilometres?|km|bornes", "length", 1000, "kilomètres"),
        ("miles?|milles?|miles anglais", "length", 1609.344, "miles"), ("pieds?", "length", 0.3048, "pieds"), ("pouces?", "length", 0.0254, "pouces"), ("yards?", "length", 0.9144, "yards"),
        ("milligrammes?|mg", "mass", 0.001, "milligrammes"), ("grammes?|g", "mass", 1, "grammes"), ("kilogrammes?|kilos?|kg", "mass", 1000, "kilos"), ("tonnes?", "mass", 1_000_000, "tonnes"),
        ("livres? (?:anglaises?|anglo saxonnes?|americaines?)|pounds?|lbs?", "mass", 453.592, "livres anglaises"), ("livres?(?: francaises?)?", "mass", 500, "livres"), ("onces?|oz", "mass", 28.3495, "onces"),
        ("millilitres?|ml", "volume", 0.001, "millilitres"), ("centilitres?|cl", "volume", 0.01, "centilitres"), ("decilitres?|dl", "volume", 0.1, "décilitres"), ("litres?|l", "volume", 1, "litres"),
        ("gallons?", "volume", 3.78541, "gallons"), ("cuilleres? a soupe", "volume", 0.015, "cuillères à soupe"), ("cuilleres? a cafe", "volume", 0.005, "cuillères à café"),
        ("secondes?", "time", 1, "secondes"), ("minutes?", "time", 60, "minutes"), ("heures?", "time", 3600, "heures"), ("jours?", "time", 86_400, "jours"), ("semaines?", "time", 604_800, "semaines"),
        ("degres? celsius|degres? centigrades?|celsius|degres?", "heat", 1, "°C"), ("degres? fahrenheit|fahrenheit", "heat", 2, "°F"),
    ]

    private static func convert(_ text: String) -> String? {
        let names = units.map(\.names).joined(separator: "|"), lead = "(?:convertis |conversion de |combien font |combien fait |c est combien |ca fait combien )?"
        var hit = groups("\(lead)([0-9]+(?:[.,][0-9]+)?) ?(\(names)) (?:ca fait |c est |egale? |font |fait )?(?:combien )?(?:en|de|d) (\(names))(?: ca fait combien| s il te plait)?", text)
        if hit == nil, let turned = groups("(?:combien de |il y a combien de |combien y a t il de |ca fait combien de )(\(names)) (?:(?:il )?y a |(?:il )?y a t il |ca fait )?(?:dans|pour|en) (?:([0-9]+(?:[.,][0-9]+)?)|une?) ?(\(names))(?: (?:la |une )?livre francaise(?: hein)?)?", text) {
            hit = [nil, turned[2] ?? "1", turned[3], turned[1]]
        }
        // "Ma recette dit 350 Fahrenheit, ça fait quoi chez nous ?"
        if hit == nil, let foreign = groups("(?:.* )?([0-9]+(?:[.,][0-9]+)?) ?(degres? fahrenheit|fahrenheit|miles?|pieds?|pouces?|yards?|onces?|gallons?|pounds?|lbs?)(?: .*)? ?(?:ca fait|c est|ca donne|ca represente)(?: quoi| combien)(?: .*)?", text) {
            let home = [("fahrenheit", "celsius"), ("mile", "kilometres"), ("pied", "metres"), ("pouce", "centimetres"), ("yard", "metres"), ("once", "grammes"), ("gallon", "litres"), ("pound", "kilos"), ("lb", "kilos")]
            hit = [nil, foreign[1], foreign[2], home.first { (foreign[2] ?? "").contains($0.0) }?.1]
        }
        // Nobody here asks for more Fahrenheit: "350 Fahrenheit, je mets le four à combien ?"
        if hit == nil, let heat = groups("(?:.* )?([0-9]+(?:[.,][0-9]+)?) ?(?:degres? )?fahrenheit(?: .*)?", text), text.range(of: "\\b(?:combien|quoi|chez nous|en france|equivalent|en vrai)\\b", options: .regularExpression) != nil {
            hit = [nil, heat[1], "fahrenheit", "celsius"]
        }
        func unit(_ name: String?) -> (names: String, kind: String, factor: Double, shown: String)? { name.flatMap { name in units.first { groups($0.names, name) != nil } } }
        guard let hit, let amount = hit[1].flatMap({ Double($0.replacingOccurrences(of: ",", with: ".")) }), let from = unit(hit[2]), let to = unit(hit[3]), from.kind == to.kind, from.shown != to.shown else { return nil }
        let result = from.kind != "heat" ? amount * from.factor / to.factor : from.factor == 1 ? amount * 9 / 5 + 32 : (amount - 32) * 5 / 9
        func named(_ unit: (names: String, kind: String, factor: Double, shown: String), _ value: Double) -> String {
            abs(value) >= 2 || unit.kind == "heat" ? unit.shown : unit.shown.split(separator: " ").map { $0.hasSuffix("s") ? String($0.dropLast()) : String($0) }.joined(separator: " ")
        }
        return "\(number(amount)) \(named(from, amount)) = \(number(result)) \(named(to, result))"
    }

    /// "Un pantalon à soixante euros avec moins trente pour cent".
    private static func reduced(_ text: String) -> String? {
        guard let hit = groups("(?:.* )?([0-9]+(?:[.,][0-9]+)?) ?(?:euros?|€|balles)(?: .*)? ?(?:moins|reduction de|remise de|solde a|soldee? a) ?([0-9]{1,2}) ?pourcent(?: .*)?|(?:.* )?moins ([0-9]{1,2}) ?pourcent (?:sur|de) .*?([0-9]+(?:[.,][0-9]+)?) ?(?:euros?|€|balles)?(?: .*)?", text),
            let price = Double((hit[1] ?? hit[4] ?? "").replacingOccurrences(of: ",", with: ".")), let off = Double(hit[2] ?? hit[3] ?? "") else { return nil }
        return "Ça fait \(number(price * (100 - off) / 100)) €, soit \(number(price * off / 100)) € de moins."
    }

    /// "On est sept et l'addition c'est 240, chacun donne combien ?"
    private static func shared(_ text: String) -> String? {
        // "On est sept": a small number alone stays a word.
        let small = ["deux", "trois", "quatre", "cinq", "six", "sept", "huit", "neuf", "dix", "onze", "douze", "treize", "quatorze", "quinze", "seize"]
        let text = text.replacingOccurrences(of: "([0-9]+) (?:euros?|€) ([0-9]{2})(?= |$)", with: "$1,$2 euros", options: .regularExpression).split(separator: " ").map { word in small.firstIndex(of: String(word)).map { String($0 + 2) } ?? String(word) }.joined(separator: " ")
        let bill = "(?:l addition|la note|le total|le resto|le cadeau|la facture|tout|ca)", people = "(?:on est|nous sommes|on sera|a|pour|divise par|entre)"
        let each = "(?: ?(?:chacun|chacune|par personne|par tete|on|ca)?(?: (?:donne|paye|paie|doit|met|fait|c est|on doit))?(?: combien)?(?: chacun| chacune| par personne| par tete)?)?"
        let sum = "([0-9]+(?:[.,][0-9]+)?)(?: euros?| €| balles)?"
        var found: (String, String)?
        if let hit = groups("\(people) ([0-9]+)(?: personnes)?(?: et)? \(bill) (?:c est|fait|est de|coute|est a|fait)? ?\(sum)\(each)", text), let many = hit[1], let total = hit[2] { found = (total, many) }
        if found == nil, let hit = groups("\(bill) (?:c est|fait|est de|coute|est a) \(sum)(?: et)? (?:on est|a|pour|on sera) ([0-9]+)(?: personnes)?\(each)", text), let total = hit[1], let many = hit[2] { found = (total, many) }
        guard let found, text.contains("chac") || text.contains("par ") || text.contains("combien"), let total = Double(found.0.replacingOccurrences(of: ",", with: ".")), let many = Double(found.1), many > 1 else { return nil }
        let part = NumberFormatter()
        (part.locale, part.numberStyle, part.minimumFractionDigits, part.maximumFractionDigits) = (Locale(identifier: "fr_FR"), .decimal, total / many == (total / many).rounded() ? 0 : 2, 2)
        return "Ça fait \(part.string(from: (total / many) as NSNumber) ?? "") € chacun."
    }

    static func number(_ value: Double) -> String {
        let format = NumberFormatter()
        format.locale = Locale(identifier: Tongue.say("fr_FR", "en_GB"))
        format.numberStyle = .decimal
        format.maximumFractionDigits = abs(value) < 1 ? 4 : 2
        return format.string(from: value as NSNumber) ?? "\(value)"
    }

    private static let months = ["janvier", "fevrier", "mars", "avril", "mai", "juin", "juillet", "aout", "septembre", "octobre", "novembre", "decembre"]

    /// "Dans combien de jours c'est Noël".
    private static func days(_ plain: String, now: Date) -> String? {
        guard let what = groups("(?:dans combien de (?:jours?|temps)(?: c est| est ce qu on est| on est| est)?|c est dans combien de (?:jours?|temps)|(?:il reste |il y a )?combien de jours (?:avant|jusqu a|il reste avant|reste t il avant)|on est a combien de jours de) (?:le |la |l )?(.+)", plain)?[1] else { return nil }
        let feasts = ["noel": (25, 12, "Noël"), "nouvel an": (1, 1, "le nouvel an"), "jour de l an": (1, 1, "le jour de l’an"), "saint valentin": (14, 2, "la Saint-Valentin"), "14 juillet": (14, 7, "le 14 juillet"), "halloween": (31, 10, "Halloween"), "reveillon": (31, 12, "le réveillon")]
        var date = feasts[what]
        let digits = SpokenNumber.digits(in: " \(what) ").trimmingCharacters(in: .whitespaces)
        if date == nil, let hit = groups("(1er|[0-9]{1,2}) (\(months.joined(separator: "|")))", digits), let day = Int(hit[1]!.replacingOccurrences(of: "er", with: "")), let month = months.firstIndex(of: hit[2]!) { date = (day, month + 1, "le \(hit[1]!) \(hit[2]!)") }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let today = calendar.startOfDay(for: now)
        guard let date, calendar.date(from: DateComponents(year: 2028, month: date.1, day: date.0)).map({ calendar.component(.day, from: $0) == date.0 }) == true else { return nil }
        if calendar.component(.day, from: today) == date.0, calendar.component(.month, from: today) == date.1 { return "C’est aujourd’hui !" }
        guard let next = calendar.nextDate(after: today, matching: DateComponents(month: date.1, day: date.0), matchingPolicy: .nextTime), let count = calendar.dateComponents([.day], from: today, to: next).day else { return nil }
        let name = date.2.prefix(1).uppercased() + date.2.dropFirst()
        return count == 1 ? "\(name), c’est demain !" : "\(name), c’est dans \(count) jours."
    }

    /// "3 heures et quart plus 50 minutes".
    private static func hours(_ text: String) -> String? {
        guard let hit = groups("(?:si on part a |il est |de )?([0-9]{1,2}) ?(?:h|heures?)(?: ?(?:et )?([0-9]{1,2}|quart|demie?|moins le quart|moins quart))? (plus|moins|et on ajoute|dans) (.+?)(?: (?:ca|ca nous) (?:fait|donne)(?: quelle heure)?| ca fait combien| il sera quelle heure)?", text),
            let hour = Int(hit[1]!), hour < 25, let added = hit[4].flatMap(seconds) else { return nil }
        let minute = switch hit[2] { case "quart": 15; case "demi", "demie": 30; case "moins le quart", "moins quart": -15; default: Int(hit[2] ?? "0") ?? 0 }
        let total = ((hour * 60 + minute + (hit[3] == "moins" ? -added : added) / 60) % 1440 + 1440) % 1440
        return "Ça fait \(total / 60) h \(String(format: "%02d", total % 60))."
    }

    private static let zones: [String: (String, String)] = [
        "new york": ("America/New_York", "New York"), "londres": ("Europe/London", "Londres"), "tokyo": ("Asia/Tokyo", "Tokyo"), "los angeles": ("America/Los_Angeles", "Los Angeles"), "san francisco": ("America/Los_Angeles", "San Francisco"),
        "montreal": ("America/Toronto", "Montréal"), "sydney": ("Australia/Sydney", "Sydney"), "pekin": ("Asia/Shanghai", "Pékin"), "shanghai": ("Asia/Shanghai", "Shanghai"), "dubai": ("Asia/Dubai", "Dubaï"), "moscou": ("Europe/Moscow", "Moscou"),
        "bangkok": ("Asia/Bangkok", "Bangkok"), "singapour": ("Asia/Singapore", "Singapour"), "hong kong": ("Asia/Hong_Kong", "Hong Kong"), "seoul": ("Asia/Seoul", "Séoul"), "rio": ("America/Sao_Paulo", "Rio"), "sao paulo": ("America/Sao_Paulo", "São Paulo"),
        "chicago": ("America/Chicago", "Chicago"), "mexico": ("America/Mexico_City", "Mexico"), "lisbonne": ("Europe/Lisbon", "Lisbonne"), "la reunion": ("Indian/Reunion", "La Réunion"), "guadeloupe": ("America/Guadeloupe", "la Guadeloupe"), "la guadeloupe": ("America/Guadeloupe", "la Guadeloupe"),
        "martinique": ("America/Martinique", "la Martinique"), "la martinique": ("America/Martinique", "la Martinique"), "tahiti": ("Pacific/Tahiti", "Tahiti"), "noumea": ("Pacific/Noumea", "Nouméa"), "dakar": ("Africa/Dakar", "Dakar"), "casablanca": ("Africa/Casablanca", "Casablanca"),
        "tunis": ("Africa/Tunis", "Tunis"), "alger": ("Africa/Algiers", "Alger"), "delhi": ("Asia/Kolkata", "Delhi"), "paris": ("Europe/Paris", "Paris"), "berlin": ("Europe/Berlin", "Berlin"), "madrid": ("Europe/Madrid", "Madrid"), "rome": ("Europe/Rome", "Rome"),
    ]

    static func zone(of place: String) -> TimeZone? { zones[French.plain(place).joined(separator: " ")].flatMap { TimeZone(identifier: $0.0) } }

    private static func worldClock(_ plain: String, now: Date) -> String? {
        guard let city = groups("(?:il est )?quelle heure (?:est il|il est|il fait|est ce qu il est)? ?(?:a|au|en) (.+?)(?: la)?(?: maintenant| en ce moment| actuellement)?", plain.replacingOccurrences(of: " la maintenant", with: " maintenant"))?[1] ?? groups("(?:c est quoi )?l heure (?:qu il est )?(?:a|au|en) (.+)", plain)?[1],
            let zone = zones[city], let place = TimeZone(identifier: zone.0) else { return nil }
        let format = DateFormatter()
        (format.locale, format.timeZone, format.dateFormat) = (Locale(identifier: "fr_FR"), place, "HH:mm")
        return "Il est \(format.string(from: now).replacingOccurrences(of: ":", with: " h ")) à \(zone.1).".replacingOccurrences(of: "à la ", with: "en ")
    }

    /// "Comment on écrit accueil": as it was heard, letter by letter.
    private static func spelling(_ said: Everyday.Said) -> String? {
        guard let word = (said.match("comment (?:ca |est ce qu on |on |s |tu )?(?:ecrit|ecris|epelle|s ecrit|ecrire)(?: t on| tu)? (?:(?:le mot|correctement) )?(\\S+)") ?? said.match("(?:le mot )?(\\S+) (?:ca )?s ecrit comment") ?? said.match("epelle(?: moi)? (?:le mot )?(\\S+)"))?[1],
            word.count > 2, word.allSatisfy(\.isLetter), !["ca", "cela", "mail", "un", "une", "ce", "cette"].contains(French.plain(word).joined()) else { return nil }
        return "« \(word) » : " + word.lowercased().map(String.init).joined(separator: " - ")
    }
}
