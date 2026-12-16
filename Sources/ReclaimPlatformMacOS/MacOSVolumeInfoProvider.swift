import Foundation
import os
import PlatformAbstraction

/// macOS implementation of `VolumeInfoProvider` using `FileManager` volume resource values and `tmutil`.
public struct MacOSVolumeInfoProvider: VolumeInfoProvider, Sendable {
    private static let volumeKeys: Set<URLResourceKey> = [
        .volumeNameKey,
        .volumeTotalCapacityKey,
        .volumeAvailableCapacityKey,
        .volumeAvailableCapacityForImportantUsageKey,
        .volumeLocalizedFormatDescriptionKey,
        .volumeIsInternalKey,
        .volumeIsReadOnlyKey,
        .volumeIsRootFileSystemKey
    ]

    private static let ignoredSystemVolumePrefixes: [String] = [
        "/System/Volumes/Data",
        "/System/Volumes/VM",
        "/System/Volumes/Preboot",
        "/System/Volumes/Update",
        "/System/Volumes/xarts",
        "/System/Volumes/iSCPreboot",
        "/System/Volumes/Hardware"
    ]

    public init() {}

    public func listVolumes() throws -> [VolumeInfo] {
        let urls = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: Array(Self.volumeKeys),
            options: [.skipHiddenVolumes]
        ) ?? []

        var volumesByMountPath: [String: VolumeInfo] = [:]

        for url in urls {
            let mountPath = url.path
            if Self.isIgnoredSystemMount(mountPath) {
                continue
            }
            guard let info = Self.buildVolumeInfo(from: url) else {
                continue
            }
            volumesByMountPath[info.mountPath] = info
        }

        // Ensure "/" is present if the OS returned /System/Volumes/Data without "/".
        if volumesByMountPath["/"] == nil {
            let rootURL = URL(fileURLWithPath: "/")
            if let rootInfo = Self.buildVolumeInfo(from: rootURL) {
                volumesByMountPath["/"] = rootInfo
            }
        }

        return volumesByMountPath.values.sorted { lhs, rhs in
            if lhs.isStartupVolume != rhs.isStartupVolume {
                return lhs.isStartupVolume
            }
            return lhs.mountPath < rhs.mountPath
        }
    }

    public func volumeInfo(for path: String) throws -> VolumeInfo? {
        let url = URL(fileURLWithPath: path)
        if let values = try? url.resourceValues(forKeys: [.volumeURLKey]),
           let volumeURL = values.volume {
            let normalizedMount = Self.canonicalMountPath(volumeURL.path)
            if let cached = try listVolumes().first(where: { $0.mountPath == normalizedMount }) {
                return cached
            }
            return Self.buildVolumeInfo(from: URL(fileURLWithPath: normalizedMount))
        }

        let volumes = try listVolumes()
        let normalizedPath = (path as NSString).standardizingPath
        return volumes
            .filter { volume in
                volume.mountPath == "/" ||
                normalizedPath == volume.mountPath ||
                normalizedPath.hasPrefix("\(volume.mountPath)/")
            }
            .max(by: { $0.mountPath.count < $1.mountPath.count })
    }

    public func listLocalSnapshots(for mountPath: String) async throws -> [LocalSnapshotInfo] {
        let normalizedMount = Self.canonicalMountPath(mountPath)
        guard FileManager.default.fileExists(atPath: normalizedMount) else {
            throw PlatformError.itemNotFound(path: normalizedMount)
        }

        let result = await Self.runAsyncProcess(
            executablePath: "/usr/bin/tmutil",
            arguments: ["listlocalsnapshots", normalizedMount],
            timeoutSeconds: 10
        )

        if result.timedOut {
            throw PlatformError.operationFailed(message: "tmutil listlocalsnapshots timed out for \(normalizedMount)")
        }

        if result.exitCode != 0 {
            let errText = (result.stderr + "\n" + result.stdout).lowercased()
            // Volumes that don't support APFS snapshots (e.g. exFAT/FAT32) should return empty list.
            if errText.contains("not supported") || errText.contains("no snapshots") || errText.contains("unable to locate") {
                return []
            }
            throw PlatformError.operationFailed(
                message: "tmutil listlocalsnapshots failed: \(result.stderr.trimmingCharacters(in: .whitespacesAndNewlines))"
            )
        }

        return Self.parseLocalSnapshots(from: result.stdout, mountPath: normalizedMount)
    }

    public func timeMachineStatus() async -> TimeMachineStatus {
        let destResult = await Self.runAsyncProcess(
            executablePath: "/usr/bin/tmutil",
            arguments: ["destinationinfo", "-X"],
            timeoutSeconds: 5
        )

        let isConfigured = Self.parseDestinationConfigured(stdout: destResult.stdout, exitCode: destResult.exitCode)
        var latestDate = Self.readLatestBackupDateFromPreferences()

        if latestDate == nil && isConfigured {
            let latestResult = await Self.runAsyncProcess(
                executablePath: "/usr/bin/tmutil",
                arguments: ["latestbackup", "-t"],
                timeoutSeconds: 5
            )
            if !latestResult.timedOut && latestResult.exitCode == 0 {
                latestDate = Self.parseLatestBackupOutput(latestResult.stdout)
            }
        }

        // Fallback to local Time Machine snapshot timestamps when destination is unplugged.
        if latestDate == nil && isConfigured {
            if let snapshots = try? await listLocalSnapshots(for: "/") {
                latestDate = snapshots.compactMap(\.date).max()
            }
        }

        let daysSince: Int?
        if let latestDate {
            let days = Calendar.current.dateComponents([.day], from: latestDate, to: Date()).day
            daysSince = days.map { max(0, $0) }
        } else {
            daysSince = nil
        }

        return TimeMachineStatus(
            isConfigured: isConfigured,
            lastBackupDate: latestDate,
            daysSinceLastBackup: daysSince
        )
    }

    // MARK: - Helpers

    private static func isIgnoredSystemMount(_ mountPath: String) -> Bool {
        ignoredSystemVolumePrefixes.contains { prefix in
            mountPath == prefix || mountPath.hasPrefix("\(prefix)/")
        }
    }

    private static func canonicalMountPath(_ mountPath: String) -> String {
        if mountPath == "/System/Volumes/Data" || mountPath.hasPrefix("/System/Volumes/Data/") {
            return "/"
        }
        return mountPath
    }

    private static func buildVolumeInfo(from url: URL) -> VolumeInfo? {
        guard let rv = try? url.resourceValues(forKeys: volumeKeys) else {
            return nil
        }
        let mountPath = url.path
        let name = rv.volumeName ?? (mountPath == "/" ? "Macintosh HD" : url.lastPathComponent)
        let totalBytes = UInt64(max(0, rv.volumeTotalCapacity ?? 0))
        let availableBytes = UInt64(max(0, rv.volumeAvailableCapacity ?? 0))
        let importantBytes: UInt64
        if let imp = rv.volumeAvailableCapacityForImportantUsage {
            importantBytes = UInt64(max(0, imp))
        } else {
            importantBytes = availableBytes
        }

        let fsType = rv.volumeLocalizedFormatDescription ?? "APFS"
        let isInternal = rv.volumeIsInternal ?? true
        let isReadOnly = rv.volumeIsReadOnly ?? false
        let isStartup = (rv.volumeIsRootFileSystem ?? false) || mountPath == "/"

        return VolumeInfo(
            name: name,
            mountPath: mountPath,
            totalBytes: totalBytes,
            availableBytes: availableBytes,
            importantAvailableBytes: importantBytes,
            fileSystemType: fsType,
            isInternal: isInternal,
            isReadOnly: isReadOnly,
            isStartupVolume: isStartup
        )
    }

    private static func parseLocalSnapshots(from output: String, mountPath: String) -> [LocalSnapshotInfo] {
        var snapshots: [LocalSnapshotInfo] = []
        for rawLine in output.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }
            if line.hasPrefix("Snapshots for ") || line.hasSuffix(":") {
                continue
            }
            let parsedDate = parseSnapshotDate(from: line)
            snapshots.append(LocalSnapshotInfo(name: line, date: parsedDate, mountPath: mountPath))
        }
        return snapshots
    }

    private static func parseSnapshotDate(from snapshotName: String) -> Date? {
        // Format: com.apple.TimeMachine.2026-12-15-103045.local (or without .local)
        let prefix = "com.apple.TimeMachine."
        guard let range = snapshotName.range(of: prefix) else { return nil }
        let remainder = snapshotName[range.upperBound...]
        let token = remainder.split(separator: ".").first.map(String.init) ?? String(remainder)
        return parseTimestamp(token)
    }

    private static func parseDestinationConfigured(stdout: String, exitCode: Int32) -> Bool {
        guard exitCode == 0 else { return false }
        let trimmed = stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        if trimmed.contains("No destinations configured") {
            return false
        }
        if let data = trimmed.data(using: .utf8),
           let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
           let destinations = plist["Destinations"] as? [[String: Any]] {
            return !destinations.isEmpty
        }
        return trimmed.contains("ID") || trimmed.contains("Destinations")
    }

    private static func readLatestBackupDateFromPreferences() -> Date? {
        let plistPath = "/Library/Preferences/com.apple.TimeMachine.plist"
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: plistPath)),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let destinations = plist["Destinations"] as? [[String: Any]]
        else {
            return nil
        }

        var latest: Date?
        for dest in destinations {
            if let dates = dest["SnapshotDates"] as? [Date], let maxDate = dates.max() {
                if latest == nil || maxDate > latest! {
                    latest = maxDate
                }
            }
        }
        return latest
    }

    private static func parseLatestBackupOutput(_ output: String) -> Date? {
        for rawLine in output.split(whereSeparator: \.isNewline).reversed() {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }
            let lastComponent = (line as NSString).lastPathComponent
            if let date = parseTimestamp(lastComponent) {
                return date
            }
        }
        return nil
    }

    private static func parseTimestamp(_ value: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        return formatter.date(from: value)
    }

    private struct AsyncProcessOutput: Sendable {
        let exitCode: Int32
        let stdout: String
        let stderr: String
        let timedOut: Bool
    }

    private static func runAsyncProcess(
        executablePath: String,
        arguments: [String],
        timeoutSeconds: TimeInterval
    ) async -> AsyncProcessOutput {
        await withCheckedContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executablePath)
            process.arguments = arguments

            let stdoutPipe = Pipe()
            let stderrPipe = Pipe()
            process.standardInput = FileHandle.nullDevice
            process.standardOutput = stdoutPipe
            process.standardError = stderrPipe

            let stateLock = OSAllocatedUnfairLock(initialState: false)
            let stdoutLock = OSAllocatedUnfairLock(initialState: Data())
            let stderrLock = OSAllocatedUnfairLock(initialState: Data())
            let readGroup = DispatchGroup()

            readGroup.enter()
            DispatchQueue.global(qos: .utility).async {
                let data = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
                stdoutLock.withLock { $0 = data }
                readGroup.leave()
            }

            readGroup.enter()
            DispatchQueue.global(qos: .utility).async {
                let data = stderrPipe.fileHandleForReading.readDataToEndOfFile()
                stderrLock.withLock { $0 = data }
                readGroup.leave()
            }

            process.terminationHandler = { proc in
                readGroup.notify(queue: .global(qos: .utility)) {
                    let alreadyResumed = stateLock.withLock { resumed -> Bool in
                        if resumed { return true }
                        resumed = true
                        return false
                    }
                    guard !alreadyResumed else { return }

                    let out = String(data: stdoutLock.withLock { $0 }, encoding: .utf8) ?? ""
                    let err = String(data: stderrLock.withLock { $0 }, encoding: .utf8) ?? ""
                    continuation.resume(returning: AsyncProcessOutput(
                        exitCode: proc.terminationStatus,
                        stdout: out,
                        stderr: err,
                        timedOut: false
                    ))
                }
            }

            do {
                try process.run()
            } catch {
                let alreadyResumed = stateLock.withLock { resumed -> Bool in
                    if resumed { return true }
                    resumed = true
                    return false
                }
                if !alreadyResumed {
                    continuation.resume(returning: AsyncProcessOutput(
                        exitCode: -1,
                        stdout: "",
                        stderr: error.localizedDescription,
                        timedOut: false
                    ))
                }
                return
            }

            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeoutSeconds) {
                let shouldTimeout = stateLock.withLock { resumed -> Bool in
                    if resumed { return false }
                    resumed = true
                    return true
                }
                guard shouldTimeout else { return }

                if process.isRunning {
                    process.terminate()
                }
                try? stdoutPipe.fileHandleForReading.close()
                try? stderrPipe.fileHandleForReading.close()
                continuation.resume(returning: AsyncProcessOutput(
                    exitCode: -1,
                    stdout: "",
                    stderr: "Timed out",
                    timedOut: true
                ))
            }
        }
    }
}
