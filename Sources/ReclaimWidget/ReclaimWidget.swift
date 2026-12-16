import Foundation
import PlatformAbstraction
import ReclaimPlatformMacOS
import SwiftUI
import WidgetKit

/// Timeline entry representing current macOS storage and safe reclaimable savings for `ReclaimWidget`.
public struct ReclaimStorageEntry: TimelineEntry, Sendable {
    public let date: Date
    public let snapshot: WidgetStorageSnapshot
    public let isPlaceholder: Bool

    public init(date: Date, snapshot: WidgetStorageSnapshot, isPlaceholder: Bool = false) {
        self.date = date
        self.snapshot = snapshot
        self.isPlaceholder = isPlaceholder
    }
}

/// WidgetKit timeline provider reading shared `WidgetSnapshotStore` data with live volume fallback.
public struct ReclaimStorageTimelineProvider: TimelineProvider {
    private let store: WidgetSnapshotStore
    private let volumeProvider: MacOSVolumeInfoProvider

    public init(
        store: WidgetSnapshotStore = WidgetSnapshotStore(),
        volumeProvider: MacOSVolumeInfoProvider = MacOSVolumeInfoProvider()
    ) {
        self.store = store
        self.volumeProvider = volumeProvider
    }

    public func placeholder(in context: Context) -> ReclaimStorageEntry {
        ReclaimStorageEntry(date: Date(), snapshot: .placeholder, isPlaceholder: true)
    }

    public func getSnapshot(in context: Context, completion: @escaping (ReclaimStorageEntry) -> Void) {
        if context.isPreview {
            completion(ReclaimStorageEntry(date: Date(), snapshot: .placeholder, isPlaceholder: true))
            return
        }
        let snapshot = loadLiveOrCachedSnapshot()
        completion(ReclaimStorageEntry(date: Date(), snapshot: snapshot, isPlaceholder: false))
    }

    public func getTimeline(in context: Context, completion: @escaping (Timeline<ReclaimStorageEntry>) -> Void) {
        let now = Date()
        let snapshot = loadLiveOrCachedSnapshot()
        let entry = ReclaimStorageEntry(date: now, snapshot: snapshot, isPlaceholder: false)
        let nextRefresh = Calendar.current.date(byAdding: .minute, value: 30, to: now) ?? now.addingTimeInterval(1800)
        completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
    }

    private func loadLiveOrCachedSnapshot() -> WidgetStorageSnapshot {
        let cached = store.load()
        if let volumes = try? volumeProvider.listVolumes(),
           let startup = volumes.first(where: { $0.isStartupVolume })
            ?? volumes.first(where: { $0.mountPath == "/" })
            ?? volumes.first {
            return WidgetStorageSnapshot(
                volume: startup,
                safeReclaimableBytes: cached?.safeReclaimableBytes ?? 0,
                updatedAt: cached?.updatedAt ?? Date()
            )
        }
        return cached ?? .placeholder
    }
}

/// macOS Desktop / Notification Center storage widget supporting small and medium sizes.
public struct ReclaimStorageWidget: Widget {
    public static let kind = "com.sunnysahsi.reclaim.widget"

    public init() {}

    public var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: ReclaimStorageTimelineProvider()) { entry in
            ReclaimStorageWidgetEntryView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Reclaim Disk Space")
        .description("Monitor free space, purgeable storage, and safe reclaimable savings on your Mac.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

#if RECLAIM_WIDGET_EXTENSION
@main
struct ReclaimStorageWidgetBundle: WidgetBundle {
    var body: some Widget {
        ReclaimStorageWidget()
    }
}
#endif

private struct ReclaimStorageWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ReclaimStorageEntry

    private var snap: WidgetStorageSnapshot { entry.snapshot }

    var body: some View {
        switch family {
        case .systemMedium:
            mediumLayout
        default:
            smallLayout
        }
    }

    private var smallLayout: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "internaldrive.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tint)
                Text(snap.volumeName)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                Spacer()
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(formatBytes(snap.availableBytes))
                    .font(.title3.bold().monospacedDigit())
                    .foregroundStyle(snap.usedFraction > 0.88 ? .orange : .primary)
                    .minimumScaleFactor(0.8)
                    .lineLimit(1)
                Text("Available")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            capacityBar

            VStack(alignment: .leading, spacing: 3) {
                if snap.purgeableBytes > 0 {
                    HStack(spacing: 4) {
                        Circle().fill(.blue).frame(width: 5, height: 5)
                        Text("Purgeable \(formatBytes(snap.purgeableBytes))")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                HStack(spacing: 4) {
                    Circle().fill(.green).frame(width: 5, height: 5)
                    Text("Safe \(formatGB(snap.safeReclaimableBytes))")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(snap.safeReclaimableBytes > 0 ? .green : .secondary)
                        .lineLimit(1)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .redacted(reason: entry.isPlaceholder ? .placeholder : [])
    }

    private var mediumLayout: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "internaldrive.fill")
                        .foregroundStyle(.tint)
                    Text(snap.volumeName)
                        .font(.headline)
                        .lineLimit(1)
                }
                Spacer()
                Text("\(formatBytes(snap.availableBytes)) free")
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(snap.usedFraction > 0.88 ? .orange : .green)
            }

            capacityBar

            HStack(spacing: 12) {
                metricBox(
                    title: "Used",
                    value: formatBytes(snap.usedBytes),
                    subtitle: "of \(formatBytes(snap.totalBytes))",
                    accent: snap.usedFraction > 0.88 ? .orange : .primary
                )

                metricBox(
                    title: "Purgeable",
                    value: formatBytes(snap.purgeableBytes),
                    subtitle: "macOS managed",
                    accent: .blue
                )

                metricBox(
                    title: "Safe Reclaimable",
                    value: formatGB(snap.safeReclaimableBytes),
                    subtitle: "Smart Review",
                    accent: snap.safeReclaimableBytes > 0 ? .green : .secondary
                )
            }

            HStack {
                Text("Updated \(snap.updatedAt, style: .relative) ago")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                Spacer()
                Text(snap.mountPath)
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .redacted(reason: entry.isPlaceholder ? .placeholder : [])
    }

    private var capacityBar: some View {
        let total = max(1.0, Double(snap.totalBytes))
        let purgeable = min(Double(snap.purgeableBytes), total)
        let usedNonPurgeable = max(0.0, Double(snap.usedBytes) - purgeable)
        let usedPct = min(1.0, usedNonPurgeable / total)
        let purgeablePct = min(max(0.0, 1.0 - usedPct), purgeable / total)

        return GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(.quaternary)

                HStack(spacing: 1) {
                    if usedPct > 0 {
                        Capsule()
                            .fill(snap.usedFraction > 0.88 ? Color.orange : Color.accentColor)
                            .frame(width: max(3, geo.size.width * usedPct))
                    }
                    if purgeablePct > 0 {
                        Capsule()
                            .fill(Color.blue.opacity(0.65))
                            .frame(width: max(2, geo.size.width * purgeablePct))
                    }
                }
            }
        }
        .frame(height: 8)
    }

    private func metricBox(title: String, value: String, subtitle: String, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(value)
                .font(.callout.bold().monospacedDigit())
                .foregroundStyle(accent)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(subtitle)
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 8))
    }

    private func formatBytes(_ bytes: UInt64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .decimal
        formatter.allowedUnits = [.useGB, .useTB, .useMB]
        formatter.isAdaptive = true
        return formatter.string(fromByteCount: Int64(clamping: bytes))
    }

    private func formatGB(_ bytes: UInt64) -> String {
        let gb = Double(bytes) / 1_000_000_000.0
        return String(format: "%.2f GB", gb)
    }
}
