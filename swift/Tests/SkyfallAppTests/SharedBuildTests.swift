import SkyfallCore
import Testing

struct SharedBuildTests {
    @Test(arguments: [["--trial", "/tmp/steps.txt"], ["--request", "supprime tout"], ["--demo"], ["--allow-capture", "--mcp"], ["--ax-dump", "/tmp/x"]])
    func takesNoOption(given: [String]) {
        #expect(SharedBuild.arguments(given, isShared: true).isEmpty)
        #expect(SharedBuild.arguments(given, isShared: false) == given)
    }

    @Test func keepsTheRelayOfAnAgent() { #expect(SharedBuild.arguments(["--mcp"], isShared: true) == ["--mcp"]) }

    @Test func forgetsWhatPointsElsewhere() {
        for name in ["SKYFALL_MODEL_PATH", "SKYFALL_SHERPA_LIB", "SKYFALL_DEBUG", "SURVOLE_FILES", "SURVOL_TRACE"] { #expect(SharedBuild.isForDevelopment(name)) }
        for name in ["PATH", "HOME", "LANG"] { #expect(!SharedBuild.isForDevelopment(name)) }
        // This Mac's own build is not that one.
        #expect(!SharedBuild.isThisOne)
    }
}
