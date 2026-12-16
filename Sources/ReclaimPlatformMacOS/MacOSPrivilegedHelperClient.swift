import Foundation
import os
import PlatformAbstraction
import ServiceManagement

/// macOS client for registering and communicating with the optional `ReclaimHelper` LaunchDaemon over XPC.
public final class MacOSPrivilegedHelperClient: PrivilegedHelperProvider, Sendable {
    private let machServiceName: String
    private let plistName: String

    public init(
        machServiceName: String = ReclaimHelperConstants.machServiceName,
        plistName: String = ReclaimHelperConstants.launchDaemonPlistName
    ) {
        self.machServiceName = machServiceName
        self.plistName = plistName
    }

    private var isRunningInAppBundle: Bool {
        Bundle.main.bundleURL.pathExtension == "app"
    }

    public func helperStatus() async -> PrivilegedHelperStatus {
        guard isRunningInAppBundle else {
            return .unavailable
        }

        let service = SMAppService.daemon(plistName: plistName)
        switch service.status {
        case .notRegistered:
            return .notInstalled
        case .enabled:
            return .enabled
        case .requiresApproval:
            return .requiresApproval
        case .notFound:
            return .unavailable
        @unknown default:
            return .unavailable
        }
    }

    public func registerHelper() async throws {
        guard isRunningInAppBundle else {
            throw PlatformError.operationFailed(
                message: "Privileged helper registration requires running from a signed .app bundle"
            )
        }

        let service = SMAppService.daemon(plistName: plistName)
        do {
            try service.register()
        } catch {
            throw PlatformError.operationFailed(
                message: "Failed to register privileged helper: \(error.localizedDescription)"
            )
        }
    }

    public func unregisterHelper() async throws {
        guard isRunningInAppBundle else {
            throw PlatformError.operationFailed(
                message: "Privileged helper unregistration requires running from a signed .app bundle"
            )
        }

        let service = SMAppService.daemon(plistName: plistName)
        do {
            try await service.unregister()
        } catch {
            throw PlatformError.operationFailed(
                message: "Failed to unregister privileged helper: \(error.localizedDescription)"
            )
        }
    }

    public func deleteProtectedItem(at path: String) async throws {
        let normalized = (path as NSString).standardizingPath
        try await withHelperProxy { proxy, finish in
            proxy.deleteProtectedItem(atPath: normalized) { success, errorMessage in
                if success {
                    finish(.success(()))
                } else {
                    finish(.failure(PlatformError.operationFailed(
                        message: errorMessage ?? "Privileged deletion failed for \(normalized)"
                    )))
                }
            }
        }
    }

    public func deleteLocalSnapshot(named name: String, onMountPath mountPath: String) async throws {
        let normalizedMount = (mountPath as NSString).standardizingPath
        try await withHelperProxy { proxy, finish in
            proxy.deleteLocalSnapshot(named: name, mountPath: normalizedMount) { success, errorMessage in
                if success {
                    finish(.success(()))
                } else {
                    finish(.failure(PlatformError.operationFailed(
                        message: errorMessage ?? "Privileged snapshot deletion failed for \(name)"
                    )))
                }
            }
        }
    }

    /// Queries the running helper daemon version over XPC.
    public func helperVersion() async throws -> String {
        try await withHelperProxy { proxy, finish in
            proxy.getVersion { version in
                if let version, !version.isEmpty {
                    finish(.success(version))
                } else {
                    finish(.failure(PlatformError.operationFailed(message: "Privileged helper returned no version")))
                }
            }
        }
    }

    // MARK: - XPC Transport

    private func withHelperProxy<T: Sendable>(
        _ invoke: @Sendable (ReclaimHelperXPCProtocol, @escaping @Sendable (Result<T, Error>) -> Void) -> Void
    ) async throws -> T {
        guard isRunningInAppBundle else {
            throw PlatformError.operationFailed(
                message: "Privileged helper communication requires running from a signed .app bundle"
            )
        }

        return try await withCheckedThrowingContinuation { continuation in
            let connectionBox = SendableXPCConnection(
                NSXPCConnection(machServiceName: machServiceName, options: .privileged)
            )
            let connection = connectionBox.rawValue
            connection.remoteObjectInterface = NSXPCInterface(with: ReclaimHelperXPCProtocol.self)

            let resumedLock = OSAllocatedUnfairLock(initialState: false)
            let finish: @Sendable (Result<T, Error>) -> Void = { result in
                let shouldResume = resumedLock.withLock { alreadyResumed -> Bool in
                    if alreadyResumed { return false }
                    alreadyResumed = true
                    return true
                }
                guard shouldResume else { return }
                connectionBox.rawValue.invalidate()
                continuation.resume(with: result)
            }

            connection.interruptionHandler = {
                finish(.failure(PlatformError.operationFailed(
                    message: "Connection to privileged helper was interrupted"
                )))
            }
            connection.invalidationHandler = {
                finish(.failure(PlatformError.operationFailed(
                    message: "Connection to privileged helper was invalidated"
                )))
            }

            connection.resume()

            guard let proxy = connection.remoteObjectProxyWithErrorHandler({ error in
                finish(.failure(PlatformError.operationFailed(
                    message: "Privileged helper XPC error: \(error.localizedDescription)"
                )))
            }) as? ReclaimHelperXPCProtocol else {
                finish(.failure(PlatformError.operationFailed(
                    message: "Failed to obtain privileged helper XPC proxy"
                )))
                return
            }

            invoke(proxy, finish)
        }
    }
}

private final class SendableXPCConnection: @unchecked Sendable {
    let rawValue: NSXPCConnection

    init(_ connection: NSXPCConnection) {
        self.rawValue = connection
    }
}
