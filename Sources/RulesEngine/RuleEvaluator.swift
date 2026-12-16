import Foundation
import PlatformAbstraction
import ScannerCore

/// A single filesystem node matched by a `CleanupRule`.
public struct MatchedItem: Sendable, Identifiable, Hashable {
    public var id: NodeID { nodeID }
    public let nodeID: NodeID
    public let path: String
    public let name: String
    public let allocatedSize: UInt64
    public let modifiedAt: Date
    public let lastOpenedAt: Date
    public let ownerApp: String?
    public let note: String?

    public init(
        nodeID: NodeID,
        path: String,
        name: String,
        allocatedSize: UInt64,
        modifiedAt: Date,
        lastOpenedAt: Date,
        ownerApp: String? = nil,
        note: String? = nil
    ) {
        self.nodeID = nodeID
        self.path = path
        self.name = name
        self.allocatedSize = allocatedSize
        self.modifiedAt = modifiedAt
        self.lastOpenedAt = lastOpenedAt
        self.ownerApp = ownerApp
        self.note = note
    }
}

/// Aggregated cleanup suggestion grouping matched items under one `CleanupRule`.
public struct CleanupSuggestion: Sendable, Identifiable, Hashable {
    public let id: String
    public let rule: CleanupRule
    public let items: [MatchedItem]
    public let totalReclaimableBytes: UInt64
    public let isPreselected: Bool
    public let canDeleteDirectly: Bool

    public init(
        id: String? = nil,
        rule: CleanupRule,
        items: [MatchedItem],
        totalReclaimableBytes: UInt64? = nil,
        isPreselected: Bool,
        canDeleteDirectly: Bool
    ) {
        self.id = id ?? rule.id
        self.rule = rule
        self.items = items
        self.totalReclaimableBytes = totalReclaimableBytes ?? items.reduce(0) { $0 &+ $1.allocatedSize }
        self.isPreselected = isPreselected
        self.canDeleteDirectly = canDeleteDirectly
    }
}

/// Complete output of evaluating a `RulePack` against a `ScanTree`.
public struct RuleEvaluationResult: Sendable {
    public let suggestions: [CleanupSuggestion]
    public let totalSafeReclaimableBytes: UInt64
    public let totalAllReclaimableBytes: UInt64

    public init(
        suggestions: [CleanupSuggestion],
        totalSafeReclaimableBytes: UInt64,
        totalAllReclaimableBytes: UInt64
    ) {
        self.suggestions = suggestions
        self.totalSafeReclaimableBytes = totalSafeReclaimableBytes
        self.totalAllReclaimableBytes = totalAllReclaimableBytes
    }
}

/// Evaluates `RulePack` definitions against a `ScanTree` and explains individual paths.
public final class RuleEvaluator: Sendable {
    public let rulePack: RulePack
    private let fileSystem: any FileSystemProvider

    public init(rulePack: RulePack = RulePackLoader.defaultBuiltInPack(), fileSystem: any FileSystemProvider) {
        self.rulePack = rulePack
        self.fileSystem = fileSystem
    }

    /// Evaluates all non-ignored rules against `tree`, returning ranked cleanup suggestions.
    public func evaluate(
        tree: ScanTree,
        ignoredRuleIDs: Set<String> = [],
        ignoredPaths: Set<String> = [],
        referenceDate: Date? = nil
    ) -> RuleEvaluationResult {
        guard tree.rootID != invalidNodeID, tree.node(id: tree.rootID) != nil else {
            return RuleEvaluationResult(suggestions: [], totalSafeReclaimableBytes: 0, totalAllReclaimableBytes: 0)
        }

        let effectiveDate = referenceDate ?? tree.scannedAt
        let homePath = ScanTree.normalizePath(fileSystem.homeDirectoryPath)
        let normalizedIgnoredPaths = Set(ignoredPaths.map { ScanTree.normalizePath($0) })
        let prioritizedRules = Self.prioritizeRules(
            rulePack.rules.filter { !ignoredRuleIDs.contains($0.id) }
        )

        var context = EvaluationContext(
            tree: tree,
            homePath: homePath,
            referenceDate: effectiveDate,
            ignoredPaths: normalizedIgnoredPaths,
            fileSystem: fileSystem
        )

        var suggestions: [CleanupSuggestion] = []

        for rule in prioritizedRules {
            let matchedItems = evaluateSingleRule(rule, context: &context)
            guard !matchedItems.isEmpty else { continue }

            let sortedItems = matchedItems.sorted { lhs, rhs in
                if lhs.allocatedSize != rhs.allocatedSize {
                    return lhs.allocatedSize > rhs.allocatedSize
                }
                return lhs.path < rhs.path
            }

            let totalBytes = sortedItems.reduce(UInt64(0)) { $0 &+ $1.allocatedSize }
            let canDelete = rule.recommendedAction.canDeleteDirectly && rule.riskLevel != .advanced
            let preselected = (rule.riskLevel == .safe) && rule.enabledByDefault && canDelete

            suggestions.append(
                CleanupSuggestion(
                    id: rule.id,
                    rule: rule,
                    items: sortedItems,
                    totalReclaimableBytes: totalBytes,
                    isPreselected: preselected,
                    canDeleteDirectly: canDelete
                )
            )
        }

        suggestions.sort { lhs, rhs in
            if lhs.rule.riskLevel != rhs.rule.riskLevel {
                return lhs.rule.riskLevel < rhs.rule.riskLevel
            }
            if lhs.totalReclaimableBytes != rhs.totalReclaimableBytes {
                return lhs.totalReclaimableBytes > rhs.totalReclaimableBytes
            }
            return lhs.rule.title.localizedCaseInsensitiveCompare(rhs.rule.title) == .orderedAscending
        }

        let totalSafe = suggestions
            .filter { $0.rule.riskLevel == .safe }
            .reduce(UInt64(0)) { $0 &+ $1.totalReclaimableBytes }

        let totalAll = suggestions
            .reduce(UInt64(0)) { $0 &+ $1.totalReclaimableBytes }

        return RuleEvaluationResult(
            suggestions: suggestions,
            totalSafeReclaimableBytes: totalSafe,
            totalAllReclaimableBytes: totalAll
        )
    }

    /// Resolves the best-matching `CleanupRule` for `path` (or its nearest matching ancestor) for Inspector explanations.
    public func explainPath(_ path: String, in tree: ScanTree) -> CleanupRule? {
        let normalizedPath = ScanTree.normalizePath(path)
        let homePath = ScanTree.normalizePath(fileSystem.homeDirectoryPath)
        let prioritizedRules = Self.prioritizeRules(rulePack.rules)

        var context = EvaluationContext(
            tree: tree,
            homePath: homePath,
            referenceDate: tree.scannedAt,
            ignoredPaths: [],
            fileSystem: fileSystem
        )

        // 1. Walk from the target path up through its ancestors until a rule matches directly.
        var candidatePath = normalizedPath
        while !candidatePath.isEmpty {
            if let nodeID = tree.findNode(byPath: candidatePath),
               let node = tree.node(id: nodeID),
               !node.isSymlink {
                for rule in prioritizedRules {
                    if matches(
                        nodeID: nodeID,
                        node: node,
                        nodePath: candidatePath,
                        rule: rule,
                        enforceAgeAndActiveFilters: false,
                        context: &context
                    ) {
                        return rule
                    }
                }
            } else {
                // Fallback if the path is not present in `tree`: match purely on path pattern & name.
                for rule in prioritizedRules where matchesPathWithoutNode(candidatePath, rule: rule, homePath: homePath) {
                    return rule
                }
            }

            // Also match if `candidatePath` is the configured prefix directory itself (e.g. ~/Library/Caches or ~/Library/Logs).
            if let relative = Self.relativePath(candidatePath, toHome: homePath) {
                for rule in prioritizedRules {
                    if let prefix = rule.matcher.pathPrefixRelativeToHome,
                       Self.normalizeRelativePrefix(prefix) == relative {
                        return rule
                    }
                }
            }

            if candidatePath == "/" || candidatePath == homePath || candidatePath == tree.rootPath {
                break
            }
            let parent = Self.parentPath(of: candidatePath)
            if parent == candidatePath {
                break
            }
            candidatePath = parent
        }

        return nil
    }

    // MARK: - Rule Evaluation

    private func evaluateSingleRule(_ rule: CleanupRule, context: inout EvaluationContext) -> [MatchedItem] {
        let tree = context.tree
        var matched: [MatchedItem] = []

        // Determine starting node(s) for traversal.
        // If `pathPrefixRelativeToHome` is specified, start directly at that subtree when present in `tree`.
        let startNodes: [NodeID]
        if let prefix = rule.matcher.pathPrefixRelativeToHome, !prefix.isEmpty {
            let cleanPrefix = Self.normalizeRelativePrefix(prefix)
            let targetPath = context.homePath == "/" ? "/\(cleanPrefix)" : "\(context.homePath)/\(cleanPrefix)"
            if let prefixNodeID = tree.findNode(byPath: targetPath) {
                startNodes = [prefixNodeID]
            } else {
                return []
            }
        } else {
            startNodes = [tree.rootID]
        }

        var stack: [NodeID] = startNodes.reversed()
        while let currentID = stack.popLast() {
            guard let node = tree.node(id: currentID) else { continue }
            if node.isSymlink || node.isUnreadable || node.isCloudPlaceholder {
                continue
            }

            let currentPath = tree.path(of: currentID)
            if context.isPathIgnored(currentPath) {
                continue
            }

            // Skip root directory itself when root is `/` or `~`.
            let isProtectedRoot = currentPath == "/" || currentPath == context.homePath
            if !isProtectedRoot &&
               !context.claimedNodeIDs.contains(currentID) &&
               !context.hasClaimedDescendant(currentID) &&
               node.allocatedSize > 0 {
                if let item = evaluateMatch(nodeID: currentID, node: node, nodePath: currentPath, rule: rule, context: &context) {
                    matched.append(item)
                    context.markClaimedSubtree(currentID)
                    // Do not descend into an already-matched directory for this rule.
                    continue
                }
            }

            if node.isDirectory && node.firstChild != invalidNodeID {
                for childID in tree.children(of: currentID).reversed() {
                    stack.append(childID)
                }
            }
        }

        return matched
    }

    private func evaluateMatch(
        nodeID: NodeID,
        node: ScanNode,
        nodePath: String,
        rule: CleanupRule,
        context: inout EvaluationContext
    ) -> MatchedItem? {
        guard matches(
            nodeID: nodeID,
            node: node,
            nodePath: nodePath,
            rule: rule,
            enforceAgeAndActiveFilters: true,
            context: &context
        ) else {
            return nil
        }

        let name = context.tree.name(of: nodeID)
        var ownerApp = rule.ownerAppHint
        var note: String?

        if rule.matcher.excludeActiveProjectDays != nil, node.parent != invalidNodeID {
            if let projectMod = context.projectLastModifiedTimestamp(projectID: node.parent, excludingSubtree: nodeID) {
                let date = Date(timeIntervalSince1970: TimeInterval(projectMod))
                let days = max(0, Int(context.referenceDate.timeIntervalSince(date) / 86_400))
                note = "Project last modified \(days) day\(days == 1 ? "" : "s") ago"
            }
        }

        if rule.matcher.checkUninstalledApp {
            let candidate = Self.extractAppIdentity(fromPath: nodePath, nodeName: name, fileSystem: fileSystem)
            ownerApp = candidate.displayOwner ?? ownerApp
            note = "Owning app does not appear installed"
        } else if ownerApp == nil {
            ownerApp = fileSystem.ownerAppName(for: nodePath)
        }

        return MatchedItem(
            nodeID: nodeID,
            path: nodePath,
            name: name,
            allocatedSize: node.allocatedSize,
            modifiedAt: node.modificationDate,
            lastOpenedAt: node.lastAccessDate,
            ownerApp: ownerApp,
            note: note
        )
    }

    private func matches(
        nodeID: NodeID,
        node: ScanNode,
        nodePath: String,
        rule: CleanupRule,
        enforceAgeAndActiveFilters: Bool,
        context: inout EvaluationContext
    ) -> Bool {
        let matcher = rule.matcher
        let nodeName = context.tree.name(of: nodeID)
        let relativeToHome = Self.relativePath(nodePath, toHome: context.homePath)

        // 1. Entry type filter
        switch matcher.matchType {
        case .directory:
            guard node.isDirectory else { return false }
        case .file:
            guard !node.isDirectory else { return false }
        case .any:
            break
        }

        // 2. Exclusions
        if let excludedNames = matcher.excludedNames, excludedNames.contains(nodeName) {
            return false
        }
        if let excludedGlobs = matcher.excludedPathGlobs,
           matchesAnyGlob(excludedGlobs, fullPath: nodePath, relativeToHome: relativeToHome) {
            return false
        }

        // 3. Path prefix relative to home
        if let rawPrefix = matcher.pathPrefixRelativeToHome, !rawPrefix.isEmpty {
            let prefix = Self.normalizeRelativePrefix(rawPrefix)
            guard let rel = relativeToHome,
                  rel == prefix || rel.hasPrefix(prefix + "/") else {
                return false
            }
        }

        // 4. Explicit path globs
        if let globs = matcher.pathGlobs, !globs.isEmpty {
            guard matchesAnyGlob(globs, fullPath: nodePath, relativeToHome: relativeToHome) else {
                return false
            }
        }

        // 5. Exact folder names
        if let exactNames = matcher.exactFolderNames, !exactNames.isEmpty {
            guard exactNames.contains(nodeName) else { return false }
        }

        // 6. File extensions
        if let extensions = matcher.extensions, !extensions.isEmpty {
            guard let ext = Self.fileExtension(of: nodeName) else { return false }
            let allowed = Set(extensions.map { $0.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ".")) })
            guard allowed.contains(ext) else { return false }
        }

        // 7. Implicit prefix match when no finer path/name/extension matcher is specified
        let hasFinePattern = !(matcher.pathGlobs?.isEmpty ?? true)
            || !(matcher.exactFolderNames?.isEmpty ?? true)
            || !(matcher.extensions?.isEmpty ?? true)
        if !hasFinePattern, let rawPrefix = matcher.pathPrefixRelativeToHome, !rawPrefix.isEmpty {
            let prefix = Self.normalizeRelativePrefix(rawPrefix)
            if matcher.matchType != .file && matcher.minAgeDays == nil {
                guard relativeToHome == prefix else { return false }
            }
        }

        // 8. Required sibling file (e.g. package.json alongside node_modules)
        if let siblingName = matcher.requiredSiblingFile, !siblingName.isEmpty {
            guard node.parent != invalidNodeID else { return false }
            let siblingInTree = context.tree.children(of: node.parent).contains {
                context.tree.name(of: $0) == siblingName
            }
            if !siblingInTree {
                let parentPath = context.tree.path(of: node.parent)
                let siblingPath = parentPath == "/" ? "/\(siblingName)" : "\(parentPath)/\(siblingName)"
                guard fileSystem.exists(at: siblingPath) else {
                    return false
                }
            }
        }

        // 9. Age and active-project checks
        if enforceAgeAndActiveFilters {
            if let minAgeDays = matcher.minAgeDays, minAgeDays > 0 {
                let effectiveTimestamp = max(node.modificationTime, node.lastAccessTime)
                let cutoff = context.referenceDate.timeIntervalSince1970 - TimeInterval(minAgeDays) * 86_400
                guard effectiveTimestamp > 0 && TimeInterval(effectiveTimestamp) <= cutoff else {
                    return false
                }
            }

            if let activeDays = matcher.excludeActiveProjectDays, activeDays > 0 {
                guard node.parent != invalidNodeID,
                      let projectMod = context.projectLastModifiedTimestamp(projectID: node.parent, excludingSubtree: nodeID),
                      projectMod > 0 else {
                    return false
                }
                let cutoff = context.referenceDate.timeIntervalSince1970 - TimeInterval(activeDays) * 86_400
                guard TimeInterval(projectMod) <= cutoff else {
                    return false
                }
            }
        }

        // 10. Uninstalled app check (App Leftovers)
        if matcher.checkUninstalledApp {
            let identity = Self.extractAppIdentity(fromPath: nodePath, nodeName: nodeName, fileSystem: fileSystem)
            // Conservative: skip Apple system identifiers or unresolved identities
            if identity.isSystemAppleIdentifier {
                return false
            }
            guard identity.bundleIdentifier != nil || identity.appName != nil else {
                return false
            }
            if context.isAppInstalled(bundleID: identity.bundleIdentifier, appName: identity.appName) {
                return false
            }
        }

        return true
    }

    private func matchesPathWithoutNode(_ path: String, rule: CleanupRule, homePath: String) -> Bool {
        let matcher = rule.matcher
        guard !matcher.checkUninstalledApp, matcher.requiredSiblingFile == nil else {
            return false
        }

        let nodeName = URL(fileURLWithPath: path).lastPathComponent
        let relativeToHome = Self.relativePath(path, toHome: homePath)

        if let excludedNames = matcher.excludedNames, excludedNames.contains(nodeName) {
            return false
        }
        if let excludedGlobs = matcher.excludedPathGlobs,
           matchesAnyGlob(excludedGlobs, fullPath: path, relativeToHome: relativeToHome) {
            return false
        }
        if let rawPrefix = matcher.pathPrefixRelativeToHome, !rawPrefix.isEmpty {
            let prefix = Self.normalizeRelativePrefix(rawPrefix)
            guard let rel = relativeToHome, rel == prefix || rel.hasPrefix(prefix + "/") else {
                return false
            }
        }
        if let globs = matcher.pathGlobs, !globs.isEmpty {
            guard matchesAnyGlob(globs, fullPath: path, relativeToHome: relativeToHome) else {
                return false
            }
        }
        if let exactNames = matcher.exactFolderNames, !exactNames.isEmpty {
            guard exactNames.contains(nodeName) else { return false }
        }
        if let extensions = matcher.extensions, !extensions.isEmpty {
            guard let ext = Self.fileExtension(of: nodeName) else { return false }
            let allowed = Set(extensions.map { $0.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ".")) })
            guard allowed.contains(ext) else { return false }
        }

        let hasFinePattern = !(matcher.pathGlobs?.isEmpty ?? true)
            || !(matcher.exactFolderNames?.isEmpty ?? true)
            || !(matcher.extensions?.isEmpty ?? true)
        if !hasFinePattern, let rawPrefix = matcher.pathPrefixRelativeToHome, !rawPrefix.isEmpty {
            return relativeToHome == Self.normalizeRelativePrefix(rawPrefix)
        }
        return true
    }

    // MARK: - Glob & Path Helpers

    private func matchesAnyGlob(_ globs: [String], fullPath: String, relativeToHome: String?) -> Bool {
        for glob in globs {
            if glob.hasPrefix("/") {
                if PathGlobMatcher.matches(pattern: glob, path: fullPath) {
                    return true
                }
            } else if let relative = relativeToHome {
                if PathGlobMatcher.matches(pattern: glob, path: relative) {
                    return true
                }
            }
        }
        return false
    }

    private static func prioritizeRules(_ rules: [CleanupRule]) -> [CleanupRule] {
        rules.sorted { lhs, rhs in
            let lScore = specificityScore(for: lhs.matcher)
            let rScore = specificityScore(for: rhs.matcher)
            if lScore != rScore {
                return lScore > rScore
            }
            return lhs.id < rhs.id
        }
    }

    private static func specificityScore(for matcher: RuleMatcher) -> Int {
        var score = 0
        if !matcher.checkUninstalledApp { score += 1000 }
        if matcher.requiredSiblingFile != nil { score += 200 }
        if let globs = matcher.pathGlobs, !globs.isEmpty {
            let bestGlobScore = globs.map { glob -> Int in
                let segments = glob.split(separator: "/").count
                let wildcardPenalty = (glob.contains("**") ? 30 : 0) + (glob.contains("*") ? 10 : 0)
                return segments * 25 - wildcardPenalty
            }.max() ?? 0
            score += bestGlobScore
        }
        if let prefix = matcher.pathPrefixRelativeToHome, !prefix.isEmpty {
            score += prefix.split(separator: "/").count * 15
        }
        if let exact = matcher.exactFolderNames, !exact.isEmpty {
            score += 40
        }
        if let exts = matcher.extensions, !exts.isEmpty {
            score += 20
        }
        return score
    }

    private static func relativePath(_ path: String, toHome homePath: String) -> String? {
        if path == homePath {
            return ""
        }
        if homePath == "/" {
            return path.hasPrefix("/") ? String(path.dropFirst()) : path
        }
        let prefix = homePath + "/"
        guard path.hasPrefix(prefix) else { return nil }
        return String(path.dropFirst(prefix.count))
    }

    private static func normalizeRelativePrefix(_ prefix: String) -> String {
        var cleaned = prefix.trimmingCharacters(in: .whitespacesAndNewlines)
        while cleaned.hasPrefix("/") { cleaned.removeFirst() }
        while cleaned.hasSuffix("/") { cleaned.removeLast() }
        return cleaned
    }

    private static func parentPath(of path: String) -> String {
        guard path != "/" else { return "/" }
        guard let slash = path.lastIndex(of: "/") else { return "" }
        if slash == path.startIndex {
            return "/"
        }
        return String(path[..<slash])
    }

    private static func fileExtension(of name: String) -> String? {
        guard let dot = name.lastIndex(of: "."), dot != name.startIndex else { return nil }
        let ext = String(name[name.index(after: dot)...]).lowercased()
        return ext.isEmpty ? nil : ext
    }

    private struct AppIdentity {
        let bundleIdentifier: String?
        let appName: String?
        let displayOwner: String?
        let isSystemAppleIdentifier: Bool
    }

    private static func extractAppIdentity(
        fromPath path: String,
        nodeName: String,
        fileSystem: any FileSystemProvider
    ) -> AppIdentity {
        var cleaned = nodeName
        for suffix in [".plist", ".savedState"] where cleaned.hasSuffix(suffix) {
            cleaned = String(cleaned.dropLast(suffix.count))
        }

        // Strip 10-char team ID prefix or `group.` if present
        if cleaned.hasPrefix("group.") {
            cleaned = String(cleaned.dropFirst("group.".count))
        }

        let lower = cleaned.lowercased()
        let isSystemApple = lower.hasPrefix("com.apple.") || lower.hasPrefix(".globalpreferences")

        let dotParts = cleaned.split(separator: ".")
        let looksLikeBundleID = dotParts.count >= 3 && !cleaned.contains(" ")

        let providerOwner = fileSystem.ownerAppName(for: path)

        let bundleID = looksLikeBundleID ? cleaned : nil
        let appName: String?
        if let providerOwner, !providerOwner.isEmpty, providerOwner != cleaned {
            appName = providerOwner
        } else if !looksLikeBundleID && !cleaned.isEmpty {
            appName = cleaned
        } else if let lastPart = dotParts.last, !lastPart.isEmpty {
            appName = String(lastPart)
        } else {
            appName = nil
        }

        return AppIdentity(
            bundleIdentifier: bundleID,
            appName: appName,
            displayOwner: providerOwner ?? appName ?? bundleID,
            isSystemAppleIdentifier: isSystemApple
        )
    }
}

// MARK: - Evaluation Context & Caching

private struct EvaluationContext {
    let tree: ScanTree
    let homePath: String
    let referenceDate: Date
    let ignoredPaths: Set<String>
    let fileSystem: any FileSystemProvider

    var claimedNodeIDs: Set<NodeID> = []
    private var appInstalledCache: [AppInstallKey: Bool] = [:]
    private var projectModTimeCache: [ProjectModKey: Int32] = [:]

    private struct AppInstallKey: Hashable {
        let bundleID: String?
        let appName: String?
    }

    private struct ProjectModKey: Hashable {
        let projectID: NodeID
        let excludedSubtreeID: NodeID
    }

    init(
        tree: ScanTree,
        homePath: String,
        referenceDate: Date,
        ignoredPaths: Set<String>,
        fileSystem: any FileSystemProvider
    ) {
        self.tree = tree
        self.homePath = homePath
        self.referenceDate = referenceDate
        self.ignoredPaths = ignoredPaths
        self.fileSystem = fileSystem
    }

    func isPathIgnored(_ path: String) -> Bool {
        if ignoredPaths.isEmpty { return false }
        if ignoredPaths.contains(path) { return true }
        for ignored in ignoredPaths {
            if ignored == "/" { return true }
            if path.hasPrefix(ignored + "/") {
                return true
            }
        }
        return false
    }

    mutating func markClaimedSubtree(_ rootID: NodeID) {
        var stack: [NodeID] = [rootID]
        while let currentID = stack.popLast() {
            claimedNodeIDs.insert(currentID)
            if let node = tree.node(id: currentID), node.isDirectory, node.firstChild != invalidNodeID {
                stack.append(contentsOf: tree.children(of: currentID))
            }
        }
    }

    func hasClaimedDescendant(_ rootID: NodeID) -> Bool {
        guard !claimedNodeIDs.isEmpty else { return false }
        var stack: [NodeID] = tree.children(of: rootID)
        while let currentID = stack.popLast() {
            if claimedNodeIDs.contains(currentID) {
                return true
            }
            if let node = tree.node(id: currentID), node.isDirectory, node.firstChild != invalidNodeID {
                stack.append(contentsOf: tree.children(of: currentID))
            }
        }
        return false
    }

    mutating func isAppInstalled(bundleID: String?, appName: String?) -> Bool {
        let key = AppInstallKey(bundleID: bundleID, appName: appName)
        if let cached = appInstalledCache[key] {
            return cached
        }
        let installed = fileSystem.isAppInstalled(bundleIdentifier: bundleID, appName: appName)
        appInstalledCache[key] = installed
        return installed
    }

    mutating func projectLastModifiedTimestamp(projectID: NodeID, excludingSubtree excludedID: NodeID) -> Int32? {
        let key = ProjectModKey(projectID: projectID, excludedSubtreeID: excludedID)
        if let cached = projectModTimeCache[key] {
            return cached
        }
        guard let projectNode = tree.node(id: projectID) else { return nil }
        var maxTimestamp = projectNode.modificationTime
        var stack: [NodeID] = tree.children(of: projectID)
        while let currentID = stack.popLast() {
            if currentID == excludedID { continue }
            guard let node = tree.node(id: currentID) else { continue }
            if node.modificationTime > maxTimestamp {
                maxTimestamp = node.modificationTime
            }
            if node.isDirectory && !node.isSymlink && node.firstChild != invalidNodeID {
                stack.append(contentsOf: tree.children(of: currentID))
            }
        }
        projectModTimeCache[key] = maxTimestamp
        return maxTimestamp
    }
}

// MARK: - Path Segment Glob Matcher

enum PathGlobMatcher {
    /// Matches POSIX-style path globs supporting `*` (within segment), `?` (single char), and `**` (0+ segments).
    static func matches(pattern: String, path: String) -> Bool {
        let patternSegments = splitSegments(pattern)
        let pathSegments = splitSegments(path)
        return matchSegments(pattern: patternSegments, pi: 0, path: pathSegments, ti: 0)
    }

    private static func splitSegments(_ path: String) -> [String] {
        path.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
    }

    private static func matchSegments(pattern: [String], pi: Int, path: [String], ti: Int) -> Bool {
        var pIndex = pi
        var tIndex = ti

        while pIndex < pattern.count {
            let pSeg = pattern[pIndex]
            if pSeg == "**" {
                // Skip consecutive `**`
                while pIndex + 1 < pattern.count && pattern[pIndex + 1] == "**" {
                    pIndex += 1
                }
                if pIndex == pattern.count - 1 {
                    return true
                }
                for nextT in tIndex...path.count {
                    if matchSegments(pattern: pattern, pi: pIndex + 1, path: path, ti: nextT) {
                        return true
                    }
                }
                return false
            }

            guard tIndex < path.count else { return false }
            guard matchSingleSegment(pattern: pSeg, text: path[tIndex]) else { return false }
            pIndex += 1
            tIndex += 1
        }

        return tIndex == path.count
    }

    private static func matchSingleSegment(pattern: String, text: String) -> Bool {
        let p = Array(pattern)
        let t = Array(text)
        var pi = 0
        var ti = 0
        var starIdx = -1
        var matchIdx = 0

        while ti < t.count {
            if pi < p.count && (p[pi] == "?" || p[pi] == t[ti]) {
                pi += 1
                ti += 1
            } else if pi < p.count && p[pi] == "*" {
                starIdx = pi
                matchIdx = ti
                pi += 1
            } else if starIdx != -1 {
                pi = starIdx + 1
                matchIdx += 1
                ti = matchIdx
            } else {
                return false
            }
        }

        while pi < p.count && p[pi] == "*" {
            pi += 1
        }
        return pi == p.count
    }
}
