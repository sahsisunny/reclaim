import Foundation

/// Errors thrown while loading or validating a `RulePack`.
public enum RulePackLoaderError: Error, LocalizedError, Sendable, Equatable {
    case bundledResourceNotFound
    case invalidJSON(String)
    case validationFailed(String)

    public var errorDescription: String? {
        switch self {
        case .bundledResourceNotFound:
            "Bundled default_rules.json resource could not be found in RulesEngine."
        case .invalidJSON(let details):
            "Failed to decode rule pack JSON: \(details)"
        case .validationFailed(let reason):
            "Rule pack validation failed: \(reason)"
        }
    }
}

/// Loads and validates bundled or custom JSON `RulePack` definitions.
public enum RulePackLoader {
    private final class BundleToken {}

    /// Safely resolves the `Reclaim_RulesEngine` resource bundle without triggering SwiftPM's `Bundle.module` `fatalError`.
    public static func resourceBundle() -> Bundle? {
        let bundleNames = ["Reclaim_RulesEngine", "RulesEngine_RulesEngine"]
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
        searchDirs.append(tokenBundle.bundleURL.deletingLastPathComponent().deletingLastPathComponent())

        for dir in searchDirs {
            for name in bundleNames {
                let candidate = dir.appendingPathComponent("\(name).bundle")
                if let bundle = Bundle(url: candidate) {
                    return bundle
                }
            }
        }
        return nil
    }

    /// Loads and validates the bundled `default_rules.json` rule pack from the RulesEngine resource bundle.
    public static func loadBundledRulePack() throws -> RulePack {
        let url = resourceBundle()?.url(forResource: "default_rules", withExtension: "json")
            ?? Bundle.main.url(forResource: "default_rules", withExtension: "json")
            ?? Bundle(for: BundleToken.self).url(forResource: "default_rules", withExtension: "json")
        guard let url else {
            throw RulePackLoaderError.bundledResourceNotFound
        }
        return try loadRulePack(from: url)
    }

    /// Loads and validates a `RulePack` from a file URL.
    public static func loadRulePack(from url: URL) throws -> RulePack {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw RulePackLoaderError.invalidJSON("Unable to read \(url.path): \(error.localizedDescription)")
        }
        return try loadRulePack(from: data)
    }

    /// Decodes and validates a `RulePack` from raw JSON data.
    public static func loadRulePack(from data: Data) throws -> RulePack {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let pack: RulePack
        do {
            pack = try decoder.decode(RulePack.self, from: data)
        } catch {
            throw RulePackLoaderError.invalidJSON(error.localizedDescription)
        }

        try validate(pack)
        return pack
    }

    /// Validates structural invariants of a decoded `RulePack`.
    public static func validate(_ pack: RulePack) throws {
        if pack.version.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw RulePackLoaderError.validationFailed("RulePack version must not be empty.")
        }
        if pack.rules.isEmpty {
            throw RulePackLoaderError.validationFailed("RulePack must contain at least one rule.")
        }

        var seenIDs: Set<String> = []
        for rule in pack.rules {
            let trimmedID = rule.id.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmedID.isEmpty {
                throw RulePackLoaderError.validationFailed("Rule id must not be empty.")
            }
            if !seenIDs.insert(trimmedID).inserted {
                throw RulePackLoaderError.validationFailed("Duplicate rule id '\(trimmedID)'.")
            }
            if rule.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                throw RulePackLoaderError.validationFailed("Rule '\(trimmedID)' title must not be empty.")
            }
            if rule.category.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                throw RulePackLoaderError.validationFailed("Rule '\(trimmedID)' category must not be empty.")
            }
            if case .ownerCommand(let cmd) = rule.recommendedAction,
               cmd.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                throw RulePackLoaderError.validationFailed("Rule '\(trimmedID)' ownerCommand must not be empty.")
            }
            if rule.riskLevel == .advanced && rule.enabledByDefault {
                throw RulePackLoaderError.validationFailed("Advanced rule '\(trimmedID)' must not have enabledByDefault=true.")
            }

            let matcher = rule.matcher
            let hasPrefix = !(matcher.pathPrefixRelativeToHome?.isEmpty ?? true)
            let hasGlobs = !(matcher.pathGlobs?.isEmpty ?? true)
            let hasExactNames = !(matcher.exactFolderNames?.isEmpty ?? true)
            let hasExtensions = !(matcher.extensions?.isEmpty ?? true)
            if !hasPrefix && !hasGlobs && !hasExactNames && !hasExtensions {
                throw RulePackLoaderError.validationFailed("Rule '\(trimmedID)' matcher has no path, name, or extension predicates.")
            }
        }
    }

    /// Returns the bundled rule pack, falling back to an embedded pure-Swift rule pack if bundle resources are unavailable.
    public static func defaultBuiltInPack() -> RulePack {
        if let bundled = try? loadBundledRulePack() {
            return bundled
        }
        return fallbackBuiltInPack()
    }

    private static func fallbackBuiltInPack() -> RulePack {
        RulePack(
            version: "1.0.0",
            updatedAt: Date(timeIntervalSince1970: 1_796_083_200),
            signature: "reclaim-builtin-fallback-v1",
            rules: [
                CleanupRule(
                    id: "user-app-caches",
                    title: "User App Caches",
                    category: "Caches & Logs",
                    riskLevel: .safe,
                    explanation: "Temporary cache files stored by third-party applications under ~/Library/Caches.",
                    regenerationInfo: "Apps automatically rebuild these cache files the next time you launch them.",
                    recommendedAction: .moveToTrash,
                    matcher: RuleMatcher(
                        pathPrefixRelativeToHome: "Library/Caches",
                        pathGlobs: ["Library/Caches/*"],
                        matchType: .directory,
                        excludedNames: ["Homebrew", "Yarn", "pip", "CocoaPods"],
                        excludedPathGlobs: ["Library/Caches/com.apple.*"]
                    ),
                    enabledByDefault: true
                ),
                CleanupRule(
                    id: "apple-app-caches",
                    title: "Apple & System App Caches",
                    category: "Caches & Logs",
                    riskLevel: .review,
                    explanation: "Cache directories belonging to Apple apps and macOS services under ~/Library/Caches.",
                    regenerationInfo: "macOS and Apple apps regenerate these caches automatically.",
                    recommendedAction: .moveToTrash,
                    ownerAppHint: "macOS",
                    matcher: RuleMatcher(
                        pathPrefixRelativeToHome: "Library/Caches",
                        pathGlobs: ["Library/Caches/com.apple.*"],
                        matchType: .directory
                    ),
                    enabledByDefault: true
                ),
                CleanupRule(
                    id: "user-logs-old",
                    title: "Old User Logs (> 30 days)",
                    category: "Caches & Logs",
                    riskLevel: .safe,
                    explanation: "Diagnostic and crash log files in ~/Library/Logs older than 30 days.",
                    regenerationInfo: "Apps create fresh logs as needed.",
                    recommendedAction: .moveToTrash,
                    matcher: RuleMatcher(
                        pathPrefixRelativeToHome: "Library/Logs",
                        pathGlobs: ["Library/Logs/**/*"],
                        minAgeDays: 30,
                        matchType: .file
                    ),
                    enabledByDefault: true
                ),
                CleanupRule(
                    id: "user-trash",
                    title: "Trash",
                    category: "Trash",
                    riskLevel: .safe,
                    explanation: "Items already moved to ~/.Trash that still occupy disk space.",
                    regenerationInfo: "Emptying Trash permanently removes these already-deleted items.",
                    recommendedAction: .emptyTrash,
                    ownerAppHint: "Finder",
                    matcher: RuleMatcher(
                        pathPrefixRelativeToHome: ".Trash",
                        pathGlobs: [".Trash/*"],
                        matchType: .any
                    ),
                    enabledByDefault: true
                ),
                CleanupRule(
                    id: "xcode-derived-data",
                    title: "Xcode DerivedData",
                    category: "Developer",
                    riskLevel: .safe,
                    explanation: "Intermediate build artifacts and indexes generated by Xcode.",
                    regenerationInfo: "Xcode cleanly rebuilds DerivedData on your next build.",
                    recommendedAction: .moveToTrash,
                    ownerAppHint: "Xcode",
                    matcher: RuleMatcher(
                        pathPrefixRelativeToHome: "Library/Developer/Xcode/DerivedData",
                        pathGlobs: ["Library/Developer/Xcode/DerivedData/*"],
                        matchType: .directory
                    ),
                    enabledByDefault: true
                ),
                CleanupRule(
                    id: "xcode-archives",
                    title: "Xcode Archives",
                    category: "Developer",
                    riskLevel: .review,
                    explanation: "Signed app archives and dSYM symbol bundles created by Xcode.",
                    regenerationInfo: "Not regenerated automatically; keep archives needed for symbolication.",
                    recommendedAction: .moveToTrash,
                    ownerAppHint: "Xcode",
                    matcher: RuleMatcher(
                        pathPrefixRelativeToHome: "Library/Developer/Xcode/Archives",
                        pathGlobs: ["Library/Developer/Xcode/Archives/*"],
                        matchType: .directory
                    ),
                    enabledByDefault: true
                ),
                CleanupRule(
                    id: "ios-device-support",
                    title: "iOS DeviceSupport Symbols",
                    category: "Developer",
                    riskLevel: .review,
                    explanation: "Debug symbol caches downloaded by Xcode for attached iOS devices.",
                    regenerationInfo: "Xcode re-downloads symbols when you reconnect a device.",
                    recommendedAction: .moveToTrash,
                    ownerAppHint: "Xcode",
                    matcher: RuleMatcher(
                        pathPrefixRelativeToHome: "Library/Developer/Xcode/iOS DeviceSupport",
                        pathGlobs: ["Library/Developer/Xcode/iOS DeviceSupport/*"],
                        matchType: .directory
                    ),
                    enabledByDefault: true
                ),
                CleanupRule(
                    id: "ios-simulators",
                    title: "iOS Simulators",
                    category: "Developer",
                    riskLevel: .review,
                    explanation: "CoreSimulator device images, runtimes, and simulator caches.",
                    regenerationInfo: "Run 'xcrun simctl delete unavailable' to prune old simulator devices.",
                    recommendedAction: .ownerCommand("xcrun simctl delete unavailable"),
                    ownerCommand: "xcrun simctl delete unavailable",
                    ownerAppHint: "Xcode",
                    matcher: RuleMatcher(
                        pathPrefixRelativeToHome: "Library/Developer/CoreSimulator",
                        pathGlobs: ["Library/Developer/CoreSimulator"],
                        matchType: .directory
                    ),
                    enabledByDefault: true
                ),
                CleanupRule(
                    id: "node-modules-inactive",
                    title: "Inactive node_modules",
                    category: "Developer",
                    riskLevel: .review,
                    explanation: "JavaScript dependency folders in projects with package.json untouched for 30+ days.",
                    regenerationInfo: "Run 'npm install', 'yarn', or 'pnpm install' to restore dependencies.",
                    recommendedAction: .moveToTrash,
                    matcher: RuleMatcher(
                        exactFolderNames: ["node_modules"],
                        requiredSiblingFile: "package.json",
                        excludeActiveProjectDays: 30,
                        matchType: .directory
                    ),
                    enabledByDefault: true
                ),
                CleanupRule(
                    id: "package-manager-caches",
                    title: "JS Package Manager Caches (npm / Yarn / pnpm)",
                    category: "Developer",
                    riskLevel: .safe,
                    explanation: "Global download caches for npm, Yarn, and pnpm.",
                    regenerationInfo: "Package managers re-download packages on future installs.",
                    recommendedAction: .moveToTrash,
                    matcher: RuleMatcher(
                        pathGlobs: [".npm/_cacache", "Library/Caches/Yarn", "Library/pnpm/store", ".pnpm-store"],
                        matchType: .directory
                    ),
                    enabledByDefault: true
                ),
                CleanupRule(
                    id: "homebrew-cache",
                    title: "Homebrew Cache",
                    category: "Developer",
                    riskLevel: .safe,
                    explanation: "Downloaded bottle tarballs cached by Homebrew.",
                    regenerationInfo: "Run 'brew cleanup' to prune outdated downloads safely.",
                    recommendedAction: .ownerCommand("brew cleanup"),
                    ownerCommand: "brew cleanup",
                    ownerAppHint: "Homebrew",
                    matcher: RuleMatcher(
                        pathPrefixRelativeToHome: "Library/Caches/Homebrew",
                        pathGlobs: ["Library/Caches/Homebrew"],
                        matchType: .directory
                    ),
                    enabledByDefault: true
                ),
                CleanupRule(
                    id: "jvm-rust-package-caches",
                    title: "Gradle / Maven / Cargo Caches",
                    category: "Developer",
                    riskLevel: .review,
                    explanation: "Cached dependency artifacts for Gradle, Maven, and Rust Cargo.",
                    regenerationInfo: "Build tools re-download required dependencies on your next build.",
                    recommendedAction: .moveToTrash,
                    matcher: RuleMatcher(
                        pathGlobs: [".gradle/caches", ".m2/repository", ".cargo/registry"],
                        matchType: .directory
                    ),
                    enabledByDefault: true
                ),
                CleanupRule(
                    id: "python-caches",
                    title: "Python Bytecode & pip Caches",
                    category: "Developer",
                    riskLevel: .safe,
                    explanation: "Compiled Python bytecode (__pycache__) and pip caches.",
                    regenerationInfo: "Python and pip regenerate these caches automatically.",
                    recommendedAction: .moveToTrash,
                    matcher: RuleMatcher(
                        pathGlobs: ["**/__pycache__", "Library/Caches/pip"],
                        matchType: .directory
                    ),
                    enabledByDefault: true
                ),
                CleanupRule(
                    id: "python-venvs",
                    title: "Python Virtual Environments (.venv)",
                    category: "Developer",
                    riskLevel: .review,
                    explanation: "Local Python virtual environment folders (.venv).",
                    regenerationInfo: "Recreate with 'python3 -m venv .venv' and reinstall requirements.",
                    recommendedAction: .moveToTrash,
                    matcher: RuleMatcher(
                        exactFolderNames: [".venv"],
                        matchType: .directory
                    ),
                    enabledByDefault: true
                ),
                CleanupRule(
                    id: "docker-desktop-data",
                    title: "Docker Desktop Data",
                    category: "Containers & VMs",
                    riskLevel: .advanced,
                    explanation: "Docker Desktop virtual disk image, container layers, and volumes.",
                    regenerationInfo: "Run 'docker system prune' or manage inside Docker Desktop.",
                    recommendedAction: .ownerCommand("docker system prune"),
                    ownerCommand: "docker system prune",
                    ownerAppHint: "Docker",
                    matcher: RuleMatcher(
                        pathPrefixRelativeToHome: "Library/Containers/com.docker.docker/Data",
                        pathGlobs: ["Library/Containers/com.docker.docker/Data"],
                        matchType: .directory
                    ),
                    enabledByDefault: false
                ),
                CleanupRule(
                    id: "ios-device-backups",
                    title: "iOS Device Backups",
                    category: "iOS Backups",
                    riskLevel: .review,
                    explanation: "Local iPhone and iPad backups under MobileSync/Backup.",
                    regenerationInfo: "Archive to an external drive or manage via Finder / Apple Devices.",
                    recommendedAction: .moveOrArchive,
                    ownerAppHint: "Finder",
                    matcher: RuleMatcher(
                        pathPrefixRelativeToHome: "Library/Application Support/MobileSync/Backup",
                        pathGlobs: ["Library/Application Support/MobileSync/Backup/*"],
                        matchType: .directory
                    ),
                    enabledByDefault: true
                ),
                CleanupRule(
                    id: "downloads-installers",
                    title: "Downloaded Installers (.dmg / .pkg)",
                    category: "Downloads",
                    riskLevel: .review,
                    explanation: "Disk images (.dmg) and installer packages (.pkg) in ~/Downloads.",
                    regenerationInfo: "Re-download from the app vendor if needed again.",
                    recommendedAction: .moveToTrash,
                    matcher: RuleMatcher(
                        pathPrefixRelativeToHome: "Downloads",
                        extensions: ["dmg", "pkg"],
                        matchType: .file
                    ),
                    enabledByDefault: true
                ),
                CleanupRule(
                    id: "mail-downloads",
                    title: "Mail Downloads",
                    category: "Mail & Messages",
                    riskLevel: .review,
                    explanation: "Cached copies of email attachments opened in Apple Mail.",
                    regenerationInfo: "Attachments remain on your mail server unless stored locally only.",
                    recommendedAction: .moveToTrash,
                    ownerAppHint: "Mail",
                    matcher: RuleMatcher(
                        pathPrefixRelativeToHome: "Library/Containers/com.apple.mail/Data/Library/Mail Downloads",
                        pathGlobs: ["Library/Containers/com.apple.mail/Data/Library/Mail Downloads/*"],
                        matchType: .any
                    ),
                    enabledByDefault: true
                ),
                CleanupRule(
                    id: "app-leftovers",
                    title: "Uninstalled App Leftovers",
                    category: "App Leftovers",
                    riskLevel: .review,
                    explanation: "Application Support, Containers, and Preferences whose owning app appears uninstalled.",
                    regenerationInfo: "Only used if you reinstall the app; verify before removing.",
                    recommendedAction: .moveToTrash,
                    matcher: RuleMatcher(
                        pathGlobs: ["Library/Application Support/*", "Library/Containers/*", "Library/Preferences/*"],
                        matchType: .any,
                        checkUninstalledApp: true,
                        excludedNames: [
                            "MobileSync", "CrashReporter", "AddressBook", "Dock",
                            "iCloud", "Knowledge", "SyncServices", "CloudDocs",
                            "FileProvider", ".GlobalPreferences.plist"
                        ],
                        excludedPathGlobs: [
                            "Library/Application Support/com.apple.*",
                            "Library/Containers/com.apple.*",
                            "Library/Containers/com.docker.docker",
                            "Library/Preferences/com.apple.*",
                            "Library/Preferences/ByHost*"
                        ]
                    ),
                    enabledByDefault: false
                ),
                CleanupRule(
                    id: "protected-libraries",
                    title: "Protected Media & Mail Libraries",
                    category: "Protected Libraries",
                    riskLevel: .advanced,
                    explanation: "Core user libraries (.photoslibrary, .musiclibrary, ~/Library/Mail) managed by Apple apps.",
                    regenerationInfo: "Manage storage inside Photos, Music, or Mail rather than deleting directly.",
                    recommendedAction: .revealAndOpenApp,
                    ownerAppHint: "Photos, Music, or Mail",
                    matcher: RuleMatcher(
                        pathGlobs: ["**/*.photoslibrary", "**/*.musiclibrary", "Library/Mail"],
                        matchType: .directory
                    ),
                    enabledByDefault: false
                )
            ]
        )
    }
}
