import Foundation

// ---------------------------------------------------------------------------
// SharedBuild: the app that goes to other Macs (build_nacre.sh --partage)
//
// Trials click for real and snapshots write files. On a developer's Mac that
// is the point; elsewhere any program could start Nacre with these options and
// act with the rights the person gave to Nacre alone.
// ---------------------------------------------------------------------------

public enum SharedBuild {
    /// Written in Info.plist, which the signature seals.
    public static let isThisOne = Bundle.main.object(forInfoDictionaryKey: "NacreShared") as? Bool ?? false

    /// Steps played from a file, see TrialRun.swift.
    public static let isTrial = !isThisOne && CommandLine.arguments.contains("--trial")

    /// The relay of a coding agent keeps its own questions; the rest is for development.
    public static func arguments(_ given: [String], isShared: Bool = isThisOne) -> [String] {
        isShared ? given.first == "--mcp" ? given : [] : given
    }

    /// Variables that point to other models, other libraries or other files.
    public static func isForDevelopment(_ name: String) -> Bool { ["SKYFALL_", "SURVOLE_", "SURVOL_"].contains { name.hasPrefix($0) } }

    public static func forgetDevelopment() {
        guard isThisOne else { return }
        for name in ProcessInfo.processInfo.environment.keys where isForDevelopment(name) { unsetenv(name) }
    }
}
