import AppKit
import Darwin
import Foundation
import PlatformAbstraction

/// macOS implementation of `PermissionsProvider` for Full Disk Access detection and Finder/Terminal actions.
public struct MacOSPermissionsProvider: PermissionsProvider, Sendable {
    private let homeDirectoryPath: String

    public init(homeDirectoryPath: String = FileManager.default.homeDirectoryForCurrentUser.path) {
        self.homeDirectoryPath = (homeDirectoryPath as NSString).standardizingPath
    }

    public func fullDiskAccessStatus() -> FDAStatus {
        let protectedFiles = [
            "\(homeDirectoryPath)/Library/Safari/Bookmarks.plist",
            "/Library/Application Support/com.apple.TCC/TCC.db",
            "/Library/Preferences/com.apple.TimeMachine.plist"
        ]
        let protectedDirectories = [
            "\(homeDirectoryPath)/Library/Mail",
            "\(homeDirectoryPath)/Library/Safari"
        ]

        var sawDenied = false

        for filePath in protectedFiles {
            switch probeFileReadability(at: filePath) {
            case .readable:
                return .granted
            case .denied:
                sawDenied = true
            case .missing:
                continue
            }
        }

        for dirPath in protectedDirectories {
            switch probeDirectoryReadability(at: dirPath) {
            case .readable:
                return .granted
            case .denied:
                sawDenied = true
            case .missing:
                continue
            }
        }

        return sawDenied ? .denied : .unknown
    }

    public func openFullDiskAccessSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") else {
            return
        }
        NSWorkspace.shared.open(url)
    }

    public func revealInFileBrowser(path: String) {
        let normalized = (path as NSString).standardizingPath
        let url = URL(fileURLWithPath: normalized)
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    public func openItem(path: String) {
        let normalized = (path as NSString).standardizingPath
        NSWorkspace.shared.open(URL(fileURLWithPath: normalized))
    }

    public func openInTerminal(path: String) {
        let normalized = (path as NSString).standardizingPath
        var isDirectory: ObjCBool = false
        let exists = FileManager.default.fileExists(atPath: normalized, isDirectory: &isDirectory)
        let targetDirectory: String
        if exists && isDirectory.boolValue {
            targetDirectory = normalized
        } else {
            targetDirectory = (normalized as NSString).deletingLastPathComponent
        }

        let targetURL = URL(fileURLWithPath: targetDirectory)
        let terminalURL =
            NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal") ??
            URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app")

        if FileManager.default.fileExists(atPath: terminalURL.path) {
            NSWorkspace.shared.open(
                [targetURL],
                withApplicationAt: terminalURL,
                configuration: NSWorkspace.OpenConfiguration()
            )
            return
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = ["-a", "Terminal", targetDirectory]
        try? process.run()
    }

    // MARK: - Readability Probes

    private enum ProbeResult {
        case readable
        case denied
        case missing
    }

    private func probeFileReadability(at path: String) -> ProbeResult {
        let fd = Darwin.open(path, O_RDONLY | O_CLOEXEC)
        if fd >= 0 {
            Darwin.close(fd)
            return .readable
        }
        let err = errno
        if err == EPERM || err == EACCES {
            return .denied
        }
        return .missing
    }

    private func probeDirectoryReadability(at path: String) -> ProbeResult {
        if let dir = opendir(path) {
            closedir(dir)
            return .readable
        }
        let err = errno
        if err == EPERM || err == EACCES {
            return .denied
        }
        return .missing
    }
}
