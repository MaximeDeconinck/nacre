import ApplicationServices
import Foundation

/// The headings of the web page in front: browsers list them for VoiceOver,
/// however long the page is, and scroll to the one asked for.
public enum PageHeadings {
    /// Scrolls to the part with this name; its title, or nil when there is none.
    public static func go(to name: String, pid: pid_t) -> String? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 1)
        guard let page = page(of: app) else { return nil }
        let headings = found("AXHeadingSearchKey", in: page, limit: 300).map { ($0, title($0)) }.filter { !$0.1.isEmpty }
        guard let index = best(name, in: headings.map(\.1)) else { return nil }
        guard AXUIElementPerformAction(headings[index].0, "AXScrollToVisible" as CFString) == .success else { return nil }
        return headings[index].1
    }

    /// The heading that is the name, else starts with it, else holds all of it.
    static func best(_ name: String, in titles: [String]) -> Int? {
        let small: Set<String> = ["le", "la", "les", "l", "de", "du", "des", "d", "et", "sur", "un", "une", "a", "au", "aux", "en", "the", "an", "of", "and", "to", "for", "in", "s"]
        func words(_ text: String) -> [String] { French.plain(text).filter { !small.contains($0) } }
        let wanted = words(name), all = titles.map(words)
        guard !wanted.isEmpty else { return nil }
        func same(_ a: String, _ b: String) -> Bool { a == b || min(a.count, b.count) >= 4 && (a.hasPrefix(b) || b.hasPrefix(a)) && abs(a.count - b.count) <= 2 }
        if let index = all.firstIndex(where: { $0.count == wanted.count && zip($0, wanted).allSatisfy(same) }) { return index }
        let holding = all.indices.filter { index in wanted.allSatisfy { word in all[index].contains { same($0, word) } } }
        // The shortest says the least besides.
        return holding.min { all[$0].count < all[$1].count }
    }

    static func page(of app: AXUIElement) -> AXUIElement? {
        axCopyAttribute(app, "AXFocusedWindow").0.flatMap(axElement(of:)).flatMap(page(in:))
    }

    static func page(in window: AXUIElement) -> AXUIElement? {
        var waiting = [window], seen = 0
        while !waiting.isEmpty, seen < 400 {
            let element = waiting.removeFirst()
            seen += 1
            let attributes = axCopyAttributes(element, ["AXRole", "AXChildren"])
            if cfToString(attributes["AXRole"]) == "AXWebArea" { return element }
            waiting += attributes["AXChildren"].map(cfArrayElements)?.compactMap(axElement(of:)) ?? []
        }
        return nil
    }

    static func found(_ key: String, in page: AXUIElement, limit: Int) -> [AXUIElement] {
        let asked: [String: Any] = ["AXDirection": "AXDirectionNext", "AXResultsLimit": limit, "AXSearchKey": key, "AXImmediateDescendantsOnly": false]
        var value: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(page, "AXUIElementsForSearchPredicate" as CFString, asked as CFDictionary, &value) == .success, let value else { return [] }
        return cfArrayElements(value).compactMap(axElement(of:))
    }

    private static func title(_ heading: AXUIElement) -> String {
        let attributes = axCopyAttributes(heading, ["AXTitle", "AXDescription", "AXValue", "AXChildren"])
        if let own = ["AXTitle", "AXDescription"].lazy.compactMap({ cfToString(attributes[$0]) }).first(where: { !$0.isEmpty }) { return cleanLabel(own) }
        let inside = (attributes["AXChildren"].map(cfArrayElements) ?? []).compactMap(axElement(of:)).prefix(6)
        return cleanLabel(inside.compactMap { child in ["AXValue", "AXTitle"].lazy.compactMap { cfToString(axCopyAttribute(child, $0).0) }.first { !$0.isEmpty } }.joined(separator: " "))
    }
}
