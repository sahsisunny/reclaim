import Foundation
import PlatformAbstraction
import ScannerCore

/// Categories of files and directories protected by Reclaim's non-negotiable safety guard.
public enum ProtectedCategory: String, Sendable, Codable, CaseIterable, Hashable {
    case systemVolumeOrOS
    case coreLibrary
    case sipProtected
    case appOwnBundle
    case mediaOrMailLibrary
    case openFile
    case recentlyModified
    case userDocumentNeedsReview
    case applicationUninstallFlow
}

/// Result of evaluating a candidate path against Reclaim's safety rules.
public enum SafetyVerdict: Sendable, Hashable, Codable {
    case allowed
    case requiresWarning(reasons: [String])
    case blocked(category: ProtectedCategory, reason: String)

    /// Returns `true` when the item is hard-blocked and must never be modified or deleted.
    public var isBlocked: Bool {
        if case .blocked = self { return true }
        return false
    }

    /// Returns `true` when the item is unconditionally allowed without warnings.
    public var isAllowed: Bool {
        if case .allowed = self { return true }
        return false
    }

    /// Returns `true` when the item requires explicit user acknowledgement of warnings before proceeding.
    public var requiresWarning: Bool {
        if case .requiresWarning = self { return true }
        return false
    }

    /// Warning reasons if the verdict is `.requiresWarning`, otherwise empty.
    public var warningReasons: [String] {
        if case .requiresWarning(let reasons) = self { return reasons }
        return []
    }

    /// Block reason if the verdict is `.blocked`, otherwise `nil`.
    public var blockReason: String? {
        if case .blocked(_, let reason) = self { return reason }
        return nil
    }
}

/// Transparency documentation entry describing a protected area for "What we never touch" (CR-9).
public struct ProtectedAreaInfo: Sendable, Codable, Identifiable, Hashable {
    public let id: String
    public let category: ProtectedCategory
    public let title: String
    public let pathPatterns: [String]
    public let description: String

    public init(
        id: String,
        category: ProtectedCategory,
        title: String,
        pathPatterns: [String],
        description: String
    ) {
        self.id = id
        self.category = category
        self.title = title
        self.pathPatterns = pathPatterns
        self.description = description
    }
}

/// Candidate leftover file or folder associated with an uninstalled or being-uninstalled application.
public struct AppLeftoverCandidate: Sendable, Codable, Identifiable, Hashable {
    public var id: String { path }
    public let path: String
    public let name: String
    public let category: String
    public let allocatedSize: UInt64
    public let nodeID: NodeID?

    public init(
        path: String,
        name: String,
        category: String,
        allocatedSize: UInt64,
        nodeID: NodeID? = nil
    ) {
        self.path = path
        self.name = name
        self.category = category
        self.allocatedSize = allocatedSize
        self.nodeID = nodeID
    }
}

/// Evaluates candidate cleanup paths against compiled-in OS denylists, active file handles,
/// media/mail library safeguards, recent modification windows, and uninstall review rules.
public struct SafetyGuard: Sendable {
    /// Optional explicit override for the running application's bundle path (useful in tests).
    public let appBundlePath: String?

    public init(appBundlePath: String? = nil) {
        self.appBundlePath = appBundlePath
    }

    /// Compiled-in exact root paths that must never be deleted directly (while allowing safe subdirectories
    /// such as `/Users/<user>/Library/Caches` or `/var/folders`).
    public static let protectedExactRoots: [(path: String, category: ProtectedCategory, reason: String)] = [
        ("/", .systemVolumeOrOS, "Root filesystem volume cannot be deleted."),
        ("/Users", .systemVolumeOrOS, "Top-level Users directory cannot be deleted."),
        ("/Applications", .coreLibrary, "Top-level Applications directory cannot be deleted."),
        ("/Library", .coreLibrary, "Top-level system Library directory cannot be deleted."),
        ("/System/Volumes", .systemVolumeOrOS, "APFS volume mount container cannot be deleted."),
        ("/System/Volumes/Data", .systemVolumeOrOS, "APFS Data volume root cannot be deleted."),
        ("/private", .systemVolumeOrOS, "macOS private system directory cannot be deleted."),
        ("/private/var", .systemVolumeOrOS, "macOS private/var directory cannot be deleted."),
        ("/var", .systemVolumeOrOS, "System /var directory cannot be deleted."),
        ("/tmp", .systemVolumeOrOS, "System /tmp directory cannot be deleted."),
        ("/private/tmp", .systemVolumeOrOS, "System /private/tmp directory cannot be deleted.")
    ]

    /// Compiled-in recursive subtree prefixes that are hard-blocked at the directory and all descendants.
    public static let protectedSubtrees: [(prefix: String, category: ProtectedCategory, reason: String)] = [
        ("/System", .sipProtected, "Protected by System Integrity Protection (/System)."),
        ("/System/Applications", .sipProtected, "Built-in macOS system applications are SIP-protected."),
        ("/System/Library", .sipProtected, "macOS core system frameworks and resources are SIP-protected."),
        ("/usr", .sipProtected, "System Unix binaries and libraries (/usr) are protected."),
        ("/bin", .sipProtected, "Essential system binaries (/bin) are protected."),
        ("/sbin", .sipProtected, "Essential system administration binaries (/sbin) are protected."),
        ("/etc", .systemVolumeOrOS, "System configuration directory (/etc) is protected."),
        ("/private/etc", .systemVolumeOrOS, "System configuration directory (/private/etc) is protected."),
        ("/private/var/db", .systemVolumeOrOS, "System database state (/private/var/db) is protected."),
        ("/var/db", .systemVolumeOrOS, "System database state (/var/db) is protected."),
        ("/private/var/vm", .systemVolumeOrOS, "Virtual memory swap and sleepimage (/private/var/vm) are managed by macOS."),
        ("/var/vm", .systemVolumeOrOS, "Virtual memory swap and sleepimage (/var/vm) are managed by macOS."),
        ("/Library/Apple", .sipProtected, "Apple system components (/Library/Apple) are SIP-protected."),
        ("/Library/Extensions", .sipProtected, "System kernel and driver extensions (/Library/Extensions) are protected."),
        ("/Library/Frameworks", .coreLibrary, "Shared system frameworks (/Library/Frameworks) are protected."),
        ("/Library/Security", .sipProtected, "System security policies and certificates (/Library/Security) are protected."),
        ("/Library/Preferences/SystemConfiguration", .coreLibrary, "Core network and system preferences are protected."),
        ("/dev", .systemVolumeOrOS, "Device filesystem (/dev) is virtual and protected."),
        ("/cores", .systemVolumeOrOS, "System core dump mount (/cores) is protected.")
    ]

    /// Human-readable transparency reference for the "What we never touch" view (CR-9).
    public static var protectedAreasDocumentation: [ProtectedAreaInfo] {
        [
            ProtectedAreaInfo(
                id: "sip-os",
                category: .sipProtected,
                title: "macOS System & SIP-Protected Files",
                pathPatterns: [
                    "/System", "/System/Applications", "/System/Library",
                    "/usr", "/bin", "/sbin", "/Library/Apple",
                    "/Library/Extensions", "/Library/Security"
                ],
                description: "Core operating system binaries, built-in Apple apps, and System Integrity Protection (SIP) directories are never modifiable or deletable."
            ),
            ProtectedAreaInfo(
                id: "system-volumes",
                category: .systemVolumeOrOS,
                title: "System Volumes, Swap & Databases",
                pathPatterns: [
                    "/", "/etc", "/var", "/private/var/db",
                    "/private/var/vm", "/dev", "/cores"
                ],
                description: "Root mount points, virtual memory swap files, system databases, and device nodes are strictly excluded from cleanup."
            ),
            ProtectedAreaInfo(
                id: "core-library",
                category: .coreLibrary,
                title: "Core Frameworks & System Configuration",
                pathPatterns: [
                    "/Library/Frameworks",
                    "/Library/Preferences/SystemConfiguration"
                ],
                description: "Shared frameworks and system-wide network/power configuration files are hard-blocked to preserve OS stability."
            ),
            ProtectedAreaInfo(
                id: "app-own-bundle",
                category: .appOwnBundle,
                title: "Reclaim Application Bundle",
                pathPatterns: ["Reclaim.app"],
                description: "Reclaim protects its own running application bundle from self-deletion or modification."
            ),
            ProtectedAreaInfo(
                id: "media-mail",
                category: .mediaOrMailLibrary,
                title: "Photos, Music, TV, Mail & Messages Databases",
                pathPatterns: [
                    "*.photoslibrary", "*.musiclibrary", "*.tvlibrary",
                    "~/Library/Mail (except Mail Downloads)",
                    "~/Library/Messages/chat.db*"
                ],
                description: "Personal media libraries, Mail mailboxes, and Messages chat databases are protected against accidental data loss."
            ),
            ProtectedAreaInfo(
                id: "open-files",
                category: .openFile,
                title: "Currently Open Files",
                pathPatterns: ["Active file descriptors"],
                description: "Files currently held open by running processes are blocked until the owning process releases them."
            )
        ]
    }

    /// Evaluates a path using the default `SafetyGuard`.
    public static func evaluate(
        path: String,
        isPermanentDelete: Bool,
        isExplicitUserSelection: Bool,
        fileSystem: any FileSystemProvider,
        now: Date = Date(),
        recentModificationHours: Double = 24
    ) -> SafetyVerdict {
        SafetyGuard().evaluate(
            path: path,
            isPermanentDelete: isPermanentDelete,
            isExplicitUserSelection: isExplicitUserSelection,
            fileSystem: fileSystem,
            now: now,
            recentModificationHours: recentModificationHours
        )
    }

    /// Evaluates whether `path` is safe to act upon, returning `.allowed`, `.requiresWarning`, or `.blocked`.
    public func evaluate(
        path: String,
        isPermanentDelete: Bool,
        isExplicitUserSelection: Bool,
        fileSystem: any FileSystemProvider,
        now: Date = Date(),
        recentModificationHours: Double = 24
    ) -> SafetyVerdict {
        let normalized = Self.normalizePath(path)
        guard !normalized.isEmpty else {
            return .blocked(category: .systemVolumeOrOS, reason: "Path cannot be empty.")
        }

        let home = Self.normalizePath(fileSystem.homeDirectoryPath)

        // 1. Exact protected root containers
        for entry in Self.protectedExactRoots where normalized == entry.path {
            return .blocked(category: entry.category, reason: entry.reason)
        }
        if !home.isEmpty && home != "/" {
            if normalized == home {
                return .blocked(category: .coreLibrary, reason: "User home directory cannot be deleted.")
            }
            if normalized == "\(home)/Library" {
                return .blocked(category: .coreLibrary, reason: "User Library root directory cannot be deleted.")
            }
        }

        // 2. Recursive system / SIP / core library denylist
        for entry in Self.protectedSubtrees {
            if Self.isSameOrSubpath(normalized, of: entry.prefix) {
                return .blocked(category: entry.category, reason: entry.reason)
            }
        }

        // 3. App's own bundle path
        if let bundlePath = resolvedAppBundlePath(), !bundlePath.isEmpty {
            if Self.isSameOrSubpath(normalized, of: bundlePath) {
                return .blocked(
                    category: .appOwnBundle,
                    reason: "Reclaim cannot delete or modify its own application bundle (\(bundlePath))."
                )
            }
        }

        // 4. Media & Mail libraries
        if let mediaBlock = checkMediaOrMailLibrary(normalizedPath: normalized, homeDirectory: home) {
            return mediaBlock
        }

        // 5. Open file check
        if fileSystem.isFileInUse(at: normalized) {
            return .blocked(
                category: .openFile,
                reason: "File is currently open or in use by a running process."
            )
        }

        // 6. Non-blocking warnings
        var warningReasons: [String] = []

        if normalized.lowercased().hasSuffix(".app") {
            warningReasons.append(
                "Application bundle detected (.app): review associated leftovers in ~/Library via the uninstall flow."
            )
        }

        let metadata = try? fileSystem.statItem(at: normalized)
        if let metadata, metadata.modificationDate > 0 {
            let ageSeconds = now.timeIntervalSince1970 - metadata.modificationDate
            let thresholdSeconds = max(0, recentModificationHours) * 3600.0
            if ageSeconds < thresholdSeconds {
                let hoursLabel = Int(recentModificationHours.rounded())
                warningReasons.append(
                    "Item was modified within the last \(hoursLabel) hours."
                )
            }
        }

        if !isExplicitUserSelection {
            if isPersonalDocumentPath(normalized, homeDirectory: home, metadata: metadata) {
                warningReasons.append(
                    "Item appears to be a personal document or user file and requires explicit user selection."
                )
            } else if isPermanentDelete {
                warningReasons.append(
                    "Permanent deletion was requested without explicit user confirmation."
                )
            }
        }

        if warningReasons.isEmpty {
            return .allowed
        }
        return .requiresWarning(reasons: warningReasons)
    }

    /// Searches a `ScanTree` for candidate Library leftovers belonging to the application at `appPath`.
    public func findAppLeftovers(
        forAppAt appPath: String,
        in tree: ScanTree,
        fileSystem: any FileSystemProvider
    ) -> [AppLeftoverCandidate] {
        let identity = extractAppIdentity(forAppAt: appPath, fileSystem: fileSystem)
        let home = Self.normalizePath(fileSystem.homeDirectoryPath)
        let searchRoots = Self.leftoverSearchDirectories(homeDirectory: home)

        var seenPaths = Set<String>()
        var candidates: [AppLeftoverCandidate] = []

        for (directoryPath, category) in searchRoots {
            guard let dirID = tree.findNode(byPath: directoryPath) else { continue }
            for childID in tree.children(of: dirID) {
                guard let childNode = tree.node(id: childID) else { continue }
                let childName = tree.name(of: childID)
                let childPath = tree.path(of: childID)
                guard !seenPaths.contains(childPath) else { continue }
                if identity.matches(entryName: childName) {
                    seenPaths.insert(childPath)
                    candidates.append(
                        AppLeftoverCandidate(
                            path: childPath,
                            name: childName,
                            category: category,
                            allocatedSize: childNode.allocatedSize,
                            nodeID: childID
                        )
                    )
                }
            }
        }

        return candidates.sorted {
            if $0.allocatedSize != $1.allocatedSize {
                return $0.allocatedSize > $1.allocatedSize
            }
            return $0.path < $1.path
        }
    }

    /// Queries the filesystem directly for candidate Library leftovers belonging to the application at `appPath`.
    public func findAppLeftovers(
        forAppAt appPath: String,
        in homeDirectory: String? = nil,
        fileSystem: any FileSystemProvider
    ) -> [AppLeftoverCandidate] {
        let identity = extractAppIdentity(forAppAt: appPath, fileSystem: fileSystem)
        let home = Self.normalizePath(homeDirectory ?? fileSystem.homeDirectoryPath)
        let searchRoots = Self.leftoverSearchDirectories(homeDirectory: home)

        var seenPaths = Set<String>()
        var candidates: [AppLeftoverCandidate] = []

        for (directoryPath, category) in searchRoots {
            guard let listing = try? fileSystem.listDirectory(at: directoryPath) else { continue }
            for entry in listing.entries {
                guard !seenPaths.contains(entry.path) else { continue }
                if identity.matches(entryName: entry.name) {
                    seenPaths.insert(entry.path)
                    candidates.append(
                        AppLeftoverCandidate(
                            path: entry.path,
                            name: entry.name,
                            category: category,
                            allocatedSize: entry.allocatedSize,
                            nodeID: nil
                        )
                    )
                }
            }
        }

        return candidates.sorted {
            if $0.allocatedSize != $1.allocatedSize {
                return $0.allocatedSize > $1.allocatedSize
            }
            return $0.path < $1.path
        }
    }

    // MARK: - Private Helpers

    private func resolvedAppBundlePath() -> String? {
        if let appBundlePath {
            let normalized = Self.normalizePath(appBundlePath)
            return normalized.isEmpty ? nil : normalized
        }
        let mainPath = Self.normalizePath(Bundle.main.bundlePath)
        if mainPath.lowercased().hasSuffix(".app") {
            return mainPath
        }
        return nil
    }

    private func checkMediaOrMailLibrary(normalizedPath: String, homeDirectory: String) -> SafetyVerdict? {
        let components = normalizedPath.split(separator: "/").map(String.init)
        for component in components {
            let lower = component.lowercased()
            if lower.hasSuffix(".photoslibrary") || lower.hasSuffix(".musiclibrary") || lower.hasSuffix(".tvlibrary") {
                return .blocked(
                    category: .mediaOrMailLibrary,
                    reason: "Protected personal media library (\(component)) cannot be deleted."
                )
            }
        }

        guard !homeDirectory.isEmpty && homeDirectory != "/" else { return nil }

        let mailRoot = "\(homeDirectory)/Library/Mail"
        if Self.isSameOrSubpath(normalizedPath, of: mailRoot) {
            if !isInsideMailDownloads(normalizedPath: normalizedPath, mailRoot: mailRoot) {
                return .blocked(
                    category: .mediaOrMailLibrary,
                    reason: "Apple Mail database and mailbox storage are protected (only Mail Downloads may be cleaned)."
                )
            }
        }

        let messagesRoot = "\(homeDirectory)/Library/Messages"
        if Self.isSameOrSubpath(normalizedPath, of: messagesRoot) {
            let lastComponent = (normalizedPath as NSString).lastPathComponent.lowercased()
            if normalizedPath == messagesRoot || lastComponent.hasPrefix("chat.db") {
                return .blocked(
                    category: .mediaOrMailLibrary,
                    reason: "Messages chat database (chat.db) is protected."
                )
            }
        }

        return nil
    }

    private func isInsideMailDownloads(normalizedPath: String, mailRoot: String) -> Bool {
        guard normalizedPath != mailRoot else { return false }
        let suffix = String(normalizedPath.dropFirst(mailRoot.count))
        let relativeComponents = suffix.split(separator: "/").map { $0.lowercased() }
        return relativeComponents.contains("mail downloads")
    }

    private func isPersonalDocumentPath(
        _ normalizedPath: String,
        homeDirectory: String,
        metadata: FileEntryMetadata?
    ) -> Bool {
        guard !homeDirectory.isEmpty && homeDirectory != "/" else { return false }
        let personalRoots = [
            "\(homeDirectory)/Documents",
            "\(homeDirectory)/Desktop",
            "\(homeDirectory)/Pictures",
            "\(homeDirectory)/Movies",
            "\(homeDirectory)/Music"
        ]
        if personalRoots.contains(where: { Self.isSameOrSubpath(normalizedPath, of: $0) }) {
            return true
        }
        if let metadata {
            let lower = normalizedPath.lowercased()
            let isInLibraryOrCache = lower.contains("/library/caches/")
                || lower.contains("/library/logs/")
                || lower.contains("/.trash/")
            if !isInLibraryOrCache {
                switch metadata.fileKindHint {
                case .document, .image, .audio, .video, .code:
                    return true
                default:
                    break
                }
            }
        }
        return false
    }

    private static func leftoverSearchDirectories(homeDirectory: String) -> [(String, String)] {
        var dirs: [(String, String)] = []
        if !homeDirectory.isEmpty && homeDirectory != "/" {
            dirs.append(("\(homeDirectory)/Library/Application Support", "Application Support"))
            dirs.append(("\(homeDirectory)/Library/Caches", "Caches"))
            dirs.append(("\(homeDirectory)/Library/Preferences", "Preferences"))
            dirs.append(("\(homeDirectory)/Library/Logs", "Logs"))
            dirs.append(("\(homeDirectory)/Library/Containers", "Containers"))
            dirs.append(("\(homeDirectory)/Library/Group Containers", "Group Containers"))
            dirs.append(("\(homeDirectory)/Library/Saved Application State", "Saved Application State"))
            dirs.append(("\(homeDirectory)/Library/HTTPStorages", "HTTP Storages"))
            dirs.append(("\(homeDirectory)/Library/WebKit", "WebKit"))
        }
        dirs.append(("/Library/Application Support", "System Application Support"))
        dirs.append(("/Library/Caches", "System Caches"))
        dirs.append(("/Library/Preferences", "System Preferences"))
        dirs.append(("/Library/Logs", "System Logs"))
        return dirs
    }

    private func extractAppIdentity(forAppAt appPath: String, fileSystem: any FileSystemProvider) -> AppIdentity {
        let normalized = Self.normalizePath(appPath)
        let lastComponent = (normalized as NSString).lastPathComponent
        let rawName: String
        if lastComponent.lowercased().hasSuffix(".app") {
            rawName = String(lastComponent.dropLast(4))
        } else {
            rawName = lastComponent
        }

        var bundleID: String?
        var bundleName: String?

        let infoPlistPath = "\(normalized)/Contents/Info.plist"
        if let plistData = try? fileSystem.readBytes(at: infoPlistPath, offset: 0, count: 262_144),
           !plistData.isEmpty,
           let parsed = try? PropertyListSerialization.propertyList(from: plistData, options: [], format: nil) as? [String: Any] {
            bundleID = parsed["CFBundleIdentifier"] as? String
            bundleName = (parsed["CFBundleDisplayName"] as? String) ?? (parsed["CFBundleName"] as? String)
        }

        return AppIdentity(
            appName: rawName,
            bundleName: bundleName,
            bundleIdentifier: bundleID
        )
    }

    static func normalizePath(_ path: String) -> String {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }

        var parts = trimmed.split(separator: "/", omittingEmptySubsequences: true)
        var resolved: [Substring] = []
        for part in parts {
            if part == "." { continue }
            if part == ".." {
                if !resolved.isEmpty { resolved.removeLast() }
                continue
            }
            resolved.append(part)
        }
        parts = resolved
        if trimmed.hasPrefix("/") {
            return "/" + parts.joined(separator: "/")
        }
        return parts.joined(separator: "/")
    }

    static func isSameOrSubpath(_ candidate: String, of root: String) -> Bool {
        if root == "/" {
            return candidate.hasPrefix("/")
        }
        if candidate == root {
            return true
        }
        return candidate.hasPrefix(root + "/")
    }
}

private struct AppIdentity {
    let appName: String
    let bundleName: String?
    let bundleIdentifier: String?

    func matches(entryName: String) -> Bool {
        let lowerEntry = entryName.lowercased()

        if let bundleID = bundleIdentifier?.lowercased(), !bundleID.isEmpty {
            if lowerEntry == bundleID
                || lowerEntry == "\(bundleID).plist"
                || lowerEntry == "\(bundleID).savedstate"
                || lowerEntry.hasPrefix("\(bundleID).")
                || lowerEntry.contains(bundleID) {
                return true
            }
        }

        var candidateNames = [appName]
        if let bundleName, !bundleName.isEmpty, bundleName != appName {
            candidateNames.append(bundleName)
        }

        for name in candidateNames {
            let lowerName = name.lowercased()
            guard lowerName.count >= 3 else { continue }
            let compactName = lowerName.replacingOccurrences(of: " ", with: "")
            let dotStripped = lowerEntry.hasSuffix(".plist") ? String(lowerEntry.dropLast(6)) : lowerEntry

            if dotStripped == lowerName || dotStripped == compactName {
                return true
            }
            if lowerEntry == lowerName || lowerEntry == compactName {
                return true
            }
            if lowerEntry.hasPrefix("\(lowerName).") || lowerEntry.hasPrefix("\(compactName).") {
                return true
            }
            if lowerEntry.hasSuffix(".\(lowerName)") || lowerEntry.hasSuffix(".\(compactName)") {
                return true
            }
        }
        return false
    }
}
