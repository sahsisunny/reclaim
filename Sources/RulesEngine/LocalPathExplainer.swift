import Foundation
import PlatformAbstraction
import ScannerCore

/// Origin of a plain-language filesystem path explanation.
public enum ExplanationSource: String, Sendable, Codable, Hashable {
    case onDeviceAI
    case ruleCatalog
    case localKnowledgeBase
}

/// Plain-language explanation and safety guidance for a scanned file or directory (`CR-8`).
public struct PathExplanation: Sendable, Hashable, Codable {
    public let title: String
    public let summary: String
    public let safetyNote: String
    public let ownerHint: String?
    public let source: ExplanationSource

    public init(
        title: String,
        summary: String,
        safetyNote: String,
        ownerHint: String? = nil,
        source: ExplanationSource
    ) {
        self.title = title
        self.summary = summary
        self.safetyNote = safetyNote
        self.ownerHint = ownerHint
        self.source = source
    }
}

/// Generates plain-language explanations for unfamiliar paths by combining `CleanupRule` metadata,
/// optional on-device AI (`OnDeviceAIExplainerProvider`), and a built-in macOS/Unix knowledge base (`CR-8`).
public struct LocalPathExplainer: Sendable {
    public init() {}

    /// Explains `path` in plain language without ever sending path strings off-device.
    public func explain(
        path: String,
        itemName: String,
        allocatedSizeBytes: UInt64,
        isDirectory: Bool,
        matchedRule: CleanupRule?,
        ownerApp: String?,
        aiProvider: (any OnDeviceAIExplainerProvider)?
    ) async -> PathExplanation {
        let normalizedPath = ScanTree.normalizePath(path)
        let resolvedName = itemName.isEmpty
            ? URL(fileURLWithPath: normalizedPath).lastPathComponent
            : itemName
        let kbEntry = Self.lookupKnowledgeBase(
            normalizedPath: normalizedPath,
            itemName: resolvedName,
            isDirectory: isDirectory
        )

        if let aiProvider, aiProvider.isAvailable {
            if let rawAI = await aiProvider.explainPath(
                normalizedPath,
                itemName: resolvedName,
                allocatedSizeBytes: allocatedSizeBytes,
                isDirectory: isDirectory
            ) {
                let trimmedAI = rawAI.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmedAI.isEmpty {
                    let title = matchedRule?.title ?? kbEntry?.title ?? resolvedName
                    let safetyNote = matchedRule?.regenerationInfo
                        ?? kbEntry?.safetyNote
                        ?? Self.defaultSafetyNote(isDirectory: isDirectory)
                    let resolvedOwner = Self.nonEmpty(ownerApp)
                        ?? Self.nonEmpty(matchedRule?.ownerAppHint)
                        ?? kbEntry?.ownerHint
                    return PathExplanation(
                        title: title,
                        summary: trimmedAI,
                        safetyNote: safetyNote,
                        ownerHint: resolvedOwner,
                        source: .onDeviceAI
                    )
                }
            }
        }

        if let rule = matchedRule {
            let resolvedOwner = Self.nonEmpty(ownerApp)
                ?? Self.nonEmpty(rule.ownerAppHint)
                ?? kbEntry?.ownerHint
            return PathExplanation(
                title: rule.title,
                summary: rule.explanation,
                safetyNote: rule.regenerationInfo,
                ownerHint: resolvedOwner,
                source: .ruleCatalog
            )
        }

        if let kbEntry {
            return PathExplanation(
                title: kbEntry.title,
                summary: kbEntry.summary,
                safetyNote: kbEntry.safetyNote,
                ownerHint: Self.nonEmpty(ownerApp) ?? kbEntry.ownerHint,
                source: .localKnowledgeBase
            )
        }

        let formattedSize = Self.formatByteCount(allocatedSizeBytes)
        let kindLabel = isDirectory ? "folder" : "file"
        let ownerClause = Self.nonEmpty(ownerApp).map { " associated with \($0)" } ?? ""
        return PathExplanation(
            title: resolvedName.isEmpty ? normalizedPath : resolvedName,
            summary: "A \(formattedSize) \(kindLabel)\(ownerClause) located at \(normalizedPath).",
            safetyNote: Self.defaultSafetyNote(isDirectory: isDirectory),
            ownerHint: Self.nonEmpty(ownerApp),
            source: .localKnowledgeBase
        )
    }

    // MARK: - Built-In macOS & Unix Knowledge Base

    private struct KnowledgeEntry {
        let title: String
        let summary: String
        let safetyNote: String
        let ownerHint: String?
    }

    private static func lookupKnowledgeBase(
        normalizedPath: String,
        itemName: String,
        isDirectory: Bool
    ) -> KnowledgeEntry? {
        let lowerPath = normalizedPath.lowercased()
        let lowerName = itemName.lowercased()
        let ext = Self.fileExtension(of: lowerName)
        let isSystemLibrary = lowerPath == "/library" || lowerPath.hasPrefix("/library/")

        // 1. SIP-protected and core OS locations
        if lowerPath == "/system" || lowerPath.hasPrefix("/system/") {
            return KnowledgeEntry(
                title: "macOS System Files",
                summary: "Core operating system binaries, frameworks, and sealed system volume resources managed by macOS.",
                safetyNote: "Protected by System Integrity Protection (SIP). Never modify or delete items under /System.",
                ownerHint: "macOS"
            )
        }

        if lowerPath == "/usr" || lowerPath.hasPrefix("/usr/")
            || lowerPath == "/bin" || lowerPath.hasPrefix("/bin/")
            || lowerPath == "/sbin" || lowerPath.hasPrefix("/sbin/")
            || lowerPath == "/etc" || lowerPath.hasPrefix("/etc/")
            || lowerPath.hasPrefix("/private/var/vm") {
            return KnowledgeEntry(
                title: "Unix & System Runtime Data",
                summary: "Essential Unix executables, system configuration, or macOS virtual memory swap/sleep files.",
                safetyNote: "Managed automatically by macOS and protected from cleanup to keep the system bootable.",
                ownerHint: "macOS"
            )
        }

        if isSystemLibrary {
            return KnowledgeEntry(
                title: "System-Wide Library (/Library)",
                summary: "Shared macOS frameworks, daemons, fonts, printer drivers, and system configuration used across all user accounts.",
                safetyNote: "Protected system area. Removing files in /Library can break installed apps or system services.",
                ownerHint: "macOS"
            )
        }

        let isApplicationBundle = isDirectory
            && lowerName.hasSuffix(".app")
            && !lowerPath.contains("/library/")
        if lowerPath == "/applications" || lowerPath.hasPrefix("/applications/") || isApplicationBundle {
            let isAppBundle = lowerName.hasSuffix(".app")
            return KnowledgeEntry(
                title: lowerPath == "/applications"
                    ? "Applications Folder"
                    : (isAppBundle ? "macOS Application Bundle" : "Application Resources"),
                summary: lowerPath == "/applications"
                    ? "Primary folder containing installed macOS applications."
                    : "Self-contained macOS application bundle or resource inside /Applications.",
                safetyNote: "Uninstall unused apps cleanly by reviewing their associated Application Support and Caches folders as well.",
                ownerHint: isAppBundle ? String(itemName.dropLast(4)) : "Finder"
            )
        }

        // 2. Developer build artifacts & environments
        if lowerName == "deriveddata" || lowerPath.contains("/library/developer/xcode/deriveddata") {
            return KnowledgeEntry(
                title: "Xcode DerivedData",
                summary: "Intermediate compiler build products, Swift module caches, and source indexes created by Xcode.",
                safetyNote: "Safe to remove. Xcode automatically regenerates DerivedData the next time you build a project.",
                ownerHint: "Xcode"
            )
        }

        if lowerName == "coresimulator" || lowerPath.contains("/library/developer/coresimulator") {
            return KnowledgeEntry(
                title: "Xcode CoreSimulator Devices & Runtimes",
                summary: "Virtual iOS, iPadOS, watchOS, and visionOS simulator disk images, OS runtimes, and device data.",
                safetyNote: "Use 'xcrun simctl delete unavailable' to prune obsolete simulators safely without breaking active Xcode runtimes.",
                ownerHint: "Xcode"
            )
        }

        if lowerName == "node_modules" && isDirectory {
            return KnowledgeEntry(
                title: "Node.js Dependencies (node_modules)",
                summary: "Downloaded JavaScript and TypeScript packages installed locally for a Node.js project.",
                safetyNote: "Safe to remove for inactive projects. Restore anytime by running 'npm install', 'yarn', or 'pnpm install'.",
                ownerHint: "Node.js / npm"
            )
        }

        if lowerName == ".git" && isDirectory {
            return KnowledgeEntry(
                title: "Git Repository History (.git)",
                summary: "Complete commit history, branches, tags, and object database for a Git repository.",
                safetyNote: "Caution: deleting .git permanently erases local commit history, stashes, and unpushed branches.",
                ownerHint: "Git"
            )
        }

        if (lowerName == ".venv" || lowerName == "venv") && isDirectory {
            return KnowledgeEntry(
                title: "Python Virtual Environment",
                summary: "Isolated Python interpreter links and site-packages installed for a specific project.",
                safetyNote: "Safe to remove if you have requirements.txt or pyproject.toml; recreate via 'python3 -m venv .venv'.",
                ownerHint: "Python"
            )
        }

        if lowerName == "__pycache__" && isDirectory {
            return KnowledgeEntry(
                title: "Python Bytecode Cache (__pycache__)",
                summary: "Compiled .pyc bytecode files generated by Python to speed up module imports.",
                safetyNote: "Safe to remove. Python regenerates these files automatically when scripts run.",
                ownerHint: "Python"
            )
        }

        // 3. Apple Personal Libraries & Backups (more specific before general Library folders)
        if lowerPath.contains("/library/application support/mobilesync") || lowerName == "mobilesync" {
            return KnowledgeEntry(
                title: "iOS & iPadOS Device Backups (MobileSync)",
                summary: "Local encrypted or unencrypted backups of iPhones and iPads created by Finder or Apple Devices.",
                safetyNote: "Review carefully before deleting — local backups are not regenerated automatically unless backed up again or stored in iCloud.",
                ownerHint: "Finder"
            )
        }

        if lowerPath.contains("/library/mail") || lowerPath.contains("/mail downloads") {
            let isMailDownloads = lowerPath.contains("mail downloads")
            return KnowledgeEntry(
                title: isMailDownloads ? "Apple Mail Cached Attachments" : "Apple Mail Database",
                summary: isMailDownloads
                    ? "Temporary copies of email attachments opened or previewed in Apple Mail."
                    : "Local mailboxes, messages, and attachments managed by Apple Mail.",
                safetyNote: isMailDownloads
                    ? "Usually safe to remove if messages remain on your IMAP/Exchange mail server."
                    : "Protected database. Manage or archive mailboxes inside Apple Mail rather than deleting files directly.",
                ownerHint: "Mail"
            )
        }

        if lowerPath.contains("/library/messages") {
            return KnowledgeEntry(
                title: "Messages Chat Database & Attachments",
                summary: "Local iMessage/SMS history (chat.db) and received photos, videos, and files.",
                safetyNote: "Protected personal data. Manage large attachments inside System Settings > General > Storage > Messages.",
                ownerHint: "Messages"
            )
        }

        if lowerPath.contains(".photoslibrary") || lowerPath.contains(".musiclibrary") {
            return KnowledgeEntry(
                title: "Apple Media Library Package",
                summary: "Managed database and original media assets stored inside an Apple Photos or Music library.",
                safetyNote: "Protected library. Open Photos or Music to manage storage safely rather than altering internal package files.",
                ownerHint: lowerPath.contains(".photoslibrary") ? "Photos" : "Music"
            )
        }

        // 4. Sandboxed App Containers, Group Containers, Saved State, Caches, Logs, Trash
        if lowerPath.contains("/library/group containers") || lowerName == "group containers" {
            return KnowledgeEntry(
                title: "App Group Containers",
                summary: "Shared sandbox storage used by suites of apps, extensions, and widgets from the same developer.",
                safetyNote: "May contain shared user databases, login tokens, or settings across multiple apps. Verify before removing.",
                ownerHint: inferBundleOwner(fromPath: normalizedPath)
            )
        }

        if lowerPath.contains("/library/containers") || lowerName == "containers" {
            if lowerPath.contains("com.docker.docker") {
                return KnowledgeEntry(
                    title: "Docker Desktop Sandbox & VM Data",
                    summary: "Docker Desktop's virtual disk image, container layers, images, and persistent volumes.",
                    safetyNote: "Use 'docker system prune' or Docker Desktop settings to reclaim space without corrupting the VM disk.",
                    ownerHint: "Docker"
                )
            }
            return KnowledgeEntry(
                title: "Sandboxed App Container",
                summary: "Isolated sandbox directory holding a macOS app's data, preferences, and internal caches.",
                safetyNote: "Deleting an active app's container resets its local state and settings; only remove leftovers of uninstalled apps.",
                ownerHint: inferBundleOwner(fromPath: normalizedPath)
            )
        }

        if lowerPath.contains("/library/saved application state")
            || lowerName == "saved application state"
            || lowerName.hasSuffix(".savedstate") {
            return KnowledgeEntry(
                title: "Saved Application Window State",
                summary: "Snapshots of open windows, scroll positions, and UI state used by macOS Resume when relaunching apps.",
                safetyNote: "Safe to remove when the owning app is closed; macOS recreates window state on next launch.",
                ownerHint: inferBundleOwner(fromPath: normalizedPath) ?? "macOS"
            )
        }

        if lowerPath.contains("/library/caches/homebrew") || lowerName == "homebrew" {
            return KnowledgeEntry(
                title: "Homebrew Package Cache",
                summary: "Cached formula bottle archives and cask downloads stored by Homebrew.",
                safetyNote: "Run 'brew cleanup' to safely prune outdated downloads while keeping installed packages intact.",
                ownerHint: "Homebrew"
            )
        }

        if lowerPath.contains("/library/caches") || lowerName == "caches" || lowerName == ".cache" || ext == "cache" {
            return KnowledgeEntry(
                title: "Application Cache",
                summary: "Temporary cached data (images, network responses, compiled shaders) stored to make apps launch and respond faster.",
                safetyNote: "Safe to remove when the owning app is not actively writing to it; apps rebuild caches automatically.",
                ownerHint: inferBundleOwner(fromPath: normalizedPath)
            )
        }

        if lowerPath.contains("/library/logs")
            || lowerPath.hasPrefix("/var/log")
            || lowerName == "logs"
            || ext == "log" || ext == "crash" || ext == "ips" {
            return KnowledgeEntry(
                title: "Diagnostic & Application Logs",
                summary: "Text logs and crash reports recorded by apps or macOS for troubleshooting.",
                safetyNote: "Old logs are safe to remove unless you are actively diagnosing a recent crash or bug.",
                ownerHint: inferBundleOwner(fromPath: normalizedPath)
            )
        }

        if lowerPath.contains("/.trash") || lowerName == ".trash" {
            return KnowledgeEntry(
                title: "User Trash (~/.Trash)",
                summary: "Files and folders you previously moved to Trash that continue occupying disk space until emptied.",
                safetyNote: "Emptying Trash permanently deletes these items and cannot be undone.",
                ownerHint: "Finder"
            )
        }

        // 5. Downloads & Installer Files (check .dmg/.pkg before generic ~/Downloads)
        if !isDirectory, let ext, ["dmg", "pkg", "mpkg", "iso"].contains(ext) {
            return KnowledgeEntry(
                title: "Disk Image or Installer Package (.\(ext))",
                summary: "Downloaded software installer or disk image used to install an application or operating system.",
                safetyNote: "Once the application is installed in /Applications, the installer file can usually be moved to Trash and re-downloaded later.",
                ownerHint: "Installer"
            )
        }

        if lowerPath.hasSuffix("/downloads") || lowerPath.contains("/downloads/") {
            return KnowledgeEntry(
                title: "Downloads Folder Item",
                summary: "File or folder downloaded from a web browser, AirDrop, or messaging app.",
                safetyNote: "Review before removing — ~/Downloads often holds personal documents alongside temporary installers and archives.",
                ownerHint: "Finder"
            )
        }

        if lowerPath.contains("/library/application support") {
            return KnowledgeEntry(
                title: "Application Support Data",
                summary: "Persistent plugins, databases, models, or configuration files stored by an application.",
                safetyNote: "Only remove if the owning application is uninstalled or you no longer need its local data.",
                ownerHint: inferBundleOwner(fromPath: normalizedPath)
            )
        }

        if lowerPath.contains("/library/preferences") {
            return KnowledgeEntry(
                title: "Application Preferences (.plist)",
                summary: "Property list file storing user settings and preferences for an application or macOS service.",
                safetyNote: "Removing a preferences file resets the app's settings to defaults.",
                ownerHint: inferBundleOwner(fromPath: normalizedPath)
            )
        }

        return nil
    }

    private static func inferBundleOwner(fromPath path: String) -> String? {
        let components = path.split(separator: "/").map(String.init)
        for component in components.reversed() {
            var candidate = component
            for suffix in [".plist", ".savedState"] where candidate.hasSuffix(suffix) {
                candidate = String(candidate.dropLast(suffix.count))
            }
            if candidate.hasPrefix("group.") {
                candidate = String(candidate.dropFirst("group.".count))
            }
            let parts = candidate.split(separator: ".")
            if parts.count >= 3 && !candidate.contains(" ") {
                if candidate.lowercased().hasPrefix("com.apple.") {
                    return "Apple (\(parts.last.map(String.init) ?? "macOS"))"
                }
                return parts.last.map(String.init)
            }
        }
        return nil
    }

    private static func fileExtension(of name: String) -> String? {
        guard let dot = name.lastIndex(of: "."), dot != name.startIndex else { return nil }
        let ext = String(name[name.index(after: dot)...])
        return ext.isEmpty ? nil : ext
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }

    private static func defaultSafetyNote(isDirectory: Bool) -> String {
        let noun = isDirectory ? "folder" : "file"
        return "Inspect this \(noun)'s contents and owning app before deleting, or move it to Trash first so you can undo if needed."
    }

    /// Formats a byte count in human-readable form for fallback explanations.
    public static func formatByteCount(_ bytes: UInt64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowedUnits = [.useBytes, .useKB, .useMB, .useGB, .useTB]
        return formatter.string(fromByteCount: Int64(min(bytes, UInt64(Int64.max))))
    }
}
