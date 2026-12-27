import Foundation

// The words of a list that a page draws itself, see SiteList.swift.

extension Shown {
    /// What the list is for: "Type de soin", from a button that is called
    /// "Choisir" and described as "Type de soin Choisir".
    public static func listName(_ said: (title: String, description: String), textBefore: String?) -> String? {
        let (title, description) = said, whole = description.isEmpty ? title : description
        if let textBefore, !textBefore.isEmpty, whole.hasPrefix(textBefore) { return textBefore }
        if !description.isEmpty, !title.isEmpty, title != description {
            guard description.hasSuffix(title) else { return description }
            let name = description.dropLast(title.count).trimmingCharacters(in: CharacterSet(charactersIn: " :,\u{A0}"))
            if !name.isEmpty { return name }
        }
        return textBefore.flatMap { $0.isEmpty ? nil : $0 } ?? (title.isEmpty ? nil : title)
    }

    /// The entry such a button shows now: what it says besides its name.
    public static func entry(shownBy said: (title: String, description: String), of name: String) -> String {
        for words in [said.title, said.description] where !words.isEmpty && words != name {
            return words.hasPrefix(name) ? String(words.dropFirst(name.count)).trimmingCharacters(in: CharacterSet(charactersIn: " :,\u{A0}")) : words
        }
        return ""
    }

    public static func isSame(_ one: String, _ other: String) -> Bool { plain(one) == plain(other) }
}
