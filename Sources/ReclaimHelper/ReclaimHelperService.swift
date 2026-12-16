import Darwin
import Foundation
import Security

/// XPC protocol implemented by `ReclaimHelper`.
/// Explicitly named `ReclaimHelperXPCProtocol` in Objective-C so `NSXPCInterface` matches across targets.
@objc(ReclaimHelperXPCProtocol)
public protocol ReclaimHelperXPCProtocol {
    func getVersion(reply: @escaping @Sendable (String?) -> Void)
    func deleteProtectedItem(atPath path: String, reply: @escaping @Sendable (Bool, String?) -> Void)
    func deleteLocalSnapshot(named name: String, mountPath: String, reply: @escaping @Sendable (Bool, String?) -> Void)
}

/// Core privileged operations and security validation for the `ReclaimHelper` LaunchDaemon.
final class ReclaimHelperService: NSObject, ReclaimHelperXPCProtocol, NSXPCListenerDelegate, Sendable {
    static let version = "1.0.0"
    static let machServiceName = "com.sunnysahsi.reclaim.helper"
    static let allowedClientBundleIdentifier = "com.sunnysahsi.reclaim"

    /// Paths whose subtrees (exact path and any descendants) must never be deleted, even as root.
    static let protectedSubtreeDenylist: [String] = [
        "/System",
        "/usr",
        "/bin",
        "/sbin",
        "/etc",
        "/private/etc",
        "/private/var/db",
        "/private/var/vm",
        "/Library/Apple",
        "/Library/Extensions",
        "/Library/Security",
        "/dev",
        "/cores"
    ]

    /// Exact directory paths that must never be deleted themselves (while safe subdirectories like `/var/log` may exist).
    static let protectedExactDenylist: Set<String> = [
        "/",
        "/var",
        "/private/var"
    ]

    private let helperTeamIdentifier: String?

    override init() {
        self.helperTeamIdentifier = Self.currentProcessTeamIdentifier()
        super.init()
    }

    // MARK: - NSXPCListenerDelegate

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection newConnection: NSXPCConnection) -> Bool {
        guard let verifiedIdentifier = validateConnectingClient(newConnection) else {
            return false
        }

        // Pin the connection to the validated identifier for all subsequent messages.
        let escapedID = verifiedIdentifier.replacingOccurrences(of: "\"", with: "\\\"")
        newConnection.setCodeSigningRequirement("identifier \"\(escapedID)\"")

        newConnection.exportedInterface = NSXPCInterface(with: ReclaimHelperXPCProtocol.self)
        newConnection.exportedObject = self
        newConnection.resume()
        return true
    }

    // MARK: - ReclaimHelperXPCProtocol

    func getVersion(reply: @escaping @Sendable (String?) -> Void) {
        reply(Self.version)
    }

    func deleteProtectedItem(atPath path: String, reply: @escaping @Sendable (Bool, String?) -> Void) {
        if let denialReason = Self.validateDeletionPath(path) {
            reply(false, denialReason)
            return
        }

        let normalized = Self.normalizePath(path)
        var st = stat()
        guard lstat(normalized, &st) == 0 else {
            let err = errno
            if err == ENOENT || err == ENOTDIR {
                reply(false, "Item not found at \(normalized)")
            } else {
                reply(false, "Cannot access \(normalized): \(String(cString: strerror(err)))")
            }
            return
        }

        do {
            try FileManager.default.removeItem(atPath: normalized)
            reply(true, nil)
        } catch {
            reply(false, "Failed to remove \(normalized): \(error.localizedDescription)")
        }
    }

    func deleteLocalSnapshot(named name: String, mountPath: String, reply: @escaping @Sendable (Bool, String?) -> Void) {
        let normalizedMount = Self.normalizePath(mountPath)
        guard normalizedMount.hasPrefix("/") else {
            reply(false, "Mount path must be absolute")
            return
        }

        var st = stat()
        guard lstat(normalizedMount, &st) == 0, (st.st_mode & S_IFMT) == S_IFDIR else {
            reply(false, "Invalid mount path: \(normalizedMount)")
            return
        }

        guard let dateSuffix = Self.extractValidatedSnapshotDate(from: name) else {
            reply(false, "Invalid Time Machine snapshot name: \(name)")
            return
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/tmutil")
        // `tmutil deletelocalsnapshots` accepts either <mount_point> OR <snapshot_date>.
        process.arguments = ["deletelocalsnapshots", dateSuffix]
        process.standardInput = FileHandle.nullDevice

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            reply(false, "Failed to invoke tmutil: \(error.localizedDescription)")
            return
        }

        if process.terminationStatus == 0 {
            reply(true, nil)
        } else {
            let stderrData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
            let stdoutData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
            let errText = String(data: stderrData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let outText = String(data: stdoutData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let detail = [errText, outText].compactMap { $0 }.first(where: { !$0.isEmpty })
                ?? "tmutil exited with status \(process.terminationStatus)"
            reply(false, detail)
        }
    }

    // MARK: - Path & Snapshot Validation

    static func validateDeletionPath(_ rawPath: String) -> String? {
        guard !rawPath.isEmpty else {
            return "Path must not be empty"
        }
        guard rawPath.hasPrefix("/") else {
            return "Path must be absolute: \(rawPath)"
        }
        guard !rawPath.contains("\0") else {
            return "Path contains invalid null byte"
        }

        let normalized = normalizePath(rawPath)
        let resolvedCandidates = Self.candidatePathsForValidation(normalized)

        for candidate in resolvedCandidates {
            if protectedExactDenylist.contains(candidate) {
                return "Refusing to delete protected system path: \(candidate)"
            }
            for deniedPrefix in protectedSubtreeDenylist {
                if candidate == deniedPrefix || candidate.hasPrefix("\(deniedPrefix)/") {
                    return "Refusing to delete protected system path: \(candidate)"
                }
            }
        }

        return nil
    }

    static func extractValidatedSnapshotDate(from snapshotName: String) -> String? {
        let trimmed = snapshotName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 128 else {
            return nil
        }

        // Strict ASCII allowlist so no control characters or shell metacharacters are ever accepted.
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789.-_")
        guard trimmed.unicodeScalars.allSatisfy({ allowed.contains($0) }) else {
            return nil
        }

        let prefix = "com.apple.TimeMachine."
        let candidateDate: String
        if trimmed.hasPrefix(prefix) {
            let remainder = String(trimmed.dropFirst(prefix.count))
            guard let firstPart = remainder.split(separator: ".", omittingEmptySubsequences: false).first,
                  !firstPart.isEmpty
            else {
                return nil
            }
            candidateDate = String(firstPart)
        } else {
            candidateDate = trimmed
        }

        guard isValidSnapshotTimestamp(candidateDate) else {
            return nil
        }
        return candidateDate
    }

    private static func isValidSnapshotTimestamp(_ value: String) -> Bool {
        // Expected format: YYYY-MM-DD-HHMMSS (17 characters)
        let bytes = Array(value.utf8)
        guard bytes.count == 17 else { return false }
        let dashIndices: Set<Int> = [4, 7, 10]
        for (idx, byte) in bytes.enumerated() {
            if dashIndices.contains(idx) {
                if byte != 0x2D { return false } // '-'
            } else {
                if byte < 0x30 || byte > 0x39 { return false } // '0'...'9'
            }
        }
        return true
    }

    private static func normalizePath(_ path: String) -> String {
        guard path != "/" else { return "/" }
        var normalized = (path as NSString).standardizingPath
        while normalized.count > 1 && normalized.hasSuffix("/") {
            normalized.removeLast()
        }
        return normalized
    }

    private static func candidatePathsForValidation(_ normalized: String) -> [String] {
        var candidates: [String] = [normalized]

        // Resolve realpath for the path itself if it exists (catches symlinks like /var/db -> /private/var/db),
        // and also resolve the parent directory's realpath so symlinks in ancestors cannot bypass the denylist.
        if let resolved = realpathString(normalized), resolved != normalized {
            candidates.append(resolved)
        }

        let parent = (normalized as NSString).deletingLastPathComponent
        let last = (normalized as NSString).lastPathComponent
        if !parent.isEmpty, let resolvedParent = realpathString(parent) {
            let combined = resolvedParent == "/" ? "/\(last)" : "\(resolvedParent)/\(last)"
            if !candidates.contains(combined) {
                candidates.append(combined)
            }
        }

        return candidates
    }

    private static func realpathString(_ path: String) -> String? {
        guard let cResolved = Darwin.realpath(path, nil) else {
            return nil
        }
        defer { free(cResolved) }
        return String(cString: cResolved)
    }

    // MARK: - Client Code Signing Validation

    private func validateConnectingClient(_ connection: NSXPCConnection) -> String? {
        guard let guestCode = copyGuestCode(for: connection) else {
            return nil
        }

        guard SecCodeCheckValidity(guestCode, SecCSFlags(), nil) == errSecSuccess else {
            return nil
        }

        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(guestCode, SecCSFlags(), &staticCode) == errSecSuccess,
              let staticCode
        else {
            return nil
        }

        var infoRef: CFDictionary?
        guard SecCodeCopySigningInformation(
            staticCode,
            SecCSFlags(rawValue: kSecCSSigningInformation),
            &infoRef
        ) == errSecSuccess,
              let info = infoRef as? [String: Any],
              let signingIdentifier = info[kSecCodeInfoIdentifier as String] as? String
        else {
            return nil
        }

        let clientTeamID = info[kSecCodeInfoTeamIdentifier as String] as? String

        if signingIdentifier == Self.allowedClientBundleIdentifier {
            if let helperTeamIdentifier, !helperTeamIdentifier.isEmpty {
                guard clientTeamID == helperTeamIdentifier else {
                    return nil
                }
            }
            return signingIdentifier
        }

        if let helperTeamIdentifier,
           !helperTeamIdentifier.isEmpty,
           clientTeamID == helperTeamIdentifier,
           signingIdentifier.hasPrefix("com.sunnysahsi.reclaim.") {
            return signingIdentifier
        }

        return nil
    }

    private func copyGuestCode(for connection: NSXPCConnection) -> SecCode? {
        if let auditValue = connection.value(forKey: "auditToken") as? NSValue {
            var tokenData = Data(count: MemoryLayout<audit_token_t>.size)
            let copied = tokenData.withUnsafeMutableBytes { rawBuffer -> Bool in
                guard let base = rawBuffer.baseAddress,
                      rawBuffer.count == MemoryLayout<audit_token_t>.size
                else {
                    return false
                }
                auditValue.getValue(base, size: MemoryLayout<audit_token_t>.size)
                return true
            }
            if copied {
                let attrs = [kSecGuestAttributeAudit: tokenData] as CFDictionary
                var code: SecCode?
                if SecCodeCopyGuestWithAttributes(nil, attrs, SecCSFlags(), &code) == errSecSuccess,
                   let code {
                    return code
                }
            }
        }

        let pid = connection.processIdentifier
        guard pid > 0 else { return nil }
        let pidAttrs = [kSecGuestAttributePid: NSNumber(value: pid)] as CFDictionary
        var pidCode: SecCode?
        guard SecCodeCopyGuestWithAttributes(nil, pidAttrs, SecCSFlags(), &pidCode) == errSecSuccess else {
            return nil
        }
        return pidCode
    }

    private static func currentProcessTeamIdentifier() -> String? {
        var selfCode: SecCode?
        guard SecCodeCopySelf(SecCSFlags(), &selfCode) == errSecSuccess,
              let selfCode
        else {
            return nil
        }

        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(selfCode, SecCSFlags(), &staticCode) == errSecSuccess,
              let staticCode
        else {
            return nil
        }

        var infoRef: CFDictionary?
        guard SecCodeCopySigningInformation(
            staticCode,
            SecCSFlags(rawValue: kSecCSSigningInformation),
            &infoRef
        ) == errSecSuccess,
              let info = infoRef as? [String: Any]
        else {
            return nil
        }

        return info[kSecCodeInfoTeamIdentifier as String] as? String
    }
}
