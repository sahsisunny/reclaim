import Foundation
import RulesEngine

/// User-selectable display language for Reclaim UI labels (`en` / `hi` / system default).
enum AppLanguage: String, CaseIterable, Identifiable, Codable, Sendable {
    case system
    case english = "en"
    case hindi = "hi"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .system: "System Default"
        case .english: "English"
        case .hindi: "हिन्दी (Hindi)"
        }
    }

    var systemImage: String {
        switch self {
        case .system: "globe"
        case .english: "textformat.abc"
        case .hindi: "character.textbox"
        }
    }

    /// Resolved ISO 639-1 language code (`"en"` or `"hi"`).
    var resolvedCode: String {
        switch self {
        case .english:
            return "en"
        case .hindi:
            return "hi"
        case .system:
            for preferred in Locale.preferredLanguages {
                let code = Locale(identifier: preferred).language.languageCode?.identifier ?? preferred
                if code.hasPrefix("hi") {
                    return "hi"
                }
                if code.hasPrefix("en") {
                    return "en"
                }
            }
            return "en"
        }
    }
}

/// Loads localized strings from compiled `.lproj` bundles or `Localizable.xcstrings` in `Bundle.module`.
enum L10n {
    private struct XCStringsCatalog: Decodable {
        struct Entry: Decodable {
            struct Localization: Decodable {
                struct StringUnit: Decodable {
                    let state: String?
                    let value: String
                }
                let stringUnit: StringUnit?
            }
            let localizations: [String: Localization]?
        }
        let sourceLanguage: String?
        let strings: [String: Entry]
    }

    /// Cached `[key: [languageCode: translatedValue]]` parsed from `Localizable.xcstrings`.
    private static let catalogStrings: [String: [String: String]] = loadCatalog()

    private static func loadCatalog() -> [String: [String: String]] {
        let candidateURLs: [URL?] = [
            Bundle.module.url(forResource: "Localizable", withExtension: "xcstrings"),
            Bundle.main.url(forResource: "Localizable", withExtension: "xcstrings")
        ]
        for url in candidateURLs.compactMap({ $0 }) {
            guard let data = try? Data(contentsOf: url),
                  let decoded = try? JSONDecoder().decode(XCStringsCatalog.self, from: data) else {
                continue
            }
            var table: [String: [String: String]] = [:]
            for (key, entry) in decoded.strings {
                var langs: [String: String] = [:]
                if let localizations = entry.localizations {
                    for (lang, loc) in localizations {
                        if let val = loc.stringUnit?.value, !val.isEmpty {
                            langs[lang] = val
                        }
                    }
                }
                table[key] = langs
            }
            return table
        }
        return [:]
    }

    static func string(_ key: String, language: AppLanguage) -> String {
        let code = language.resolvedCode

        // 1. Try compiled .lproj inside Bundle.module (when built via Xcode / xcstringstool)
        if let lprojPath = Bundle.module.path(forResource: code, ofType: "lproj"),
           let langBundle = Bundle(path: lprojPath) {
            let localized = langBundle.localizedString(forKey: key, value: nil, table: nil)
            if localized != key {
                return localized
            }
        }

        // 2. Fallback to parsed Localizable.xcstrings JSON in Bundle.module
        if let translated = catalogStrings[key]?[code], !translated.isEmpty {
            return translated
        }
        if let fallbackEn = catalogStrings[key]?["en"], !fallbackEn.isEmpty, code == "en" {
            return fallbackEn
        }

        return Bundle.module.localizedString(forKey: key, value: key, table: nil)
    }

    static func riskName(_ risk: RiskLevel, language: AppLanguage) -> String {
        string(risk.displayName, language: language)
    }
}
