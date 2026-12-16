import Foundation
import PlatformAbstraction
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Optional strictly on-device filesystem item explainer powered by Apple's `FoundationModels` when available.
public struct MacOSOnDeviceAIExplainer: OnDeviceAIExplainerProvider, Sendable {
    public init() {}

    public var isAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            if case .available = SystemLanguageModel.default.availability {
                return true
            }
        }
        #endif
        return false
    }

    public func explainPath(
        _ path: String,
        itemName: String,
        allocatedSizeBytes: UInt64,
        isDirectory: Bool
    ) async -> String? {
        guard isAvailable else {
            return nil
        }

        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            let sizeText = ByteCountFormatter.string(
                fromByteCount: Int64(clamping: allocatedSizeBytes),
                countStyle: .file
            )
            let kindText = isDirectory ? "directory" : "file"
            let prompt = """
                Explain what this macOS \(kindText) typically is and whether removing it is generally safe or risky, in 1-2 concise sentences:
                Name: \(itemName)
                Path: \(path)
                Size: \(sizeText)
                """

            do {
                let session = LanguageModelSession(
                    instructions: "You are an offline macOS disk storage assistant. Give a concise, factual 1-2 sentence explanation in plain text."
                )
                let response = try await session.respond(to: prompt)
                let trimmed = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
                return trimmed.isEmpty ? nil : trimmed
            } catch {
                return nil
            }
        }
        #endif

        return nil
    }
}
