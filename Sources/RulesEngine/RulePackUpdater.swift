import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import PlatformAbstraction

/// Result of importing or fetching an updated JSON `RulePack`.
public struct RulePackUpdateResult: Sendable, Hashable {
    public let pack: RulePack
    public let signatureStatus: RulePackSignatureStatus
    public let wasUpdated: Bool
    public let message: String

    public init(
        pack: RulePack,
        signatureStatus: RulePackSignatureStatus,
        wasUpdated: Bool,
        message: String
    ) {
        self.pack = pack
        self.signatureStatus = signatureStatus
        self.wasUpdated = wasUpdated
        self.message = message
    }
}

/// Errors thrown during rule pack validation, signature verification, or network update.
public enum RulePackUpdateError: Error, LocalizedError, Sendable, Equatable {
    case signatureVerificationFailed(RulePackSignatureStatus)
    case invalidVersion(String)
    case networkFailure(String)
    case invalidHTTPStatus(Int)

    public var errorDescription: String? {
        switch self {
        case .signatureVerificationFailed(let status):
            switch status {
            case .unsigned:
                return "Rule pack is unsigned and cannot be trusted."
            case .invalidSignature:
                return "Rule pack signature verification failed."
            case .verified:
                return "Rule pack signature verified."
            }
        case .invalidVersion(let version):
            return "Rule pack version '\(version)' is not a valid semantic version."
        case .networkFailure(let details):
            return "Failed to fetch rule pack: \(details)"
        case .invalidHTTPStatus(let statusCode):
            return "Rule pack server returned HTTP status \(statusCode)."
        }
    }
}

/// Actor managing versioned, Ed25519-signed `RulePack` loading, local import, and explicit remote updates (`CR-7`).
public actor RulePackUpdater {
    public let storageURL: URL
    public let publicKeyBase64: String
    private let bundledPackProvider: @Sendable () -> RulePack
    private let dataFetcher: @Sendable (URL) async throws -> Data

    /// Default persistence location for user-updated rule packs (`Application Support/Reclaim/rules.json`).
    public static func defaultStorageURL(fileManager: FileManager = .default) -> URL {
        let baseDir = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return baseDir
            .appendingPathComponent("Reclaim", isDirectory: true)
            .appendingPathComponent("rules.json", isDirectory: false)
    }

    public init(
        storageURL: URL = RulePackUpdater.defaultStorageURL(),
        publicKeyBase64: String = RulePackSignatureVerifier.defaultPublicKeyBase64,
        bundledPackProvider: @escaping @Sendable () -> RulePack = { RulePackLoader.defaultBuiltInPack() },
        dataFetcher: (@Sendable (URL) async throws -> Data)? = nil
    ) {
        self.storageURL = storageURL
        self.publicKeyBase64 = publicKeyBase64
        self.bundledPackProvider = bundledPackProvider
        self.dataFetcher = dataFetcher ?? Self.defaultFetchData
    }

    /// Loads the persisted rule pack if it is structurally valid, verified (when `signatureProvider` is supplied),
    /// and strictly newer than the bundled pack; otherwise returns the bundled pack.
    public func loadActiveRulePack(
        signatureProvider: (any SignatureProvider)? = nil
    ) -> (pack: RulePack, status: RulePackSignatureStatus) {
        let bundled = bundledPackProvider()
        let bundledStatus: RulePackSignatureStatus
        if let signatureProvider {
            bundledStatus = RulePackSignatureVerifier.verify(
                bundled,
                using: signatureProvider,
                publicKeyBase64: publicKeyBase64
            )
        } else {
            bundledStatus = .unsigned
        }

        guard FileManager.default.fileExists(atPath: storageURL.path),
              let persisted = try? RulePackLoader.loadRulePack(from: storageURL),
              let persistedVersion = SemanticVersion.parse(persisted.version),
              let bundledVersion = SemanticVersion.parse(bundled.version),
              persistedVersion > bundledVersion else {
            return (bundled, bundledStatus)
        }

        if let signatureProvider {
            let status = RulePackSignatureVerifier.verify(
                persisted,
                using: signatureProvider,
                publicKeyBase64: publicKeyBase64
            )
            guard status == .verified else {
                return (bundled, bundledStatus)
            }
            return (persisted, status)
        }

        return (persisted, .unsigned)
    }

    /// Validates schema, signature, and SemVer version of `data`, persisting the pack when valid and newer.
    public func importRulePack(
        data: Data,
        signatureProvider: any SignatureProvider,
        requireValidSignature: Bool = true
    ) throws -> RulePackUpdateResult {
        let incoming = try RulePackLoader.loadRulePack(from: data)
        guard let incomingVersion = SemanticVersion.parse(incoming.version) else {
            throw RulePackUpdateError.invalidVersion(incoming.version)
        }

        let signatureStatus = RulePackSignatureVerifier.verify(
            incoming,
            using: signatureProvider,
            publicKeyBase64: publicKeyBase64
        )
        if requireValidSignature && signatureStatus != .verified {
            throw RulePackUpdateError.signatureVerificationFailed(signatureStatus)
        }

        let current = loadActiveRulePack(signatureProvider: signatureProvider)
        if let currentVersion = SemanticVersion.parse(current.pack.version),
           incomingVersion <= currentVersion {
            return RulePackUpdateResult(
                pack: current.pack,
                signatureStatus: current.status,
                wasUpdated: false,
                message: "Rule pack v\(current.pack.version) is already active (incoming v\(incoming.version) is not newer)."
            )
        }

        try persistRulePackData(data)

        return RulePackUpdateResult(
            pack: incoming,
            signatureStatus: signatureStatus,
            wasUpdated: true,
            message: "Updated rule pack to v\(incoming.version) (\(incoming.rules.count) rules)."
        )
    }

    /// Explicitly fetches a signed JSON rule pack from `url` without transmitting any local filesystem paths.
    public func fetchRulePack(
        from url: URL,
        signatureProvider: any SignatureProvider,
        requireValidSignature: Bool = true
    ) async throws -> RulePackUpdateResult {
        let data = try await dataFetcher(url)
        return try importRulePack(
            data: data,
            signatureProvider: signatureProvider,
            requireValidSignature: requireValidSignature
        )
    }

    // MARK: - Private Helpers

    private func persistRulePackData(_ data: Data) throws {
        let parentDir = storageURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: parentDir, withIntermediateDirectories: true)
        try data.write(to: storageURL, options: .atomic)
    }

    private static func defaultFetchData(from url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw RulePackUpdateError.networkFailure(error.localizedDescription)
        }

        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw RulePackUpdateError.invalidHTTPStatus(http.statusCode)
        }
        return data
    }
}
