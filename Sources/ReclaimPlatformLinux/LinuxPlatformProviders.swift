import Foundation
import PlatformAbstraction

#if !os(Linux)
/// Host availability metadata when building `ReclaimPlatformLinux` on non-Linux hosts (such as macOS).
public enum ReclaimPlatformLinuxMetadata: Sendable {
    public static let isLinuxHost = false
}
#else
import Dispatch
import Glibc

public enum ReclaimPlatformLinuxMetadata: Sendable {
    public static let isLinuxHost = true
}

// MARK: - LinuxFileSystemProvider

/// Linux implementation of `FileSystemProvider` using `opendir`/`readdir`/`fstatat`/`lstat`.
public struct LinuxFileSystemProvider: FileSystemProvider, Sendable {
    public let homeDirectoryPath: String

    public init(homeDirectoryPath: String = FileManager.default.homeDirectoryForCurrentUser.path) {
        self.homeDirectoryPath = Self.normalizePath(homeDirectoryPath)
    }

    public func listDirectory(at path: String) throws -> DirectoryListing {
        let normalizedDir = Self.normalizePath(path)
        guard let dir = opendir(normalizedDir) else {
            let err = errno
            if err == EACCES || err == EPERM {
                return DirectoryListing(entries: [], unreadableReason: "Permission denied")
            }
            if err == ENOENT || err == ENOTDIR {
                throw PlatformError.itemNotFound(path: normalizedDir)
            }
            throw PlatformError.operationFailed(
                message: "opendir failed for \(normalizedDir): \(String(cString: strerror(err)))"
            )
        }
        defer { closedir(dir) }

        let dfd = dirfd(dir)
        var entries: [FileEntryMetadata] = []

        while let entryPtr = readdir(dir) {
            let name = withUnsafePointer(to: &entryPtr.pointee.d_name) { ptr in
                ptr.withMemoryRebound(to: CChar.self, capacity: Int(NAME_MAX) + 1) { cStr in
                    String(cString: cStr)
                }
            }
            if name.isEmpty || name == "." || name == ".." {
                continue
            }

            var st = stat()
            if fstatat(dfd, name, &st, Int32(AT_SYMLINK_NOFOLLOW)) != 0 {
                continue
            }

            let childPath = Self.joinPath(normalizedDir, child: name)
            entries.append(Self.metadata(from: st, name: name, path: childPath))
        }

        return DirectoryListing(entries: entries)
    }

    public func statItem(at path: String) throws -> FileEntryMetadata {
        let normalized = Self.normalizePath(path)
        var st = stat()
        if lstat(normalized, &st) != 0 {
            let err = errno
            if err == EACCES || err == EPERM {
                throw PlatformError.permissionDenied(path: normalized)
            }
            if err == ENOENT || err == ENOTDIR {
                throw PlatformError.itemNotFound(path: normalized)
            }
            throw PlatformError.operationFailed(
                message: "lstat failed for \(normalized): \(String(cString: strerror(err)))"
            )
        }

        let name = normalized == "/" ? "/" : (normalized as NSString).lastPathComponent
        return Self.metadata(from: st, name: name, path: normalized)
    }

    public func isFirmlinkedDuplicate(path: String, rootPath: String) -> Bool {
        false
    }

    public func isFileInUse(at path: String) -> Bool {
        let normalized = Self.normalizePath(path)
        guard exists(at: normalized) else { return false }

        // Best-effort check via `lsof` if installed on the Linux host.
        let lsofPath = "/usr/bin/lsof"
        guard FileManager.default.isExecutableFile(atPath: lsofPath) else {
            return false
        }

        let output = Self.runProcess(
            executablePath: lsofPath,
            arguments: ["-F", "p", "-n", "-P", "--", normalized]
        )
        guard output.exitCode == 0, !output.stdout.isEmpty else {
            return false
        }

        let currentPID = String(getpid())
        for line in output.stdout.split(separator: "\n") where line.hasPrefix("p") {
            let pid = line.dropFirst()
            if !pid.isEmpty && pid != currentPID {
                return true
            }
        }
        return false
    }

    public func ownerAppName(for path: String) -> String? {
        nil
    }

    public func isAppInstalled(bundleIdentifier: String?, appName: String?) -> Bool {
        let candidates = [appName, bundleIdentifier]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !candidates.isEmpty else { return false }

        let desktopDirs = [
            "/usr/share/applications",
            "/usr/local/share/applications",
            "\(homeDirectoryPath)/.local/share/applications"
        ]

        for dir in desktopDirs {
            guard let items = try? FileManager.default.contentsOfDirectory(atPath: dir) else {
                continue
            }
            for item in items where item.hasSuffix(".desktop") {
                let stem = String(item.dropLast(".desktop".count))
                if candidates.contains(where: { stem.caseInsensitiveCompare($0) == .orderedSame }) {
                    return true
                }
            }
        }

        if let pathEnv = ProcessInfo.processInfo.environment["PATH"] {
            for dir in pathEnv.split(separator: ":").map(String.init) where !dir.isEmpty {
                for candidate in candidates {
                    let binPath = Self.joinPath(dir, child: candidate)
                    if FileManager.default.isExecutableFile(atPath: binPath) {
                        return true
                    }
                }
            }
        }

        return false
    }

    public func readBytes(at path: String, offset: UInt64, count: Int) throws -> Data {
        guard count > 0 else { return Data() }
        let normalized = Self.normalizePath(path)
        guard exists(at: normalized) else {
            throw PlatformError.itemNotFound(path: normalized)
        }

        let handle = try FileHandle(forReadingFrom: URL(fileURLWithPath: normalized))
        defer { try? handle.close() }
        try handle.seek(toOffset: offset)
        return try handle.read(upToCount: count) ?? Data()
    }

    public func moveItem(from sourcePath: String, to destinationPath: String) throws {
        let src = Self.normalizePath(sourcePath)
        let dst = Self.normalizePath(destinationPath)
        guard exists(at: src) else {
            throw PlatformError.itemNotFound(path: src)
        }

        let destURL = URL(fileURLWithPath: dst)
        try FileManager.default.createDirectory(
            at: destURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try FileManager.default.moveItem(atPath: src, toPath: dst)
    }

    public func compressItem(at sourcePath: String, to archivePath: String) throws {
        let src = Self.normalizePath(sourcePath)
        let dst = Self.normalizePath(archivePath)
        guard exists(at: src) else {
            throw PlatformError.itemNotFound(path: src)
        }

        let archiveURL = URL(fileURLWithPath: dst)
        try FileManager.default.createDirectory(
            at: archiveURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        let sourceURL = URL(fileURLWithPath: src)
        let result = Self.runProcess(
            executablePath: "/usr/bin/tar",
            arguments: [
                "-czf", dst,
                "-C", sourceURL.deletingLastPathComponent().path,
                sourceURL.lastPathComponent
            ]
        )
        if result.exitCode != 0 {
            throw PlatformError.operationFailed(
                message: "Failed to compress \(src): \(result.stderr)"
            )
        }
    }

    public func exists(at path: String) -> Bool {
        var st = stat()
        return lstat(path, &st) == 0
    }

    // MARK: - Helpers

    private static func metadata(from st: stat, name: String, path: String) -> FileEntryMetadata {
        let fileType = st.st_mode & S_IFMT
        let isRegularFile = fileType == S_IFREG
        let isDirectory = fileType == S_IFDIR
        let isSymlink = fileType == S_IFLNK
        let allocated = isRegularFile ? UInt64(max(0, st.st_blocks)) * 512 : 0
        let logical = isRegularFile ? UInt64(max(0, st.st_size)) : 0
        let isSparse = isRegularFile && allocated < logical

        return FileEntryMetadata(
            name: name,
            path: path,
            allocatedSize: allocated,
            logicalSize: logical,
            deviceID: UInt64(st.st_dev),
            inode: UInt64(st.st_ino),
            linkCount: UInt32(st.st_nlink),
            isDirectory: isDirectory,
            isSymlink: isSymlink,
            isPackage: false,
            isHidden: name.hasPrefix("."),
            isCloudPlaceholder: false,
            isCloneOrSparse: isSparse,
            modificationDate: TimeInterval(st.st_mtim.tv_sec) + TimeInterval(st.st_mtim.tv_nsec) / 1_000_000_000.0,
            lastAccessDate: TimeInterval(st.st_atim.tv_sec) + TimeInterval(st.st_atim.tv_nsec) / 1_000_000_000.0
        )
    }

    fileprivate static func normalizePath(_ path: String) -> String {
        guard path != "/" else { return "/" }
        var normalized = (path as NSString).standardizingPath
        while normalized.count > 1 && normalized.hasSuffix("/") {
            normalized.removeLast()
        }
        return normalized
    }

    fileprivate static func joinPath(_ directory: String, child: String) -> String {
        if directory == "/" {
            return "/\(child)"
        }
        return "\(directory)/\(child)"
    }

    fileprivate struct ProcessResult {
        let exitCode: Int32
        let stdout: String
        let stderr: String
    }

    fileprivate static func runProcess(executablePath: String, arguments: [String]) -> ProcessResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executablePath)
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice

        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe

        do {
            try process.run()
            process.waitUntilExit()
            let out = String(data: outPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            let err = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            return ProcessResult(exitCode: process.terminationStatus, stdout: out, stderr: err)
        } catch {
            return ProcessResult(exitCode: -1, stdout: "", stderr: error.localizedDescription)
        }
    }
}

// MARK: - LinuxTrashProvider

/// Linux implementation of `TrashProvider` following the freedesktop.org Trash specification.
public struct LinuxTrashProvider: TrashProvider, Sendable {
    private let trashDirectoryPath: String

    public init(trashDirectoryPath: String? = nil) {
        if let trashDirectoryPath {
            self.trashDirectoryPath = LinuxFileSystemProvider.normalizePath(trashDirectoryPath)
        } else if let xdgDataHome = ProcessInfo.processInfo.environment["XDG_DATA_HOME"], !xdgDataHome.isEmpty {
            self.trashDirectoryPath = LinuxFileSystemProvider.joinPath(
                LinuxFileSystemProvider.normalizePath(xdgDataHome),
                child: "Trash"
            )
        } else {
            let home = FileManager.default.homeDirectoryForCurrentUser.path
            self.trashDirectoryPath = "\(LinuxFileSystemProvider.normalizePath(home))/.local/share/Trash"
        }
    }

    public func moveToTrash(at path: String, allocatedSize: UInt64) throws -> TrashReceipt {
        let normalized = LinuxFileSystemProvider.normalizePath(path)
        var st = stat()
        guard lstat(normalized, &st) == 0 else {
            throw PlatformError.itemNotFound(path: normalized)
        }

        let filesDir = "\(trashDirectoryPath)/files"
        let infoDir = "\(trashDirectoryPath)/info"
        let perms = [FileAttributeKey.posixPermissions: 0o700]
        try FileManager.default.createDirectory(atPath: filesDir, withIntermediateDirectories: true, attributes: perms)
        try FileManager.default.createDirectory(atPath: infoDir, withIntermediateDirectories: true, attributes: perms)

        let baseName = (normalized as NSString).lastPathComponent
        let now = Date()
        let (trashItemName, infoFilePath) = try reserveUniqueTrashInfoFile(
            baseName: baseName,
            originalPath: normalized,
            deletionDate: now,
            infoDir: infoDir,
            filesDir: filesDir
        )

        let trashedPath = "\(filesDir)/\(trashItemName)"
        do {
            try FileManager.default.moveItem(atPath: normalized, toPath: trashedPath)
        } catch {
            unlink(infoFilePath)
            throw PlatformError.operationFailed(message: "Failed to move \(normalized) to Trash: \(error.localizedDescription)")
        }

        return TrashReceipt(
            originalPath: normalized,
            trashedPath: trashedPath,
            trashedAt: now,
            allocatedSize: allocatedSize
        )
    }

    public func restore(receipt: TrashReceipt) throws {
        var st = stat()
        guard lstat(receipt.trashedPath, &st) == 0 else {
            throw PlatformError.itemNotFound(path: receipt.trashedPath)
        }
        guard lstat(receipt.originalPath, &st) != 0 else {
            throw PlatformError.operationFailed(
                message: "Cannot restore item because destination already exists: \(receipt.originalPath)"
            )
        }

        let parentDir = (receipt.originalPath as NSString).deletingLastPathComponent
        try FileManager.default.createDirectory(atPath: parentDir, withIntermediateDirectories: true)
        try FileManager.default.moveItem(atPath: receipt.trashedPath, toPath: receipt.originalPath)

        let trashName = (receipt.trashedPath as NSString).lastPathComponent
        let infoPath = "\(trashDirectoryPath)/info/\(trashName).trashinfo"
        try? FileManager.default.removeItem(atPath: infoPath)
    }

    public func deletePermanently(at path: String) throws {
        let normalized = LinuxFileSystemProvider.normalizePath(path)
        var st = stat()
        guard lstat(normalized, &st) == 0 else {
            throw PlatformError.itemNotFound(path: normalized)
        }
        try FileManager.default.removeItem(atPath: normalized)
    }

    private func reserveUniqueTrashInfoFile(
        baseName: String,
        originalPath: String,
        deletionDate: Date,
        infoDir: String,
        filesDir: String
    ) throws -> (trashName: String, infoPath: String) {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        let encodedPath = Self.percentEncodeTrashPath(originalPath)
        let infoContent = "[Trash Info]\nPath=\(encodedPath)\nDeletionDate=\(formatter.string(from: deletionDate))\n"

        for attempt in 0..<1000 {
            let candidateName = attempt == 0 ? baseName : "\(baseName).\(attempt)"
            let candidateFile = "\(filesDir)/\(candidateName)"
            var fileStat = stat()
            if lstat(candidateFile, &fileStat) == 0 {
                continue
            }

            let candidateInfo = "\(infoDir)/\(candidateName).trashinfo"
            let fd = open(candidateInfo, O_WRONLY | O_CREAT | O_EXCL, S_IRUSR | S_IWUSR)
            if fd < 0 {
                if errno == EEXIST {
                    continue
                }
                throw PlatformError.operationFailed(
                    message: "Failed to create .trashinfo file at \(candidateInfo): \(String(cString: strerror(errno)))"
                )
            }

            let bytes = Array(infoContent.utf8)
            let written = bytes.withUnsafeBytes { ptr -> Int in
                guard let base = ptr.baseAddress else { return -1 }
                return write(fd, base, ptr.count)
            }
            close(fd)

            if written != bytes.count {
                unlink(candidateInfo)
                throw PlatformError.operationFailed(message: "Failed to write .trashinfo metadata")
            }

            return (candidateName, candidateInfo)
        }

        throw PlatformError.operationFailed(message: "Could not allocate unique Trash name for \(baseName)")
    }

    private static func percentEncodeTrashPath(_ path: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "/-._~")
        return path.addingPercentEncoding(withAllowedCharacters: allowed) ?? path
    }
}

// MARK: - LinuxVolumeInfoProvider

/// Linux implementation of `VolumeInfoProvider` backed by `/proc/mounts` and `statvfs`.
public struct LinuxVolumeInfoProvider: VolumeInfoProvider, Sendable {
    private static let ignoredFSTypes: Set<String> = [
        "proc", "sysfs", "devtmpfs", "devpts", "cgroup", "cgroup2",
        "pstore", "securityfs", "debugfs", "tracefs", "hugetlbfs",
        "mqueue", "fusectl", "configfs", "bpf", "ramfs", "autofs",
        "binfmt_misc", "nsfs", "efivarfs", "selinuxfs", "rpc_pipefs"
    ]

    public init() {}

    public func listVolumes() throws -> [VolumeInfo] {
        let content = try String(contentsOfFile: "/proc/mounts", encoding: .utf8)
        var volumesByMount: [String: VolumeInfo] = [:]

        for line in content.split(whereSeparator: \.isNewline) {
            let fields = line.split(separator: " ", omittingEmptySubsequences: true)
            guard fields.count >= 3 else { continue }

            let device = String(fields[0])
            let mountPath = Self.unescapeProcMountsField(String(fields[1]))
            let fsType = String(fields[2])

            if Self.ignoredFSTypes.contains(fsType) {
                continue
            }

            var vfs = statvfs()
            guard statvfs(mountPath, &vfs) == 0 else {
                continue
            }

            let blockSize = UInt64(vfs.f_frsize > 0 ? vfs.f_frsize : vfs.f_bsize)
            let totalBytes = UInt64(vfs.f_blocks) * blockSize
            let availableBytes = UInt64(vfs.f_bavail) * blockSize
            guard totalBytes > 0 else { continue }

            let isReadOnly = (vfs.f_flag & UInt(ST_RDONLY)) != 0
            let isStartup = mountPath == "/"
            let isNetwork = fsType.hasPrefix("nfs") || fsType == "cifs" || fsType == "smb3" || fsType == "9p"
            let name = isStartup ? "Root" : ((mountPath as NSString).lastPathComponent.isEmpty ? device : (mountPath as NSString).lastPathComponent)

            volumesByMount[mountPath] = VolumeInfo(
                name: name,
                mountPath: mountPath,
                totalBytes: totalBytes,
                availableBytes: availableBytes,
                importantAvailableBytes: availableBytes,
                purgeableBytes: 0,
                fileSystemType: fsType,
                isInternal: !isNetwork,
                isReadOnly: isReadOnly,
                isStartupVolume: isStartup
            )
        }

        return volumesByMount.values.sorted { lhs, rhs in
            if lhs.isStartupVolume != rhs.isStartupVolume {
                return lhs.isStartupVolume
            }
            return lhs.mountPath < rhs.mountPath
        }
    }

    public func volumeInfo(for path: String) throws -> VolumeInfo? {
        let normalized = LinuxFileSystemProvider.normalizePath(path)
        let volumes = try listVolumes()
        return volumes
            .filter { volume in
                volume.mountPath == "/" ||
                normalized == volume.mountPath ||
                normalized.hasPrefix("\(volume.mountPath)/")
            }
            .max(by: { $0.mountPath.count < $1.mountPath.count })
    }

    public func listLocalSnapshots(for mountPath: String) async throws -> [LocalSnapshotInfo] {
        []
    }

    public func timeMachineStatus() async -> TimeMachineStatus {
        TimeMachineStatus(isConfigured: false)
    }

    private static func unescapeProcMountsField(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\040", with: " ")
            .replacingOccurrences(of: "\\011", with: "\t")
            .replacingOccurrences(of: "\\012", with: "\n")
            .replacingOccurrences(of: "\\134", with: "\\")
    }
}

// MARK: - LinuxPermissionsProvider

/// Linux implementation of `PermissionsProvider` using `xdg-open` and desktop terminal launchers.
public struct LinuxPermissionsProvider: PermissionsProvider, Sendable {
    public init() {}

    public func fullDiskAccessStatus() -> FDAStatus {
        .granted
    }

    public func openFullDiskAccessSettings() {}

    public func revealInFileBrowser(path: String) {
        let normalized = LinuxFileSystemProvider.normalizePath(path)
        var st = stat()
        let target: String
        if lstat(normalized, &st) == 0 && (st.st_mode & S_IFMT) == S_IFDIR {
            target = normalized
        } else {
            target = (normalized as NSString).deletingLastPathComponent
        }
        Self.spawnDetached(executable: "xdg-open", arguments: [target])
    }

    public func openItem(path: String) {
        let normalized = LinuxFileSystemProvider.normalizePath(path)
        Self.spawnDetached(executable: "xdg-open", arguments: [normalized])
    }

    public func openInTerminal(path: String) {
        let normalized = LinuxFileSystemProvider.normalizePath(path)
        var st = stat()
        let dir: String
        if lstat(normalized, &st) == 0 && (st.st_mode & S_IFMT) == S_IFDIR {
            dir = normalized
        } else {
            dir = (normalized as NSString).deletingLastPathComponent
        }

        let terminals = [
            "x-terminal-emulator",
            "gnome-terminal",
            "konsole",
            "xfce4-terminal",
            "xterm"
        ]
        for term in terminals {
            if let resolved = Self.findExecutable(named: term) {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: resolved)
                process.currentDirectoryURL = URL(fileURLWithPath: dir)
                process.standardInput = FileHandle.nullDevice
                process.standardOutput = FileHandle.nullDevice
                process.standardError = FileHandle.nullDevice
                try? process.run()
                return
            }
        }
    }

    private static func spawnDetached(executable: String, arguments: [String]) {
        guard let resolved = findExecutable(named: executable) else { return }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: resolved)
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try? process.run()
    }

    private static func findExecutable(named name: String) -> String? {
        if name.hasPrefix("/") {
            return FileManager.default.isExecutableFile(atPath: name) ? name : nil
        }
        guard let pathEnv = ProcessInfo.processInfo.environment["PATH"] else { return nil }
        for dir in pathEnv.split(separator: ":").map(String.init) where !dir.isEmpty {
            let full = LinuxFileSystemProvider.joinPath(dir, child: name)
            if FileManager.default.isExecutableFile(atPath: full) {
                return full
            }
        }
        return nil
    }
}

// MARK: - LinuxInotifyWatcher

/// Live filesystem watcher backed by Linux `inotify`.
public final class LinuxInotifyWatcher: FileSystemWatcherProvider, @unchecked Sendable {
    public init() {}

    public func watchChanges(at rootPath: String) -> AsyncStream<FileChangeEvent> {
        let normalizedRoot = LinuxFileSystemProvider.normalizePath(rootPath)

        return AsyncStream { continuation in
            let fd = inotify_init1(Int32(IN_NONBLOCK | IN_CLOEXEC))
            guard fd >= 0 else {
                continuation.finish()
                return
            }

            let mask = UInt32(IN_CREATE | IN_DELETE | IN_MOVED_FROM | IN_MOVED_TO | IN_MODIFY | IN_ATTRIB)
            let wd = inotify_add_watch(fd, normalizedRoot, mask)
            guard wd >= 0 else {
                close(fd)
                continuation.finish()
                return
            }

            let queue = DispatchQueue(label: "com.sunnysahsi.reclaim.inotify.\(UUID().uuidString)", qos: .utility)
            let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
            let state = InotifyState(fd: fd, wd: wd, source: source)

            source.setEventHandler {
                let bufferSize = 16 * 1024
                var buffer = [UInt8](repeating: 0, count: bufferSize)
                var changedPaths: [String] = []

                while true {
                    let bytesRead = buffer.withUnsafeMutableBytes { raw -> Int in
                        guard let base = raw.baseAddress else { return -1 }
                        return read(fd, base, raw.count)
                    }
                    if bytesRead <= 0 {
                        break
                    }

                    var offset = 0
                    let eventSize = MemoryLayout<inotify_event>.stride
                    while offset + eventSize <= bytesRead {
                        let event = buffer.withUnsafeBytes { raw in
                            raw.loadUnaligned(fromByteOffset: offset, as: inotify_event.self)
                        }
                        let nameLen = Int(event.len)
                        let nameStart = offset + MemoryLayout<inotify_event>.size
                        if nameLen > 0, nameStart + nameLen <= bytesRead {
                            let slice = buffer[nameStart..<(nameStart + nameLen)]
                            let nullIdx = slice.firstIndex(of: 0) ?? slice.endIndex
                            let name = String(decoding: slice[..<nullIdx], as: UTF8.self)
                            if !name.isEmpty {
                                changedPaths.append(LinuxFileSystemProvider.joinPath(normalizedRoot, child: name))
                            }
                        } else {
                            changedPaths.append(normalizedRoot)
                        }
                        offset += MemoryLayout<inotify_event>.size + nameLen
                    }
                }

                if !changedPaths.isEmpty && !state.isTerminated {
                    continuation.yield(FileChangeEvent(paths: changedPaths, timestamp: Date()))
                }
            }

            source.setCancelHandler {
                inotify_rm_watch(fd, wd)
                close(fd)
            }

            source.resume()

            continuation.onTermination = { @Sendable _ in
                state.cancel()
            }
        }
    }
}

private final class InotifyState: @unchecked Sendable {
    private let lock = NSLock()
    private var terminated = false
    private let source: DispatchSourceRead

    init(fd: Int32, wd: Int32, source: DispatchSourceRead) {
        self.source = source
    }

    var isTerminated: Bool {
        lock.lock()
        defer { lock.unlock() }
        return terminated
    }

    func cancel() {
        lock.lock()
        let alreadyTerminated = terminated
        terminated = true
        lock.unlock()
        if !alreadyTerminated {
            source.cancel()
        }
    }
}
#endif
