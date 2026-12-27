import Foundation

/// The English a Mac speaks and hears: British where it is set to a place that
/// writes "colour", American elsewhere.
public enum SpokenEnglish {
    public static var region: String { region(Locale.current.region?.identifier) }
    static func region(_ place: String?) -> String {
        switch place {
        case "AU", "NZ": "en-AU"
        case "IE": "en-IE"
        case "GB", "ZA", "IN", "FR", "BE", "CH", "LU", "DE", "NL", "ES", "IT", "PT": "en-GB"
        default: "en-US"
        }
    }
}
