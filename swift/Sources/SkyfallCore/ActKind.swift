import Foundation

/// The kind of thing a request asks for, before what it is about: d1 is right
/// about it more often than about the thing itself.
enum ActKind: CaseIterable {
    case click, press, type, scroll, open, web, answer

    /// Below this the kind says nothing.
    static let sure = 0.5

    private var words: String {
        switch self {
        case .click: "Click a button, a link or a box on the screen"
        case .press: "Press a key or a keyboard shortcut"
        case .type: "Write text in a field"
        case .scroll: "Scroll the page up or down"
        case .open: "Open an app, or switch to it"
        case .web: "Look something up on the web"
        case .answer: "Answer a question about what is on the screen"
        }
    }

    /// Where what is asked would be found.
    enum Place { case here, web }

    struct Found {
        let kind: ActKind?
        let p: Double
        let place: Place?

        /// d1 names the web in one of its two answers: 36 of 50 searches said
        /// without "cherche" nor "internet", and 4 of 144 other requests.
        var isSearch: Bool { kind == .web || place == .web }
        /// d1 is sure of something to press, write or scroll.
        var isGesture: Bool { p >= ActKind.sure && [.click, .press, .type, .scroll].contains(kind) }
        /// Something to do with what is on the screen.
        var isHere: Bool {
            guard !isSearch else { return false }
            if place == .here { return true }
            switch kind {
            case .click?, .type?, .scroll?, .press?: return p >= 0.4
            default: return false
            }
        }
    }

    static func of(_ task: String, app: String, elements: [Element], model: any ChoosingModel) throws -> Found {
        let shown = elements.filter { !$0.label.isEmpty }.prefix(40).map { "\($0.role) \"\($0.label.prefix(80))\"" }.joined(separator: "; ")
        let state = "App in front: \(app)\nOn the screen: \(shown)\nRequest: \(task)"
        let told = try model.ranks([
            ("Which kind of action does this request need?", allCases.map(\.words), "It is unclear, or the screen cannot do it"),
            ("What would do what the user asks?", ["Something on this screen or on this Mac", "A search on the web"], "Neither"),
        ], about: state)
        func best(_ one: (options: [Double], none: Double)) -> (index: Int?, p: Double) {
            guard let top = one.options.indices.max(by: { one.options[$0] < one.options[$1] }), one.options[top] > one.none else { return (nil, one.none) }
            return (top, one.options[top])
        }
        let kind = best(told[0]), place = best(told[1])
        return Found(kind: kind.index.map { allCases[$0] }, p: kind.p, place: place.index.map { $0 == 0 ? .here : .web })
    }
}
