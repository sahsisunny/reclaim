import Foundation

/// High-level file category used for visualization coloring, filtering, and smart categories.
public enum FileKind: UInt8, Codable, Sendable, CaseIterable {
    case folder = 0
    case app = 1
    case archive = 2
    case audio = 3
    case video = 4
    case image = 5
    case document = 6
    case code = 7
    case developer = 8
    case cache = 9
    case log = 10
    case diskImage = 11
    case backup = 12
    case system = 13
    case other = 14

    public var displayName: String {
        switch self {
        case .folder: "Folder"
        case .app: "Application"
        case .archive: "Archive"
        case .audio: "Audio"
        case .video: "Video"
        case .image: "Image"
        case .document: "Document"
        case .code: "Source Code"
        case .developer: "Developer"
        case .cache: "Cache"
        case .log: "Log"
        case .diskImage: "Disk Image"
        case .backup: "Backup"
        case .system: "System"
        case .other: "Other"
        }
    }

    /// Infer file kind from filename and directory/package flags in pure Swift.
    public static func infer(name: String, isDirectory: Bool, isPackage: Bool) -> FileKind {
        let lower = name.lowercased()
        if isPackage {
            if lower.hasSuffix(".app") { return .app }
            if lower.hasSuffix(".photoslibrary") || lower.hasSuffix(".musiclibrary") { return .backup }
            if lower.hasSuffix(".xcodeproj") || lower.hasSuffix(".xcworkspace") || lower.hasSuffix(".playground") {
                return .developer
            }
            return .folder
        }
        if isDirectory {
            if lower == "node_modules" || lower == "deriveddata" || lower == ".venv" || lower == "venv" || lower == "__pycache__" || lower == ".gradle" || lower == "coresimulator" {
                return .developer
            }
            if lower == "caches" { return .cache }
            if lower == "logs" { return .log }
            return .folder
        }

        guard let dotIndex = lower.lastIndex(of: ".") else {
            return .other
        }
        let ext = String(lower[lower.index(after: dotIndex)...])
        switch ext {
        case "app": return .app
        case "zip", "tar", "gz", "tgz", "bz2", "xz", "7z", "rar", "zst": return .archive
        case "dmg", "iso", "pkg", "mpkg", "sparseimage", "sparsebundle": return .diskImage
        case "mp3", "m4a", "aac", "wav", "flac", "aiff", "ogg": return .audio
        case "mp4", "mov", "mkv", "avi", "webm", "m4v", "prores": return .video
        case "jpg", "jpeg", "png", "heic", "heif", "webp", "gif", "tiff", "raw", "cr2", "nef", "arw", "dng", "svg", "psd": return .image
        case "pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "pages", "numbers", "key", "txt", "rtf", "md", "csv": return .document
        case "swift", "py", "js", "ts", "tsx", "jsx", "rs", "go", "c", "cpp", "h", "hpp", "m", "mm", "java", "kt", "rb", "php", "sh", "zsh", "json", "yaml", "yml", "toml", "xml", "html", "css": return .code
        case "o", "a", "dylib", "framework", "ipa", "xcarchive", "dSYM", "simruntime", "vmdk", "qcow2": return .developer
        case "log", "crash", "ips", "diag": return .log
        case "cache", "db-wal", "db-shm": return .cache
        case "bak", "backup", "ipsw": return .backup
        default: return .other
        }
    }
}

/// Low-level file metadata returned by a FileSystemProvider for a single directory entry.
public struct FileEntryMetadata: Sendable, Hashable {
    public let name: String
    public let path: String
    public let allocatedSize: UInt64
    public let logicalSize: UInt64
    public let deviceID: UInt64
    public let inode: UInt64
    public let linkCount: UInt32
    public let isDirectory: Bool
    public let isSymlink: Bool
    public let isPackage: Bool
    public let isHidden: Bool
    public let isCloudPlaceholder: Bool
    public let isCloneOrSparse: Bool
    public let modificationDate: TimeInterval
    public let lastAccessDate: TimeInterval
    public let fileKindHint: FileKind

    public init(
        name: String,
        path: String,
        allocatedSize: UInt64,
        logicalSize: UInt64,
        deviceID: UInt64 = 0,
        inode: UInt64 = 0,
        linkCount: UInt32 = 1,
        isDirectory: Bool,
        isSymlink: Bool = false,
        isPackage: Bool = false,
        isHidden: Bool = false,
        isCloudPlaceholder: Bool = false,
        isCloneOrSparse: Bool = false,
        modificationDate: TimeInterval = 0,
        lastAccessDate: TimeInterval = 0,
        fileKindHint: FileKind? = nil
    ) {
        self.name = name
        self.path = path
        self.allocatedSize = allocatedSize
        self.logicalSize = logicalSize
        self.deviceID = deviceID
        self.inode = inode
        self.linkCount = linkCount
        self.isDirectory = isDirectory
        self.isSymlink = isSymlink
        self.isPackage = isPackage
        self.isHidden = isHidden
        self.isCloudPlaceholder = isCloudPlaceholder
        self.isCloneOrSparse = isCloneOrSparse
        self.modificationDate = modificationDate
        self.lastAccessDate = lastAccessDate
        self.fileKindHint = fileKindHint ?? FileKind.infer(name: name, isDirectory: isDirectory, isPackage: isPackage)
    }
}

/// Represents a path that could not be read during scanning (e.g. missing Full Disk Access or SIP).
public struct UnreadableArea: Sendable, Codable, Hashable, Identifiable {
    public var id: String { path }
    public let path: String
    public let reason: String

    public init(path: String, reason: String) {
        self.path = path
        self.reason = reason
    }
}

/// Result of enumerating a single directory.
public struct DirectoryListing: Sendable {
    public let entries: [FileEntryMetadata]
    public let unreadableReason: String?

    public init(entries: [FileEntryMetadata], unreadableReason: String? = nil) {
        self.entries = entries
        self.unreadableReason = unreadableReason
    }
}

/// Receipt emitted when moving an item to Trash, enabling Undo restoration.
public struct TrashReceipt: Sendable, Codable, Hashable, Identifiable {
    public let id: UUID
    public let originalPath: String
    public let trashedPath: String
    public let trashedAt: Date
    public let allocatedSize: UInt64

    public init(
        id: UUID = UUID(),
        originalPath: String,
        trashedPath: String,
        trashedAt: Date = Date(),
        allocatedSize: UInt64
    ) {
        self.id = id
        self.originalPath = originalPath
        self.trashedPath = trashedPath
        self.trashedAt = trashedAt
        self.allocatedSize = allocatedSize
    }
}

/// Information about a mounted disk volume.
public struct VolumeInfo: Sendable, Codable, Hashable, Identifiable {
    public var id: String { mountPath }
    public let name: String
    public let mountPath: String
    public let totalBytes: UInt64
    public let availableBytes: UInt64
    public let importantAvailableBytes: UInt64
    public let purgeableBytes: UInt64
    public let fileSystemType: String
    public let isInternal: Bool
    public let isReadOnly: Bool
    public let isStartupVolume: Bool

    public var usedBytes: UInt64 {
        totalBytes > availableBytes ? totalBytes - availableBytes : 0
    }

    public init(
        name: String,
        mountPath: String,
        totalBytes: UInt64,
        availableBytes: UInt64,
        importantAvailableBytes: UInt64? = nil,
        purgeableBytes: UInt64? = nil,
        fileSystemType: String = "APFS",
        isInternal: Bool = true,
        isReadOnly: Bool = false,
        isStartupVolume: Bool = false
    ) {
        self.name = name
        self.mountPath = mountPath
        self.totalBytes = totalBytes
        self.availableBytes = availableBytes
        let important = importantAvailableBytes ?? availableBytes
        self.importantAvailableBytes = important
        if let explicitPurgeable = purgeableBytes {
            self.purgeableBytes = explicitPurgeable
        } else {
            self.purgeableBytes = important > availableBytes ? important - availableBytes : 0
        }
        self.fileSystemType = fileSystemType
        self.isInternal = isInternal
        self.isReadOnly = isReadOnly
        self.isStartupVolume = isStartupVolume
    }
}

/// Represents a local APFS Time Machine snapshot.
public struct LocalSnapshotInfo: Sendable, Codable, Hashable, Identifiable {
    public var id: String { name }
    public let name: String
    public let date: Date?
    public let mountPath: String

    public init(name: String, date: Date? = nil, mountPath: String = "/") {
        self.name = name
        self.date = date
        self.mountPath = mountPath
    }
}

/// Time Machine backup status used to warn before first permanent deletion.
public struct TimeMachineStatus: Sendable, Codable, Hashable {
    public let isConfigured: Bool
    public let lastBackupDate: Date?
    public let daysSinceLastBackup: Int?

    public var hasRecentBackup: Bool {
        guard isConfigured, let days = daysSinceLastBackup else { return false }
        return days <= 14
    }

    public init(isConfigured: Bool, lastBackupDate: Date? = nil, daysSinceLastBackup: Int? = nil) {
        self.isConfigured = isConfigured
        self.lastBackupDate = lastBackupDate
        self.daysSinceLastBackup = daysSinceLastBackup
    }
}

/// Full Disk Access status.
public enum FDAStatus: String, Sendable, Codable {
    case granted
    case denied
    case unknown
}

/// File system change batch emitted by a directory watcher (FSEvents / inotify).
public struct FileChangeEvent: Sendable, Hashable {
    public let paths: [String]
    public let timestamp: Date

    public init(paths: [String], timestamp: Date = Date()) {
        self.paths = paths
        self.timestamp = timestamp
    }
}

/// Registration status of the optional privileged administrator helper (`SMAppService`).
public enum PrivilegedHelperStatus: String, Sendable, Codable {
    case notInstalled
    case requiresApproval
    case enabled
    case unavailable

    public var displayName: String {
        switch self {
        case .notInstalled: "Not Installed"
        case .requiresApproval: "Approval Required in System Settings"
        case .enabled: "Enabled"
        case .unavailable: "Unavailable (App Bundle Required)"
        }
    }
}

/// Platform errors.
public enum PlatformError: Error, LocalizedError, Sendable {
    case permissionDenied(path: String)
    case itemNotFound(path: String)
    case readOnlyVolume(path: String)
    case operationFailed(message: String)
    case unsupportedOnPlatform(feature: String)

    public var errorDescription: String? {
        switch self {
        case .permissionDenied(let path):
            "Permission denied accessing \(path)"
        case .itemNotFound(let path):
            "Item not found at \(path)"
        case .readOnlyVolume(let path):
            "Volume is read-only for \(path)"
        case .operationFailed(let message):
            message
        case .unsupportedOnPlatform(let feature):
            "\(feature) is not supported on this platform"
        }
    }
}
