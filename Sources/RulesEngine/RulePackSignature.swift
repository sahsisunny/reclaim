import Foundation
import PlatformAbstraction

/// Cryptographic verification outcome for a `RulePack`.
public enum RulePackSignatureStatus: String, Sendable, Codable, Hashable {
    case verified
    case unsigned
    case invalidSignature
}

/// Deterministic Semantic Version (SemVer 2.0.0) parser and comparator shared by rule-pack and app updates.
public struct SemanticVersion: Comparable, Sendable, Hashable {
    public let major: Int
    public let minor: Int
    public let patch: Int
    public let prerelease: [String]

    public init(major: Int, minor: Int = 0, patch: Int = 0, prerelease: [String] = []) {
        self.major = major
        self.minor = minor
        self.patch = patch
        self.prerelease = prerelease
    }

    /// Parses a version string such as `"1.2.3"`, `"v1.2"`, or `"2.0.0-beta.1+build42"`.
    public static func parse(_ raw: String) -> SemanticVersion? {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if trimmed.hasPrefix("v") || trimmed.hasPrefix("V") {
            trimmed.removeFirst()
        }
        guard !trimmed.isEmpty else { return nil }

        // Strip build metadata (+...)
        let withoutBuild = trimmed.split(separator: "+", maxSplits: 1, omittingEmptySubsequences: false)[0]
        let parts = withoutBuild.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        let coreSegments = parts[0].split(separator: ".", omittingEmptySubsequences: false)
        guard (1...3).contains(coreSegments.count) else { return nil }

        var numericCore: [Int] = []
        numericCore.reserveCapacity(3)
        for seg in coreSegments {
            guard !seg.isEmpty, seg.allSatisfy(\.isNumber), let value = Int(seg), value >= 0 else {
                return nil
            }
            numericCore.append(value)
        }

        let major = numericCore[0]
        let minor = numericCore.count > 1 ? numericCore[1] : 0
        let patch = numericCore.count > 2 ? numericCore[2] : 0

        var prereleaseIDs: [String] = []
        if parts.count == 2 {
            let rawPrerelease = String(parts[1])
            guard !rawPrerelease.isEmpty else { return nil }
            let splitIDs = rawPrerelease.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
            guard !splitIDs.contains(where: \.isEmpty) else { return nil }
            prereleaseIDs = splitIDs
        }

        return SemanticVersion(major: major, minor: minor, patch: patch, prerelease: prereleaseIDs)
    }

    public static func < (lhs: SemanticVersion, rhs: SemanticVersion) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        if lhs.patch != rhs.patch { return lhs.patch < rhs.patch }

        // Normal version has higher precedence than a pre-release version.
        if lhs.prerelease.isEmpty && rhs.prerelease.isEmpty { return false }
        if lhs.prerelease.isEmpty { return false }
        if rhs.prerelease.isEmpty { return true }

        let count = min(lhs.prerelease.count, rhs.prerelease.count)
        for index in 0..<count {
            let lPart = lhs.prerelease[index]
            let rPart = rhs.prerelease[index]
            if lPart == rPart { continue }

            let lNum = Int(lPart)
            let rNum = Int(rPart)
            switch (lNum, rNum) {
            case (.some(let lInt), .some(let rInt)):
                return lInt < rInt
            case (.some, .none):
                return true
            case (.none, .some):
                return false
            case (.none, .none):
                return lPart < rPart
            }
        }
        return lhs.prerelease.count < rhs.prerelease.count
    }
}

/// Computes canonical payloads and verifies Ed25519 signatures for `RulePack` bundles.
public enum RulePackSignatureVerifier: Sendable {
    /// Default Reclaim Ed25519 public key (Base64-encoded 32-byte raw public key) used to verify official rule packs.
    public static let defaultPublicKeyBase64 = "NxB99ECCAKwVeoQMdghYKBk7FGaYWkNcLHdSm2ZiCY4="

    private struct CanonicalPayload: Encodable {
        let version: String
        let updatedAt: Date
        let rules: [CleanupRule]
    }

    /// Produces a deterministic JSON payload covering `version`, `updatedAt`, and `rules` (excluding `signature`).
    public static func canonicalPayload(for pack: RulePack) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(
            CanonicalPayload(
                version: pack.version,
                updatedAt: pack.updatedAt,
                rules: pack.rules
            )
        )
    }

    /// Verifies `pack`'s Ed25519 signature against `publicKeyBase64` using `provider`.
    public static func verify(
        _ pack: RulePack,
        using provider: any SignatureProvider,
        publicKeyBase64: String = defaultPublicKeyBase64
    ) -> RulePackSignatureStatus {
        guard let rawSignature = pack.signature?.trimmingCharacters(in: .whitespacesAndNewlines),
              !rawSignature.isEmpty else {
            return .unsigned
        }

        guard let payload = try? canonicalPayload(for: pack) else {
            return .invalidSignature
        }

        return provider.verifyEd25519(
            signatureBase64: rawSignature,
            publicKeyBase64: publicKeyBase64,
            message: payload
        ) ? .verified : .invalidSignature
    }
}
