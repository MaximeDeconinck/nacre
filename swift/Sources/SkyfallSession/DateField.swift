import ApplicationServices
import Foundation
import SkyfallCore

// ---------------------------------------------------------------------------
// DateField: a page's own field for a date, <input type="date">
//
// It is three numbers side by side, not a text: each is given the focus, then
// typed. A click would open a calendar over the fields below.
// ---------------------------------------------------------------------------

enum DateField {
    static let role = "AXDateTimeArea"
    private enum Part { case day, month, year }

    /// The field one of its three numbers belongs to, or itself.
    static func area(of element: AXUIElement) -> AXUIElement? {
        var here: AXUIElement? = element
        for _ in 0..<5 {
            guard let one = here else { return nil }
            if AXActions.role(one) == role { return parts(of: one) == nil ? nil : one }
            here = value(one, kAXParentAttribute).flatMap { CFGetTypeID($0) == AXUIElementGetTypeID() ? ($0 as! AXUIElement) : nil }
        }
        return nil
    }

    /// "17/04/2026"; empty while a part of it is.
    static func text(_ area: AXUIElement) -> String? {
        guard let parts = parts(of: area) else { return nil }
        func number(_ part: Part) -> Int { parts.first { $0.part == part }.flatMap { value($0.element, kAXValueAttribute) as? NSNumber }?.intValue ?? 0 }
        let (day, month, year) = (number(.day), number(.month), number(.year))
        return day > 0 && month > 0 && year > 0 ? String(format: Tongue.current == .english ? "%04d-%02d-%02d" : "%3$02d/%2$02d/%1$04d", year, month, day) : ""
    }

    /// nil when it holds that date by the end, else why not.
    static func write(_ said: String, in area: AXUIElement, input: LiveInputController, while goesOn: () -> Bool) async -> String? {
        guard let day = Shown.dayMonthYear(said) else { return Tongue.say("« \(said) » n’est pas une date.", "“\(said)” is not a date.") }
        guard let parts = parts(of: area) else { return Tongue.say("Je ne sais pas remplir cette date.", "I can’t fill in this date.") }
        for _ in 0..<2 {
            for (element, part) in parts {
                guard goesOn() else { return nil }
                AXUIElementSetAttributeValue(element, kAXFocusedAttribute as CFString, kCFBooleanTrue)
                try? await Task.sleep(for: .milliseconds(50))
                let digits = switch part {
                case .day: String(format: "%02d", day.day)
                case .month: String(format: "%02d", day.month)
                case .year: String(day.year)
                }
                for digit in digits {
                    guard goesOn() else { return nil }
                    input.postText(String(digit))
                    try? await Task.sleep(for: .milliseconds(15))
                }
            }
            for _ in 0..<10 {
                if let now = text(area).flatMap(Shown.dayMonthYear), now == day { return nil }
                try? await Task.sleep(for: .milliseconds(40))
            }
        }
        return Tongue.say("La date n’a pas pris « \(said) ».", "The date did not take “\(said)”.")
    }

    /// Its day, month and year as they stand; nil when it is another field: an
    /// hour, a month alone.
    private static func parts(of area: AXUIElement) -> [(element: AXUIElement, part: Part)]? {
        func numbers(_ element: AXUIElement, _ depth: Int) -> [AXUIElement] {
            if AXActions.role(element) == kAXIncrementorRole { return [element] }
            return depth > 4 ? [] : (value(element, kAXChildrenAttribute) as? [AXUIElement] ?? []).flatMap { numbers($0, depth + 1) }
        }
        let found = numbers(area, 0).compactMap { element -> (AXUIElement, Part)? in
            let name = [kAXDescriptionAttribute, kAXTitleAttribute].lazy.compactMap { value(element, $0) as? String }.first { !$0.isEmpty }?.lowercased() ?? ""
            if name.hasPrefix("jour") || name.hasPrefix("day") { return (element, .day) }
            if name.hasPrefix("mois") || name.hasPrefix("month") { return (element, .month) }
            return name.hasPrefix("ann") || name.hasPrefix("year") ? (element, .year) : nil
        }
        return found.count == 3 && Set(found.map { "\($0.1)" }).count == 3 && numbers(area, 0).count == 3 ? found : nil
    }

    private static func value(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }
}
