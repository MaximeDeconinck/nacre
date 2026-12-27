import ApplicationServices
import Foundation

/// The page in front as a player reads it: its words and buttons with where
/// they are, again and again. Only what lies in the part it plays in is asked
/// for, so that one reading takes a few milliseconds.
public final class GamePage: @unchecked Sendable {
    public struct Item: Equatable, Sendable {
        public enum Kind: Sendable { case text, button, field }
        public var kind: Kind
        public var text: String
        public var frame: CGRect
        public init(_ kind: Kind, _ text: String, _ frame: CGRect) { (self.kind, self.text, self.frame) = (kind, text, frame) }
        public var center: CGPoint { CGPoint(x: frame.midX, y: frame.midY) }
        /// "1 234" is a number too.
        public var digits: String? {
            let bare = text.filter { !$0.isWhitespace && $0 != "," }
            return kind == .text && !bare.isEmpty && bare.allSatisfy(\.isASCII) && bare.allSatisfy(\.isNumber) ? bare : nil
        }
    }

    private let page: AXUIElement

    public init?(pid: pid_t) {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 1)
        guard let window = axCopyAttribute(app, "AXFocusedWindow").0.flatMap(axElement(of:)) ?? axCopyAttribute(app, "AXMainWindow").0.flatMap(axElement(of:)) else { return nil }
        var waiting = [window], seen = 0
        while seen < min(400, waiting.count) {
            let element = waiting[seen]
            seen += 1
            let attributes = axCopyAttributes(element, ["AXRole", "AXChildren"])
            if cfToString(attributes["AXRole"]) == "AXWebArea" { page = element; return }
            waiting += attributes["AXChildren"].map(cfArrayElements)?.compactMap(axElement(of:)) ?? []
        }
        return nil
    }

    private func frame(of element: AXUIElement) -> CGRect? {
        let attributes = axCopyAttributes(element, ["AXPosition", "AXSize"])
        return axFrame(attributes["AXPosition"], attributes["AXSize"])
    }

    /// The part of the page that shows, and how far it is scrolled down.
    public var view: (shown: CGRect, scrolled: CGFloat)? {
        guard let whole = frame(of: page) else { return nil }
        let around = axCopyAttribute(page, "AXParent").0.flatMap(axElement(of:)).flatMap(frame(of:)) ?? whole
        return (whole.intersection(around), around.minY - whole.minY)
    }

    public func title() -> String? { cfToString(axCopyAttribute(page, "AXTitle").0) }

    public func items(in area: CGRect) -> [Item] {
        var found: [Item] = [], waiting = [page], asked = 0
        while let element = waiting.popLast(), asked < 1500 {
            asked += 1
            let attributes = axCopyAttributes(element, ["AXRole", "AXPosition", "AXSize", "AXValue", "AXTitle", "AXDescription", "AXChildren"])
            let role = cfToString(attributes["AXRole"]) ?? "", at = axFrame(attributes["AXPosition"], attributes["AXSize"])
            if let at, at.width > 0, at.height > 0, !at.intersects(area) { continue }
            func words(_ names: [String]) -> String { names.lazy.compactMap { cfToString(attributes[$0]) }.first { !$0.isEmpty } ?? "" }
            switch role {
            case "AXStaticText":
                if let at, area.contains(CGPoint(x: at.midX, y: at.midY)) { found.append(Item(.text, words(["AXValue", "AXTitle"]), at)) }
                continue
            case "AXButton":
                if let at { found.append(Item(.button, words(["AXTitle", "AXDescription"]), at)) }
                continue
            case "AXTextField", "AXTextArea", "AXSecureTextField":
                if let at { found.append(Item(.field, words(["AXValue"]), at)) }
                continue
            default: break
            }
            // Last in, first out: backwards, to read on from the top.
            waiting += (attributes["AXChildren"].map(cfArrayElements)?.compactMap(axElement(of:)) ?? []).reversed()
        }
        return found
    }
}
