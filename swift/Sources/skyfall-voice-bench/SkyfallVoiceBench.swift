import ArgumentParser
import Foundation
import SkyfallVoice
import Foundation

@main
struct SkyfallVoiceBench: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "skyfall-voice-bench",
        abstract: "Voice input spike for Skyfall: fixtures, streamed bench, echo/barge-in.",
        version: "0.1.0",
        subcommands: [Heard.self, 
            VoiceGenerate.self,
            Run.self,
            Echo.self, EchoRooms.self,
            BargeIn.self,
            Record.self,
            Decide.self,
            E2E.self,
            Filler.self,
            TreeWalk.self,
            Pause.self, Wake.self,
        ]
    )
}
struct Heard: AsyncParsableCommand {
    static let configuration = CommandConfiguration(commandName: "heard", abstract: "French phrases spoken into files by the voices of macOS, and what is heard.")
    @Argument(help: "bench/french/voix.json") var list: String
    @Argument(help: "The folder of the sounds.") var sounds: String
    @Flag(help: "Ask for the final words as soon as the key is let go.") var settle = false
    @Flag var verbose = false
    func run() async throws { try await benchHeard(list: URL(fileURLWithPath: list), sounds: URL(fileURLWithPath: sounds), settles: settle, verbose: verbose) }
}
