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

/// Loads localized strings from compiled `.lproj` bundles or `Localizable.xcstrings` in `Reclaim_ReclaimApp.bundle`.
enum L10n {
    private final class BundleToken {}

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

    private static let resourceBundle: Bundle? = resolveResourceBundle()

    private static func resolveResourceBundle() -> Bundle? {
        let bundleName = "Reclaim_ReclaimApp"
        var searchDirs: [URL] = []

        if let override = ProcessInfo.processInfo.environment["PACKAGE_RESOURCE_BUNDLE_PATH"]
            ?? ProcessInfo.processInfo.environment["PACKAGE_RESOURCE_BUNDLE_URL"] {
            let overrideURL = URL(fileURLWithPath: override)
            if let direct = Bundle(url: overrideURL) {
                return direct
            }
            searchDirs.append(overrideURL)
        }

        if let mainResources = Bundle.main.resourceURL {
            searchDirs.append(mainResources)
        }
        let tokenBundle = Bundle(for: BundleToken.self)
        if let tokenResources = tokenBundle.resourceURL {
            searchDirs.append(tokenResources)
        }
        searchDirs.append(Bundle.main.bundleURL)
        if let execDir = Bundle.main.executableURL?.deletingLastPathComponent() {
            searchDirs.append(execDir)
        }
        searchDirs.append(tokenBundle.bundleURL)
        searchDirs.append(tokenBundle.bundleURL.deletingLastPathComponent())

        for dir in searchDirs {
            let candidate = dir.appendingPathComponent("\(bundleName).bundle")
            if let bundle = Bundle(url: candidate) {
                return bundle
            }
        }
        return nil
    }

    /// Cached `[key: [languageCode: translatedValue]]` parsed from `Localizable.xcstrings`.
    private static let catalogStrings: [String: [String: String]] = loadCatalog()

    private static func loadCatalog() -> [String: [String: String]] {
        let candidateURLs: [URL?] = [
            resourceBundle?.url(forResource: "Localizable", withExtension: "xcstrings"),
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

        // 1. Try compiled .lproj inside resource bundle or main bundle (when built via Xcode / xcstringstool)
        if let lprojPath = resourceBundle?.path(forResource: code, ofType: "lproj")
            ?? Bundle.main.path(forResource: code, ofType: "lproj"),
           let langBundle = Bundle(path: lprojPath) {
            let localized = langBundle.localizedString(forKey: key, value: nil, table: nil)
            if localized != key {
                return localized
            }
        }

        // 2. Fallback to parsed Localizable.xcstrings JSON
        if let translated = catalogStrings[key]?[code], !translated.isEmpty {
            return translated
        }
        if let fallbackEn = catalogStrings[key]?["en"], !fallbackEn.isEmpty, code == "en" {
            return fallbackEn
        }

        if let resourceBundle {
            return resourceBundle.localizedString(forKey: key, value: key, table: nil)
        }
        return Bundle.main.localizedString(forKey: key, value: key, table: nil)
    }

    static func riskName(_ risk: RiskLevel, language: AppLanguage) -> String {
        string(risk.displayName, language: language)
    }
}
