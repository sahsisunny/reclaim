import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import RulesEngine

// MARK: - Sparkle-Compatible Appcast Update Checker (6.9)

/// Release channel for application updates.
public enum UpdateChannel: String, Sendable, Codable, CaseIterable, Identifiable {
    case stable
    case beta

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .stable: "Stable"
        case .beta: "Beta"
        }
    }
}

/// Update candidate parsed from a Sparkle-compatible RSS appcast feed.
public struct AppUpdateInfo: Sendable, Hashable, Codable {
    public let version: String
    public let buildNumber: Int
    public let channel: UpdateChannel
    public let releaseNotes: String
    public let downloadURL: String
    public let publishedAt: String
    public let minimumSystemVersion: String?
    public let isNewer: Bool

    public init(
        version: String,
        buildNumber: Int,
        channel: UpdateChannel,
        releaseNotes: String,
        downloadURL: String,
        publishedAt: String,
        minimumSystemVersion: String? = nil,
        isNewer: Bool
    ) {
        self.version = version
        self.buildNumber = buildNumber
        self.channel = channel
        self.releaseNotes = releaseNotes
        self.downloadURL = downloadURL
        self.publishedAt = publishedAt
        self.minimumSystemVersion = minimumSystemVersion
        self.isNewer = isNewer
    }
}

/// Errors thrown while fetching or parsing Sparkle Appcast XML feeds.
public enum AppUpdateError: Error, LocalizedError, Sendable, Equatable {
    case invalidXML(String)
    case networkError(String)
    case invalidHTTPStatus(Int)

    public var errorDescription: String? {
        switch self {
        case .invalidXML(let reason):
            "Invalid appcast XML: \(reason)"
        case .networkError(let reason):
            "Failed to check for updates: \(reason)"
        case .invalidHTTPStatus(let code):
            "Update server returned HTTP status \(code)."
        }
    }
}

/// Pure-Swift Sparkle-compatible Appcast XML update checker using `Foundation.XMLParser`.
public struct AppUpdateChecker: Sendable {
    private let dataFetcher: @Sendable (URL) async throws -> Data

    public init(dataFetcher: (@Sendable (URL) async throws -> Data)? = nil) {
        self.dataFetcher = dataFetcher ?? Self.defaultFetchData
    }

    /// Parses a Sparkle-compatible RSS appcast XML feed and returns the highest-versioned release
    /// eligible for `channel` and `currentOSVersion`, with `isNewer` compared against `currentVersion`.
    public static func parseAppcastXML(
        _ xmlData: Data,
        channel: UpdateChannel,
        currentVersion: String,
        currentOSVersion: OperatingSystemVersion? = nil
    ) throws -> AppUpdateInfo? {
        guard !xmlData.isEmpty else {
            throw AppUpdateError.invalidXML("Empty XML payload.")
        }

        let delegate = AppcastXMLParserDelegate()
        let parser = XMLParser(data: xmlData)
        parser.delegate = delegate
        guard parser.parse() else {
            let description = parser.parserError?.localizedDescription ?? "Malformed XML."
            throw AppUpdateError.invalidXML(description)
        }

        let currentSemVer = SemanticVersion.parse(currentVersion)
        let hostOSVersion: ComparableOSVersion?
        if let currentOSVersion {
            hostOSVersion = ComparableOSVersion(currentOSVersion)
        } else {
            #if os(macOS)
            hostOSVersion = ComparableOSVersion(ProcessInfo.processInfo.operatingSystemVersion)
            #else
            hostOSVersion = nil
            #endif
        }

        struct RankedCandidate {
            let info: AppUpdateInfo
            let semVer: SemanticVersion
            let minOS: ComparableOSVersion
        }

        var candidates: [RankedCandidate] = []
        for raw in delegate.items {
            let resolvedVersion = raw.shortVersionString ?? raw.sparkleVersion
            guard let versionString = resolvedVersion?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !versionString.isEmpty,
                  let semVer = SemanticVersion.parse(versionString) else {
                continue
            }

            let resolvedChannel = Self.resolveChannel(
                rawChannel: raw.channel,
                semVer: semVer
            )

            // Stable users only receive stable releases; beta users receive both beta and stable releases.
            if channel == .stable && resolvedChannel == .beta {
                continue
            }

            let parsedMinOS = ComparableOSVersion(parsing: raw.minimumSystemVersion)
            if let hostOSVersion, let parsedMinOS, parsedMinOS > hostOSVersion {
                continue
            }

            let buildNumber = raw.sparkleVersion
                .flatMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) } ?? 0

            let isNewer: Bool
            if let currentSemVer {
                isNewer = semVer > currentSemVer
            } else {
                isNewer = false
            }

            let cleanMinOS = raw.minimumSystemVersion?.trimmingCharacters(in: .whitespacesAndNewlines)
            let info = AppUpdateInfo(
                version: versionString,
                buildNumber: buildNumber,
                channel: resolvedChannel,
                releaseNotes: raw.releaseNotes.trimmingCharacters(in: .whitespacesAndNewlines),
                downloadURL: raw.downloadURL.trimmingCharacters(in: .whitespacesAndNewlines),
                publishedAt: raw.publishedAt.trimmingCharacters(in: .whitespacesAndNewlines),
                minimumSystemVersion: (cleanMinOS?.isEmpty == false) ? cleanMinOS : nil,
                isNewer: isNewer
            )
            candidates.append(
                RankedCandidate(
                    info: info,
                    semVer: semVer,
                    minOS: parsedMinOS ?? ComparableOSVersion(major: 0, minor: 0, patch: 0)
                )
            )
        }

        return candidates.max { lhs, rhs in
            if lhs.semVer != rhs.semVer {
                return lhs.semVer < rhs.semVer
            }
            if lhs.info.buildNumber != rhs.info.buildNumber {
                return lhs.info.buildNumber < rhs.info.buildNumber
            }
            return lhs.minOS < rhs.minOS
        }?.info
    }

    /// Instance wrapper around `AppUpdateChecker.parseAppcastXML(_:channel:currentVersion:currentOSVersion:)`.
    public func parseAppcastXML(
        _ xmlData: Data,
        channel: UpdateChannel,
        currentVersion: String,
        currentOSVersion: OperatingSystemVersion? = nil
    ) throws -> AppUpdateInfo? {
        try Self.parseAppcastXML(
            xmlData,
            channel: channel,
            currentVersion: currentVersion,
            currentOSVersion: currentOSVersion
        )
    }

    /// Fetches a Sparkle-compatible appcast XML feed using `URLSession` and checks for updates.
    public static func checkForUpdates(
        appcastURL: URL,
        channel: UpdateChannel,
        currentVersion: String,
        currentOSVersion: OperatingSystemVersion? = nil
    ) async throws -> AppUpdateInfo? {
        try await AppUpdateChecker().checkForUpdates(
            appcastURL: appcastURL,
            channel: channel,
            currentVersion: currentVersion,
            currentOSVersion: currentOSVersion
        )
    }

    /// Fetches an appcast XML feed via the configured fetcher (`URLSession` by default) and checks for updates.
    public func checkForUpdates(
        appcastURL: URL,
        channel: UpdateChannel,
        currentVersion: String,
        currentOSVersion: OperatingSystemVersion? = nil
    ) async throws -> AppUpdateInfo? {
        let data = try await dataFetcher(appcastURL)
        return try Self.parseAppcastXML(
            data,
            channel: channel,
            currentVersion: currentVersion,
            currentOSVersion: currentOSVersion
        )
    }

    // MARK: - Helpers

    private static func resolveChannel(rawChannel: String?, semVer: SemanticVersion) -> UpdateChannel {
        if let raw = rawChannel?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
           !raw.isEmpty {
            switch raw {
            case "beta", "alpha", "rc", "prerelease", "dev":
                return .beta
            case "stable", "release", "default":
                return .stable
            default:
                return raw.contains("beta") || raw.contains("alpha") || raw.contains("rc")
                    ? .beta
                    : .stable
            }
        }
        return semVer.prerelease.isEmpty ? .stable : .beta
    }

    private static func defaultFetchData(from url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/rss+xml, application/xml, text/xml", forHTTPHeaderField: "Accept")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw AppUpdateError.networkError(error.localizedDescription)
        }

        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw AppUpdateError.invalidHTTPStatus(http.statusCode)
        }
        return data
    }
}

private struct ComparableOSVersion: Comparable, Sendable {
    let major: Int
    let minor: Int
    let patch: Int

    init(major: Int, minor: Int, patch: Int) {
        self.major = major
        self.minor = minor
        self.patch = patch
    }

    init(_ version: OperatingSystemVersion) {
        self.major = version.majorVersion
        self.minor = version.minorVersion
        self.patch = version.patchVersion
    }

    init?(parsing raw: String?) {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let parts = trimmed.split(separator: ".").map { Int($0) }
        guard !parts.isEmpty, parts.allSatisfy({ $0 != nil }) else { return nil }
        self.major = parts[0] ?? 0
        self.minor = parts.count > 1 ? (parts[1] ?? 0) : 0
        self.patch = parts.count > 2 ? (parts[2] ?? 0) : 0
    }

    static func < (lhs: ComparableOSVersion, rhs: ComparableOSVersion) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        return lhs.patch < rhs.patch
    }
}

// MARK: - XMLParser Delegate

private final class AppcastXMLParserDelegate: NSObject, XMLParserDelegate {
    struct RawItem {
        var sparkleVersion: String?
        var shortVersionString: String?
        var channel: String?
        var minimumSystemVersion: String?
        var releaseNotes: String = ""
        var downloadURL: String = ""
        var publishedAt: String = ""
    }

    var items: [RawItem] = []

    private var currentItem: RawItem?
    private var currentElement: String?
    private var textBuffer: String = ""

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        let localName = Self.stripNamespace(elementName)

        if localName == "item" {
            currentItem = RawItem()
            currentElement = nil
            textBuffer = ""
            return
        }

        guard var item = currentItem else { return }

        if localName == "enclosure" {
            if let url = attributeDict["url"], !url.isEmpty {
                item.downloadURL = url
            }
            if let shortVer = Self.attribute(named: "shortVersionString", in: attributeDict), !shortVer.isEmpty {
                item.shortVersionString = shortVer
            }
            if let ver = Self.attribute(named: "version", in: attributeDict), !ver.isEmpty {
                item.sparkleVersion = ver
            }
            if let ch = Self.attribute(named: "channel", in: attributeDict), !ch.isEmpty {
                item.channel = ch
            }
            if let minOS = Self.attribute(named: "minimumSystemVersion", in: attributeDict), !minOS.isEmpty {
                item.minimumSystemVersion = minOS
            }
            currentItem = item
            currentElement = nil
            textBuffer = ""
            return
        }

        currentElement = localName
        textBuffer = ""
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        guard currentItem != nil, currentElement != nil else { return }
        textBuffer += string
    }

    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        guard currentItem != nil, currentElement != nil,
              let text = String(data: CDATABlock, encoding: .utf8) else { return }
        textBuffer += text
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        let localName = Self.stripNamespace(elementName)

        if localName == "item" {
            if let item = currentItem {
                items.append(item)
            }
            currentItem = nil
            currentElement = nil
            textBuffer = ""
            return
        }

        guard var item = currentItem, currentElement == localName else { return }
        let value = textBuffer.trimmingCharacters(in: .whitespacesAndNewlines)

        switch localName {
        case "version":
            if !value.isEmpty {
                item.sparkleVersion = value
            }
        case "shortVersionString":
            if !value.isEmpty {
                item.shortVersionString = value
            }
        case "channel":
            if !value.isEmpty {
                item.channel = value
            }
        case "minimumSystemVersion":
            if !value.isEmpty {
                item.minimumSystemVersion = value
            }
        case "description":
            if !value.isEmpty {
                item.releaseNotes = value
            }
        case "pubDate":
            if !value.isEmpty {
                item.publishedAt = value
            }
        default:
            break
        }

        currentItem = item
        currentElement = nil
        textBuffer = ""
    }

    private static func stripNamespace(_ name: String) -> String {
        if let colon = name.lastIndex(of: ":") {
            return String(name[name.index(after: colon)...])
        }
        return name
    }

    private static func attribute(named localName: String, in dict: [String: String]) -> String? {
        if let exact = dict[localName] { return exact }
        if let sparkle = dict["sparkle:\(localName)"] { return sparkle }
        for (key, value) in dict where stripNamespace(key) == localName {
            return value
        }
        return nil
    }
}
