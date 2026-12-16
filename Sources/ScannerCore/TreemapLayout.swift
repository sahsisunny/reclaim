import Foundation
import PlatformAbstraction

/// A positioned rectangle representing a node in a squarified treemap visualization.
public struct TreemapRect: Sendable, Hashable, Identifiable {
    public let id: NodeID
    public let x: Double
    public let y: Double
    public let width: Double
    public let height: Double
    public let depth: Int
    public let kind: FileKind
    public let allocatedSize: UInt64
    public let modificationTime: Int32
    public let label: String

    public init(
        id: NodeID,
        x: Double,
        y: Double,
        width: Double,
        height: Double,
        depth: Int,
        kind: FileKind,
        allocatedSize: UInt64,
        modificationTime: Int32,
        label: String
    ) {
        self.id = id
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.depth = depth
        self.kind = kind
        self.allocatedSize = allocatedSize
        self.modificationTime = modificationTime
        self.label = label
    }
}

/// Computes squarified treemap rectangles (Bruls, Huizing, van Wijk) off the main thread.
public enum SquarifiedTreemapLayout {
    public static func compute(
        tree: ScanTree,
        rootID: NodeID,
        width: Double,
        height: Double,
        maxDepth: Int = 2,
        maxItems: Int = 400
    ) -> [TreemapRect] {
        guard width > 0, height > 0, maxDepth >= 1, maxItems >= 1 else {
            return []
        }
        guard tree.node(id: rootID) != nil else {
            return []
        }

        var result: [TreemapRect] = []
        result.reserveCapacity(min(maxItems, 128))

        let topChildren = sortedNonZeroChildren(of: rootID, in: tree, limit: maxItems)
        guard !topChildren.isEmpty else {
            return []
        }

        let topRects = squarify(
            items: topChildren,
            tree: tree,
            boundsX: 0,
            boundsY: 0,
            boundsWidth: width,
            boundsHeight: height,
            depth: 1
        )
        result.append(contentsOf: topRects)

        guard maxDepth > 1, result.count < maxItems else {
            return Array(result.prefix(maxItems))
        }

        // Expand larger containers first so visual budget goes to the biggest directories.
        var expandable: [TreemapRect] = topRects.filter { rect in
            guard let node = tree.node(id: rect.id) else { return false }
            return node.isDirectory && !node.isSymlink && node.firstChild != invalidNodeID &&
                rect.width >= 4.0 && rect.height >= 4.0
        }
        expandable.sort { $0.allocatedSize > $1.allocatedSize }

        while !expandable.isEmpty && result.count < maxItems {
            let parentRect = expandable.removeFirst()
            guard parentRect.depth < maxDepth else { continue }
            let remainingBudget = maxItems - result.count
            guard remainingBudget > 0 else { break }

            let children = sortedNonZeroChildren(of: parentRect.id, in: tree, limit: remainingBudget)
            guard !children.isEmpty else { continue }

            let childRects = squarify(
                items: children,
                tree: tree,
                boundsX: parentRect.x,
                boundsY: parentRect.y,
                boundsWidth: parentRect.width,
                boundsHeight: parentRect.height,
                depth: parentRect.depth + 1
            )
            result.append(contentsOf: childRects)

            if parentRect.depth + 1 < maxDepth {
                let moreContainers = childRects.filter { rect in
                    guard let node = tree.node(id: rect.id) else { return false }
                    return node.isDirectory && !node.isSymlink && node.firstChild != invalidNodeID &&
                        rect.width >= 4.0 && rect.height >= 4.0
                }
                if !moreContainers.isEmpty {
                    expandable.append(contentsOf: moreContainers)
                    expandable.sort { $0.allocatedSize > $1.allocatedSize }
                }
            }
        }

        return result
    }

    private struct ChildItem {
        let id: NodeID
        let node: ScanNode
        let label: String
    }

    private static func sortedNonZeroChildren(
        of parentID: NodeID,
        in tree: ScanTree,
        limit: Int
    ) -> [ChildItem] {
        var items: [ChildItem] = []
        for childID in tree.children(of: parentID) {
            guard let node = tree.node(id: childID), node.allocatedSize > 0 else { continue }
            items.append(ChildItem(id: childID, node: node, label: tree.name(of: childID)))
        }
        items.sort {
            if $0.node.allocatedSize != $1.node.allocatedSize {
                return $0.node.allocatedSize > $1.node.allocatedSize
            }
            return $0.id < $1.id
        }
        if items.count > limit {
            return Array(items.prefix(limit))
        }
        return items
    }

    private static func squarify(
        items: [ChildItem],
        tree: ScanTree,
        boundsX: Double,
        boundsY: Double,
        boundsWidth: Double,
        boundsHeight: Double,
        depth: Int
    ) -> [TreemapRect] {
        guard !items.isEmpty, boundsWidth > 0, boundsHeight > 0 else { return [] }

        let totalSize = items.reduce(0.0) { $0 + Double($1.node.allocatedSize) }
        guard totalSize > 0 else { return [] }

        let totalArea = boundsWidth * boundsHeight
        let scale = totalArea / totalSize
        let areas = items.map { max(0.0, Double($0.node.allocatedSize) * scale) }

        var rects: [TreemapRect] = []
        rects.reserveCapacity(items.count)

        var rx = boundsX
        var ry = boundsY
        var rw = boundsWidth
        var rh = boundsHeight

        var index = 0
        while index < items.count {
            let shortSide = min(rw, rh)
            guard shortSide > 0 else { break }

            var rowEnd = index + 1
            var rowSum = areas[index]
            var currentWorst = worstAspectRatio(
                maxArea: areas[index],
                minArea: areas[index],
                sum: rowSum,
                sideLength: shortSide
            )

            while rowEnd < items.count {
                let candidateArea = areas[rowEnd]
                let nextSum = rowSum + candidateArea
                let nextWorst = worstAspectRatio(
                    maxArea: areas[index], // Sorted descending, so index is always max
                    minArea: candidateArea,
                    sum: nextSum,
                    sideLength: shortSide
                )
                if nextWorst <= currentWorst {
                    rowSum = nextSum
                    currentWorst = nextWorst
                    rowEnd += 1
                } else {
                    break
                }
            }

            // Lay out items[index..<rowEnd] in a strip along the short side.
            let horizontalStrip = rw < rh
            let stripThickness = rowSum > 0 ? (rowSum / shortSide) : 0
            let clampedThickness = horizontalStrip ? min(stripThickness, rh) : min(stripThickness, rw)

            var cursor = horizontalStrip ? rx : ry
            let stripEnd = horizontalStrip ? (rx + rw) : (ry + rh)

            for i in index..<rowEnd {
                let item = items[i]
                let isLastInRow = (i == rowEnd - 1)
                let length: Double
                if isLastInRow {
                    length = max(0.0, stripEnd - cursor)
                } else if rowSum > 0 {
                    length = max(0.0, (areas[i] / rowSum) * shortSide)
                } else {
                    length = 0
                }

                let rectX = horizontalStrip ? cursor : rx
                let rectY = horizontalStrip ? ry : cursor
                let rectW = horizontalStrip ? length : clampedThickness
                let rectH = horizontalStrip ? clampedThickness : length

                rects.append(
                    TreemapRect(
                        id: item.id,
                        x: rectX,
                        y: rectY,
                        width: rectW,
                        height: rectH,
                        depth: depth,
                        kind: item.node.kind,
                        allocatedSize: item.node.allocatedSize,
                        modificationTime: item.node.modificationTime,
                        label: item.label
                    )
                )
                cursor += length
            }

            if horizontalStrip {
                ry += clampedThickness
                rh = max(0.0, rh - clampedThickness)
            } else {
                rx += clampedThickness
                rw = max(0.0, rw - clampedThickness)
            }

            index = rowEnd
        }

        return rects
    }

    private static func worstAspectRatio(
        maxArea: Double,
        minArea: Double,
        sum: Double,
        sideLength: Double
    ) -> Double {
        guard sum > 0, sideLength > 0, minArea > 0 else {
            return Double.greatestFiniteMagnitude
        }
        let s2 = sum * sum
        let w2 = sideLength * sideLength
        let r1 = (w2 * maxArea) / s2
        let r2 = s2 / (w2 * minArea)
        return max(r1, r2)
    }
}
