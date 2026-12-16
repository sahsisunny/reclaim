#!/usr/bin/env swift

import CryptoKit
import Foundation

// MARK: - Mirror of RulesEngine Codable Schema for Canonical Signing

private enum RiskLevel: String, Codable {
    case safe
    case review
    case advanced
}

private enum RecommendedAction: Codable {
    case moveToTrash
    case ownerCommand(String)
    case revealAndOpenApp
    case moveOrArchive
    case emptyTrash

    private enum CodingKeys: String, CodingKey {
        case type
        case command
    }

    private enum ActionKind: String, Codable {
        case moveToTrash
        case ownerCommand
        case revealAndOpenApp
        case moveOrArchive
        case emptyTrash
    }

    init(from decoder: Decoder) throws {
        if let singleValue = try? decoder.singleValueContainer(),
           let stringKind = try? singleValue.decode(String.self) {
            switch stringKind {
            case "moveToTrash": self = .moveToTrash
            case "revealAndOpenApp": self = .revealAndOpenApp
            case "moveOrArchive": self = .moveOrArchive
            case "emptyTrash": self = .emptyTrash
            default:
                throw DecodingError.dataCorruptedError(
                    in: singleValue,
                    debugDescription: "Unknown RecommendedAction '\(stringKind)'"
                )
            }
            return
        }
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let kind = try container.decode(ActionKind.self, forKey: .type)
        switch kind {
        case .moveToTrash: self = .moveToTrash
        case .ownerCommand: self = .ownerCommand(try container.decode(String.self, forKey: .command))
        case .revealAndOpenApp: self = .revealAndOpenApp
        case .moveOrArchive: self = .moveOrArchive
        case .emptyTrash: self = .emptyTrash
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .moveToTrash:
            try container.encode(ActionKind.moveToTrash, forKey: .type)
        case .ownerCommand(let command):
            try container.encode(ActionKind.ownerCommand, forKey: .type)
            try container.encode(command, forKey: .command)
        case .revealAndOpenApp:
            try container.encode(ActionKind.revealAndOpenApp, forKey: .type)
        case .moveOrArchive:
            try container.encode(ActionKind.moveOrArchive, forKey: .type)
        case .emptyTrash:
            try container.encode(ActionKind.emptyTrash, forKey: .type)
        }
    }
}

private enum RuleMatchType: String, Codable {
    case directory
    case file
    case any
}

private struct RuleMatcher: Codable {
    var pathPrefixRelativeToHome: String?
    var pathGlobs: [String]?
    var exactFolderNames: [String]?
    var requiredSiblingFile: String?
    var extensions: [String]?
    var minAgeDays: Int?
    var excludeActiveProjectDays: Int?
    var matchType: RuleMatchType
    var checkUninstalledApp: Bool
    var excludedNames: [String]?
    var excludedPathGlobs: [String]?

    private enum CodingKeys: String, CodingKey {
        case pathPrefixRelativeToHome
        case pathGlobs
        case exactFolderNames
        case requiredSiblingFile
        case extensions
        case minAgeDays
        case excludeActiveProjectDays
        case matchType
        case checkUninstalledApp
        case excludedNames
        case excludedPathGlobs
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        pathPrefixRelativeToHome = try container.decodeIfPresent(String.self, forKey: .pathPrefixRelativeToHome)
        pathGlobs = try container.decodeIfPresent([String].self, forKey: .pathGlobs)
        exactFolderNames = try container.decodeIfPresent([String].self, forKey: .exactFolderNames)
        requiredSiblingFile = try container.decodeIfPresent(String.self, forKey: .requiredSiblingFile)
        extensions = try container.decodeIfPresent([String].self, forKey: .extensions)
        minAgeDays = try container.decodeIfPresent(Int.self, forKey: .minAgeDays)
        excludeActiveProjectDays = try container.decodeIfPresent(Int.self, forKey: .excludeActiveProjectDays)
        matchType = try container.decodeIfPresent(RuleMatchType.self, forKey: .matchType) ?? .any
        checkUninstalledApp = try container.decodeIfPresent(Bool.self, forKey: .checkUninstalledApp) ?? false
        excludedNames = try container.decodeIfPresent([String].self, forKey: .excludedNames)
        excludedPathGlobs = try container.decodeIfPresent([String].self, forKey: .excludedPathGlobs)
    }
}

private struct CleanupRule: Codable {
    let id: String
    let title: String
    let category: String
    let riskLevel: RiskLevel
    let explanation: String
    let regenerationInfo: String
    let recommendedAction: RecommendedAction
    let ownerCommand: String?
    let ownerAppHint: String?
    let matcher: RuleMatcher
    let enabledByDefault: Bool

    private enum CodingKeys: String, CodingKey {
        case id
        case title
        case category
        case riskLevel
        case explanation
        case regenerationInfo
        case recommendedAction
        case ownerCommand
        case ownerAppHint
        case matcher
        case enabledByDefault
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        category = try container.decode(String.self, forKey: .category)
        let risk = try container.decode(RiskLevel.self, forKey: .riskLevel)
        riskLevel = risk
        explanation = try container.decode(String.self, forKey: .explanation)
        regenerationInfo = try container.decode(String.self, forKey: .regenerationInfo)
        recommendedAction = try container.decode(RecommendedAction.self, forKey: .recommendedAction)
        ownerCommand = try container.decodeIfPresent(String.self, forKey: .ownerCommand)
        ownerAppHint = try container.decodeIfPresent(String.self, forKey: .ownerAppHint)
        matcher = try container.decode(RuleMatcher.self, forKey: .matcher)
        enabledByDefault = try container.decodeIfPresent(Bool.self, forKey: .enabledByDefault) ?? (risk != .advanced)
    }
}

private struct RulePack: Codable {
    let version: String
    let updatedAt: Date
    let signature: String?
    let rules: [CleanupRule]
}

private struct CanonicalRulePackPayload: Encodable {
    let version: String
    let updatedAt: Date
    let rules: [CleanupRule]
}

private func canonicalPayload(for pack: RulePack) throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    encoder.dateEncodingStrategy = .iso8601
    return try encoder.encode(
        CanonicalRulePackPayload(
            version: pack.version,
            updatedAt: pack.updatedAt,
            rules: pack.rules
        )
    )
}

private func printUsage() {
    let text = """
    Usage:
      swift scripts/sign-rule-pack.swift generate-keypair
      swift scripts/sign-rule-pack.swift sign <rules.json> <private-key-base64> [--write]
      swift scripts/sign-rule-pack.swift verify <rules.json> <public-key-base64>
    """
    print(text)
}

let args = Array(CommandLine.arguments.dropFirst())
guard let subcommand = args.first else {
    printUsage()
    exit(1)
}

do {
    switch subcommand {
    case "generate-keypair":
        let privateKey = Curve25519.Signing.PrivateKey()
        let publicKey = privateKey.publicKey
        print("PRIVATE_KEY_BASE64=\(privateKey.rawRepresentation.base64EncodedString())")
        print("PUBLIC_KEY_BASE64=\(publicKey.rawRepresentation.base64EncodedString())")

    case "sign":
        guard args.count >= 3 else {
            printUsage()
            exit(1)
        }
        let fileURL = URL(fileURLWithPath: args[1])
        let privBase64 = args[2]
        let writeInPlace = args.contains("--write")

        guard let privData = Data(base64Encoded: privBase64) else {
            fputs("Error: Invalid base64 private key.\n", stderr)
            exit(1)
        }
        let privateKey = try Curve25519.Signing.PrivateKey(rawRepresentation: privData)

        let rawData = try Data(contentsOf: fileURL)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let pack = try decoder.decode(RulePack.self, from: rawData)
        let payload = try canonicalPayload(for: pack)
        let signature = try privateKey.signature(for: payload)
        let sigBase64 = signature.base64EncodedString()

        if writeInPlace {
            let signedPack = RulePack(
                version: pack.version,
                updatedAt: pack.updatedAt,
                signature: sigBase64,
                rules: pack.rules
            )
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            encoder.dateEncodingStrategy = .iso8601
            var outData = try encoder.encode(signedPack)
            outData.append(Data("\n".utf8))
            try outData.write(to: fileURL, options: .atomic)
        }
        print("SIGNATURE_BASE64=\(sigBase64)")
        print("PUBLIC_KEY_BASE64=\(privateKey.publicKey.rawRepresentation.base64EncodedString())")

    case "verify":
        guard args.count >= 3 else {
            printUsage()
            exit(1)
        }
        let fileURL = URL(fileURLWithPath: args[1])
        let pubBase64 = args[2]

        guard let pubData = Data(base64Encoded: pubBase64) else {
            fputs("Error: Invalid base64 public key.\n", stderr)
            exit(1)
        }
        let publicKey = try Curve25519.Signing.PublicKey(rawRepresentation: pubData)

        let rawData = try Data(contentsOf: fileURL)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let pack = try decoder.decode(RulePack.self, from: rawData)
        guard let sigBase64 = pack.signature,
              let sigData = Data(base64Encoded: sigBase64) else {
            fputs("Signature status: unsigned\n", stderr)
            exit(2)
        }
        let payload = try canonicalPayload(for: pack)
        if publicKey.isValidSignature(sigData, for: payload) {
            print("Signature status: verified")
        } else {
            fputs("Signature status: invalidSignature\n", stderr)
            exit(3)
        }

    default:
        printUsage()
        exit(1)
    }
} catch {
    fputs("Error: \(error)\n", stderr)
    exit(1)
}
