import Testing
@testable import SkyfallSession

@Suite struct MicLevelTests {
    @Test("Silence, room noise and bad input read as zero")
    func silence() {
        #expect(MicLevel.display(rms: 0) == 0)
        #expect(MicLevel.display(rms: -0.1) == 0)
        #expect(MicLevel.display(rms: .nan) == 0)
        #expect(MicLevel.display(rms: 4.6e-8) == 0)
        #expect(MicLevel.display(rms: 5e-4) == 0)
    }

    @Test("Normal speech lands mid-scale, loud speech near the top")
    func speech() {
        let quiet = MicLevel.display(rms: 0.01)
        let normal = MicLevel.display(rms: 0.03)
        let loud = MicLevel.display(rms: 0.15)
        #expect(quiet > 0.2 && quiet < 0.45)
        #expect(normal > 0.4 && normal < 0.7)
        #expect(loud > 0.85)
        #expect(quiet < normal && normal < loud)
    }

    @Test("Full-scale input clamps to one")
    func clamp() {
        #expect(MicLevel.display(rms: 1) == 1)
        #expect(MicLevel.display(rms: 4) == 1)
    }

    @Test("A voice is told thirty times a second, silence once")
    func silenceIsToldRarely() {
        let voice = 0.1, room = 0.000_5, dead = 0.0
        #expect(!MicLevel.isNews(voice, last: voice, since: 20))
        #expect(MicLevel.isNews(voice, last: voice, since: 33))
        // The first word, and the end of the last one, are told at once.
        #expect(MicLevel.isNews(voice, last: room, since: 33))
        #expect(MicLevel.isNews(room, last: voice, since: 33))
        #expect(!MicLevel.isNews(room, last: room, since: 500))
        #expect(!MicLevel.isNews(dead, last: room, since: 500))
        #expect(MicLevel.isNews(dead, last: room, since: 1000))
    }
}
