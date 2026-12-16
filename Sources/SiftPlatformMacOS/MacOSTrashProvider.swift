import Darwin
import Foundation
import PlatformAbstraction

/// macOS implementation of `TrashProvider` backed by `FileManager` Trash and undo restoration.
public struct MacOSTrashProvider: TrashProvider, Sendable {
    public init() {}

    public func moveToTrash(at path: String, allocatedSize: UInt64) throws -> TrashReceipt {
        let normalized = (path as NSString).standardizingPath
        guard Self.entryExists(at: normalized) else {
            throw PlatformError.itemNotFound(path: normalized)
        }

        let sourceURL = URL(fileURLWithPath: normalized)
        var resultingURL: NSURL?

        do {
            try FileManager.default.trashItem(at: sourceURL, resultingItemURL: &resultingURL)
        } catch let error as NSError {
            throw MacOSFileSystemProvider.mapCocoaError(error, path: normalized)
        }

        guard let trashedURL = resultingURL as URL? else {
            throw PlatformError.operationFailed(
                message: "Trash operation completed without returning a trashed path for \(normalized)"
            )
        }

        return TrashReceipt(
            originalPath: normalized,
            trashedPath: trashedURL.path,
            trashedAt: Date(),
            allocatedSize: allocatedSize
        )
    }

    public func restore(receipt: TrashReceipt) throws {
        guard Self.entryExists(at: receipt.trashedPath) else {
            throw PlatformError.itemNotFound(path: receipt.trashedPath)
        }

        if Self.entryExists(at: receipt.originalPath) {
            throw PlatformError.operationFailed(
                message: "Cannot restore item because destination already exists: \(receipt.originalPath)"
            )
        }

        let destinationURL = URL(fileURLWithPath: receipt.originalPath)
        let parentURL = destinationURL.deletingLastPathComponent()

        do {
            try FileManager.default.createDirectory(at: parentURL, withIntermediateDirectories: true)
            try FileManager.default.moveItem(atPath: receipt.trashedPath, toPath: receipt.originalPath)
        } catch let error as NSError {
            throw MacOSFileSystemProvider.mapCocoaError(error, path: receipt.originalPath)
        }
    }

    public func deletePermanently(at path: String) throws {
        let normalized = (path as NSString).standardizingPath
        guard Self.entryExists(at: normalized) else {
            throw PlatformError.itemNotFound(path: normalized)
        }

        do {
            try FileManager.default.removeItem(atPath: normalized)
        } catch let error as NSError {
            throw MacOSFileSystemProvider.mapCocoaError(error, path: normalized)
        }
    }

    private static func entryExists(at path: String) -> Bool {
        var st = stat()
        return lstat(path, &st) == 0
    }
}
