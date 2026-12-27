import CoreGraphics
import Foundation

// ---------------------------------------------------------------------------
// Game: a test or a game on the page in front, played after its own rules.
//
// "Fais ce test" says nothing of how. The page does: d1 reads its rules and
// picks one of the ways to play below. A small model answers in 100 ms, far too
// slow for reflexes, so it is asked once; the code watches the window, keeps
// what was shown in mind, and clicks (`GamePlayer`). Nothing here knows a site.
// ---------------------------------------------------------------------------

public enum Game: String, CaseIterable, Sendable {
    /// Wait for a colour, then click.
    case colour
    /// Click each thing that appears.
    case targets
    /// A number is shown, then has to be typed.
    case number
    /// Words one by one: seen before, or new.
    case seen
    /// Click the numbers in order, from memory once they are hidden.
    case order
    /// Squares light up one after the other: the same again.
    case sequence
    /// Several squares light up together: find them again.
    case tiles
    /// Type the text that is shown.
    case copy

    /// As d1 is told of it.
    var means: String {
        switch self {
        case .colour: "Wait until the screen or a box changes colour, then click as fast as possible (reaction time)"
        case .targets: "Targets appear in different places; the player hits each one with a click (aim)"
        case .number: "A number or digits are shown for a moment and disappear; the player types the number from memory"
        case .seen: "Say for each word whether it was already shown before or is new"
        case .order: "Squares have numbers written on them; the player clicks them in order according to their numbers: 1, 2, 3"
        case .sequence: "Buttons, squares or lights come on one after the other; the player presses them again in the same order"
        case .tiles: "Several squares flash at the same time; the player finds those same squares again"
        case .copy: "Type the text that is shown, as fast as possible (typing speed)"
        }
    }

    static let none = "Something else: an article, a shop, a form, a video, or a game with other rules"
    static let threshold = 0.5

    /// "Fais ce test", "joue à ce jeu", "clique dès que ça devient vert".
    public static func isAsked(_ request: String) -> Bool {
        let said = French.plain(request).joined(separator: " ")
        func has(_ pattern: String) -> Bool { said.range(of: "\\b(?:\(pattern))\\b", options: .regularExpression) != nil }
        if Tongue.current == .english {
            return has("(?:do|take|play|try|pass|complete|run|start|beat) (?:\\w+ ){0,3}(?:tests?|game|challenge|trainer|level)")
                || has("(?:click|tap|press) (?:\\w+ ){0,3}(?:as soon as|when|once|the moment) (?:\\w+ ){0,4}(?:turns?|goes|becomes?|gets?) (?:\(colours))")
        }
        return has("(?:fais|fait|faire|passe|passer|joue|jouer|reussis|reussir|lance|lancer|commence|essaie|tente|termine) (?:\\w+ ){0,3}(?:tests?|jeux?|epreuves?|exercices?|defis?|partie|niveaux?)")
            || has("cliques? (?:\\w+ ){0,3}(?:des que|quand|lorsque|aussitot que) (?:\\w+ ){0,4}(?:devient|passe|vire|est|sera) (?:au |en )?(?:\(colours))")
    }

    /// Which of them the page describes; nil when it is none.
    public static func read(_ request: String, title: String?, page: String, model: any ChoosingModel) throws -> (game: Game, p: Double)? {
        chosen(try ranks(request, title: title, page: page, model: model))
    }

    static func ranks(_ request: String, title: String?, page: String, model: any ChoosingModel) throws -> (options: [Double], none: Double) {
        // The rules are short; ads and statistics around them are not.
        let state = "A web page\(title.map { ", \"\($0.prefix(80))\"" } ?? ""):\n\(page.prefix(1500))"
        let picked = try model.rank("How is the game or test on this page played?", about: state, options: allCases.map(\.means), none: none)
        // Eight answers share one certainty: each is asked by itself too.
        let each = try model.sure(allCases.map { "Is this how the game or test on this page is played: \($0.means)?" } + ["Is there a game or a test of skill to play on this page?"], about: state)
        guard each.count == allCases.count + 1 else { return picked }
        if ProcessInfo.processInfo.environment["GAME_PROBE"] != nil { print("     ", zip(allCases.map(\.rawValue), each).map { String(format: "%@ %.2f", $0.0, $0.1) }.joined(separator: " "), String(format: "| game %.2f", each.last!)) }
        return (zip(picked.options, each).map { ($0 + $1) / 2 }, picked.none)
    }

    static func chosen(_ ranked: (options: [Double], none: Double)) -> (game: Game, p: Double)? {
        guard let top = ranked.options.indices.max(by: { ranked.options[$0] < ranked.options[$1] }), ranked.options[top] >= threshold, ranked.options[top] > ranked.none else { return nil }
        return (allCases[top], ranked.options[top])
    }

    // MARK: What is written there

    private static let colours = "vert|verte|rouge|bleu|bleue|jaune|orange|green|red|blue|yellow"

    /// The colour to wait for: the one it "turns", in the request, else in the
    /// rules ("When the red box turns green, click").
    public static func awaited(_ request: String, page: String) -> Hue? {
        for text in [request, page] {
            let said = French.plain(text).joined(separator: " ")
            guard let found = said.range(of: "\\b(?:turns?|goes|becomes?|gets?|devient|passe(?: au| en)?|vire(?: au)?|est|sera) (?:\(colours))\\b", options: .regularExpression) else { continue }
            if let hue = Hue(named: String(said[found].split(separator: " ").last ?? "")) { return hue }
        }
        return nil
    }

    /// Nothing more to play: what is left is to start again.
    public static func isOver(_ texts: [String]) -> Bool {
        texts.contains { matches($0, "(?:try again|save score|play again|game over|rejouer|recommencer|reessayer|partie terminee|nouvelle partie|enregistrer (?:le|mon) score)") }
    }

    /// The result as the page words it: "Reaction Time 34ms", "Level 12".
    public static func score(_ texts: [String]) -> String? {
        let all = texts.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        let measure = "(?i)(?:level|niveau|score)\\W{0,3}\\d+|\\d[\\d.,]*\\s?(?:ms|wpm|mpm|words?|mots?|points?|pts|%)"
        for (index, text) in all.enumerated() {
            guard text.range(of: measure, options: .regularExpression) != nil else { continue }
            // "Level31Lives": what is beside the level is no part of it.
            if let level = text.range(of: "(?i)^(?:level|niveau|score)\\W{0,3}\\d+(?=\\p{L})", options: .regularExpression) {
                let said = text[level]
                return said.prefix { $0.isLetter } + " " + said.drop { !$0.isNumber }
            }
            // The words before say what is measured.
            if index > 0, text.count < 12, !all[index - 1].contains(where: \.isNumber), all[index - 1].count < 40 { return all[index - 1] + " : " + text }
            return text
        }
        guard let index = all.firstIndex(where: { $0.contains(where: \.isNumber) }) else { return nil }
        return index > 0 ? all[index - 1] + " : " + all[index] : all[index]
    }

    /// The button that begins, or goes on to the next turn.
    public static func isStart(_ label: String) -> Bool {
        matches(label, "(?:start|begin|play|go|next|continue|ready|commencer|demarrer|jouer|suivant|continuer|c est parti|pret)(?: (?:test|the test|game|now|le test|le jeu|la partie|level|niveau))?")
    }

    static func matches(_ text: String, _ pattern: String) -> Bool {
        French.plain(text).joined(separator: " ").range(of: "^(?:\(pattern))$", options: .regularExpression) != nil
    }

    public enum Answer: Sendable { case seen, new }
    public static func answer(_ label: String) -> Answer? {
        if matches(label, "(?:already |deja )?(?:seen|vue?|old|yes|oui)") { return .seen }
        return matches(label, "(?:new|nouveau|nouvelle|pas vue?|jamais vue?|unseen|not seen|no|non)") ? .new : nil
    }

    public enum Hue: String, Sendable {
        case green, red, blue, yellow, orange

        init?(named word: String) {
            switch word {
            case "green", "vert", "verte": self = .green
            case "red", "rouge": self = .red
            case "blue", "bleu", "bleue": self = .blue
            case "yellow", "jaune": self = .yellow
            case "orange": self = .orange
            default: return nil
            }
        }

        public func fits(_ c: Colour) -> Bool {
            let (r, g, b) = (Int(c.r), Int(c.g), Int(c.b))
            return switch self {
            case .green: g > r + 30 && g > b + 30
            case .red: r > g + 60 && r > b + 60
            case .blue: b > r + 30 && b > g + 15
            case .yellow: r > b + 80 && g > b + 80 && abs(r - g) < 60
            case .orange: r > g + 40 && g > b + 30
            }
        }
    }
}

public struct Colour: Equatable, Sendable {
    public var r: UInt8, g: UInt8, b: UInt8
    public init(_ r: UInt8, _ g: UInt8, _ b: UInt8) { (self.r, self.g, self.b) = (r, g, b) }

    public func distance(_ other: Colour) -> Int { abs(Int(r) - Int(other.r)) + abs(Int(g) - Int(other.g)) + abs(Int(b) - Int(other.b)) }
    public var isWhite: Bool { min(r, g, b) > 232 }
}

/// A small picture of a part of the screen, four bytes a point: B G R A.
public struct Snap: Sendable {
    public let width: Int, height: Int
    public let bytes: [UInt8]
    /// Where it lies on the screen, in points.
    public let area: CGRect

    public init(width: Int, height: Int, bytes: [UInt8], area: CGRect) { (self.width, self.height, self.bytes, self.area) = (width, height, bytes, area) }

    public subscript(x: Int, y: Int) -> Colour {
        let at = (y * width + x) * 4
        return Colour(bytes[at + 2], bytes[at + 1], bytes[at])
    }

    /// The colour there is most of, among the points `within` rows.
    public func mainColour(rows: Range<Int>? = nil, columns: [Int]? = nil) -> (colour: Colour, share: Double) {
        var counts = [Int](repeating: 0, count: 4096), sample = [Colour](repeating: Colour(0, 0, 0), count: 4096), total = 0
        for y in rows ?? 0..<height {
            for x in columns ?? Array(stride(from: 0, to: width, by: 2)) {
                let c = self[x, y], key = Int(c.r >> 4) << 8 | Int(c.g >> 4) << 4 | Int(c.b >> 4)
                counts[key] += 1; sample[key] = c; total += 1
            }
        }
        let top = counts.indices.max { counts[$0] < counts[$1] } ?? 0
        return (sample[top], Double(counts[top]) / Double(max(1, total)))
    }

    /// The band of the page the game is in: the rows that are mostly of one
    /// colour that is no white or grey of a page. Everything when there is none.
    public func board() -> CGRect {
        var best: Range<Int>?, start: Int?, colour = Colour(0, 0, 0)
        func close(_ end: Int) {
            if let from = start, end - from > (best?.count ?? 0) { best = from..<end }
            start = nil
        }
        let side = max(2, width / 40)
        for y in 0..<height {
            // Looked at on both sides: a white box in the middle is part of it.
            let (main, share) = mainColour(rows: y..<y + 1, columns: Array(0..<side) + Array(width - side..<width)), spread = Int(max(main.r, main.g, main.b)) - Int(min(main.r, main.g, main.b))
            if share > 0.6, spread > 40 {
                if start != nil, main.distance(colour) > 40 { close(y) }
                if start == nil { (start, colour) = (y, main) }
            } else if start != nil { close(y) }
        }
        close(height)
        guard let best, best.count > height / 6 else { return area }
        let scale = area.height / CGFloat(height)
        return CGRect(x: area.minX, y: area.minY + CGFloat(best.lowerBound) * scale, width: area.width, height: CGFloat(best.count) * scale)
    }

    /// Things that touch, among the points that `fits`, in points of the screen.
    public func blobs(_ fits: (Colour) -> Bool) -> [Blob] {
        var seen = [Bool](repeating: false, count: width * height), found: [Blob] = [], waiting: [Int] = []
        for at in seen.indices where !seen[at] {
            seen[at] = true
            guard fits(self[at % width, at / width]) else { continue }
            var (left, right, top, bottom, count) = (width, 0, height, 0, 0)
            waiting.append(at)
            while let next = waiting.popLast() {
                let x = next % width, y = next / width
                count += 1
                (left, right, top, bottom) = (min(left, x), max(right, x), min(top, y), max(bottom, y))
                for (nx, ny) in [(x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)] where nx >= 0 && ny >= 0 && nx < width && ny < height {
                    let n = ny * width + nx
                    if !seen[n] { seen[n] = true; if fits(self[nx, ny]) { waiting.append(n) } }
                }
            }
            guard count > 8 else { continue }
            let scale = area.width / CGFloat(width)
            found.append(Blob(
                frame: CGRect(x: area.minX + CGFloat(left) * scale, y: area.minY + CGFloat(top) * scale, width: CGFloat(right - left + 1) * scale, height: CGFloat(bottom - top + 1) * scale),
                fill: Double(count) / Double((right - left + 1) * (bottom - top + 1))
            ))
        }
        return found
    }

    /// What stands out of the background and is about as wide as high.
    public func target(sides: ClosedRange<CGFloat> = 24...220) -> Blob? {
        let ground = mainColour().colour
        return blobs { $0.distance(ground) > 60 }
            .filter { sides.contains($0.frame.width) && sides.contains($0.frame.height) && $0.isEven && $0.fill > 0.4 }
            .max { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }
    }

    /// Full squares that are lit: neither letters nor hearts.
    public func lit(sides: ClosedRange<CGFloat> = 14...260) -> [Blob] {
        blobs(\.isWhite).filter { sides.contains($0.frame.width) && sides.contains($0.frame.height) && $0.isEven && $0.fill > 0.88 }
    }

    /// Lit squares of one grid: as wide as each other. A heart, or a white
    /// patch of an advertisement over the page, is not; one that covers the
    /// last row leaves its squares less high.
    public func squares() -> [Blob] {
        let all = lit()
        let groups = all.map { one in all.filter { abs($0.frame.width - one.frame.width) <= max(2, one.frame.width * 0.08) } }
        return groups.filter { $0.count > 1 }.max { $0.count == $1.count ? $0[0].frame.width < $1[0].frame.width : $0.count < $1.count } ?? []
    }
}

public struct Blob: Equatable, Sendable {
    public var frame: CGRect
    /// How much of its frame it fills.
    public var fill: Double
    public init(frame: CGRect, fill: Double) { (self.frame, self.fill) = (frame, fill) }

    var isEven: Bool { frame.width < frame.height * 1.3 && frame.height < frame.width * 1.3 }
    public var center: CGPoint { CGPoint(x: frame.midX, y: frame.midY) }
    public func isAt(_ other: Blob) -> Bool { hypot(center.x - other.center.x, center.y - other.center.y) < min(frame.width, other.frame.width) / 2 }
}

/// What was lit, one after the other, until it stays dark for a while.
public struct Flashes: Sendable {
    public private(set) var seen: [Blob] = []
    private var lit: [Blob] = []
    private var darkSince: Double?
    public init() {}

    /// `at` in seconds.
    public mutating func see(_ now: [Blob], at: Double) {
        for blob in now where !lit.contains(where: blob.isAt) { seen.append(blob) }
        lit = now
        darkSince = now.isEmpty ? darkSince ?? at : nil
    }

    /// Dark for this long since the last one.
    public func isOver(at: Double, after quiet: Double) -> Bool {
        guard !seen.isEmpty, let darkSince else { return false }
        return at - darkSince >= quiet
    }
}
