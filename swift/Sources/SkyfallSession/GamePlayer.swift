import CoreGraphics
import CoreMedia
import Foundation
import ScreenCaptureKit
import SkyfallCore

// ---------------------------------------------------------------------------
// GamePlayer: plays what `Game` read in the rules of the page.
//
// It sees in two ways: the words and buttons through accessibility, colours and
// shapes in a small moving picture of that part of the screen. Every click asks
// first whether it may go on: Esc, a hand on the mouse or another app in front
// end the game at once.
// ---------------------------------------------------------------------------

/// The latest picture of a part of the screen, as soon as it changes.
final class ScreenWatch: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    private let news = NSCondition(), area: CGRect
    private var latest: Snap?
    private var number = 0
    private var stream: SCStream?

    private init(area: CGRect) { self.area = area }

    /// `scale` is pixels of the picture to a point of the screen.
    static func start(_ area: CGRect, scale: CGFloat) async -> ScreenWatch? {
        guard CGPreflightScreenCaptureAccess(), let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true),
            let display = content.displays.first(where: { $0.frame.contains(CGPoint(x: area.midX, y: area.midY)) }) else { return nil }
        let filter = SCContentFilter(display: display, excludingApplications: content.applications.filter { $0.processID == getpid() }, exceptingWindows: [])
        let how = SCStreamConfiguration()
        how.sourceRect = area.offsetBy(dx: -display.frame.minX, dy: -display.frame.minY)
        (how.width, how.height) = (max(16, Int(area.width * scale)), max(16, Int(area.height * scale)))
        how.minimumFrameInterval = CMTime(value: 1, timescale: 120)
        (how.pixelFormat, how.showsCursor, how.queueDepth) = (kCVPixelFormatType_32BGRA, false, 4)
        let watch = ScreenWatch(area: area), stream = SCStream(filter: filter, configuration: how, delegate: watch)
        do {
            try stream.addStreamOutput(watch, type: .screen, sampleHandlerQueue: DispatchQueue(label: "nacre.watch", qos: .userInteractive))
            try await stream.startCapture()
        } catch { return nil }
        watch.stream = stream
        return watch
    }

    func stop() { stream?.stopCapture { _ in } }

    func stream(_ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, let picture = sample.imageBuffer else { return }
        CVPixelBufferLockBaseAddress(picture, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(picture, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(picture) else { return }
        let width = CVPixelBufferGetWidth(picture), height = CVPixelBufferGetHeight(picture), row = CVPixelBufferGetBytesPerRow(picture)
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        bytes.withUnsafeMutableBytes { to in
            for y in 0..<height { to.baseAddress!.advanced(by: y * width * 4).copyMemory(from: base.advanced(by: y * row), byteCount: width * 4) }
        }
        news.lock()
        latest = Snap(width: width, height: height, bytes: bytes, area: area)
        number += 1
        news.broadcast()
        news.unlock()
    }

    /// The first picture later than `seen`; nil when nothing changed in time.
    func next(after seen: inout Int, within seconds: Double) -> Snap? {
        let end = Date().addingTimeInterval(seconds)
        news.lock()
        defer { news.unlock() }
        while number <= seen { if !news.wait(until: end) { return nil } }
        seen = number
        return latest
    }
}

final class GamePlayer: @unchecked Sendable {
    struct Outcome: Sendable {
        var turns = 0
        /// What the page says at the end; nil when it was not over.
        var score: String?
        var problem: String?

        var note: String {
            score.map { Tongue.say("Fini. \($0)", "Done. \($0)") }
                ?? Tongue.say("J\u{2019}ai joué \(turns) coup\(turns > 1 ? "s" : ""), puis je me suis arrêté.", "I played \(turns) turn\(turns == 1 ? "" : "s"), then stopped.")
        }
    }

    /// Some of them never end for a player who forgets nothing.
    static let longest = 180.0

    private let page: GamePage, input: LiveInputController, goesOn: () -> Bool
    private var board = CGRect.zero
    private var ends = 0.0
    private var outcome = Outcome()

    init(page: GamePage, input: LiveInputController, while goesOn: @escaping () -> Bool) { (self.page, self.input, self.goesOn) = (page, input, goesOn) }

    private static func now() -> Double { ProcessInfo.processInfo.systemUptime }
    private var mayGoOn: Bool { goesOn() && Self.now() < ends }

    func play(_ game: Game, awaited: Game.Hue?) async -> Outcome {
        func failed(_ fr: String, _ en: String) -> Outcome { Outcome(problem: Tongue.say(fr, en)) }
        guard var view = page.view, view.shown.width > 200, view.shown.height > 150 else { return failed("Je ne vois pas la page du jeu.", "I can\u{2019}t see the page of the game.") }
        if view.scrolled > 2 {
            input.scroll(direction: .up, amount: 40, at: CGPoint(x: view.shown.midX, y: view.shown.midY))
            try? await Task.sleep(for: .milliseconds(500))
            view = page.view ?? view
        }
        guard let first = await ScreenWatch.start(view.shown, scale: 0.25) else {
            return failed("Pour jouer, je dois voir l\u{2019}écran : autorise Nacre dans Réglages Système › Confidentialité › Enregistrement de l\u{2019}écran.", "To play I need to see the screen: allow Nacre in System Settings \u{203A} Privacy \u{203A} Screen Recording.")
        }
        var seen = 0
        board = first.next(after: &seen, within: 2)?.board() ?? view.shown
        first.stop()
        ends = Self.now() + Self.longest
        var watch: ScreenWatch?
        switch game {
        case .colour: watch = await ScreenWatch.start(board, scale: 0.1)
        case .targets: watch = await ScreenWatch.start(board, scale: 0.5)
        case .sequence, .tiles: watch = await ScreenWatch.start(board, scale: 0.35)
        default: break
        }
        defer { watch?.stop() }
        // On a thread of its own: it waits for pictures.
        return await withCheckedContinuation { done in
            DispatchQueue(label: "nacre.play", qos: .userInteractive).async { [self] in
                switch (game, watch) {
                case (.colour, let watch?): colour(awaited ?? .green, watch)
                case (.targets, let watch?): targets(watch)
                case (.sequence, let watch?): sequence(watch)
                case (.tiles, let watch?): tiles(watch)
                case (.number, _): number()
                case (.seen, _): seenBefore()
                case (.order, _): order()
                case (.copy, _): copy()
                default: outcome.problem = Tongue.say("Je n\u{2019}arrive pas à regarder l\u{2019}écran.", "I can\u{2019}t watch the screen.")
                }
                // Out of time, not out of the game: how far it got.
                if outcome.score == nil, outcome.problem == nil { outcome.score = Game.score(page.items(in: board).filter { $0.kind == .text }.map(\.text)) }
                done.resume(returning: outcome)
            }
        }
    }

    // MARK: Reading

    private func click(_ point: CGPoint) { input.click(at: point, atOnce: true, while: goesOn) }
    private func pause(_ seconds: Double) { Thread.sleep(forTimeInterval: seconds) }

    /// What is there now, or nil once the game is over.
    private func look() -> [GamePage.Item]? {
        let items = page.items(in: board)
        guard Game.isOver(items.filter { $0.kind != .field }.map(\.text)) else { return items }
        outcome.score = Game.score(items.filter { $0.kind == .text }.map(\.text))
        return nil
    }

    /// Two readings that agree: a page changes one word after the other.
    private func settled(_ first: [GamePage.Item]) -> [GamePage.Item]? {
        var last = first
        for _ in 0..<20 {
            pause(0.012)
            guard let now = look() else { return nil }
            if now == last { return now }
            last = now
        }
        return last
    }

    /// Presses the button that begins or goes on, if there is one.
    private func starts(_ items: [GamePage.Item]) -> Bool {
        guard let button = items.first(where: { $0.kind == .button && Game.isStart($0.text) }) else { return false }
        click(button.center)
        pause(0.12)
        return true
    }

    // MARK: Playing

    private func colour(_ hue: Game.Hue, _ watch: ScreenWatch) {
        var seen = 0, now: Colour?, since = Self.now(), waits: [Colour] = []
        let middle = CGPoint(x: board.midX, y: board.midY)
        func isKnown(_ colour: Colour) -> Bool { waits.contains { $0.distance(colour) < 40 } }
        while mayGoOn {
            if let snap = watch.next(after: &seen, within: 0.1) {
                let main = snap.mainColour().colour
                if now.map({ $0.distance(main) > 40 }) ?? true { (now, since) = (main, Self.now()) }
                if hue.fits(main) {
                    click(middle)
                    outcome.turns += 1
                    while mayGoOn, let next = watch.next(after: &seen, within: 1) {
                        let after = next.mainColour().colour
                        // Kept: no other picture comes until something changes.
                        if !hue.fits(after) { (now, since) = (after, Self.now()); break }
                    }
                    continue
                }
            }
            guard let still = now, !isKnown(still), Self.now() - since > 0.4 else { continue }
            guard let items = look() else { return }
            if !starts(items) { click(middle) }
            // The colour that comes next is the one to sit out.
            let asked = Self.now()
            while mayGoOn, Self.now() - asked < 1.5 {
                guard let snap = watch.next(after: &seen, within: 0.2) else { continue }
                let main = snap.mainColour().colour
                if main.distance(still) > 40 {
                    if !hue.fits(main) { waits.append(main); (now, since) = (main, Self.now()) } else { click(middle); outcome.turns += 1; now = nil }
                    break
                }
            }
            since = Self.now()
        }
    }

    private func targets(_ watch: ScreenWatch) {
        var seen = 0, last: (blob: Blob, at: Double)?, again = 0, foundAt = Self.now()
        if let items = look(), starts(items) { foundAt = Self.now() }
        while mayGoOn {
            guard let snap = watch.next(after: &seen, within: 0.3), let target = snap.target() else {
                if Self.now() - foundAt > 0.8 { guard look() != nil, Self.now() - foundAt < 6 else { return } }
                continue
            }
            foundAt = Self.now()
            if let last, last.blob.isAt(target) {
                guard Self.now() - last.at > 0.25 else { continue }
                again += 1
                guard look() != nil, again < 4 else { return }
            } else { again = 0; outcome.turns += 1 }
            click(target.center)
            last = (target, Self.now())
        }
    }

    private func sequence(_ watch: ScreenWatch) {
        var seen = 0, idle = Self.now()
        if let items = look() { _ = starts(items) }
        while mayGoOn {
            var flashes = Flashes(), lit: [Blob] = []
            while mayGoOn, !flashes.isOver(at: Self.now(), after: 1) {
                if let snap = watch.next(after: &seen, within: 0.05) { lit = snap.lit() }
                flashes.see(lit, at: Self.now())
                if !lit.isEmpty { idle = Self.now() }
                if Self.now() - idle > 4 {
                    guard let items = look(), starts(items) || Self.now() - idle < 9 else { return }
                }
            }
            for blob in flashes.seen {
                guard mayGoOn else { return }
                click(blob.center)
                pause(0.15)
            }
            outcome.turns += 1
            // Its own presses light up too.
            pause(0.2)
            while let _ = watch.next(after: &seen, within: 0) {}
            idle = Self.now()
        }
    }

    private func tiles(_ watch: ScreenWatch) {
        var seen = 0, idle = Self.now()
        if let items = look() { _ = starts(items) }
        while mayGoOn {
            // Lit while they turn over, the squares are narrower: keep the
            // moment they are the largest.
            var best: [Blob] = [], size: CGFloat = 0, isDark = false, darkSince: Double?
            while mayGoOn, !isDark {
                // Seen edge-on while they turn over, they look dark for a moment.
                if let darkSince, Self.now() - darkSince > 0.25 { isDark = true; break }
                guard let snap = watch.next(after: &seen, within: darkSince == nil ? 0.3 : 0.05) else {
                    if darkSince != nil { continue }
                    if Self.now() - idle > 3 { guard let items = look(), starts(items) || Self.now() - idle < 9 else { return } }
                    continue
                }
                let lit = snap.squares(), all = lit.reduce(0) { $0 + $1.frame.width * $1.frame.height }
                if all > size { (best, size, idle) = (lit, all, Self.now()) }
                // Other things on the page may stay white.
                let hasNone = !best.isEmpty && !snap.blobs(\.isWhite).contains { white in best.contains(where: white.isAt) }
                darkSince = hasNone ? darkSince ?? Self.now() : nil
            }
            // They take a click only once they have turned over, and some are
            // missed: those still dark are clicked again.
            let dark = Self.now()
            var left = best
            trace("dark, \(best.count) to click")
            while mayGoOn, !left.isEmpty, Self.now() - dark < 5 {
                for blob in left {
                    guard mayGoOn else { return }
                    click(blob.center)
                    pause(0.03)
                }
                let clicked = Self.now()
                while !left.isEmpty, Self.now() - clicked < 0.45 {
                    guard let snap = watch.next(after: &seen, within: 0.05) else { continue }
                    let white = snap.blobs(\.isWhite)
                    left.removeAll { square in white.contains { $0.isAt(square) } }
                }
                trace("clicked, \(left.count) still dark after \(Int((Self.now() - dark) * 1000)) ms")
            }
            outcome.turns += 1
            // The squares found stay lit until the next level.
            let asked = Self.now()
            while mayGoOn, Self.now() - asked < 3 {
                if let snap = watch.next(after: &seen, within: 0.3), Self.now() - asked > 0.15, !snap.blobs(\.isWhite).contains(where: { white in best.contains(where: white.isAt) }) { break }
            }
            idle = Self.now()
        }
    }

    /// What it does, on the error stream, for the one who mends it.
    private func trace(_ said: String) {
        if Self.isTraced { FileHandle.standardError.write(Data("[game] \(said)\n".utf8)) }
    }
    private static let isTraced = ProcessInfo.processInfo.environment["GAME_TRACE"] != nil

    private func number() {
        var kept: String?, typed = 0, right = 0
        while mayGoOn, let items = look() {
            if let field = items.first(where: { $0.kind == .field }), let number = kept {
                click(field.center)
                pause(0.05)
                input.postText(number)
                pause(0.05)
                input.press(KeyCombo(modifiers: [], key: "return"))
                (kept, typed, outcome.turns) = (nil, number.count, outcome.turns + 1)
                pause(0.2)
            } else if !starts(items), !items.contains(where: { $0.kind == .field }) {
                kept = items.filter { $0.digits != nil }.max { $0.frame.height < $1.frame.height }?.digits ?? kept
                // A longer one comes only when the last one was right.
                if let kept, kept.count > typed { right = typed }
                pause(0.03)
            }
        }
        if outcome.score == nil, right > 0 { outcome.score = Tongue.say("\(right) chiffres retenus d\u{2019}un coup.", "\(right) digits remembered at once.") }
    }

    private func seenBefore() {
        var words: Set<String> = [], last = "", at = 0.0
        while mayGoOn, let items = look() {
            let buttons = items.filter { $0.kind == .button }
            guard let old = buttons.first(where: { Game.answer($0.text) == .seen }), let new = buttons.first(where: { Game.answer($0.text) == .new }) else {
                if !starts(items) { pause(0.05) }
                continue
            }
            func said(_ items: [GamePage.Item]) -> String { items.filter { $0.kind == .text }.map(\.text).joined(separator: "|") }
            guard said(items) != last || Self.now() - at > 1.5 else { pause(0.005); continue }
            guard let sure = settled(items), let word = sure.filter({ $0.kind == .text && $0.text.contains(where: \.isLetter) && Game.answer($0.text) == nil }).max(by: { $0.frame.height < $1.frame.height })?.text else { continue }
            guard said(sure) != last || Self.now() - at > 1.5 else { continue }
            click(words.contains(word) ? old.center : new.center)
            words.insert(word)
            (last, at) = (said(sure), Self.now())
            outcome.turns += 1
        }
    }

    private func order() {
        var last: [GamePage.Item] = []
        while mayGoOn, let items = look() {
            if starts(items) { last = []; continue }
            let numbers = items.filter { $0.digits != nil }.sorted { (Int($0.text) ?? 0) < (Int($1.text) ?? 0) }
            guard numbers.count > 1, numbers != last, numbers.enumerated().allSatisfy({ $0.element.digits == String($0.offset + 1) }), settled(items) == items else { pause(0.03); continue }
            for square in numbers {
                guard mayGoOn else { return }
                click(square.center)
                pause(0.025)
            }
            (last, outcome.turns) = (numbers, outcome.turns + 1)
            pause(0.1)
        }
    }

    private func copy() {
        guard let items = look() else { return }
        let texts = items.filter { $0.kind == .text }
        // Some pages have every letter in a piece of its own.
        let letters = texts.filter { $0.text.count == 1 }
        let long = texts.max { $0.text.count < $1.text.count }
        let text = letters.count > 40 ? letters.map(\.text).joined() : long?.text ?? ""
        guard text.count > 40, let place = letters.count > 40 ? letters.first?.center : long?.center else {
            outcome.problem = Tongue.say("Je ne trouve pas le texte à recopier.", "I can\u{2019}t find the text to type.")
            return
        }
        click(place)
        pause(0.15)
        for letter in text {
            guard mayGoOn else { return }
            input.postText(letter == "\u{a0}" ? " " : String(letter))
            pause(0.004)
        }
        outcome.turns = text.count
        for _ in 0..<30 { if look() == nil { return }; pause(0.1) }
        outcome.score = Game.score(page.items(in: board).filter { $0.kind == .text }.map(\.text))
    }
}
