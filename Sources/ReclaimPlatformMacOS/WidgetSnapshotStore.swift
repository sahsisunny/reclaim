import Foundation
import PlatformAbstraction

/// Storage summary snapshot shared between `ReclaimApp` and `ReclaimWidget` (`WidgetKit`).
public struct WidgetStorageSnapshot: Sendable, Codable, Hashable {
    public let volumeName: String
    public let mountPath: String
    public let totalBytes: UInt64
    public let usedBytes: UInt64
    public let availableBytes: UInt64
    public let purgeableBytes: UInt64
    public let safeReclaimableBytes: UInt64
    public let updatedAt: Date

    public init(
        volumeName: String,
        mountPath: String,
        totalBytes: UInt64,
        usedBytes: UInt64,
        availableBytes: UInt64,
        purgeableBytes: UInt64,
        safeReclaimableBytes: UInt64,
        updatedAt: Date = Date()
    ) {
        self.volumeName = volumeName
        self.mountPath = mountPath
        self.totalBytes = totalBytes
        self.usedBytes = usedBytes
        self.availableBytes = availableBytes
        self.purgeableBytes = purgeableBytes
        self.safeReclaimableBytes = safeReclaimableBytes
        self.updatedAt = updatedAt
    }

    public init(volume: VolumeInfo, safeReclaimableBytes: UInt64 = 0, updatedAt: Date = Date()) {
        self.volumeName = volume.name
        self.mountPath = volume.mountPath
        self.totalBytes = volume.totalBytes
        self.usedBytes = volume.usedBytes
        self.availableBytes = volume.availableBytes
        self.purgeableBytes = volume.purgeableBytes
        self.safeReclaimableBytes = safeReclaimableBytes
        self.updatedAt = updatedAt
    }

    public var usedFraction: Double {
        guard totalBytes > 0 else { return 0 }
        return min(1.0, Double(usedBytes) / Double(totalBytes))
    }

    public static let placeholder = WidgetStorageSnapshot(
        volumeName: "Macintosh HD",
        mountPath: "/",
        totalBytes: 500_000_000_000,
        usedBytes: 340_000_000_000,
        availableBytes: 160_000_000_000,
        purgeableBytes: 24_000_000_000,
        safeReclaimableBytes: 12_500_000_000,
        updatedAt: Date()
    )
}

/// Reads and writes `WidgetStorageSnapshot` JSON at `~/Library/Application Support/Reclaim/widget-snapshot.json`
/// (and an optional App Group container when available).
public struct WidgetSnapshotStore: Sendable {
    public static let defaultAppGroupIdentifier = "group.com.sunnysahsi.reclaim"
    public static let fileName = "widget-snapshot.json"

    public let storageURL: URL
    public let appGroupIdentifier: String?

    public init(
        storageURL: URL = WidgetSnapshotStore.defaultStorageURL(),
        appGroupIdentifier: String? = WidgetSnapshotStore.defaultAppGroupIdentifier
    ) {
        self.storageURL = storageURL
        self.appGroupIdentifier = appGroupIdentifier
    }

    public static func defaultStorageURL(fileManager: FileManager = .default) -> URL {
        let baseDir = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return baseDir
            .appendingPathComponent("Reclaim", isDirectory: true)
            .appendingPathComponent(fileName, isDirectory: false)
    }

    /// Returns the App Group snapshot file URL if an App Group container is accessible for this process.
    public func appGroupStorageURL(fileManager: FileManager = .default) -> URL? {
        guard let appGroupIdentifier, !appGroupIdentifier.isEmpty else { return nil }
        guard let container = fileManager.containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier) else {
            return nil
        }
        return container
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Application Support", isDirectory: true)
            .appendingPathComponent("Reclaim", isDirectory: true)
            .appendingPathComponent(Self.fileName, isDirectory: false)
    }

    /// Persists `snapshot` atomically to Application Support and, if present, the App Group container.
    public func save(_ snapshot: WidgetStorageSnapshot) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(snapshot)

        try writeAtomically(data, to: storageURL)

        if let groupURL = appGroupStorageURL() {
            try? writeAtomically(data, to: groupURL)
        }
    }

    /// Loads the newest available `WidgetStorageSnapshot` from Application Support or the App Group container.
    public func load() -> WidgetStorageSnapshot? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        var candidates: [WidgetStorageSnapshot] = []
        if let appSupportSnap = readSnapshot(from: storageURL, decoder: decoder) {
            candidates.append(appSupportSnap)
        }
        if let groupURL = appGroupStorageURL(),
           let groupSnap = readSnapshot(from: groupURL, decoder: decoder) {
            candidates.append(groupSnap)
        }

        return candidates.max(by: { $0.updatedAt < $1.updatedAt })
    }

    /// Reads the live startup volume and persists an updated snapshot while preserving or updating `safeReclaimableBytes`.
    @discardableResult
    public func refreshFromVolumeProvider(
        _ volumeProvider: any VolumeInfoProvider = MacOSVolumeInfoProvider(),
        safeReclaimableBytes: UInt64? = nil
    ) -> WidgetStorageSnapshot? {
        let existing = load()
        guard let volumes = try? volumeProvider.listVolumes(),
              let startup = volumes.first(where: { $0.isStartupVolume })
                ?? volumes.first(where: { $0.mountPath == "/" })
                ?? volumes.first else {
            return existing
        }

        let resolvedSafeBytes = safeReclaimableBytes ?? existing?.safeReclaimableBytes ?? 0
        let snapshot = WidgetStorageSnapshot(
            volume: startup,
            safeReclaimableBytes: resolvedSafeBytes,
            updatedAt: Date()
        )
        try? save(snapshot)
        return snapshot
    }

    private func readSnapshot(from url: URL, decoder: JSONDecoder) -> WidgetStorageSnapshot? {
        guard FileManager.default.fileExists(atPath: url.path),
              let data = try? Data(contentsOf: url) else {
            return nil
        }
        return try? decoder.decode(WidgetStorageSnapshot.self, from: data)
    }

    private func writeAtomically(_ data: Data, to url: URL) throws {
        let dir = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }
}
