import Foundation

/// The apps that come with a Mac, to be allowed in one go in the settings.
public enum NativeApps {
    /// Passwords, disks, scripts, settings and other Macs: each of these asks
    /// for itself.
    static let sensitive: Set<String> = [
        "com.apple.Passwords", "com.apple.keychainaccess", "com.apple.Terminal", "com.apple.ScriptEditor2", "com.apple.Automator", "com.apple.shortcuts",
        "com.apple.DiskUtility", "com.apple.MigrateAssistant", "com.apple.systempreferences", "com.apple.ScreenSharing", "com.apple.ScreenContinuity",
        "com.apple.airport.airportutility", "com.apple.BluetoothFileExchange", "com.apple.backup.launcher", "com.apple.campo", "com.apple.siri.launcher",
        "com.apple.apps.launcher", "com.apple.exposelauncher", "com.apple.dt.Xcode", "com.apple.VoiceOverUtility", "com.apple.screenshot.launcher",
    ]

    public static func offered(_ apps: [AppRef] = AppIndex.shared.apps) -> [AppRef] {
        apps.filter { app in
            app.bundleId.hasPrefix("com.apple.") && !sensitive.contains(app.bundleId)
                && (app.url?.hasPrefix("/System/Applications/") == true || app.url?.hasPrefix("/Applications/") == true || app.bundleId == "com.apple.finder" || app.bundleId == "com.apple.Safari")
        }
    }
}
