import Foundation

/// What the English menus of an app and a request in English add to
/// MenuChoice.swift. The menus are in the language of the Mac, which is not
/// always the one spoken.
extension MenuChoice {
    static let englishNoise: Set<String> = [
        "services", "substitutions", "transformations", "spelling and grammar", "spelling", "autofill", "auto fill", "speech", "open recent", "history", "bookmarks", "account", "writing tools",
    ]
    static let englishNoisy: Set<String> = ["emoji symbols", "emoji and symbols", "start dictation", "start dictation mac", "bring all to front", "arrange in front", "show all", "hide others"]
    static let englishOwn = ["hide others", "show all", "about ", "quit ", "hide "]
    static let englishHelp: Set<String> = ["help", "manual", "guide", "instructions", "tutorial", "support", "tips"]
    static func englishWantsSettings(_ words: [String]) -> Bool { words.contains { $0.hasPrefix("setting") || $0.hasPrefix("preference") || $0.hasPrefix("option") || $0.hasPrefix("config") || $0.hasPrefix("customi") } }
    static let englishFiles: Set<String> = ["file", "files", "document", "documents", "selection", "image", "images", "picture", "pictures", "pdf"]
    /// "Send them a message" is to write one, not to send this one.
    static func englishWritesNew(_ said: String) -> Bool { Wording.has("\\b(?:an?|some)(?: new| quick| short| little)? (?:e ?mails?|mails?|messages?|texts?|notes?|reply|word|letter|sms)\\b", said) }
}
