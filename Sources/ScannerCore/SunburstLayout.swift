import Foundation
import PlatformAbstraction

/// A single radial wedge in a sunburst disk usage visualization.
public struct SunburstSlice: Sendable, Hashable, Identifiable {
    public let id: String
    public let nodeID: NodeID?
    public let aggregateCount: Int
    public let parentNodeID: NodeID
    public let depth: Int
    public let startAngle: Double
    public let endAngle: Double
    public let innerRadius: Double
    public let outerRadius: Double
    public let allocatedSize: UInt64
    public let kind: FileKind
    public let label: String
    public let isAggregate: Bool

    public init(
        id: String,
        nodeID: NodeID?,
        aggregateCount: Int,
        parentNodeID: NodeID,
        depth: Int,
        startAngle: Double,
        endAngle: Double,
        innerRadius: Double,
        outerRadius: Double,
        allocatedSize: UInt64,
        kind: FileKind,
        label: String,
        isAggregate: Bool
    ) {
        self.id = id
        self.nodeID = nodeID
        self.aggregateCount = aggregateCount
        self.parentNodeID = parentNodeID
        self.depth = depth
        self.startAngle = startAngle
        self.endAngle = endAngle
        self.innerRadius = innerRadius
        self.outerRadius = outerRadius
        self.allocatedSize = allocatedSize
        self.kind = kind
        self.label = label
        self.isAggregate = isAggregate
    }
}

/// Computes radial sunburst slices and hit-testing geometry from a `ScanTree`.
public enum SunburstLayout {
    private static let centerHoleRadius: Double = 0.2

    public static func compute(
        tree: ScanTree,
        rootID: NodeID,
        maxDepth: Int = 4,
        minAngleRadians: Double = 0.025
    ) -> [SunburstSlice] {
        guard maxDepth >= 1, tree.node(id: rootID) != nil else {
            return []
        }

        let ringWidth = (1.0 - centerHoleRadius) / Double(maxDepth)
        var slices: [SunburstSlice] = []

        appendSlices(
            parentID: rootID,
            tree: tree,
            depth: 1,
            maxDepth: maxDepth,
            startAngle: 0.0,
            endAngle: 2.0 * Double.pi,
            ringWidth: ringWidth,
            minAngleRadians: max(0.0, minAngleRadians),
            into: &slices
        )

        return slices
    }

    public static func hitTest(
        slices: [SunburstSlice],
        angle: Double,
        radius: Double
    ) -> SunburstSlice? {
        guard !slices.isEmpty, radius >= 0 else { return nil }
        let twoPi = 2.0 * Double.pi
        var normalizedAngle = angle.truncatingRemainder(dividingBy: twoPi)
        if normalizedAngle < 0 {
            normalizedAngle += twoPi
        }

        return slices.first { slice in
            radius >= slice.innerRadius &&
            radius <= slice.outerRadius &&
            normalizedAngle >= slice.startAngle &&
            normalizedAngle <= slice.endAngle
        }
    }

    private static func appendSlices(
        parentID: NodeID,
        tree: ScanTree,
        depth: Int,
        maxDepth: Int,
        startAngle: Double,
        endAngle: Double,
        ringWidth: Double,
        minAngleRadians: Double,
        into slices: inout [SunburstSlice]
    ) {
        guard depth <= maxDepth else { return }
        let parentSpan = endAngle - startAngle
        guard parentSpan > 0 else { return }

        var children: [(id: NodeID, node: ScanNode)] = []
        for childID in tree.children(of: parentID) {
            guard let childNode = tree.node(id: childID), childNode.allocatedSize > 0 else {
                continue
            }
            children.append((childID, childNode))
        }
        guard !children.isEmpty else { return }

        children.sort {
            if $0.node.allocatedSize != $1.node.allocatedSize {
                return $0.node.allocatedSize > $1.node.allocatedSize
            }
            return $0.id < $1.id
        }

        let totalBytes = children.reduce(UInt64(0)) { $0 &+ $1.node.allocatedSize }
        guard totalBytes > 0 else { return }

        let innerRadius = centerHoleRadius + Double(depth - 1) * ringWidth
        let outerRadius = centerHoleRadius + Double(depth) * ringWidth

        var cursor = startAngle
        var aggregatedBytes: UInt64 = 0
        var aggregatedCount = 0

        for child in children {
            let fraction = Double(child.node.allocatedSize) / Double(totalBytes)
            let span = parentSpan * fraction

            if span >= minAngleRadians {
                let sliceEnd = min(endAngle, cursor + span)
                let slice = SunburstSlice(
                    id: "node-\(child.id)",
                    nodeID: child.id,
                    aggregateCount: 1,
                    parentNodeID: parentID,
                    depth: depth,
                    startAngle: cursor,
                    endAngle: sliceEnd,
                    innerRadius: innerRadius,
                    outerRadius: outerRadius,
                    allocatedSize: child.node.allocatedSize,
                    kind: child.node.kind,
                    label: tree.name(of: child.id),
                    isAggregate: false
                )
                slices.append(slice)

                if depth < maxDepth &&
                    child.node.isDirectory &&
                    !child.node.isSymlink &&
                    child.node.firstChild != invalidNodeID {
                    appendSlices(
                        parentID: child.id,
                        tree: tree,
                        depth: depth + 1,
                        maxDepth: maxDepth,
                        startAngle: cursor,
                        endAngle: sliceEnd,
                        ringWidth: ringWidth,
                        minAngleRadians: minAngleRadians,
                        into: &slices
                    )
                }

                cursor = sliceEnd
            } else {
                aggregatedBytes &+= child.node.allocatedSize
                aggregatedCount += 1
            }
        }

        if aggregatedCount > 0 && endAngle > cursor {
            let label = aggregatedCount == 1
                ? "1 smaller item"
                : "\(aggregatedCount) smaller items"
            slices.append(
                SunburstSlice(
                    id: "agg-\(parentID)-\(depth)",
                    nodeID: nil,
                    aggregateCount: aggregatedCount,
                    parentNodeID: parentID,
                    depth: depth,
                    startAngle: cursor,
                    endAngle: endAngle,
                    innerRadius: innerRadius,
                    outerRadius: outerRadius,
                    allocatedSize: aggregatedBytes,
                    kind: .other,
                    label: label,
                    isAggregate: true
                )
            )
        }
    }
}
