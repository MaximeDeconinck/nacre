import Foundation
import SwiftUI

public enum L10nTable: String, CaseIterable, Sendable {
    case common = "Common"
    case app = "App"
    case settings = "Settings"
    case onboarding = "Onboarding"
    case session = "Session"
}

public struct L10n: Sendable, Equatable {
    public let language: UILanguage

    public init(language: UILanguage) {
        self.language = language
    }

    public static let english = L10n(language: .english)
    public static let chinese = L10n(language: .simplifiedChinese)
    public static let french = L10n(language: .french)
    /// The language of the running app: set once at launch, before any window.
    nonisolated(unsafe) public static var app: L10n = .french
    public var isFrench: Bool { language == .french }
    /// One of the two Nacre is made for: nothing Chinese is offered.
    public var isOwn: Bool { UILanguage.spoken.contains(language) }
    /// As chosen in Settings, else as the Mac speaks: French, or English for all others.
    public static func spoken(_ preference: UILanguagePreference = .load(), mac: [String] = Locale.preferredLanguages) -> L10n {
        resolved(preference: preference, preferredLocalizations: mac, available: UILanguage.spoken)
    }
    /// Words written where they are used.
    public func say(_ french: @autoclosure () -> String, _ english: @autoclosure () -> String) -> String { isFrench ? french() : english() }

    public var locale: Locale { language.locale }

    /// Resolve the active UI language for a running app process.
    /// Precedence:
    /// 1. Explicit override (e.g. `--snapshot-language`)
    /// 2. User in-app language preference (`skyfall.interfaceLanguage`)
    /// 3. macOS negotiated localization (`Bundle.main.preferredLocalizations`)
    ///    matched against `available` bundled localizations
    /// 4. English fallback
    public static func resolved(
        override: UILanguage? = nil,
        preference: UILanguagePreference = .load(),
        preferredLocalizations: [String] = Bundle.main.preferredLocalizations,
        available: [UILanguage] = UILanguage.available
    ) -> L10n {
        if let override {
            return L10n(language: override)
        }
        if let explicit = preference.explicitLanguage, available.contains(explicit) {
            return L10n(language: explicit)
        }
        for loc in preferredLocalizations {
            if let matched = UILanguage.parse(loc, available: available) {
                return L10n(language: matched)
            }
        }
        return .english
    }

    public static var resourceBundle: Bundle {
        Bundle.module
    }

    public func string(_ key: String, table: L10nTable, fallback: String? = nil) -> String {
        let sentinel = "__SKYFALL_MISSING_KEY__"
        let localized = Bundle.module.localizedString(
            forKey: key,
            value: sentinel,
            table: table.rawValue,
            localizations: [language.localeLanguage]
        )
        if localized != sentinel {
            return localized
        }
        if language != .english {
            let english = Bundle.module.localizedString(
                forKey: key,
                value: sentinel,
                table: table.rawValue,
                localizations: [UILanguage.english.localeLanguage]
            )
            if english != sentinel {
                return english
            }
        }
        return fallback ?? key
    }

    public func format(
        _ key: String,
        table: L10nTable,
        fallback: String? = nil,
        _ args: CVarArg...
    ) -> String {
        let template = string(key, table: table, fallback: fallback)
        return String(format: template, locale: language.locale, arguments: args)
    }

    public func joinList(_ items: [String]) -> String {
        let formatter = ListFormatter()
        formatter.locale = language.locale
        return formatter.string(from: items) ?? items.joined(separator: ", ")
    }
}

private struct L10nEnvironmentKey: EnvironmentKey {
    /// Also for a view whose environment is not in place yet.
    static var defaultValue: L10n { .app }
}

extension EnvironmentValues {
    public var l10n: L10n {
        get { self[L10nEnvironmentKey.self] }
        set { self[L10nEnvironmentKey.self] = newValue }
    }
}

extension View {
    public func skyfallLocalization(_ l10n: L10n) -> some View {
        self
            .environment(\.l10n, l10n)
            .environment(\.locale, l10n.locale)
    }
}
