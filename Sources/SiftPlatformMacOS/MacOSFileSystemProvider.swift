import AppKit
import Darwin
import Foundation
import os
import PlatformAbstraction

/// macOS implementation of `FileSystemProvider` using `getattrlistbulk` with `fstatat` fallback,
/// APFS firmlink/clone/dataless handling, and LaunchServices/bundle inspection.
public struct MacOSFileSystemProvider: FileSystemProvider, Sendable {
    public let homeDirectoryPath: String

    private static let packageExtensions: Set<String> = [
        "app", "bundle", "framework", "plugin", "kext", "xpc", "appex",
        "photoslibrary", "musiclibrary", "tvlibrary", "fcpbundle", "imovielibrary",
        "xcodeproj", "xcworkspace", "playground", "xcarchive", "dsym",
        "rtfd", "pages", "numbers", "key", "scptd", "workflow", "action",
        "sparsebundle", "band", "logicx", "vmwarevm", "pvm",
        "saver", "prefpane", "qlgenerator", "mdimporter", "scriv"
    ]

    private static let firmlinkedSystemPrefixes: [String] = [
        "/System/Volumes/Data",
        "/System/Volumes/VM",
        "/System/Volumes/Preboot",
        "/System/Volumes/Update",
        "/System/Volumes/xarts",
        "/System/Volumes/iSCPreboot",
        "/System/Volumes/Hardware",
        "/dev"
    ]

    public init(homeDirectoryPath: String = FileManager.default.homeDirectoryForCurrentUser.path) {
        self.homeDirectoryPath = Self.normalizePath(homeDirectoryPath)
    }

    // MARK: - Directory Enumeration

    public func listDirectory(at path: String) throws -> DirectoryListing {
        let normalizedDir = Self.normalizePath(path)
        let fd = Darwin.open(normalizedDir, O_RDONLY | O_DIRECTORY | O_CLOEXEC)
        if fd < 0 {
            let err = errno
            if err == EACCES || err == EPERM {
                return DirectoryListing(
                    entries: [],
                    unreadableReason: "Permission denied (Full Disk Access may be required)"
                )
            }
            if err == ENOENT || err == ENOTDIR {
                throw PlatformError.itemNotFound(path: normalizedDir)
            }
            throw PlatformError.operationFailed(
                message: "Failed to open directory \(normalizedDir): \(String(cString: strerror(err)))"
            )
        }

        let result = enumerateWithGetattrlistbulk(dirfd: fd, directoryPath: normalizedDir)
        Darwin.close(fd)

        switch result {
        case .success(let entries):
            return DirectoryListing(entries: entries)
        case .permissionDenied:
            return DirectoryListing(
                entries: [],
                unreadableReason: "Permission denied (Full Disk Access may be required)"
            )
        case .unsupported:
            return try listDirectoryPosixFallback(at: normalizedDir)
        case .failure(let error):
            throw error
        }
    }

    private enum BulkReadOutcome {
        case success([FileEntryMetadata])
        case permissionDenied
        case unsupported
        case failure(PlatformError)
    }

    private func enumerateWithGetattrlistbulk(dirfd: Int32, directoryPath: String) -> BulkReadOutcome {
        // First attempt includes FSOPT_ATTR_CMN_EXTENDED for APFS clone detection (ATTR_CMNEXT_EXT_FLAGS).
        let extendedOutcome = runGetattrlistbulkLoop(
            dirfd: dirfd,
            directoryPath: directoryPath,
            useExtendedCommonAttrs: true
        )
        if case .unsupported = extendedOutcome {
            if Darwin.lseek(dirfd, 0, SEEK_SET) == -1 {
                return .unsupported
            }
            return runGetattrlistbulkLoop(
                dirfd: dirfd,
                directoryPath: directoryPath,
                useExtendedCommonAttrs: false
            )
        }
        return extendedOutcome
    }

    private func runGetattrlistbulkLoop(
        dirfd: Int32,
        directoryPath: String,
        useExtendedCommonAttrs: Bool
    ) -> BulkReadOutcome {
        var attrList = attrlist()
        attrList.bitmapcount = UInt16(ATTR_BIT_MAP_COUNT)
        attrList.reserved = 0
        attrList.commonattr =
            UInt32(ATTR_CMN_RETURNED_ATTRS) |
            UInt32(ATTR_CMN_NAME) |
            UInt32(ATTR_CMN_DEVID) |
            UInt32(ATTR_CMN_OBJTYPE) |
            UInt32(ATTR_CMN_MODTIME) |
            UInt32(ATTR_CMN_ACCTIME) |
            UInt32(ATTR_CMN_FLAGS) |
            UInt32(ATTR_CMN_FILEID) |
            UInt32(ATTR_CMN_ERROR)
        attrList.volattr = 0
        attrList.dirattr = 0
        attrList.fileattr =
            UInt32(ATTR_FILE_LINKCOUNT) |
            UInt32(ATTR_FILE_ALLOCSIZE) |
            UInt32(ATTR_FILE_DATALENGTH)
        attrList.forkattr = useExtendedCommonAttrs ? UInt32(ATTR_CMNEXT_EXT_FLAGS) : 0

        let options: UInt64 = useExtendedCommonAttrs ? UInt64(FSOPT_ATTR_CMN_EXTENDED) : 0

        var bufferSize = 64 * 1024
        var buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: bufferSize, alignment: 8)
        defer { buffer.deallocate() }

        var entries: [FileEntryMetadata] = []
        var anyBatchSucceeded = false

        while true {
            guard let baseAddress = buffer.baseAddress else {
                return .failure(.operationFailed(message: "Failed to allocate attribute buffer"))
            }

            let count = getattrlistbulk(dirfd, &attrList, baseAddress, bufferSize, options)
            if count == 0 {
                return .success(entries)
            }
            if count < 0 {
                let err = errno
                if err == ERANGE && bufferSize < 1024 * 1024 {
                    buffer.deallocate()
                    bufferSize *= 2
                    buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: bufferSize, alignment: 8)
                    continue
                }
                if err == EACCES || err == EPERM {
                    return .permissionDenied
                }
                if !anyBatchSucceeded && (err == ENOTSUP || err == EINVAL || err == ENOSYS) {
                    return .unsupported
                }
                return .failure(.operationFailed(
                    message: "getattrlistbulk failed for \(directoryPath): \(String(cString: strerror(err)))"
                ))
            }

            anyBatchSucceeded = true
            let rawConstBuffer = UnsafeRawBufferPointer(buffer)
            var entryOffset = 0

            for _ in 0..<count {
                guard entryOffset + MemoryLayout<UInt32>.size <= bufferSize else { break }
                let entryLength = Int(rawConstBuffer.loadUnaligned(fromByteOffset: entryOffset, as: UInt32.self))
                guard entryLength >= MemoryLayout<UInt32>.size + MemoryLayout<attribute_set_t>.size,
                      entryOffset + entryLength <= bufferSize
                else {
                    break
                }

                if let entry = parseBulkEntry(
                    rawConstBuffer,
                    entryOffset: entryOffset,
                    entryLength: entryLength,
                    directoryPath: directoryPath
                ) {
                    entries.append(entry)
                }
                entryOffset += entryLength
            }
        }
    }

    private func parseBulkEntry(
        _ buffer: UnsafeRawBufferPointer,
        entryOffset: Int,
        entryLength: Int,
        directoryPath: String
    ) -> FileEntryMetadata? {
        let entryEnd = entryOffset + entryLength
        var cursor = entryOffset + MemoryLayout<UInt32>.size

        let returned = buffer.loadUnaligned(fromByteOffset: cursor, as: attribute_set_t.self)
        cursor += MemoryLayout<attribute_set_t>.size

        // ATTR_CMN_ERROR immediately follows ATTR_CMN_RETURNED_ATTRS when present.
        if (returned.commonattr & UInt32(ATTR_CMN_ERROR)) != 0 {
            guard cursor + MemoryLayout<UInt32>.size <= entryEnd else { return nil }
            let entryError = buffer.loadUnaligned(fromByteOffset: cursor, as: UInt32.self)
            cursor += MemoryLayout<UInt32>.size
            if entryError != 0 {
                return nil
            }
        }

        guard (returned.commonattr & UInt32(ATTR_CMN_NAME)) != 0,
              cursor + MemoryLayout<attrreference_t>.size <= entryEnd
        else {
            return nil
        }

        let nameRefOffset = cursor
        let nameRef = buffer.loadUnaligned(fromByteOffset: nameRefOffset, as: attrreference_t.self)
        cursor += MemoryLayout<attrreference_t>.size

        let nameStart = nameRefOffset + Int(nameRef.attr_dataoffset)
        let nameLength = Int(nameRef.attr_length)
        guard nameStart >= entryOffset, nameLength > 0, nameStart + nameLength <= entryEnd else {
            return nil
        }

        let nameSlice = UnsafeRawBufferPointer(rebasing: buffer[nameStart..<(nameStart + nameLength)])
        let nullIndex = nameSlice.firstIndex(of: 0) ?? nameSlice.count
        let name = String(decoding: nameSlice[..<nullIndex], as: UTF8.self)
        if name.isEmpty || name == "." || name == ".." {
            return nil
        }

        var deviceID: UInt64 = 0
        if (returned.commonattr & UInt32(ATTR_CMN_DEVID)) != 0,
           cursor + MemoryLayout<dev_t>.size <= entryEnd {
            let dev = buffer.loadUnaligned(fromByteOffset: cursor, as: dev_t.self)
            cursor += MemoryLayout<dev_t>.size
            deviceID = UInt64(UInt32(bitPattern: dev))
        }

        var objType: UInt32 = 0
        if (returned.commonattr & UInt32(ATTR_CMN_OBJTYPE)) != 0,
           cursor + MemoryLayout<fsobj_type_t>.size <= entryEnd {
            objType = buffer.loadUnaligned(fromByteOffset: cursor, as: fsobj_type_t.self)
            cursor += MemoryLayout<fsobj_type_t>.size
        }

        var modTime: TimeInterval = 0
        if (returned.commonattr & UInt32(ATTR_CMN_MODTIME)) != 0,
           cursor + MemoryLayout<timespec>.size <= entryEnd {
            let ts = buffer.loadUnaligned(fromByteOffset: cursor, as: timespec.self)
            cursor += MemoryLayout<timespec>.size
            modTime = Self.timeInterval(from: ts)
        }

        var accTime: TimeInterval = 0
        if (returned.commonattr & UInt32(ATTR_CMN_ACCTIME)) != 0,
           cursor + MemoryLayout<timespec>.size <= entryEnd {
            let ts = buffer.loadUnaligned(fromByteOffset: cursor, as: timespec.self)
            cursor += MemoryLayout<timespec>.size
            accTime = Self.timeInterval(from: ts)
        }

        var flags: UInt32 = 0
        if (returned.commonattr & UInt32(ATTR_CMN_FLAGS)) != 0,
           cursor + MemoryLayout<UInt32>.size <= entryEnd {
            flags = buffer.loadUnaligned(fromByteOffset: cursor, as: UInt32.self)
            cursor += MemoryLayout<UInt32>.size
        }

        var inode: UInt64 = 0
        if (returned.commonattr & UInt32(ATTR_CMN_FILEID)) != 0,
           cursor + MemoryLayout<UInt64>.size <= entryEnd {
            inode = buffer.loadUnaligned(fromByteOffset: cursor, as: UInt64.self)
            cursor += MemoryLayout<UInt64>.size
        }

        var linkCount: UInt32 = 1
        if (returned.fileattr & UInt32(ATTR_FILE_LINKCOUNT)) != 0,
           cursor + MemoryLayout<UInt32>.size <= entryEnd {
            linkCount = buffer.loadUnaligned(fromByteOffset: cursor, as: UInt32.self)
            cursor += MemoryLayout<UInt32>.size
        }

        var rawAllocSize: Int64 = 0
        if (returned.fileattr & UInt32(ATTR_FILE_ALLOCSIZE)) != 0,
           cursor + MemoryLayout<off_t>.size <= entryEnd {
            rawAllocSize = buffer.loadUnaligned(fromByteOffset: cursor, as: off_t.self)
            cursor += MemoryLayout<off_t>.size
        }

        var rawDataLength: Int64 = 0
        if (returned.fileattr & UInt32(ATTR_FILE_DATALENGTH)) != 0,
           cursor + MemoryLayout<off_t>.size <= entryEnd {
            rawDataLength = buffer.loadUnaligned(fromByteOffset: cursor, as: off_t.self)
            cursor += MemoryLayout<off_t>.size
        }

        var extFlags: UInt64 = 0
        if (returned.forkattr & UInt32(ATTR_CMNEXT_EXT_FLAGS)) != 0,
           cursor + MemoryLayout<UInt64>.size <= entryEnd {
            extFlags = buffer.loadUnaligned(fromByteOffset: cursor, as: UInt64.self)
            cursor += MemoryLayout<UInt64>.size
        }

        let isDirectory = objType == UInt32(VDIR.rawValue)
        let isSymlink = objType == UInt32(VLNK.rawValue)
        let isRegularFile = objType == UInt32(VREG.rawValue)
        let childPath = Self.joinPath(directoryPath, child: name)

        return Self.buildMetadata(
            name: name,
            path: childPath,
            isRegularFile: isRegularFile,
            isDirectory: isDirectory,
            isSymlink: isSymlink,
            rawAllocatedBytes: UInt64(max(0, rawAllocSize)),
            rawLogicalBytes: UInt64(max(0, rawDataLength)),
            deviceID: deviceID,
            inode: inode,
            linkCount: linkCount,
            flags: flags,
            extFlags: extFlags,
            modificationDate: modTime,
            lastAccessDate: accTime
        )
    }

    private func listDirectoryPosixFallback(at directoryPath: String) throws -> DirectoryListing {
        guard let dir = opendir(directoryPath) else {
            let err = errno
            if err == EACCES || err == EPERM {
                return DirectoryListing(
                    entries: [],
                    unreadableReason: "Permission denied (Full Disk Access may be required)"
                )
            }
            if err == ENOENT || err == ENOTDIR {
                throw PlatformError.itemNotFound(path: directoryPath)
            }
            throw PlatformError.operationFailed(
                message: "opendir failed for \(directoryPath): \(String(cString: strerror(err)))"
            )
        }
        defer { closedir(dir) }

        let dfd = dirfd(dir)
        var entries: [FileEntryMetadata] = []

        while let entryPtr = readdir(dir) {
            let name = withUnsafePointer(to: &entryPtr.pointee.d_name) { ptr in
                ptr.withMemoryRebound(to: CChar.self, capacity: Int(MAXNAMLEN) + 1) { cStr in
                    String(cString: cStr)
                }
            }
            if name.isEmpty || name == "." || name == ".." {
                continue
            }

            var st = stat()
            if fstatat(dfd, name, &st, AT_SYMLINK_NOFOLLOW) != 0 {
                continue
            }

            let childPath = Self.joinPath(directoryPath, child: name)
            entries.append(Self.metadata(from: st, name: name, path: childPath, extFlags: 0))
        }

        return DirectoryListing(entries: entries)
    }

    // MARK: - Single Item Stat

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
        let extFlags = Self.fetchExtendedFlags(at: normalized)
        return Self.metadata(from: st, name: name, path: normalized, extFlags: extFlags, verifyPackageResource: true)
    }

    private static func fetchExtendedFlags(at path: String) -> UInt64 {
        var list = attrlist()
        list.bitmapcount = UInt16(ATTR_BIT_MAP_COUNT)
        list.commonattr = UInt32(ATTR_CMN_RETURNED_ATTRS)
        list.forkattr = UInt32(ATTR_CMNEXT_EXT_FLAGS)

        // Kernel packs attributes at 4-byte boundaries (UInt32 + attribute_set_t + UInt64 = 32 bytes).
        let bufSize = MemoryLayout<UInt32>.size + MemoryLayout<attribute_set_t>.size + MemoryLayout<UInt64>.size
        let buf = UnsafeMutableRawBufferPointer.allocate(byteCount: bufSize, alignment: 4)
        defer { buf.deallocate() }

        guard let base = buf.baseAddress else { return 0 }
        let status = getattrlist(
            path,
            &list,
            base,
            bufSize,
            UInt32(FSOPT_NOFOLLOW | FSOPT_ATTR_CMN_EXTENDED)
        )
        guard status == 0 else { return 0 }

        let raw = UnsafeRawBufferPointer(buf)
        let returned = raw.loadUnaligned(fromByteOffset: MemoryLayout<UInt32>.size, as: attribute_set_t.self)
        guard (returned.forkattr & UInt32(ATTR_CMNEXT_EXT_FLAGS)) != 0 else { return 0 }
        return raw.loadUnaligned(
            fromByteOffset: MemoryLayout<UInt32>.size + MemoryLayout<attribute_set_t>.size,
            as: UInt64.self
        )
    }

    private static func metadata(
        from st: stat,
        name: String,
        path: String,
        extFlags: UInt64,
        verifyPackageResource: Bool = false
    ) -> FileEntryMetadata {
        let fileType = st.st_mode & S_IFMT
        let isRegularFile = fileType == S_IFREG
        let isDirectory = fileType == S_IFDIR
        let isSymlink = fileType == S_IFLNK
        let allocated = isRegularFile ? UInt64(max(0, st.st_blocks)) * 512 : 0
        let logical = isRegularFile ? UInt64(max(0, st.st_size)) : 0

        return buildMetadata(
            name: name,
            path: path,
            isRegularFile: isRegularFile,
            isDirectory: isDirectory,
            isSymlink: isSymlink,
            rawAllocatedBytes: allocated,
            rawLogicalBytes: logical,
            deviceID: UInt64(UInt32(bitPattern: st.st_dev)),
            inode: UInt64(st.st_ino),
            linkCount: UInt32(st.st_nlink),
            flags: st.st_flags,
            extFlags: extFlags,
            modificationDate: timeInterval(from: st.st_mtimespec),
            lastAccessDate: timeInterval(from: st.st_atimespec),
            verifyPackageResource: verifyPackageResource
        )
    }

    private static func buildMetadata(
        name: String,
        path: String,
        isRegularFile: Bool,
        isDirectory: Bool,
        isSymlink: Bool,
        rawAllocatedBytes: UInt64,
        rawLogicalBytes: UInt64,
        deviceID: UInt64,
        inode: UInt64,
        linkCount: UInt32,
        flags: UInt32,
        extFlags: UInt64,
        modificationDate: TimeInterval,
        lastAccessDate: TimeInterval,
        verifyPackageResource: Bool = false
    ) -> FileEntryMetadata {
        let isCloudPlaceholder = (flags & UInt32(SF_DATALESS)) != 0
        let isHidden = name.hasPrefix(".") || (flags & UInt32(UF_HIDDEN)) != 0

        let allocatedSize: UInt64 = (isRegularFile && !isCloudPlaceholder) ? rawAllocatedBytes : 0
        let logicalSize: UInt64 = isRegularFile ? rawLogicalBytes : 0

        let isCompressed = (flags & UInt32(UF_COMPRESSED)) != 0
        let isClone = (extFlags & UInt64(EF_MAY_SHARE_BLOCKS)) != 0
        let isSparse = isRegularFile && !isCloudPlaceholder && allocatedSize < logicalSize
        let isCloneOrSparse = isRegularFile && !isCloudPlaceholder && (isSparse || isCompressed || isClone)

        var isPackage = false
        if isDirectory && !isSymlink {
            if isKnownPackageExtension(name) {
                isPackage = true
            } else if verifyPackageResource {
                let rv = try? URL(fileURLWithPath: path).resourceValues(forKeys: [.isPackageKey])
                isPackage = rv?.isPackage ?? false
            }
        }

        return FileEntryMetadata(
            name: name,
            path: path,
            allocatedSize: allocatedSize,
            logicalSize: logicalSize,
            deviceID: deviceID,
            inode: inode,
            linkCount: linkCount,
            isDirectory: isDirectory,
            isSymlink: isSymlink,
            isPackage: isPackage,
            isHidden: isHidden,
            isCloudPlaceholder: isCloudPlaceholder,
            isCloneOrSparse: isCloneOrSparse,
            modificationDate: modificationDate,
            lastAccessDate: lastAccessDate
        )
    }

    private static func isKnownPackageExtension(_ name: String) -> Bool {
        guard let dot = name.lastIndex(of: ".") else { return false }
        let ext = name[name.index(after: dot)...].lowercased()
        return packageExtensions.contains(ext)
    }

    // MARK: - Firmlink / Duplicate Mount Detection

    public func isFirmlinkedDuplicate(path: String, rootPath: String) -> Bool {
        let normalizedRoot = Self.normalizePath(rootPath)
        guard normalizedRoot == "/" else {
            return false
        }

        let normalizedPath = Self.normalizePath(path)
        for prefix in Self.firmlinkedSystemPrefixes {
            if Self.matchesPathOrDescendant(normalizedPath, prefix: prefix) {
                return true
            }
        }

        // Skip /Volumes/<startup-volume> when it points back to "/" (e.g. /Volumes/Macintosh HD).
        if normalizedPath.hasPrefix("/Volumes/") {
            let components = normalizedPath.split(separator: "/")
            if components.count >= 2 {
                let volumeMount = "/Volumes/\(components[1])"
                let resolved = URL(fileURLWithPath: volumeMount).resolvingSymlinksInPath().path
                if resolved == "/" || volumeMount == "/Volumes/Macintosh HD" {
                    return true
                }
            }
        }

        return false
    }

    // MARK: - File-In-Use & App Ownership

    public func isFileInUse(at path: String) -> Bool {
        let normalized = Self.normalizePath(path)
        guard exists(at: normalized) else { return false }

        // Fast path for running .app bundles via LaunchServices.
        if normalized.lowercased().hasSuffix(".app") {
            for app in NSWorkspace.shared.runningApplications {
                if app.bundleURL?.path == normalized {
                    return true
                }
            }
        }

        // Best-effort lsof check with strict short timeout so bulk/UI flows never hang.
        guard FileManager.default.isExecutableFile(atPath: "/usr/sbin/lsof") else {
            return false
        }

        let result = Self.runProcess(
            executablePath: "/usr/sbin/lsof",
            arguments: ["-F", "p", "-n", "-P", "--", normalized],
            timeoutSeconds: 1.5
        )
        guard let output = result.stdout, !output.isEmpty else {
            return false
        }

        let currentPID = String(getpid())
        for line in output.split(separator: "\n") where line.hasPrefix("p") {
            let pid = line.dropFirst()
            if !pid.isEmpty && pid != currentPID {
                return true
            }
        }
        return false
    }

    public func ownerAppName(for path: String) -> String? {
        let normalized = Self.normalizePath(path)
        let components = (normalized as NSString).pathComponents

        // 1. Inside or pointing to a .app bundle.
        for (idx, component) in components.enumerated() where component.lowercased().hasSuffix(".app") {
            let appPath = NSString.path(withComponents: Array(components.prefix(idx + 1)))
            if let displayName = Self.appDisplayName(atBundlePath: appPath) {
                return displayName
            }
            return String(component.dropLast(4))
        }

        // 2. Inspect well-known macOS Library locations.
        guard let libraryIndex = components.firstIndex(of: "Library"),
              libraryIndex + 2 < components.count
        else {
            return nil
        }

        let category = components[libraryIndex + 1]
        let identifierOrName = components[libraryIndex + 2]

        switch category {
        case "Containers", "Application Scripts", "HTTPStorages", "WebKit":
            return resolveDisplayNameOrIdentifier(identifierOrName)
        case "Group Containers":
            let cleaned = Self.stripTeamPrefix(from: identifierOrName)
            return resolveDisplayNameOrIdentifier(cleaned)
        case "Saved Application State":
            let stripped = identifierOrName.hasSuffix(".savedState")
                ? String(identifierOrName.dropLast(".savedState".count))
                : identifierOrName
            return resolveDisplayNameOrIdentifier(stripped)
        case "Application Support", "Caches", "Logs":
            return resolveDisplayNameOrIdentifier(identifierOrName)
        case "Preferences":
            let stripped = identifierOrName.hasSuffix(".plist")
                ? String(identifierOrName.dropLast(".plist".count))
                : identifierOrName
            return resolveDisplayNameOrIdentifier(stripped)
        default:
            return nil
        }
    }

    private func resolveDisplayNameOrIdentifier(_ candidate: String) -> String? {
        guard !candidate.isEmpty else { return nil }
        if candidate.contains("."),
           let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: candidate) {
            return Self.appDisplayName(atBundlePath: appURL.path)
                ?? appURL.deletingPathExtension().lastPathComponent
        }
        return candidate
    }

    public func isAppInstalled(bundleIdentifier: String?, appName: String?) -> Bool {
        let trimmedBundleID = bundleIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedAppName = appName?.trimmingCharacters(in: .whitespacesAndNewlines)

        if let bundleID = trimmedBundleID, !bundleID.isEmpty {
            if NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) != nil {
                return true
            }
        }

        let appDirs = [
            "/Applications",
            "\(homeDirectoryPath)/Applications",
            "/System/Applications",
            "/System/Applications/Utilities"
        ]

        let targetAppFileName: String? = trimmedAppName.flatMap { name in
            guard !name.isEmpty else { return nil }
            return name.lowercased().hasSuffix(".app") ? name : "\(name).app"
        }

        for dir in appDirs {
            if let fileName = targetAppFileName,
               exists(at: Self.joinPath(dir, child: fileName)) {
                return true
            }

            guard let contents = try? FileManager.default.contentsOfDirectory(atPath: dir) else {
                continue
            }
            for item in contents {
                let itemPath = Self.joinPath(dir, child: item)
                if item.lowercased().hasSuffix(".app") {
                    if Self.bundleMatches(at: itemPath, bundleID: trimmedBundleID, appName: trimmedAppName) {
                        return true
                    }
                } else {
                    // Check one subfolder level (e.g. /Applications/Utilities/...)
                    var isSubdir: ObjCBool = false
                    if FileManager.default.fileExists(atPath: itemPath, isDirectory: &isSubdir),
                       isSubdir.boolValue,
                       let subItems = try? FileManager.default.contentsOfDirectory(atPath: itemPath) {
                        for subItem in subItems where subItem.lowercased().hasSuffix(".app") {
                            let subPath = Self.joinPath(itemPath, child: subItem)
                            if Self.bundleMatches(at: subPath, bundleID: trimmedBundleID, appName: trimmedAppName) {
                                return true
                            }
                        }
                    }
                }
            }
        }

        return false
    }

    // MARK: - Byte Reading & File Operations

    public func readBytes(at path: String, offset: UInt64, count: Int) throws -> Data {
        guard count > 0 else { return Data() }

        var st = stat()
        if lstat(path, &st) != 0 {
            let err = errno
            if err == EACCES || err == EPERM {
                throw PlatformError.permissionDenied(path: path)
            }
            if err == ENOENT || err == ENOTDIR {
                throw PlatformError.itemNotFound(path: path)
            }
            throw PlatformError.operationFailed(
                message: "Cannot stat \(path): \(String(cString: strerror(err)))"
            )
        }

        if (st.st_flags & UInt32(SF_DATALESS)) != 0 {
            throw PlatformError.operationFailed(
                message: "Cannot read dataless cloud placeholder without triggering download: \(path)"
            )
        }

        let handle = try FileHandle(forReadingFrom: URL(fileURLWithPath: path))
        defer { try? handle.close() }
        try handle.seek(toOffset: offset)
        return try handle.read(upToCount: count) ?? Data()
    }

    public func moveItem(from sourcePath: String, to destinationPath: String) throws {
        guard exists(at: sourcePath) else {
            throw PlatformError.itemNotFound(path: sourcePath)
        }

        let destURL = URL(fileURLWithPath: destinationPath)
        let parentURL = destURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: parentURL, withIntermediateDirectories: true)

        do {
            try FileManager.default.moveItem(atPath: sourcePath, toPath: destinationPath)
        } catch let error as NSError {
            throw Self.mapCocoaError(error, path: sourcePath)
        }
    }

    public func compressItem(at sourcePath: String, to archivePath: String) throws {
        guard exists(at: sourcePath) else {
            throw PlatformError.itemNotFound(path: sourcePath)
        }

        let archiveURL = URL(fileURLWithPath: archivePath)
        try FileManager.default.createDirectory(
            at: archiveURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        let lowerArchive = archivePath.lowercased()
        let executable: String
        let arguments: [String]

        if lowerArchive.hasSuffix(".tar.gz") || lowerArchive.hasSuffix(".tgz") {
            let sourceURL = URL(fileURLWithPath: sourcePath)
            executable = "/usr/bin/tar"
            arguments = [
                "-czf", archivePath,
                "-C", sourceURL.deletingLastPathComponent().path,
                sourceURL.lastPathComponent
            ]
        } else {
            executable = "/usr/bin/ditto"
            arguments = ["-c", "-k", "--sequesterRsrc", "--keepParent", sourcePath, archivePath]
        }

        let result = Self.runProcess(executablePath: executable, arguments: arguments, timeoutSeconds: 300)
        if result.timedOut {
            throw PlatformError.operationFailed(message: "Compression timed out for \(sourcePath)")
        }
        if result.exitCode != 0 {
            let detail = result.stderr?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "exit code \(result.exitCode)"
            throw PlatformError.operationFailed(message: "Failed to compress \(sourcePath): \(detail)")
        }
    }

    public func exists(at path: String) -> Bool {
        var st = stat()
        return lstat(path, &st) == 0
    }

    // MARK: - Internal Helpers

    private static func normalizePath(_ path: String) -> String {
        guard path != "/" else { return "/" }
        var normalized = (path as NSString).standardizingPath
        while normalized.count > 1 && normalized.hasSuffix("/") {
            normalized.removeLast()
        }
        return normalized
    }

    private static func joinPath(_ directory: String, child: String) -> String {
        if directory == "/" {
            return "/\(child)"
        }
        if directory.hasSuffix("/") {
            return "\(directory)\(child)"
        }
        return "\(directory)/\(child)"
    }

    private static func matchesPathOrDescendant(_ path: String, prefix: String) -> Bool {
        path == prefix || path.hasPrefix("\(prefix)/")
    }

    private static func timeInterval(from ts: timespec) -> TimeInterval {
        TimeInterval(ts.tv_sec) + TimeInterval(ts.tv_nsec) / 1_000_000_000.0
    }

    private static func stripTeamPrefix(from groupID: String) -> String {
        // Group containers often look like "UBF8T346G9.com.microsoft.Word" or "group.com.vendor.App"
        if groupID.hasPrefix("group.") {
            return String(groupID.dropFirst("group.".count))
        }
        if let dotIdx = groupID.firstIndex(of: "."),
           groupID.distance(from: groupID.startIndex, to: dotIdx) == 10 {
            return String(groupID[groupID.index(after: dotIdx)...])
        }
        return groupID
    }

    private static func appDisplayName(atBundlePath bundlePath: String) -> String? {
        let infoPlistPath = joinPath(bundlePath, child: "Contents/Info.plist")
        guard let dict = NSDictionary(contentsOfFile: infoPlistPath) else { return nil }
        if let display = dict["CFBundleDisplayName"] as? String, !display.isEmpty {
            return display
        }
        if let name = dict["CFBundleName"] as? String, !name.isEmpty {
            return name
        }
        return nil
    }

    private static func bundleMatches(at bundlePath: String, bundleID: String?, appName: String?) -> Bool {
        if let appName, !appName.isEmpty {
            let base = (bundlePath as NSString).lastPathComponent
            let withoutExt = base.lowercased().hasSuffix(".app") ? String(base.dropLast(4)) : base
            if withoutExt.caseInsensitiveCompare(appName) == .orderedSame {
                return true
            }
        }

        let infoPlistPath = joinPath(bundlePath, child: "Contents/Info.plist")
        guard let dict = NSDictionary(contentsOfFile: infoPlistPath) else { return false }

        if let bundleID, !bundleID.isEmpty,
           let plistBundleID = dict["CFBundleIdentifier"] as? String,
           plistBundleID.caseInsensitiveCompare(bundleID) == .orderedSame {
            return true
        }
        if let appName, !appName.isEmpty {
            for key in ["CFBundleDisplayName", "CFBundleName"] {
                if let value = dict[key] as? String,
                   value.caseInsensitiveCompare(appName) == .orderedSame {
                    return true
                }
            }
        }
        return false
    }

    static func mapCocoaError(_ error: NSError, path: String) -> PlatformError {
        if error.domain == NSCocoaErrorDomain {
            switch error.code {
            case NSFileReadNoPermissionError, NSFileWriteNoPermissionError:
                return .permissionDenied(path: path)
            case NSFileNoSuchFileError, NSFileReadNoSuchFileError:
                return .itemNotFound(path: path)
            case NSFileWriteVolumeReadOnlyError:
                return .readOnlyVolume(path: path)
            default:
                break
            }
        }
        if error.domain == NSPOSIXErrorDomain {
            if error.code == Int(EACCES) || error.code == Int(EPERM) {
                return .permissionDenied(path: path)
            }
            if error.code == Int(ENOENT) {
                return .itemNotFound(path: path)
            }
            if error.code == Int(EROFS) {
                return .readOnlyVolume(path: path)
            }
        }
        return .operationFailed(message: error.localizedDescription)
    }

    private struct ProcessOutput {
        let exitCode: Int32
        let stdout: String?
        let stderr: String?
        let timedOut: Bool
    }

    private static func runProcess(
        executablePath: String,
        arguments: [String],
        timeoutSeconds: TimeInterval
    ) -> ProcessOutput {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executablePath)
        process.arguments = arguments

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        let stdoutLock = OSAllocatedUnfairLock(initialState: Data())
        let stderrLock = OSAllocatedUnfairLock(initialState: Data())
        let group = DispatchGroup()

        let semaphore = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in
            semaphore.signal()
        }

        do {
            try process.run()
        } catch {
            return ProcessOutput(exitCode: -1, stdout: nil, stderr: error.localizedDescription, timedOut: false)
        }

        group.enter()
        DispatchQueue.global(qos: .utility).async {
            let data = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
            stdoutLock.withLock { $0 = data }
            group.leave()
        }

        group.enter()
        DispatchQueue.global(qos: .utility).async {
            let data = stderrPipe.fileHandleForReading.readDataToEndOfFile()
            stderrLock.withLock { $0 = data }
            group.leave()
        }

        let waitResult = semaphore.wait(timeout: .now() + timeoutSeconds)
        if waitResult == .timedOut {
            process.terminate()
            _ = semaphore.wait(timeout: .now() + 0.2)
            try? stdoutPipe.fileHandleForReading.close()
            try? stderrPipe.fileHandleForReading.close()
            return ProcessOutput(exitCode: -1, stdout: nil, stderr: "Timed out", timedOut: true)
        }

        group.wait()
        let stdoutData = stdoutLock.withLock { $0 }
        let stderrData = stderrLock.withLock { $0 }
        return ProcessOutput(
            exitCode: process.terminationStatus,
            stdout: String(data: stdoutData, encoding: .utf8),
            stderr: String(data: stderrData, encoding: .utf8),
            timedOut: false
        )
    }
}
