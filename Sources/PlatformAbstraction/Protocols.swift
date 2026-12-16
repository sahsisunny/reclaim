import Foundation

/// Abstracts low-level filesystem traversal, metadata queries, and file operations.
/// Implementations live in Platform-macOS (and later Platform-Linux).
public protocol FileSystemProvider: Sendable {
    var homeDirectoryPath: String { get }

    /// Lists direct children of `path` with bulk metadata.
    /// If `skipOtherMounts` is true, entries residing on a different device than `rootDeviceID`
    /// may be skipped or flagged appropriately (handled by scanner/provider).
    func listDirectory(at path: String) throws -> DirectoryListing

    /// Stats a single path (non-following symlinks where possible).
    func statItem(at path: String) throws -> FileEntryMetadata

    /// Returns true if traversing `path` from `rootPath` would double-count an APFS firmlink
    /// (for example `/System/Volumes/Data` when scanning `/`).
    func isFirmlinkedDuplicate(path: String, rootPath: String) -> Bool

    /// Best-effort check whether a file is currently open by another process.
    func isFileInUse(at path: String) -> Bool

    /// Attempts to resolve an owning application name or bundle ID for a path.
    func ownerAppName(for path: String) -> String?

    /// Checks whether an app with the given bundle ID or display name appears installed.
    func isAppInstalled(bundleIdentifier: String?, appName: String?) -> Bool

    /// Reads up to `count` bytes starting at `offset` (used for duplicate hashing).
    func readBytes(at path: String, offset: UInt64, count: Int) throws -> Data

    /// Moves a file or directory to another location (e.g. external drive).
    func moveItem(from sourcePath: String, to destinationPath: String) throws

    /// Compresses a file or directory to a `.zip` or `.tar.gz` archive at `archivePath`.
    func compressItem(at sourcePath: String, to archivePath: String) throws

    /// Checks if a path currently exists on disk.
    func exists(at path: String) -> Bool
}

/// Abstracts Trash / Undo / Permanent Delete operations.
public protocol TrashProvider: Sendable {
    func moveToTrash(at path: String, allocatedSize: UInt64) throws -> TrashReceipt
    func restore(receipt: TrashReceipt) throws
    func deletePermanently(at path: String) throws
}

/// Abstracts mounted volume capacity, purgeable space, and Time Machine snapshot metadata.
public protocol VolumeInfoProvider: Sendable {
    func listVolumes() throws -> [VolumeInfo]
    func volumeInfo(for path: String) throws -> VolumeInfo?
    func listLocalSnapshots(for mountPath: String) async throws -> [LocalSnapshotInfo]
    func timeMachineStatus() async -> TimeMachineStatus
}

/// Abstracts OS permissions (Full Disk Access) and desktop integration actions.
public protocol PermissionsProvider: Sendable {
    func fullDiskAccessStatus() -> FDAStatus
    func openFullDiskAccessSettings()
    func revealInFileBrowser(path: String)
    func openItem(path: String)
    func openInTerminal(path: String)
}

/// Abstracts live file system event watching (`FSEvents` on macOS, `inotify` on Linux).
public protocol FileSystemWatcherProvider: Sendable {
    func watchChanges(at rootPath: String) -> AsyncStream<FileChangeEvent>
}

/// Abstracts Ed25519 signature verification for signed rule packs.
public protocol SignatureProvider: Sendable {
    func verifyEd25519(signatureBase64: String, publicKeyBase64: String, message: Data) -> Bool
}

/// Abstracts perceptual 64-bit difference hashing (dHash) for similar-photo detection.
public protocol PerceptualImageHashProvider: Sendable {
    func computeDHash64(at path: String) -> UInt64?
}

/// Abstracts the optional opt-in privileged helper (`SMAppService` + XPC) for protected deletes and snapshots.
public protocol PrivilegedHelperProvider: Sendable {
    func helperStatus() async -> PrivilegedHelperStatus
    func registerHelper() async throws
    func unregisterHelper() async throws
    func deleteProtectedItem(at path: String) async throws
    func deleteLocalSnapshot(named name: String, onMountPath mountPath: String) async throws
}

/// Abstracts optional on-device AI explanation of unfamiliar filesystem paths (never sends paths off-device).
public protocol OnDeviceAIExplainerProvider: Sendable {
    var isAvailable: Bool { get }
    func explainPath(
        _ path: String,
        itemName: String,
        allocatedSizeBytes: UInt64,
        isDirectory: Bool
    ) async -> String?
}
