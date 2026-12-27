import CoreGraphics
import Foundation
import Testing
@testable import SkyfallCore

struct GameTests {
    @Test(arguments: [
        "Fais ce test", "fais le test de temps de réaction", "Joue à ce jeu", "passe l'épreuve", "Clique dès que ça devient vert",
        "clique quand le carré passe au rouge", "lance le test de mémoire", "fais une partie",
    ])
    func isAskedToPlay(request: String) { #expect(Game.isAsked(request)) }

    @Test(arguments: [
        "Fais les comptes", "clique sur Start", "joue de la musique", "c'est quoi ce test ?", "mets le mode sombre", "ouvre mes tests",
        "clique quand tu veux sur envoyer", "passe à l'onglet suivant", "fais le point sur mes factures",
    ])
    func isNoGame(request: String) { #expect(!Game.isAsked(request)) }

    @Test func isAskedInEnglish() {
        Tongue.$fixed.withValue(.english) {
            for request in ["Take this test", "play this game", "click as soon as it turns green", "do the reaction time test"] { #expect(Game.isAsked(request), "\(request)") }
            for request in ["play some music", "click on Start", "what is this test about", "take a note"] { #expect(!Game.isAsked(request), "\(request)") }
        }
    }

    @Test func theColourToWaitFor() {
        #expect(Game.awaited("clique dès que ça devient vert", page: "") == .green)
        #expect(Game.awaited("fais ce test", page: "When the red box turns green, click as quickly as you can.") == .green)
        #expect(Game.awaited("clique quand ça passe au rouge", page: "turns green") == .red)
        #expect(Game.awaited("fais ce test", page: "Click the targets.") == nil)
        #expect(Game.Hue.green.fits(Colour(75, 219, 106)))
        #expect(!Game.Hue.green.fits(Colour(206, 38, 54)))
        #expect(Game.Hue.red.fits(Colour(206, 38, 54)))
        #expect(!Game.Hue.green.fits(Colour(43, 135, 209)))
        #expect(!Game.Hue.green.fits(Colour(255, 255, 255)))
    }

    @Test func whatAButtonMeans() {
        #expect(Game.isStart("Start") && Game.isStart("NEXT") && Game.isStart("Commencer le test") && Game.isStart("C’est parti"))
        #expect(!Game.isStart("Start free trial") && !Game.isStart("Save score") && !Game.isStart("Try again"))
        #expect(Game.answer("SEEN") == .seen && Game.answer("New") == .new && Game.answer("Déjà vu") == .seen && Game.answer("Nouveau") == .new)
        #expect(Game.answer("Newsletter") == nil)
        #expect(Game.isOver(["Level 4", "Try again"]) && !Game.isOver(["Level 4", "Start"]))
    }

    @Test func theScoreAsThePageSaysIt() {
        #expect(Game.score(["Reaction Time", "34ms", "Save your score"]) == "Reaction Time : 34ms")
        #expect(Game.score(["Number Memory", "Level 12", "Save your score"]) == "Number Memory : Level 12")
        #expect(Game.score(["Verbal Memory", "150 words"]) == "Verbal Memory : 150 words")
        #expect(Game.score(["Level31Lives"]) == "Level 31")
        #expect(Game.score(["Nothing here"]) == nil)
    }

    @Test func theCommandGoesThereAndBack() {
        for game in Game.allCases { #expect(MacControl(address: MacControl.play(game, nil).address) == .play(game, nil)) }
        #expect(MacControl(address: MacControl.play(.colour, .red).address) == .play(.colour, .red))
        #expect(MacControl.play(.tiles, nil).isInApp)
        #expect(MacControl(address: "survole://play/chess") == nil)
    }

    // MARK: Seeing

    /// A picture painted with rectangles, one point a pixel.
    private func snap(_ width: Int = 300, _ height: Int = 200, ground: Colour, at origin: CGPoint = .zero, _ things: [(CGRect, Colour)]) -> Snap {
        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let c = things.last { $0.0.contains(CGPoint(x: x, y: y)) }?.1 ?? ground, at = (y * width + x) * 4
                (bytes[at], bytes[at + 1], bytes[at + 2]) = (c.b, c.g, c.r)
            }
        }
        return Snap(width: width, height: height, bytes: bytes, area: CGRect(origin: origin, size: CGSize(width: width, height: height)))
    }
    private let blue = Colour(43, 135, 209), white = Colour(255, 255, 255), tile = Colour(35, 105, 168)

    @Test func litSquaresAreFound() {
        let seen = snap(ground: blue, at: CGPoint(x: 100, y: 50), [
            (CGRect(x: 20, y: 20, width: 40, height: 40), tile), (CGRect(x: 80, y: 20, width: 40, height: 40), white),
            (CGRect(x: 140, y: 20, width: 40, height: 40), white), (CGRect(x: 10, y: 180, width: 90, height: 6), white),
        ]).lit()
        #expect(seen.map(\.center) == [CGPoint(x: 200, y: 90), CGPoint(x: 260, y: 90)])
    }

    @Test func aPatchOfAnAdvertisementIsNoSquare() {
        let seen = snap(ground: blue, [
            (CGRect(x: 60, y: 20, width: 40, height: 40), white), (CGRect(x: 110, y: 20, width: 40, height: 40), white), (CGRect(x: 110, y: 120, width: 40, height: 32), white),
            (CGRect(x: 220, y: 160, width: 26, height: 26), white),
        ])
        #expect(seen.lit().count == 4 && seen.squares().count == 3)
        #expect(snap(ground: blue, [(CGRect(x: 220, y: 160, width: 26, height: 26), white)]).squares().isEmpty)
    }

    @Test func theTargetIsWhatStandsOut() {
        let seen = snap(ground: blue, [(CGRect(x: 200, y: 100, width: 60, height: 60), white), (CGRect(x: 210, y: 110, width: 40, height: 40), tile), (CGRect(x: 0, y: 0, width: 120, height: 8), white)])
        #expect(seen.target().map { abs($0.center.x - 230) < 1 && abs($0.center.y - 130) < 1 } == true)
        #expect(snap(ground: blue, []).target() == nil)
    }

    @Test func theBoardIsTheColouredBand() {
        let page = snap(ground: white, at: CGPoint(x: 0, y: 100), [(CGRect(x: 0, y: 30, width: 300, height: 100), blue), (CGRect(x: 120, y: 60, width: 30, height: 30), white)])
        #expect(page.board() == CGRect(x: 0, y: 130, width: 300, height: 100))
        // The text to copy, in a white box nearly as wide as the band.
        let typed = snap(ground: white, at: CGPoint(x: 0, y: 100), [(CGRect(x: 0, y: 30, width: 300, height: 100), blue), (CGRect(x: 12, y: 60, width: 276, height: 40), white)])
        #expect(typed.board() == CGRect(x: 0, y: 130, width: 300, height: 100))
        let plain = snap(ground: white, [])
        #expect(plain.board() == plain.area)
    }

    @Test func flashesAreKeptInOrder() {
        func at(_ x: CGFloat) -> Blob { Blob(frame: CGRect(x: x, y: 0, width: 40, height: 40), fill: 1) }
        var flashes = Flashes()
        // The second square twice: it went dark between.
        for (time, lit) in [(0.0, [at(0)]), (0.1, [at(0)]), (0.4, []), (0.6, [at(100)]), (0.9, []), (1.1, [at(100)]), (1.4, [])] { flashes.see(lit, at: time) }
        #expect(flashes.seen.map(\.frame.minX) == [0, 100, 100])
        #expect(!flashes.isOver(at: 1.9, after: 1))
        flashes.see([], at: 2.5)
        #expect(flashes.isOver(at: 2.5, after: 1))
        #expect(!Flashes().isOver(at: 9, after: 1))
    }
}
