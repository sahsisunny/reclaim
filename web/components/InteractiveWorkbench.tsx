"use client";

import React, { useId, useMemo, useState } from "react";
import {
  AlertTriangle,
  ArrowUpDown,
  Check,
  CheckCircle2,
  ChevronDown,
  ChevronUp,
  Copy,
  Cpu,
  Disc,
  FolderOpen,
  HardDrive,
  Info,
  Layers,
  List,
  Lock,
  RotateCcw,
  Search,
  ShieldCheck,
  Sparkles,
  Terminal,
  Trash2,
  X,
} from "lucide-react";
import { ReclaimLogo } from "@/components/ReclaimLogo";

type ViewId = "sunburst" | "treemap" | "list" | "smart-review" | "system-data";
type RiskLevel = "Safe" | "Review" | "Advanced" | "Protected";
type ResourceModeId = "low" | "balanced" | "fast";
type SortColumn = "name" | "size" | "percent" | "risk";
type SortDirection = "ascending" | "descending";

interface ResourceMode {
  id: ResourceModeId;
  label: string;
  shortLabel: string;
  threads: number;
  qos: string;
  cpuPercent: number;
  ramMb: number;
  description: string;
}

interface WorkbenchItem {
  id: string;
  name: string;
  parentGroup: string;
  path: string;
  allocatedSizeGb: number;
  risk: RiskLevel;
  color: string;
  tintClass: string;
  whatIs: string;
  whatRecreates: string;
  stageable: boolean;
  defaultStaged: boolean;
  command?: string;
}

interface SmartReviewCard {
  id: string;
  linkedItemId?: string;
  title: string;
  path: string;
  sizeGb: number;
  risk: "Safe" | "Review" | "Advanced";
  explanation: string;
  recreatesWith: string;
  command?: string;
  stageable: boolean;
}

interface SystemDataSlice {
  id: string;
  name: string;
  sizeGb: number;
  risk: "Safe" | "Review" | "Info";
  color: string;
  badgeClass: string;
  explanation: string;
  linkedItemId?: string;
}

const TOTAL_SCANNED_GB = 208.3;
const DISK_CAPACITY_GB = 500.0;

const RESOURCE_MODES: Record<ResourceModeId, ResourceMode> = {
  low: {
    id: "low",
    label: "Low Impact • 2 threads",
    shortLabel: "Low Impact",
    threads: 2,
    qos: "Background QoS",
    cpuPercent: 6,
    ramMb: 64,
    description: "Background-friendly while compiling or editing 4K video.",
  },
  balanced: {
    id: "balanced",
    label: "Balanced • 4 threads",
    shortLabel: "Balanced",
    threads: 4,
    qos: "Utility QoS",
    cpuPercent: 14,
    ramMb: 92,
    description: "Recommended default for fast APFS traversal with low heat.",
  },
  fast: {
    id: "fast",
    label: "Fast • 8 threads",
    shortLabel: "Fast",
    threads: 8,
    qos: "User-Initiated",
    cpuPercent: 29,
    ramMb: 138,
    description: "Maxes Apple Silicon NVMe throughput for instant rescans.",
  },
};

const WORKBENCH_ITEMS: WorkbenchItem[] = [
  {
    id: "movies-renders",
    name: "Movies & 4K Renders",
    parentGroup: "Media & Apps",
    path: "~/Movies/Final Cut & Exports",
    allocatedSizeGb: 64.0,
    risk: "Review",
    color: "#8b5cf6",
    tintClass: "bg-violet-500",
    whatIs:
      "Large Final Cut Pro render caches, optical flow files, and older 4K ProRes/HEVC exports.",
    whatRecreates:
      "Render caches regenerate inside Final Cut Pro; exported videos are recoverable from Trash until emptied.",
    stageable: true,
    defaultStaged: false,
  },
  {
    id: "applications",
    name: "Applications",
    parentGroup: "Media & Apps",
    path: "/Applications",
    allocatedSizeGb: 42.1,
    risk: "Review",
    color: "#3b82f6",
    tintClass: "bg-blue-500",
    whatIs:
      "Installed macOS app bundles. Reclaim's App Uninstaller pairs unused apps with leftover Containers and Preferences.",
    whatRecreates:
      "Reinstallable from the Mac App Store, Homebrew Cask, or original signed DMG.",
    stageable: true,
    defaultStaged: false,
  },
  {
    id: "system-data",
    name: "System Data",
    parentGroup: "macOS & System",
    path: "~/Library + /private/var + APFS Snapshots",
    allocatedSizeGb: 31.2,
    risk: "Protected",
    color: "#64748b",
    tintClass: "bg-slate-500",
    whatIs:
      "Non-overlapping sum of user caches, dev symbols, containers, logs, purgeable space, and local Time Machine snapshots.",
    whatRecreates:
      "Protected aggregate root. Reclaim never raw-deletes System Data; inspect safe contributors in the System Data tab.",
    stageable: false,
    defaultStaged: false,
  },
  {
    id: "xcode-derived",
    name: "Xcode DerivedData",
    parentGroup: "Developer & Caches",
    path: "~/Library/Developer/Xcode/DerivedData",
    allocatedSizeGb: 28.4,
    risk: "Safe",
    color: "#10b981",
    tintClass: "bg-emerald-500",
    whatIs:
      "Build intermediates, module caches, and Swift/Obj-C symbol indexes left over from Xcode builds.",
    whatRecreates:
      "Xcode rebuilds DerivedData automatically the next time you compile a project.",
    stageable: true,
    defaultStaged: true,
  },
  {
    id: "ios-simulators",
    name: "iOS Simulators",
    parentGroup: "Developer & Caches",
    path: "~/Library/Developer/CoreSimulator",
    allocatedSizeGb: 18.6,
    risk: "Review",
    color: "#f59e0b",
    tintClass: "bg-amber-500",
    whatIs:
      "Unavailable iOS/watchOS simulator runtimes and orphaned device data from older Xcode releases.",
    whatRecreates:
      "Downloadable anytime in Xcode → Settings → Platforms or via xcodebuild -downloadPlatform.",
    stageable: true,
    defaultStaged: false,
    command: "xcrun simctl delete unavailable",
  },
  {
    id: "node-modules",
    name: "node_modules (old)",
    parentGroup: "Developer & Caches",
    path: "~/Code/archive/*/node_modules",
    allocatedSizeGb: 14.2,
    risk: "Review",
    color: "#14b8a6",
    tintClass: "bg-teal-500",
    whatIs:
      "Dependency trees in archived web repositories untouched for 30+ days. Active projects (< 30d) are skipped automatically.",
    whatRecreates:
      "Run npm install, yarn, or pnpm install inside the project folder if you revisit it.",
    stageable: true,
    defaultStaged: false,
  },
  {
    id: "user-caches",
    name: "User Caches",
    parentGroup: "Developer & Caches",
    path: "~/Library/Caches",
    allocatedSizeGb: 9.8,
    risk: "Safe",
    color: "#0ea5e9",
    tintClass: "bg-sky-500",
    whatIs:
      "Transient browser caches, Homebrew bottle archives, and SwiftPM/pip download caches.",
    whatRecreates:
      "macOS and apps recreate needed cache entries automatically on next launch.",
    stageable: true,
    defaultStaged: true,
    command: "brew cleanup",
  },
];

const SMART_REVIEW_CARDS: SmartReviewCard[] = [
  {
    id: "sr-xcode",
    linkedItemId: "xcode-derived",
    title: "Xcode DerivedData & Build Indexes",
    path: "~/Library/Developer/Xcode/DerivedData",
    sizeGb: 28.4,
    risk: "Safe",
    explanation:
      "14 stale build folders from older Xcode projects. Cleaning keeps all source code intact and moves intermediates to Trash.",
    recreatesWith: "Xcode rebuilds automatically on next Build (⌘B).",
    stageable: true,
  },
  {
    id: "sr-node",
    linkedItemId: "node-modules",
    title: "Inactive node_modules (11 archived projects)",
    path: "~/Code/archive/*/node_modules",
    sizeGb: 14.2,
    risk: "Review",
    explanation:
      "Projects untouched for 30+ days. Reclaim verified each folder has a sibling package.json and skipped active repos modified under 30 days.",
    recreatesWith: "npm install / yarn / pnpm install restores exact lockfile versions.",
    stageable: true,
  },
  {
    id: "sr-caches",
    linkedItemId: "user-caches",
    title: "Homebrew Bottles & User Caches",
    path: "~/Library/Caches/Homebrew",
    sizeGb: 9.8,
    risk: "Safe",
    explanation:
      "Cached formula tarballs and browser media caches already superseded by newer versions.",
    recreatesWith: "Apps and Homebrew re-download only if reinstalled.",
    command: "brew cleanup",
    stageable: true,
  },
  {
    id: "sr-simulators",
    linkedItemId: "ios-simulators",
    title: "Unavailable iOS Simulator Runtimes",
    path: "~/Library/Developer/CoreSimulator",
    sizeGb: 18.6,
    risk: "Review",
    explanation:
      "Orphaned iOS 17.x and 18.0 simulator volumes no longer matched to your installed Xcode toolchain.",
    recreatesWith: "Use Xcode Platforms or Apple's native simctl command.",
    command: "xcrun simctl delete unavailable",
    stageable: true,
  },
  {
    id: "sr-renders",
    linkedItemId: "movies-renders",
    title: "Final Cut Render Caches & Old 4K Exports",
    path: "~/Movies/Final Cut & Exports",
    sizeGb: 64.0,
    risk: "Review",
    explanation:
      "Large media renders and exports older than 90 days. Review individual clips in Quick Look before committing.",
    recreatesWith: "Render files regenerate in Final Cut; exports move to Trash first.",
    stageable: true,
  },
  {
    id: "sr-docker",
    title: "Docker Desktop Virtual Disk & Unused Images",
    path: "~/Library/Containers/com.docker.docker/Data",
    sizeGb: 16.4,
    risk: "Advanced",
    explanation:
      "Never raw-deleted by Reclaim. Deleting Docker's VM image directly can corrupt active volumes—use Docker's own prune CLI instead.",
    recreatesWith: "Pull or rebuild images with docker compose up.",
    command: "docker system prune",
    stageable: false,
  },
];

const SYSTEM_DATA_SLICES: SystemDataSlice[] = [
  {
    id: "sd-caches",
    name: "User & App Caches",
    sizeGb: 9.8,
    risk: "Safe",
    color: "#0ea5e9",
    badgeClass: "bg-sky-500",
    explanation:
      "Browser, Spotify, and Homebrew bottle caches in ~/Library/Caches. Fully regenerable and safe to move to Trash.",
    linkedItemId: "user-caches",
  },
  {
    id: "sd-dev",
    name: "Xcode / Dev Support",
    sizeGb: 6.4,
    risk: "Review",
    color: "#10b981",
    badgeClass: "bg-emerald-500",
    explanation:
      "iOS DeviceSupport symbols, SwiftPM caches, and toolchain logs counted accurately without APFS firmlink duplication.",
  },
  {
    id: "sd-containers",
    name: "App Containers & VMs",
    sizeGb: 6.2,
    risk: "Review",
    color: "#6366f1",
    badgeClass: "bg-indigo-500",
    explanation:
      "Sandboxed ~/Library/Containers and Group Containers. Reclaim flags orphaned app containers separately from active apps.",
  },
  {
    id: "sd-purgeable",
    name: "APFS Purgeable Space",
    sizeGb: 3.9,
    risk: "Info",
    color: "#94a3b8",
    badgeClass: "bg-slate-400",
    explanation:
      "Space macOS can reclaim automatically on demand (iCloud cached assets, APFS clones). Shown separately so free space isn't overstated.",
  },
  {
    id: "sd-snapshots",
    name: "Time Machine Snapshots",
    sizeGb: 2.8,
    risk: "Review",
    color: "#f59e0b",
    badgeClass: "bg-amber-500",
    explanation:
      "Local APFS snapshots held until your backup drive reconnects. Inspectable via tmutil listlocalsnapshots without breaking backups.",
  },
  {
    id: "sd-logs",
    name: "Logs & Diagnostic Reports",
    sizeGb: 2.1,
    risk: "Safe",
    color: "#14b8a6",
    badgeClass: "bg-teal-500",
    explanation:
      "Rotated crash reports, ASL logs, and installer receipts in ~/Library/Logs.",
  },
];

const RISK_STYLES: Record<RiskLevel, string> = {
  Safe: "bg-emerald-500/12 text-emerald-700 border-emerald-500/25 dark:bg-emerald-500/15 dark:text-emerald-300 dark:border-emerald-500/30",
  Review:
    "bg-amber-500/12 text-amber-800 border-amber-500/25 dark:bg-amber-500/15 dark:text-amber-300 dark:border-amber-500/30",
  Advanced:
    "bg-rose-500/12 text-rose-700 border-rose-500/25 dark:bg-rose-500/15 dark:text-rose-300 dark:border-rose-500/30",
  Protected:
    "bg-slate-500/12 text-slate-700 border-slate-500/25 dark:bg-slate-500/20 dark:text-slate-300 dark:border-slate-500/30",
};

const RISK_ORDER: Record<RiskLevel, number> = {
  Safe: 1,
  Review: 2,
  Advanced: 3,
  Protected: 4,
};

const TABS: Array<{ id: ViewId; label: string; icon: React.ComponentType<{ className?: string }> }> =
  [
    { id: "sunburst", label: "Sunburst", icon: Disc },
    { id: "treemap", label: "Treemap", icon: Layers },
    { id: "list", label: "List", icon: List },
    { id: "smart-review", label: "Smart Review", icon: Sparkles },
    { id: "system-data", label: "System Data", icon: HardDrive },
  ];

function polarToCartesian(cx: number, cy: number, radius: number, angleDeg: number) {
  const rad = ((angleDeg - 90) * Math.PI) / 180;
  return {
    x: cx + radius * Math.cos(rad),
    y: cy + radius * Math.sin(rad),
  };
}

function describeRingArc(
  cx: number,
  cy: number,
  innerRadius: number,
  outerRadius: number,
  startAngle: number,
  endAngle: number
) {
  const clampedEnd = endAngle - startAngle >= 359.9 ? startAngle + 359.9 : endAngle;
  const outerStart = polarToCartesian(cx, cy, outerRadius, clampedEnd);
  const outerEnd = polarToCartesian(cx, cy, outerRadius, startAngle);
  const innerStart = polarToCartesian(cx, cy, innerRadius, clampedEnd);
  const innerEnd = polarToCartesian(cx, cy, innerRadius, startAngle);
  const largeArcFlag = clampedEnd - startAngle <= 180 ? "0" : "1";

  return [
    `M ${outerStart.x.toFixed(2)} ${outerStart.y.toFixed(2)}`,
    `A ${outerRadius} ${outerRadius} 0 ${largeArcFlag} 0 ${outerEnd.x.toFixed(2)} ${outerEnd.y.toFixed(2)}`,
    `L ${innerEnd.x.toFixed(2)} ${innerEnd.y.toFixed(2)}`,
    `A ${innerRadius} ${innerRadius} 0 ${largeArcFlag} 1 ${innerStart.x.toFixed(2)} ${innerStart.y.toFixed(2)}`,
    "Z",
  ].join(" ");
}

interface TreemapRect {
  item: WorkbenchItem;
  x: number;
  y: number;
  w: number;
  h: number;
}

function computeTreemapLayout(items: WorkbenchItem[]): TreemapRect[] {
  if (items.length === 0) return [];
  const sorted = [...items].sort((a, b) => b.allocatedSizeGb - a.allocatedSizeGb);
  const total = sorted.reduce((acc, item) => acc + item.allocatedSizeGb, 0);
  if (total <= 0) return [];

  const rects: TreemapRect[] = [];
  let x = 0;
  let y = 0;
  let w = 100;
  let h = 100;
  let remainingTotal = total;
  let index = 0;

  // Binary / slice-and-dice squarified partition keeping aspect ratios balanced
  while (index < sorted.length) {
    const remaining = sorted.slice(index);
    if (remaining.length === 1) {
      rects.push({ item: remaining[0], x, y, w, h });
      break;
    }

    const horizontalSplit = w >= h;
    let groupSize = 0;
    let splitAt = 1;
    const targetHalf = remainingTotal * 0.45;

    for (let i = 0; i < remaining.length - 1; i++) {
      groupSize += remaining[i].allocatedSizeGb;
      splitAt = i + 1;
      if (groupSize >= targetHalf) break;
    }

    const group = remaining.slice(0, splitAt);
    const ratio = groupSize / remainingTotal;

    if (horizontalSplit) {
      const groupW = w * ratio;
      let cursorY = y;
      for (const item of group) {
        const itemH = h * (item.allocatedSizeGb / groupSize);
        rects.push({ item, x, y: cursorY, w: groupW, h: itemH });
        cursorY += itemH;
      }
      x += groupW;
      w -= groupW;
    } else {
      const groupH = h * ratio;
      let cursorX = x;
      for (const item of group) {
        const itemW = w * (item.allocatedSizeGb / groupSize);
        rects.push({ item, x: cursorX, y, w: itemW, h: groupH });
        cursorX += itemW;
      }
      y += groupH;
      h -= groupH;
    }

    remainingTotal -= groupSize;
    index += splitAt;
  }

  return rects;
}

export function InteractiveWorkbench() {
  const uid = useId();
  const [activeView, setActiveView] = useState<ViewId>("sunburst");
  const [resourceModeId, setResourceModeId] = useState<ResourceModeId>("balanced");
  const [searchQuery, setSearchQuery] = useState("");
  const [selectedId, setSelectedId] = useState<string>("xcode-derived");
  const [hoveredId, setHoveredId] = useState<string | null>(null);
  const [stagedIds, setStagedIds] = useState<string[]>(["xcode-derived", "user-caches"]);
  const [trashedReceipt, setTrashedReceipt] = useState<{
    items: WorkbenchItem[];
    freedGb: number;
    receiptId: string;
  } | null>(null);
  const [undoFeedback, setUndoFeedback] = useState<string | null>(null);
  const [copiedCommand, setCopiedCommand] = useState<string | null>(null);
  const [riskFilter, setRiskFilter] = useState<"All" | "Safe" | "Review" | "Advanced">("All");
  const [sortColumn, setSortColumn] = useState<SortColumn>("size");
  const [sortDirection, setSortDirection] = useState<SortDirection>("descending");
  const [sortAnnouncement, setSortAnnouncement] = useState<string>("");
  const [selectedSystemSliceId, setSelectedSystemSliceId] = useState<string>("sd-caches");

  const resourceMode = RESOURCE_MODES[resourceModeId];

  const trashedIdSet = useMemo(
    () => new Set(trashedReceipt ? trashedReceipt.items.map((i) => i.id) : []),
    [trashedReceipt]
  );

  const visibleItems = useMemo(() => {
    const q = searchQuery.trim().toLowerCase();
    return WORKBENCH_ITEMS.filter((item) => {
      if (trashedIdSet.has(item.id)) return false;
      if (!q) return true;
      return (
        item.name.toLowerCase().includes(q) ||
        item.path.toLowerCase().includes(q) ||
        item.parentGroup.toLowerCase().includes(q) ||
        item.risk.toLowerCase().includes(q)
      );
    });
  }, [searchQuery, trashedIdSet]);

  const sortedListItems = useMemo(() => {
    const collator = new Intl.Collator(undefined, { numeric: true, sensitivity: "base" });
    const factor = sortDirection === "ascending" ? 1 : -1;
    return [...visibleItems].sort((a, b) => {
      switch (sortColumn) {
        case "name":
          return factor * collator.compare(a.name, b.name);
        case "size":
        case "percent":
          return factor * (a.allocatedSizeGb - b.allocatedSizeGb);
        case "risk":
          return factor * (RISK_ORDER[a.risk] - RISK_ORDER[b.risk]);
      }
    });
  }, [visibleItems, sortColumn, sortDirection]);

  const activeTotalGb = useMemo(
    () => visibleItems.reduce((sum, item) => sum + item.allocatedSizeGb, 0),
    [visibleItems]
  );

  const totalRemainingScannedGb = useMemo(
    () =>
      WORKBENCH_ITEMS.filter((i) => !trashedIdSet.has(i.id)).reduce(
        (sum, item) => sum + item.allocatedSizeGb,
        0
      ),
    [trashedIdSet]
  );

  const inspectedItem = useMemo(() => {
    const targetId = hoveredId ?? selectedId;
    const found =
      visibleItems.find((i) => i.id === targetId) ??
      visibleItems[0] ??
      WORKBENCH_ITEMS.find((i) => i.id === targetId) ??
      WORKBENCH_ITEMS[0];
    return found;
  }, [hoveredId, selectedId, visibleItems]);

  const stagedItems = useMemo(
    () => WORKBENCH_ITEMS.filter((item) => stagedIds.includes(item.id) && !trashedIdSet.has(item.id)),
    [stagedIds, trashedIdSet]
  );

  const stagedTotalGb = useMemo(
    () => stagedItems.reduce((sum, item) => sum + item.allocatedSizeGb, 0),
    [stagedItems]
  );

  const sunburstGeometry = useMemo(() => {
    const total = activeTotalGb > 0 ? activeTotalGb : 1;
    // Order slices so parent groups stay contiguous around the circle
    const ordered = [
      "xcode-derived",
      "ios-simulators",
      "node-modules",
      "user-caches",
      "movies-renders",
      "applications",
      "system-data",
    ]
      .map((id) => visibleItems.find((i) => i.id === id))
      .filter((i): i is WorkbenchItem => Boolean(i));

    let currentAngle = 0;
    const outerSlices = ordered.map((item) => {
      const sweep = (item.allocatedSizeGb / total) * 360;
      const startAngle = currentAngle;
      const endAngle = currentAngle + sweep;
      currentAngle = endAngle;
      return { item, startAngle, endAngle, midAngle: (startAngle + endAngle) / 2 };
    });

    const groupTotals = new Map<string, { total: number; color: string }>();
    for (const s of outerSlices) {
      const prev = groupTotals.get(s.item.parentGroup);
      if (prev) {
        prev.total += s.item.allocatedSizeGb;
      } else {
        const groupColor =
          s.item.parentGroup === "Developer & Caches"
            ? "#0d9488"
            : s.item.parentGroup === "Media & Apps"
              ? "#6366f1"
              : "#475569";
        groupTotals.set(s.item.parentGroup, {
          total: s.item.allocatedSizeGb,
          color: groupColor,
        });
      }
    }

    let innerCursor = 0;
    const innerRings = Array.from(groupTotals.entries()).map(([group, data]) => {
      const sweep = (data.total / total) * 360;
      const startAngle = innerCursor;
      const endAngle = innerCursor + sweep;
      innerCursor = endAngle;
      return { group, ...data, startAngle, endAngle };
    });

    return { outerSlices, innerRings };
  }, [visibleItems, activeTotalGb]);

  const treemapRects = useMemo(() => computeTreemapLayout(visibleItems), [visibleItems]);

  const filteredSmartCards = useMemo(() => {
    const q = searchQuery.trim().toLowerCase();
    return SMART_REVIEW_CARDS.filter((card) => {
      if (card.linkedItemId && trashedIdSet.has(card.linkedItemId)) return false;
      if (riskFilter !== "All" && card.risk !== riskFilter) return false;
      if (!q) return true;
      return (
        card.title.toLowerCase().includes(q) ||
        card.path.toLowerCase().includes(q) ||
        card.explanation.toLowerCase().includes(q)
      );
    });
  }, [riskFilter, searchQuery, trashedIdSet]);

  const selectedSystemSlice = useMemo(
    () =>
      SYSTEM_DATA_SLICES.find((s) => s.id === selectedSystemSliceId) ?? SYSTEM_DATA_SLICES[0],
    [selectedSystemSliceId]
  );

  function toggleStage(id: string) {
    const target = WORKBENCH_ITEMS.find((i) => i.id === id);
    if (!target || !target.stageable) return;
    setUndoFeedback(null);
    setStagedIds((prev) =>
      prev.includes(id) ? prev.filter((item) => item !== id) : [...prev, id]
    );
  }

  function handleDryRunClean() {
    if (stagedItems.length === 0) return;
    const freedGb = Number(stagedTotalGb.toFixed(1));
    const receiptId = `TR-${String(Math.floor(1000 + stagedItems.length * 137))}`;
    setTrashedReceipt({
      items: stagedItems,
      freedGb,
      receiptId,
    });
    setStagedIds([]);
    setUndoFeedback(null);
  }

  function handleUndoRestore() {
    if (!trashedReceipt) return;
    const restoredIds = trashedReceipt.items.map((i) => i.id);
    const restoredGb = trashedReceipt.freedGb;
    const count = trashedReceipt.items.length;
    setTrashedReceipt(null);
    setStagedIds(restoredIds);
    setUndoFeedback(
      `Restored ${count} ${count === 1 ? "item" : "items"} (${restoredGb.toFixed(1)} GB) from Trash to original paths.`
    );
  }

  function handleCopyCommand(cmd: string) {
    if (typeof navigator !== "undefined" && navigator.clipboard) {
      navigator.clipboard.writeText(cmd).catch(() => {});
    }
    setCopiedCommand(cmd);
    setTimeout(() => {
      setCopiedCommand((prev) => (prev === cmd ? null : prev));
    }, 1800);
  }

  function handleSort(column: SortColumn, label: string) {
    const nextDir: SortDirection =
      sortColumn === column && sortDirection === "descending" ? "ascending" : "descending";
    setSortColumn(column);
    setSortDirection(nextDir);
    setSortAnnouncement(`Sorted by ${label}, ${nextDir}, ${sortedListItems.length} rows`);
  }

  function handleTabKeyDown(e: React.KeyboardEvent<HTMLButtonElement>, currentIndex: number) {
    let nextIndex: number | null = null;
    if (e.key === "ArrowRight") nextIndex = (currentIndex + 1) % TABS.length;
    else if (e.key === "ArrowLeft") nextIndex = (currentIndex - 1 + TABS.length) % TABS.length;
    else if (e.key === "Home") nextIndex = 0;
    else if (e.key === "End") nextIndex = TABS.length - 1;

    if (nextIndex !== null) {
      e.preventDefault();
      const nextTab = TABS[nextIndex];
      setActiveView(nextTab.id);
      const nextEl = document.getElementById(`${uid}-tab-${nextTab.id}`);
      nextEl?.focus();
    }
  }

  const inspectorVisible =
    activeView === "sunburst" || activeView === "treemap" || activeView === "list";

  return (
    <div className="rounded-3xl border border-zinc-200/90 bg-white/95 shadow-[0_24px_80px_-24px_rgba(15,23,42,0.18)] backdrop-blur-xl dark:border-zinc-800 dark:bg-zinc-950/95 dark:shadow-[0_24px_80px_-24px_rgba(0,0,0,0.65)] overflow-hidden">
      {/* Top macOS Window Chrome */}
      <div className="border-b border-zinc-200/80 bg-zinc-50/90 px-4 py-3 dark:border-zinc-800/90 dark:bg-zinc-900/90">
        <div className="flex flex-wrap items-center justify-between gap-3">
          {/* Left: Traffic Lights + App Title */}
          <div className="flex items-center gap-3 min-w-0">
            <div className="flex items-center gap-1.5" aria-hidden="true">
              <span className="h-3 w-3 rounded-full bg-[#ff5f57] ring-1 ring-black/10" />
              <span className="h-3 w-3 rounded-full bg-[#febc2e] ring-1 ring-black/10" />
              <span className="h-3 w-3 rounded-full bg-[#28c840] ring-1 ring-black/10" />
            </div>
            <div className="flex items-center gap-2 pl-1">
              <ReclaimLogo size={20} className="h-5 w-5" />
              <span className="text-sm font-semibold tracking-tight text-zinc-900 dark:text-zinc-50">
                reclaim
              </span>
              <span className="hidden sm:inline-flex items-center gap-1 rounded-full border border-zinc-200 bg-white px-2 py-0.5 text-[11px] font-medium text-zinc-600 dark:border-zinc-700 dark:bg-zinc-800 dark:text-zinc-300">
                <HardDrive className="h-3 w-3 text-sky-500" aria-hidden="true" />
                Macintosh HD • {totalRemainingScannedGb.toFixed(1)} / {DISK_CAPACITY_GB} GB
              </span>
            </div>
          </div>

          {/* Right: Resource Mode Pill + Search Pill */}
          <div className="flex flex-wrap items-center gap-2">
            {/* Resource mode selector + live CPU/RAM readout */}
            <div
              className="flex items-center gap-1 rounded-full border border-zinc-200 bg-white p-1 dark:border-zinc-700/80 dark:bg-zinc-950"
              role="group"
              aria-label="Scanner CPU and memory resource mode"
            >
              {(["low", "balanced", "fast"] as ResourceModeId[]).map((modeId) => {
                const mode = RESOURCE_MODES[modeId];
                const isActive = resourceModeId === modeId;
                return (
                  <button
                    key={modeId}
                    type="button"
                    onClick={() => setResourceModeId(modeId)}
                    aria-pressed={isActive}
                    className={`rounded-full px-2.5 py-1 text-[11px] font-medium transition-colors focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-sky-500 ${
                      isActive
                        ? "bg-zinc-900 text-white dark:bg-zinc-100 dark:text-zinc-900"
                        : "text-zinc-600 hover:text-zinc-900 dark:text-zinc-400 dark:hover:text-zinc-100"
                    }`}
                  >
                    {modeId === "balanced" ? mode.label : mode.shortLabel}
                  </button>
                );
              })}
            </div>

            {/* Search / filter pill */}
            <div className="relative">
              <Search
                className="pointer-events-none absolute left-2.5 top-1/2 h-3.5 w-3.5 -translate-y-1/2 text-zinc-400"
                aria-hidden="true"
              />
              <input
                type="search"
                value={searchQuery}
                onChange={(e) => setSearchQuery(e.target.value)}
                placeholder="Filter paths or items…"
                aria-label="Filter storage items"
                className="w-44 sm:w-52 rounded-full border border-zinc-200 bg-white py-1.5 pl-8 pr-7 text-xs text-zinc-900 placeholder:text-zinc-400 focus:border-sky-500 focus:outline-none dark:border-zinc-700 dark:bg-zinc-950 dark:text-zinc-100 dark:placeholder:text-zinc-500"
              />
              {searchQuery && (
                <button
                  type="button"
                  onClick={() => setSearchQuery("")}
                  aria-label="Clear filter"
                  className="absolute right-2 top-1/2 -translate-y-1/2 rounded-full p-0.5 text-zinc-400 hover:text-zinc-700 dark:hover:text-zinc-200"
                >
                  <X className="h-3 w-3" />
                </button>
              )}
            </div>
          </div>
        </div>

        {/* Second Toolbar Row: Segmented View Switcher + Live CPU/RAM Meter */}
        <div className="mt-3 flex flex-wrap items-center justify-between gap-3">
          {/* Segmented View Switcher */}
          <div
            role="tablist"
            aria-label="Workbench views"
            className="flex max-w-full items-center gap-1 overflow-x-auto rounded-xl border border-zinc-200/90 bg-zinc-100/90 p-1 dark:border-zinc-800 dark:bg-zinc-950/80"
          >
            {TABS.map((tab, idx) => {
              const Icon = tab.icon;
              const isSelected = activeView === tab.id;
              return (
                <button
                  key={tab.id}
                  id={`${uid}-tab-${tab.id}`}
                  type="button"
                  role="tab"
                  aria-selected={isSelected}
                  tabIndex={isSelected ? 0 : -1}
                  onClick={() => setActiveView(tab.id)}
                  onKeyDown={(e) => handleTabKeyDown(e, idx)}
                  className={`flex shrink-0 items-center gap-1.5 rounded-lg px-3 py-1.5 text-xs font-medium transition-all focus-visible:outline-2 focus-visible:outline-offset-1 focus-visible:outline-sky-500 ${
                    isSelected
                      ? "bg-white text-zinc-950 shadow-sm ring-1 ring-zinc-200/80 dark:bg-zinc-800 dark:text-white dark:ring-zinc-700"
                      : "text-zinc-600 hover:text-zinc-900 dark:text-zinc-400 dark:hover:text-zinc-200"
                  }`}
                >
                  <Icon className="h-3.5 w-3.5" aria-hidden="true" />
                  <span>{tab.label}</span>
                </button>
              );
            })}
          </div>

          {/* Live CPU / RAM Meter */}
          <div
            className="flex items-center gap-3 rounded-xl border border-zinc-200/80 bg-white/80 px-3 py-1.5 text-[11px] dark:border-zinc-800 dark:bg-zinc-950/70"
            aria-live="polite"
          >
            <div className="flex items-center gap-1.5 text-zinc-600 dark:text-zinc-400">
              <Cpu className="h-3.5 w-3.5 text-emerald-500" aria-hidden="true" />
              <span className="font-medium text-zinc-800 dark:text-zinc-200">
                {resourceMode.threads} threads
              </span>
              <span className="hidden md:inline text-zinc-400">• {resourceMode.qos}</span>
            </div>
            <div className="flex items-center gap-1.5">
              <span className="text-zinc-500 dark:text-zinc-400">CPU</span>
              <div className="h-1.5 w-14 overflow-hidden rounded-full bg-zinc-200 dark:bg-zinc-800">
                <div
                  className="h-full rounded-full bg-sky-500 transition-all duration-300 motion-reduce:transition-none"
                  style={{ width: `${Math.min(100, resourceMode.cpuPercent * 2.5)}%` }}
                />
              </div>
              <span className="font-mono font-medium tabular-nums text-zinc-800 dark:text-zinc-200">
                {resourceMode.cpuPercent}%
              </span>
            </div>
            <div className="flex items-center gap-1.5 border-l border-zinc-200 pl-2.5 dark:border-zinc-800">
              <span className="text-zinc-500 dark:text-zinc-400">RAM</span>
              <span className="font-mono font-medium tabular-nums text-zinc-800 dark:text-zinc-200">
                {resourceMode.ramMb} MB
              </span>
            </div>
          </div>
        </div>
      </div>

      {/* Main Content Area */}
      <div
        role="tabpanel"
        aria-labelledby={`${uid}-tab-${activeView}`}
        className="grid grid-cols-1 lg:grid-cols-12 min-h-[450px]"
      >
        {/* Left/Center Interactive View */}
        <div
          className={`${
            inspectorVisible ? "lg:col-span-7 xl:col-span-8" : "lg:col-span-12"
          } p-5 sm:p-6`}
        >
          {/* SUNBURST VIEW */}
          {activeView === "sunburst" && (
            <div className="flex flex-col items-center justify-between gap-6 sm:flex-row">
              {visibleItems.length === 0 ? (
                <EmptyFilterState onReset={() => setSearchQuery("")} />
              ) : (
                <>
                  <div className="relative flex w-full max-w-[330px] shrink-0 items-center justify-center">
                    <svg
                      viewBox="0 0 320 320"
                      className="h-auto w-full drop-shadow-sm"
                      role="img"
                      aria-label="Interactive Sunburst disk map"
                    >
                      {/* Outer background track */}
                      <circle
                        cx="160"
                        cy="160"
                        r="142"
                        className="fill-zinc-100/70 dark:fill-zinc-900/70"
                      />

                      {/* Inner category ring */}
                      {sunburstGeometry.innerRings.map((ring) => (
                        <path
                          key={ring.group}
                          d={describeRingArc(160, 160, 62, 92, ring.startAngle, ring.endAngle)}
                          fill={ring.color}
                          fillOpacity={0.28}
                          stroke="currentColor"
                          strokeWidth={1.5}
                          className="text-white dark:text-zinc-950"
                        />
                      ))}

                      {/* Outer interactive slices */}
                      {sunburstGeometry.outerSlices.map(({ item, startAngle, endAngle }) => {
                        const isSelected = inspectedItem.id === item.id;
                        const isStaged = stagedIds.includes(item.id);
                        return (
                          <path
                            key={item.id}
                            d={describeRingArc(
                              160,
                              160,
                              95,
                              isSelected ? 148 : 140,
                              startAngle,
                              endAngle
                            )}
                            fill={item.color}
                            fillOpacity={isSelected ? 1 : 0.82}
                            stroke="currentColor"
                            strokeWidth={isSelected ? 2.5 : 1.5}
                            className="cursor-pointer text-white transition-all duration-150 focus:outline-none dark:text-zinc-950"
                            role="button"
                            tabIndex={0}
                            aria-label={`${item.name}, ${item.allocatedSizeGb.toFixed(1)} GB, ${item.risk}${isStaged ? ", staged in Collector" : ""}`}
                            onMouseEnter={() => setHoveredId(item.id)}
                            onMouseLeave={() => setHoveredId(null)}
                            onClick={() => setSelectedId(item.id)}
                            onKeyDown={(e) => {
                              if (e.key === "Enter" || e.key === " ") {
                                e.preventDefault();
                                setSelectedId(item.id);
                              }
                            }}
                          />
                        );
                      })}

                      {/* Center Hub */}
                      <circle
                        cx="160"
                        cy="160"
                        r="58"
                        className="fill-white stroke-zinc-200 dark:fill-zinc-950 dark:stroke-zinc-800"
                        strokeWidth={1.5}
                      />
                    </svg>

                    {/* Center Hub Overlay Text */}
                    <div className="pointer-events-none absolute inset-0 flex flex-col items-center justify-center px-12 text-center">
                      <span
                        className="h-2 w-2 rounded-full mb-1"
                        style={{ backgroundColor: inspectedItem.color }}
                      />
                      <span className="text-[11px] font-medium text-zinc-500 dark:text-zinc-400 line-clamp-1">
                        {inspectedItem.name}
                      </span>
                      <span className="font-mono text-lg font-bold tracking-tight tabular-nums text-zinc-950 dark:text-white">
                        {inspectedItem.allocatedSizeGb.toFixed(1)} GB
                      </span>
                      <span className="text-[10px] text-zinc-500 dark:text-zinc-400">
                        {((inspectedItem.allocatedSizeGb / TOTAL_SCANNED_GB) * 100).toFixed(1)}% of
                        scanned
                      </span>
                    </div>
                  </div>

                  {/* Interactive Slice Legend */}
                  <div className="w-full space-y-1.5">
                    <div className="mb-2 flex items-center justify-between text-xs text-zinc-500 dark:text-zinc-400">
                      <span className="font-medium uppercase tracking-wider text-[10px]">
                        Click or hover any ring slice
                      </span>
                      <span className="font-mono tabular-nums">
                        {activeTotalGb.toFixed(1)} GB shown
                      </span>
                    </div>
                    {visibleItems.map((item) => {
                      const isSelected = inspectedItem.id === item.id;
                      const isStaged = stagedIds.includes(item.id);
                      return (
                        <button
                          key={item.id}
                          type="button"
                          onMouseEnter={() => setHoveredId(item.id)}
                          onMouseLeave={() => setHoveredId(null)}
                          onClick={() => setSelectedId(item.id)}
                          className={`flex w-full items-center justify-between rounded-xl border px-3 py-2 text-left text-xs transition-colors ${
                            isSelected
                              ? "border-sky-500/60 bg-sky-50/70 dark:border-sky-400/50 dark:bg-sky-950/30"
                              : "border-zinc-200/70 bg-zinc-50/50 hover:bg-zinc-100/70 dark:border-zinc-800/80 dark:bg-zinc-900/40 dark:hover:bg-zinc-800/60"
                          }`}
                        >
                          <div className="flex items-center gap-2.5 min-w-0">
                            <span
                              className="h-2.5 w-2.5 shrink-0 rounded-full"
                              style={{ backgroundColor: item.color }}
                              aria-hidden="true"
                            />
                            <span className="truncate font-medium text-zinc-900 dark:text-zinc-100">
                              {item.name}
                            </span>
                            {isStaged && (
                              <span className="inline-flex items-center gap-0.5 rounded-full bg-emerald-500/15 px-1.5 py-0.5 text-[10px] font-medium text-emerald-700 dark:text-emerald-300">
                                <Check className="h-2.5 w-2.5" />
                                Staged
                              </span>
                            )}
                          </div>
                          <span className="ml-2 shrink-0 font-mono font-semibold tabular-nums text-zinc-700 dark:text-zinc-300">
                            {item.allocatedSizeGb.toFixed(1)} GB
                          </span>
                        </button>
                      );
                    })}
                  </div>
                </>
              )}
            </div>
          )}

          {/* TREEMAP VIEW */}
          {activeView === "treemap" && (
            <div className="space-y-3">
              <div className="flex flex-wrap items-center justify-between gap-2 text-xs text-zinc-500 dark:text-zinc-400">
                <span>
                  Squarified proportional tiles — area reflects allocated APFS blocks on disk
                </span>
                <span className="font-mono tabular-nums">{activeTotalGb.toFixed(1)} GB</span>
              </div>

              {treemapRects.length === 0 ? (
                <EmptyFilterState onReset={() => setSearchQuery("")} />
              ) : (
                <div className="relative h-[340px] w-full overflow-hidden rounded-2xl border border-zinc-200 bg-zinc-100 p-1 dark:border-zinc-800 dark:bg-zinc-900">
                  <div className="relative h-full w-full">
                    {treemapRects.map(({ item, x, y, w, h }) => {
                      const isSelected = inspectedItem.id === item.id;
                      const isStaged = stagedIds.includes(item.id);
                      const isCompact = w < 22 || h < 22;
                      return (
                        <button
                          key={item.id}
                          type="button"
                          onClick={() => setSelectedId(item.id)}
                          style={{
                            left: `${x}%`,
                            top: `${y}%`,
                            width: `${w}%`,
                            height: `${h}%`,
                          }}
                          aria-label={`${item.name}, ${item.allocatedSizeGb.toFixed(1)} GB, ${item.risk}`}
                          className="group absolute p-0.5 text-left focus:z-10 focus:outline-none"
                        >
                          <div
                            style={{ backgroundColor: item.color }}
                            className={`flex h-full w-full flex-col justify-between rounded-xl p-2.5 text-white transition-all ${
                              isSelected
                                ? "ring-2 ring-zinc-950 ring-offset-1 dark:ring-white"
                                : "opacity-90 group-hover:opacity-100"
                            }`}
                          >
                            <div className="flex items-start justify-between gap-1">
                              <span
                                className={`font-semibold leading-tight drop-shadow-sm ${
                                  isCompact ? "text-[11px] line-clamp-1" : "text-xs sm:text-sm"
                                }`}
                              >
                                {item.name}
                              </span>
                              {isStaged && (
                                <span className="shrink-0 rounded-full bg-black/30 p-0.5">
                                  <Check className="h-3 w-3 text-white" aria-hidden="true" />
                                </span>
                              )}
                            </div>

                            <div className="flex items-end justify-between gap-1">
                              <span className="font-mono text-xs sm:text-sm font-bold tabular-nums drop-shadow-sm">
                                {item.allocatedSizeGb.toFixed(1)} GB
                              </span>
                              {!isCompact && (
                                <span className="rounded-md bg-black/25 px-1.5 py-0.5 text-[10px] font-medium backdrop-blur-xs">
                                  {item.risk}
                                </span>
                              )}
                            </div>
                          </div>
                        </button>
                      );
                    })}
                  </div>
                </div>
              )}
            </div>
          )}

          {/* LIST VIEW */}
          {activeView === "list" && (
            <div className="space-y-3">
              <div role="status" className="sr-only">
                {sortAnnouncement}
              </div>
              {sortedListItems.length === 0 ? (
                <EmptyFilterState onReset={() => setSearchQuery("")} />
              ) : (
                <div
                  tabIndex={0}
                  role="region"
                  aria-label="Sortable storage items table"
                  className="overflow-x-auto rounded-2xl border border-zinc-200/90 dark:border-zinc-800"
                >
                  <table className="w-full min-w-[540px] border-collapse text-left text-xs">
                    <caption className="sr-only">
                      Scanned Macintosh HD storage items with allocated size, percentage, risk, and
                      staging action
                    </caption>
                    <thead className="bg-zinc-50 text-[11px] uppercase tracking-wider text-zinc-500 dark:bg-zinc-900/90 dark:text-zinc-400">
                      <tr className="border-b border-zinc-200/80 dark:border-zinc-800">
                        {(
                          [
                            { key: "name", label: "Name", align: "text-left" },
                            { key: "size", label: "Allocated Size", align: "text-right" },
                            { key: "percent", label: "%", align: "text-right" },
                            { key: "risk", label: "Risk", align: "text-left" },
                          ] as const
                        ).map((col) => {
                          const isSorted = sortColumn === col.key;
                          return (
                            <th
                              key={col.key}
                              scope="col"
                              aria-sort={isSorted ? sortDirection : undefined}
                              className="p-0 font-semibold"
                            >
                              <button
                                type="button"
                                title={`Sort by ${col.label}`}
                                onClick={() => handleSort(col.key, col.label)}
                                className={`flex w-full items-center gap-1 px-3 py-2.5 hover:text-zinc-900 dark:hover:text-zinc-100 ${
                                  col.align === "text-right" ? "justify-end" : "justify-start"
                                }`}
                              >
                                <span>{col.label}</span>
                                {isSorted ? (
                                  sortDirection === "ascending" ? (
                                    <ChevronUp className="h-3.5 w-3.5" aria-hidden="true" />
                                  ) : (
                                    <ChevronDown className="h-3.5 w-3.5" aria-hidden="true" />
                                  )
                                ) : (
                                  <ArrowUpDown
                                    className="h-3 w-3 opacity-45"
                                    aria-hidden="true"
                                  />
                                )}
                              </button>
                            </th>
                          );
                        })}
                        <th scope="col" className="px-3 py-2.5 text-right font-semibold">
                          Action
                        </th>
                      </tr>
                    </thead>
                    <tbody className="divide-y divide-zinc-200/70 dark:divide-zinc-800/80">
                      {sortedListItems.map((item) => {
                        const isSelected = inspectedItem.id === item.id;
                        const isStaged = stagedIds.includes(item.id);
                        const pctNum = (item.allocatedSizeGb / TOTAL_SCANNED_GB) * 100;
                        const pct = pctNum.toFixed(1);
                        const barWidth = `${Math.min(100, Math.max(1, pctNum)).toFixed(1)}%`;
                        return (
                          <tr
                            key={item.id}
                            onClick={() => setSelectedId(item.id)}
                            style={
                              isSelected
                                ? undefined
                                : {
                                    backgroundImage: `linear-gradient(90deg, ${item.color}24 0%, ${item.color}24 ${barWidth}, transparent ${barWidth})`,
                                  }
                            }
                            className={`cursor-pointer transition-colors ${
                              isSelected
                                ? "bg-sky-50/70 dark:bg-sky-950/30"
                                : "hover:bg-zinc-50/60 dark:hover:bg-zinc-900/40"
                            }`}
                          >
                            <td className="px-3 py-2.5">
                              <div className="flex items-center gap-2">
                                <span
                                  className="h-2.5 w-2.5 shrink-0 rounded-full"
                                  style={{ backgroundColor: item.color }}
                                  aria-hidden="true"
                                />
                                <div className="min-w-0">
                                  <div className="font-medium text-zinc-900 dark:text-zinc-100">
                                    {item.name}
                                  </div>
                                  <div className="truncate font-mono text-[10px] text-zinc-500 dark:text-zinc-400">
                                    {item.path}
                                  </div>
                                </div>
                              </div>
                            </td>
                            <td className="px-3 py-2.5 text-right font-mono font-semibold tabular-nums text-zinc-900 dark:text-zinc-100">
                              {item.allocatedSizeGb.toFixed(1)} GB
                            </td>
                            <td className="px-3 py-2.5 text-right font-mono tabular-nums text-zinc-600 dark:text-zinc-400">
                              {pct}%
                            </td>
                            <td className="px-3 py-2.5">
                              <span
                                className={`inline-flex items-center rounded-full border px-2 py-0.5 text-[10px] font-semibold ${RISK_STYLES[item.risk]}`}
                              >
                                {item.risk}
                              </span>
                            </td>
                            <td
                              className="px-3 py-2.5 text-right"
                              onClick={(e) => e.stopPropagation()}
                            >
                              {item.stageable ? (
                                <button
                                  type="button"
                                  onClick={() => toggleStage(item.id)}
                                  className={`rounded-lg px-2.5 py-1 text-[11px] font-medium transition-colors ${
                                    isStaged
                                      ? "bg-emerald-500/15 text-emerald-700 ring-1 ring-emerald-500/30 hover:bg-emerald-500/25 dark:text-emerald-300"
                                      : "bg-zinc-900 text-white hover:bg-zinc-700 dark:bg-zinc-100 dark:text-zinc-900 dark:hover:bg-zinc-300"
                                  }`}
                                >
                                  {isStaged ? "Staged ✓" : "Stage"}
                                </button>
                              ) : (
                                <button
                                  type="button"
                                  onClick={() => setActiveView("system-data")}
                                  className="rounded-lg border border-zinc-200 px-2.5 py-1 text-[11px] font-medium text-zinc-600 hover:bg-zinc-100 dark:border-zinc-700 dark:text-zinc-300 dark:hover:bg-zinc-800"
                                >
                                  Breakdown
                                </button>
                              )}
                            </td>
                          </tr>
                        );
                      })}
                    </tbody>
                  </table>
                </div>
              )}
            </div>
          )}

          {/* SMART REVIEW VIEW */}
          {activeView === "smart-review" && (
            <div className="space-y-4">
              <div className="flex flex-wrap items-center justify-between gap-3">
                <div>
                  <h3 className="text-sm font-semibold text-zinc-900 dark:text-zinc-50">
                    Explainable Cleanup Suggestions
                  </h3>
                  <p className="text-xs text-zinc-500 dark:text-zinc-400">
                    Every suggestion states what it is, what recreates it, and its Safety Guard
                    tier.
                  </p>
                </div>

                {/* Risk Filter Pills */}
                <div className="flex flex-wrap items-center gap-1.5">
                  {(["All", "Safe", "Review", "Advanced"] as const).map((level) => (
                    <button
                      key={level}
                      type="button"
                      onClick={() => setRiskFilter(level)}
                      aria-pressed={riskFilter === level}
                      className={`rounded-full border px-2.5 py-1 text-[11px] font-medium transition-colors ${
                        riskFilter === level
                          ? "border-zinc-900 bg-zinc-900 text-white dark:border-zinc-100 dark:bg-zinc-100 dark:text-zinc-900"
                          : "border-zinc-200 bg-white text-zinc-600 hover:bg-zinc-50 dark:border-zinc-700 dark:bg-zinc-900 dark:text-zinc-300 dark:hover:bg-zinc-800"
                      }`}
                    >
                      {level}
                    </button>
                  ))}
                </div>
              </div>

              {filteredSmartCards.length === 0 ? (
                <EmptyFilterState
                  onReset={() => {
                    setSearchQuery("");
                    setRiskFilter("All");
                  }}
                />
              ) : (
                <div className="grid grid-cols-1 gap-3 md:grid-cols-2">
                  {filteredSmartCards.map((card) => {
                    const isStaged = card.linkedItemId
                      ? stagedIds.includes(card.linkedItemId)
                      : false;
                    const checkboxId = `${uid}-sr-${card.id}`;
                    return (
                      <div
                        key={card.id}
                        className={`flex flex-col justify-between rounded-2xl border p-4 transition-colors ${
                          isStaged
                            ? "border-emerald-500/40 bg-emerald-50/40 dark:border-emerald-500/35 dark:bg-emerald-950/20"
                            : "border-zinc-200/80 bg-zinc-50/50 dark:border-zinc-800 dark:bg-zinc-900/50"
                        }`}
                      >
                        <div className="space-y-2">
                          <div className="flex items-start justify-between gap-2">
                            <div className="flex items-start gap-2.5">
                              {card.stageable && card.linkedItemId ? (
                                <input
                                  id={checkboxId}
                                  type="checkbox"
                                  checked={isStaged}
                                  onChange={() => toggleStage(card.linkedItemId!)}
                                  className="mt-1 h-4 w-4 rounded border-zinc-300 text-emerald-600 focus:ring-sky-500 dark:border-zinc-600 dark:bg-zinc-900"
                                />
                              ) : (
                                <Lock
                                  className="mt-1 h-4 w-4 shrink-0 text-rose-500"
                                  aria-hidden="true"
                                />
                              )}
                              <div>
                                <label
                                  htmlFor={card.stageable ? checkboxId : undefined}
                                  className={`block text-xs font-semibold text-zinc-900 dark:text-zinc-50 ${
                                    card.stageable ? "cursor-pointer" : ""
                                  }`}
                                >
                                  {card.title}
                                </label>
                                <div className="mt-0.5 font-mono text-[10px] text-zinc-500 dark:text-zinc-400">
                                  {card.path}
                                </div>
                              </div>
                            </div>

                            <div className="flex shrink-0 flex-col items-end gap-1">
                              <span className="font-mono text-xs font-bold tabular-nums text-zinc-900 dark:text-zinc-100">
                                {card.sizeGb.toFixed(1)} GB
                              </span>
                              <span
                                className={`inline-flex items-center rounded-full border px-2 py-0.5 text-[10px] font-semibold ${RISK_STYLES[card.risk]}`}
                              >
                                {card.risk}
                              </span>
                            </div>
                          </div>

                          <p className="text-xs leading-relaxed text-zinc-600 dark:text-zinc-300">
                            {card.explanation}
                          </p>
                        </div>

                        <div className="mt-3 space-y-2 border-t border-zinc-200/70 pt-2.5 dark:border-zinc-800">
                          <div className="text-[11px] text-zinc-500 dark:text-zinc-400">
                            <span className="font-semibold text-zinc-700 dark:text-zinc-300">
                              Recreates with:{" "}
                            </span>
                            {card.recreatesWith}
                          </div>

                          {card.command && (
                            <div className="flex items-center justify-between gap-2 rounded-lg border border-zinc-200 bg-zinc-900 px-2.5 py-1.5 text-[11px] text-zinc-100 dark:border-zinc-700 dark:bg-black">
                              <code className="flex items-center gap-1.5 truncate font-mono">
                                <Terminal
                                  className="h-3 w-3 shrink-0 text-emerald-400"
                                  aria-hidden="true"
                                />
                                {card.command}
                              </code>
                              <button
                                type="button"
                                onClick={() => handleCopyCommand(card.command!)}
                                aria-label={`Copy command ${card.command}`}
                                className="inline-flex shrink-0 items-center gap-1 rounded bg-zinc-800 px-1.5 py-0.5 text-[10px] font-medium text-zinc-200 hover:bg-zinc-700"
                              >
                                {copiedCommand === card.command ? (
                                  <>
                                    <Check className="h-2.5 w-2.5 text-emerald-400" />
                                    Copied
                                  </>
                                ) : (
                                  <>
                                    <Copy className="h-2.5 w-2.5" />
                                    Copy
                                  </>
                                )}
                              </button>
                            </div>
                          )}
                        </div>
                      </div>
                    );
                  })}
                </div>
              )}
            </div>
          )}

          {/* SYSTEM DATA VIEW */}
          {activeView === "system-data" && (
            <div className="space-y-5">
              <div className="flex flex-wrap items-start justify-between gap-3">
                <div>
                  <h3 className="text-sm font-semibold text-zinc-900 dark:text-zinc-50">
                    macOS &ldquo;System Data&rdquo; Breakdown — 31.2 GB (Non-Overlapping)
                  </h3>
                  <p className="mt-0.5 text-xs text-zinc-500 dark:text-zinc-400">
                    Reclaim deduplicates APFS clones and firmlinks so every contributor sums cleanly
                    without double-counting.
                  </p>
                </div>
                <span className="inline-flex items-center gap-1.5 rounded-full border border-sky-500/25 bg-sky-500/10 px-2.5 py-1 text-[11px] font-medium text-sky-700 dark:text-sky-300">
                  <ShieldCheck className="h-3.5 w-3.5" aria-hidden="true" />
                  APFS Clone &amp; Firmlink Aware
                </span>
              </div>

              {/* Non-overlapping stacked bar */}
              <div className="space-y-2">
                <div
                  className="flex h-6 w-full overflow-hidden rounded-xl border border-zinc-200 bg-zinc-100 p-0.5 dark:border-zinc-800 dark:bg-zinc-900"
                  role="group"
                  aria-label="System Data non-overlapping breakdown bar"
                >
                  {SYSTEM_DATA_SLICES.map((slice) => {
                    const widthPct = (slice.sizeGb / 31.2) * 100;
                    const isActive = selectedSystemSlice.id === slice.id;
                    return (
                      <button
                        key={slice.id}
                        type="button"
                        onClick={() => setSelectedSystemSliceId(slice.id)}
                        style={{ width: `${widthPct}%`, backgroundColor: slice.color }}
                        aria-label={`${slice.name}: ${slice.sizeGb.toFixed(1)} GB`}
                        title={`${slice.name}: ${slice.sizeGb.toFixed(1)} GB`}
                        className={`h-full first:rounded-l-lg last:rounded-r-lg transition-opacity ${
                          isActive ? "opacity-100 ring-2 ring-inset ring-white/90" : "opacity-80 hover:opacity-100"
                        }`}
                      />
                    );
                  })}
                </div>
                <div className="flex flex-wrap items-center justify-between gap-2 text-[11px] text-zinc-500 dark:text-zinc-400">
                  <span>0 GB</span>
                  <span className="font-mono font-medium text-zinc-700 dark:text-zinc-300">
                    Total verified: 9.8 + 6.4 + 6.2 + 3.9 + 2.8 + 2.1 = 31.2 GB
                  </span>
                </div>
              </div>

              {/* Contributors Grid */}
              <div className="grid grid-cols-1 gap-2.5 sm:grid-cols-2 lg:grid-cols-3">
                {SYSTEM_DATA_SLICES.map((slice) => {
                  const isActive = selectedSystemSlice.id === slice.id;
                  const linkedStaged = slice.linkedItemId
                    ? stagedIds.includes(slice.linkedItemId)
                    : false;
                  return (
                    <div
                      key={slice.id}
                      onClick={() => setSelectedSystemSliceId(slice.id)}
                      className={`cursor-pointer rounded-2xl border p-3.5 transition-colors ${
                        isActive
                          ? "border-sky-500/60 bg-sky-50/50 dark:border-sky-400/50 dark:bg-sky-950/25"
                          : "border-zinc-200/80 bg-zinc-50/60 hover:bg-zinc-100/60 dark:border-zinc-800 dark:bg-zinc-900/50 dark:hover:bg-zinc-800/60"
                      }`}
                    >
                      <div className="flex items-center justify-between gap-2">
                        <div className="flex items-center gap-2 min-w-0">
                          <span
                            className={`h-2.5 w-2.5 shrink-0 rounded-full ${slice.badgeClass}`}
                            aria-hidden="true"
                          />
                          <span className="truncate text-xs font-semibold text-zinc-900 dark:text-zinc-50">
                            {slice.name}
                          </span>
                        </div>
                        <span className="font-mono text-xs font-bold tabular-nums text-zinc-900 dark:text-zinc-100">
                          {slice.sizeGb.toFixed(1)} GB
                        </span>
                      </div>
                      <p className="mt-2 text-[11px] leading-relaxed text-zinc-600 dark:text-zinc-300">
                        {slice.explanation}
                      </p>
                      <div className="mt-2.5 flex items-center justify-between">
                        <span className="text-[10px] font-medium text-zinc-500 dark:text-zinc-400">
                          {slice.risk === "Info" ? "OS Managed" : `${slice.risk} Tier`}
                        </span>
                        {slice.linkedItemId && !trashedIdSet.has(slice.linkedItemId) && (
                          <button
                            type="button"
                            onClick={(e) => {
                              e.stopPropagation();
                              toggleStage(slice.linkedItemId!);
                            }}
                            className={`rounded-lg px-2 py-0.5 text-[10px] font-semibold ${
                              linkedStaged
                                ? "bg-emerald-500/15 text-emerald-700 dark:text-emerald-300"
                                : "bg-zinc-900 text-white dark:bg-zinc-100 dark:text-zinc-900"
                            }`}
                          >
                            {linkedStaged ? "Staged ✓" : "Stage Caches"}
                          </button>
                        )}
                      </div>
                    </div>
                  );
                })}
              </div>
            </div>
          )}
        </div>

        {/* Right Inspector Pane (shown alongside Sunburst, Treemap, and List) */}
        {inspectorVisible && (
          <aside
            aria-label="Selected item inspector"
            className="lg:col-span-5 xl:col-span-4 flex flex-col justify-between border-t border-zinc-200/80 bg-zinc-50/70 p-5 dark:border-zinc-800 dark:bg-zinc-900/50 lg:border-l lg:border-t-0"
          >
            <div className="space-y-4">
              <div className="flex items-start justify-between gap-3">
                <div className="min-w-0">
                  <div className="flex items-center gap-2">
                    <span
                      className="h-3 w-3 shrink-0 rounded-full"
                      style={{ backgroundColor: inspectedItem.color }}
                      aria-hidden="true"
                    />
                    <span className="text-[11px] font-semibold uppercase tracking-wider text-zinc-500 dark:text-zinc-400">
                      Inspector
                    </span>
                  </div>
                  <h3 className="mt-1 text-base font-semibold text-zinc-950 dark:text-white">
                    {inspectedItem.name}
                  </h3>
                  <div className="mt-0.5 flex items-center gap-1.5 font-mono text-[11px] text-zinc-500 dark:text-zinc-400">
                    <FolderOpen className="h-3 w-3 shrink-0" aria-hidden="true" />
                    <span className="truncate">{inspectedItem.path}</span>
                  </div>
                </div>

                <span
                  className={`shrink-0 inline-flex items-center rounded-full border px-2.5 py-0.5 text-[11px] font-semibold ${RISK_STYLES[inspectedItem.risk]}`}
                >
                  {inspectedItem.risk}
                </span>
              </div>

              {/* Allocated Size Metric Box */}
              <div className="rounded-2xl border border-zinc-200/80 bg-white p-3.5 dark:border-zinc-800 dark:bg-zinc-950/90">
                <div className="flex items-baseline justify-between">
                  <span className="text-xs text-zinc-500 dark:text-zinc-400">allocatedSize</span>
                  <span className="text-[11px] font-medium text-zinc-500 dark:text-zinc-400">
                    {((inspectedItem.allocatedSizeGb / TOTAL_SCANNED_GB) * 100).toFixed(1)}% of
                    scanned
                  </span>
                </div>
                <div className="mt-1 font-mono text-2xl font-bold tracking-tight tabular-nums text-zinc-950 dark:text-white">
                  {inspectedItem.allocatedSizeGb.toFixed(1)} GB
                </div>
              </div>

              {/* Plain-Language Explainer */}
              <div className="space-y-3 text-xs">
                <div>
                  <div className="flex items-center gap-1.5 font-semibold text-zinc-900 dark:text-zinc-100">
                    <Info className="h-3.5 w-3.5 text-sky-500" aria-hidden="true" />
                    What is this?
                  </div>
                  <p className="mt-1 leading-relaxed text-zinc-600 dark:text-zinc-300">
                    {inspectedItem.whatIs}
                  </p>
                </div>

                <div>
                  <div className="flex items-center gap-1.5 font-semibold text-zinc-900 dark:text-zinc-100">
                    <RotateCcw className="h-3.5 w-3.5 text-emerald-500" aria-hidden="true" />
                    What recreates it?
                  </div>
                  <p className="mt-1 leading-relaxed text-zinc-600 dark:text-zinc-300">
                    {inspectedItem.whatRecreates}
                  </p>
                </div>

                {inspectedItem.command && (
                  <div className="rounded-xl border border-zinc-200 bg-zinc-900 px-3 py-2 text-[11px] text-zinc-100 dark:border-zinc-700 dark:bg-black">
                    <div className="mb-1 text-[10px] uppercase tracking-wider text-zinc-400">
                      Owner-aware CLI alternative
                    </div>
                    <div className="flex items-center justify-between gap-2">
                      <code className="truncate font-mono text-emerald-300">
                        {inspectedItem.command}
                      </code>
                      <button
                        type="button"
                        onClick={() => handleCopyCommand(inspectedItem.command!)}
                        className="shrink-0 rounded bg-zinc-800 px-1.5 py-0.5 text-[10px] hover:bg-zinc-700"
                      >
                        {copiedCommand === inspectedItem.command ? "Copied" : "Copy"}
                      </button>
                    </div>
                  </div>
                )}
              </div>
            </div>

            {/* Inspector Primary Action */}
            <div className="mt-5 pt-4 border-t border-zinc-200/80 dark:border-zinc-800">
              {inspectedItem.stageable ? (
                <button
                  type="button"
                  onClick={() => toggleStage(inspectedItem.id)}
                  className={`flex w-full items-center justify-center gap-2 rounded-xl px-4 py-2.5 text-xs font-semibold transition-colors focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-sky-500 ${
                    stagedIds.includes(inspectedItem.id)
                      ? "border border-emerald-500/40 bg-emerald-500/15 text-emerald-700 hover:bg-emerald-500/25 dark:text-emerald-300"
                      : "bg-zinc-950 text-white hover:bg-zinc-800 dark:bg-white dark:text-zinc-950 dark:hover:bg-zinc-200"
                  }`}
                >
                  {stagedIds.includes(inspectedItem.id) ? (
                    <>
                      <CheckCircle2 className="h-4 w-4" aria-hidden="true" />
                      Staged in Collector (Click to Remove)
                    </>
                  ) : (
                    <>
                      <Trash2 className="h-4 w-4" aria-hidden="true" />
                      Add to Collector ({inspectedItem.allocatedSizeGb.toFixed(1)} GB)
                    </>
                  )}
                </button>
              ) : (
                <button
                  type="button"
                  onClick={() => setActiveView("system-data")}
                  className="flex w-full items-center justify-center gap-2 rounded-xl border border-zinc-300 bg-white px-4 py-2.5 text-xs font-semibold text-zinc-800 hover:bg-zinc-100 dark:border-zinc-700 dark:bg-zinc-950 dark:text-zinc-200 dark:hover:bg-zinc-800"
                >
                  <ShieldCheck className="h-4 w-4 text-sky-500" aria-hidden="true" />
                  Protected Aggregate — View System Data
                </button>
              )}
            </div>
          </aside>
        )}
      </div>

      {/* Bottom Collector Tray */}
      <div className="border-t border-zinc-200/90 bg-zinc-50/95 px-4 py-3.5 sm:px-6 dark:border-zinc-800 dark:bg-zinc-900/95">
        {trashedReceipt ? (
          <div className="flex flex-wrap items-center justify-between gap-3">
            <div className="flex items-center gap-3">
              <div className="flex h-9 w-9 shrink-0 items-center justify-center rounded-xl bg-emerald-500/15 text-emerald-600 dark:text-emerald-400">
                <CheckCircle2 className="h-5 w-5" aria-hidden="true" />
              </div>
              <div>
                <div className="flex flex-wrap items-center gap-2">
                  <span className="text-sm font-semibold text-zinc-950 dark:text-white">
                    Freed {trashedReceipt.freedGb.toFixed(1)} GB (Moved to Trash)
                  </span>
                  <span className="rounded-full border border-zinc-200 bg-white px-2 py-0.5 font-mono text-[10px] text-zinc-600 dark:border-zinc-700 dark:bg-zinc-800 dark:text-zinc-300">
                    Receipt {trashedReceipt.receiptId}
                  </span>
                </div>
                <p className="text-xs text-zinc-500 dark:text-zinc-400">
                  Moved {trashedReceipt.items.map((i) => i.name).join(", ")} safely to macOS Trash.
                </p>
              </div>
            </div>

            <button
              type="button"
              onClick={handleUndoRestore}
              className="inline-flex items-center gap-2 rounded-xl border border-amber-500/40 bg-amber-500/15 px-4 py-2 text-xs font-semibold text-amber-800 transition-colors hover:bg-amber-500/25 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-amber-500 dark:text-amber-200"
            >
              <RotateCcw className="h-3.5 w-3.5" aria-hidden="true" />
              Undo (Restore from Trash)
            </button>
          </div>
        ) : (
          <div className="flex flex-wrap items-center justify-between gap-3">
            <div className="flex flex-wrap items-center gap-2.5">
              <div className="flex items-center gap-2">
                <span className="inline-flex h-7 items-center rounded-lg bg-zinc-900 px-2.5 font-mono text-xs font-semibold tabular-nums text-white dark:bg-zinc-100 dark:text-zinc-950">
                  {stagedItems.length} {stagedItems.length === 1 ? "item" : "items"}
                </span>
                <span className="text-xs font-semibold text-zinc-900 dark:text-zinc-100">
                  Collector: {stagedTotalGb.toFixed(1)} GB reclaimable
                </span>
              </div>

              {undoFeedback && (
                <span className="inline-flex items-center gap-1 rounded-full bg-emerald-500/15 px-2.5 py-0.5 text-[11px] font-medium text-emerald-700 dark:text-emerald-300">
                  <CheckCircle2 className="h-3 w-3" aria-hidden="true" />
                  {undoFeedback}
                </span>
              )}

              <div className="flex flex-wrap items-center gap-1.5">
                {stagedItems.map((item) => (
                  <span
                    key={item.id}
                    className="inline-flex items-center gap-1 rounded-full border border-zinc-200 bg-white pl-2.5 pr-1 py-0.5 text-[11px] text-zinc-700 dark:border-zinc-700 dark:bg-zinc-800 dark:text-zinc-200"
                  >
                    <span>{item.name}</span>
                    <span className="font-mono text-[10px] text-zinc-400">
                      {item.allocatedSizeGb.toFixed(1)}G
                    </span>
                    <button
                      type="button"
                      onClick={() => toggleStage(item.id)}
                      aria-label={`Remove ${item.name} from Collector`}
                      className="rounded-full p-0.5 text-zinc-400 hover:bg-zinc-100 hover:text-zinc-700 dark:hover:bg-zinc-700 dark:hover:text-zinc-100"
                    >
                      <X className="h-3 w-3" />
                    </button>
                  </span>
                ))}
              </div>
            </div>

            <div className="flex items-center gap-2">
              {stagedItems.length > 0 && (
                <button
                  type="button"
                  onClick={() => setStagedIds([])}
                  className="rounded-xl px-3 py-2 text-xs font-medium text-zinc-600 hover:bg-zinc-200/70 dark:text-zinc-400 dark:hover:bg-zinc-800"
                >
                  Clear
                </button>
              )}
              <button
                type="button"
                disabled={stagedItems.length === 0}
                onClick={handleDryRunClean}
                className="inline-flex items-center gap-2 rounded-xl bg-sky-600 px-4 py-2 text-xs font-semibold text-white shadow-sm transition-colors hover:bg-sky-500 disabled:cursor-not-allowed disabled:opacity-45 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-sky-500"
              >
                <Trash2 className="h-3.5 w-3.5" aria-hidden="true" />
                Dry-Run &amp; Clean
              </button>
            </div>
          </div>
        )}
      </div>
    </div>
  );
}

function EmptyFilterState({ onReset }: { onReset: () => void }) {
  return (
    <div className="flex w-full flex-col items-center justify-center rounded-2xl border border-dashed border-zinc-300 px-6 py-12 text-center dark:border-zinc-700">
      <AlertTriangle className="h-6 w-6 text-zinc-400" aria-hidden="true" />
      <p className="mt-2 text-sm font-medium text-zinc-800 dark:text-zinc-200">
        No matching storage items
      </p>
      <p className="mt-1 text-xs text-zinc-500 dark:text-zinc-400">
        Try clearing your search or risk filter to inspect all scanned folders.
      </p>
      <button
        type="button"
        onClick={onReset}
        className="mt-4 rounded-lg bg-zinc-900 px-3 py-1.5 text-xs font-medium text-white hover:bg-zinc-700 dark:bg-zinc-100 dark:text-zinc-900"
      >
        Reset Filters
      </button>
    </div>
  );
}
