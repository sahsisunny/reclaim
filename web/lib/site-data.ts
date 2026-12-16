export const SITE_URL = "https://reclaim.sunnysahsi.com";
export const APP_NAME = "Reclaim";
export const APP_TAGLINE = "See every byte, understand it, and clean it safely, with an undo.";
export const APP_VERSION = "0.1.0";
export const SUPPORT_EMAIL = "sahsisunny@gmail.com";

export const GITHUB_REPO_URL = "https://github.com/sahsisunny/reclaim";
export const RELEASES_URL = `${GITHUB_REPO_URL}/releases`;
export const LATEST_RELEASE_URL = `${GITHUB_REPO_URL}/releases/latest`;
export const MACOS_26_DMG_URL = `${LATEST_RELEASE_URL}/download/Reclaim-macOS-26.dmg`;
export const MACOS_26_ZIP_URL = `${LATEST_RELEASE_URL}/download/Reclaim-macOS-26.zip`;
export const MACOS_15_DMG_URL = `${LATEST_RELEASE_URL}/download/Reclaim-macOS-15.dmg`;
export const MACOS_15_ZIP_URL = `${LATEST_RELEASE_URL}/download/Reclaim-macOS-15.zip`;
export const APPCAST_URL = "/appcast.xml";
export const RULES_FEED_URL = "/rules/latest.json";

export const DEVELOPER_INFO = {
  name: "Sunny Sahsi",
  role: "Full Stack & Systems Engineer",
  location: "India",
  email: "sahsisunny@gmail.com",
  website: "https://sunnysahsi.com",
  github: "https://github.com/sahsisunny",
  linkedin: "https://www.linkedin.com/in/sahsisunny/",
  twitter: "https://twitter.com/sahsisunny",
} as const;

export interface FeatureCardItem {
  id: string;
  badge: string;
  title: string;
  summary: string;
  highlights: string[];
  iconName:
    | "gauge"
    | "disc"
    | "shieldCheck"
    | "terminal"
    | "sparkles"
    | "undo"
    | "cpu"
    | "layers"
    | "globe";
}

export interface HomePillarItem {
  title: string;
  href: string;
  linkLabel: string;
  points: string[];
  iconName: FeatureCardItem["iconName"];
}

/** Concise homepage pillars pointing to each dedicated page (no duplicate full grids). */
export const HOME_PILLARS: HomePillarItem[] = [
  {
    title: "Explorer & Visualizations",
    href: "/features",
    linkLabel: "All engine specs",
    iconName: "disc",
    points: [
      "Parallel getattrlistbulk APFS scanner",
      "Synced Sunburst, Treemap & % Bar List",
      "3-stage SHA-256 duplicates + dHash photos",
    ],
  },
  {
    title: "Safety & Trash Undo",
    href: "/safety",
    linkLabel: "Safety rules",
    iconName: "shieldCheck",
    points: [
      "Hard-blocked SIP, OS & Mail/Photos DBs",
      "Mandatory Dry-Run staging in Collector",
      "One-click Trash-First Undo receipts",
    ],
  },
  {
    title: "Developers & Creators",
    href: "/developers",
    linkLabel: "Developer guide",
    iconName: "terminal",
    points: [
      "Xcode DerivedData & CoreSimulator cleanup",
      "30-day active repo guard for node_modules",
      "Safe CLI handoffs (simctl, brew, docker)",
    ],
  },
  {
    title: "Low CPU & RAM Impact",
    href: "/download",
    linkLabel: "Build & setup",
    iconName: "cpu",
    points: [
      "Home scan targets & idle on launch",
      "Configurable worker threads (2–4 default)",
      "Utility QoS & bounded live RAM updates",
    ],
  },
];

export const CORE_CAPABILITIES: FeatureCardItem[] = [
  {
    id: "scanner",
    badge: "Scanner",
    title: "Parallel getattrlistbulk APFS Engine",
    summary: "Compact 56-byte ScanNodes count real on-disk blocks without bloating RAM.",
    highlights: [
      "Hard-link deduplication & APFS firmlink boundaries",
      "Zero-byte iCloud dataless placeholders never auto-downloaded",
      "Separate macOS purgeable & Time Machine snapshot totals",
    ],
    iconName: "gauge",
  },
  {
    id: "views",
    badge: "3 Views",
    title: "Sunburst, Treemap & Virtualized List",
    summary: "Synchronized selection, breadcrumbs, and back/forward history across all views.",
    highlights: [
      "Color Treemap tiles by File Type, Age, or Folder",
      "Color-coded % of Parent background bars in AppKit List",
      "Quick Look (Spacebar), Reveal in Finder, Open in Terminal",
    ],
    iconName: "disc",
  },
  {
    id: "smart-review",
    badge: "Smart Review",
    title: "Explainable Cleanup Suggestions",
    summary: "Every item explains what it is, its risk tier, and what recreates it.",
    highlights: [
      "Safe (regenerates), Review (confirm), Advanced (hidden)",
      "Ed25519-signed JSON rule packs + local path explainer",
      "Stage items into Collector with mandatory Dry-Run",
    ],
    iconName: "sparkles",
  },
  {
    id: "duplicates",
    badge: "Duplicates",
    title: "3-Stage SHA-256 & Similar Photos",
    summary: "Exact byte duplicates and visual near-duplicates without touching cloud files.",
    highlights: [
      "Size group → 4 KB header check → full SHA-256 hash",
      "Perceptual 64-bit dHash photo burst clustering",
      "Never auto-selects originals or copies for removal",
    ],
    iconName: "layers",
  },
  {
    id: "monitoring",
    badge: "Incremental",
    title: "FSEvents Rescan, Exports & Menu Bar",
    summary: "Live directory delta updates, CSV/JSON reports, and Menu Bar monitor.",
    highlights: [
      "FSEvents subtree rescan updates changes in milliseconds",
      "Export scan trees to CSV, JSON, and redacted diagnostics",
      "Menu Bar capacity check + opt-in low-disk alerts",
    ],
    iconName: "cpu",
  },
  {
    id: "macos-craft",
    badge: "Native macOS",
    title: "Polite Resources, Liquid Glass & Locale",
    summary: "Built in Swift 6, SwiftUI & AppKit with macOS 26+ Liquid Glass and bounded CPU/RAM.",
    highlights: [
      "No auto-scan on launch; configurable threads & QoS",
      "5-tab Settings, multi-window support & native macOS tabs",
      "VoiceOver, Reduce Motion, High-Contrast & macOS system EN/HI",
    ],
    iconName: "globe",
  },
];

export interface DevItem {
  category: string;
  paths: string[];
  risk: "Safe" | "Review" | "Advanced";
  typicalSize: string;
  note: string;
  command?: string;
  handlingLabel?: string;
}

export const DEVELOPER_CLEANUP_ITEMS: DevItem[] = [
  {
    category: "Xcode DerivedData",
    paths: ["~/Library/Developer/Xcode/DerivedData"],
    risk: "Safe",
    typicalSize: "8–45 GB",
    note: "Build intermediates and indexes rebuilt automatically on next compile.",
    handlingLabel: "Trash-First via Collector",
  },
  {
    category: "iOS Simulators",
    paths: ["~/Library/Developer/CoreSimulator"],
    risk: "Review",
    typicalSize: "10–40 GB",
    note: "Unavailable runtimes and unused simulator devices.",
    command: "xcrun simctl delete unavailable",
  },
  {
    category: "Inactive node_modules",
    paths: ["**/node_modules", "Sibling package.json"],
    risk: "Review",
    typicalSize: "4–30 GB",
    note: "Skips repos modified within 30 days; restore via npm/yarn/pnpm install.",
    handlingLabel: "Auto-skips active < 30d repos",
  },
  {
    category: "Homebrew Cache",
    paths: ["~/Library/Caches/Homebrew"],
    risk: "Safe",
    typicalSize: "2–12 GB",
    note: "Downloaded bottle archives for already-installed formulas.",
    command: "brew cleanup",
  },
  {
    category: "Cargo / Gradle / Maven / pip",
    paths: ["~/.cargo/registry", "~/.gradle/caches", "~/.m2", "~/Library/Caches/pip"],
    risk: "Review",
    typicalSize: "3–25 GB",
    note: "Downloaded dependency registries and Python wheel caches.",
    handlingLabel: "Dry-Run + Trash Receipt",
  },
  {
    category: "Docker Desktop Data",
    paths: ["~/Library/Containers/com.docker.docker/Data"],
    risk: "Advanced",
    typicalSize: "12–80 GB",
    note: "Never raw-deleted; hands off to Docker's native prune command.",
    command: "docker system prune",
  },
];

export interface ProtectedArea {
  title: string;
  paths: string[];
  enforcement: "Hard-Blocked" | "Requires Warning";
  reason: string;
}

export const PROTECTED_AREAS: ProtectedArea[] = [
  {
    title: "macOS System & SIP Roots",
    paths: ["/System", "/usr", "/bin", "/sbin", "/etc", "/private/var/db", "/private/var/vm", "/dev", "/cores"],
    enforcement: "Hard-Blocked",
    reason: "OS binaries, swap/VM files, and SIP-protected system roots.",
  },
  {
    title: "System Libraries & Home Roots",
    paths: ["/Library/Apple", "/Library/Extensions", "/Library/Frameworks", "/Library/Security", "~", "~/Library"],
    enforcement: "Hard-Blocked",
    reason: "System frameworks and top-level user or Library folders.",
  },
  {
    title: "Personal Media & Mail Databases",
    paths: ["*.photoslibrary", "*.musiclibrary", "*.tvlibrary", "~/Library/Mail (except Downloads)", "chat.db*"],
    enforcement: "Hard-Blocked",
    reason: "Opens the owning app instead of mutating library databases.",
  },
  {
    title: "Open Files & Reclaim.app",
    paths: ["Active file descriptors", "Reclaim.app"],
    enforcement: "Hard-Blocked",
    reason: "Files held open by running apps and Reclaim itself cannot be staged.",
  },
  {
    title: "User Documents & Recent Files (< 24h)",
    paths: ["~/Documents", "~/Desktop", "Modified < 24h"],
    enforcement: "Requires Warning",
    reason: "Never auto-suggested; always prompts for explicit user confirmation.",
  },
];

export interface ComparisonRow {
  feature: string;
  reclaim: string;
  daisydisk: string;
  sensei: string;
  cleanmymac: string;
  grandperspective: string;
}

export const COMPETITOR_COMPARISON: ComparisonRow[] = [
  {
    feature: "Sunburst + Treemap + List",
    reclaim: "All 3 synced",
    daisydisk: "Sunburst + list",
    sensei: "List only",
    cleanmymac: "Bubble map",
    grandperspective: "Treemap only",
  },
  {
    feature: "Explainable Risk Tiers",
    reclaim: "Safe / Review / Advanced",
    daisydisk: "Manual only",
    sensei: "Partial",
    cleanmymac: "Limited",
    grandperspective: "Manual only",
  },
  {
    feature: "Developer Clutter + Owner CLIs",
    reclaim: "Included",
    daisydisk: "Manual browse",
    sensei: "Yes",
    cleanmymac: "Limited",
    grandperspective: "Manual browse",
  },
  {
    feature: "System Data Breakdown",
    reclaim: "Non-overlapping buckets",
    daisydisk: "No",
    sensei: "Partial",
    cleanmymac: "No",
    grandperspective: "No",
  },
  {
    feature: "Dry-Run + Trash Receipts",
    reclaim: "Built-in",
    daisydisk: "Via Trash",
    sensei: "Via Trash",
    cleanmymac: "Partial",
    grandperspective: "Via Trash",
  },
  {
    feature: "CPU & RAM Controls",
    reclaim: "Threads, QoS & RAM",
    daisydisk: "Fixed",
    sensei: "Fixed",
    cleanmymac: "Background agent",
    grandperspective: "Fixed",
  },
  {
    feature: "100% Local, Free & No Account",
    reclaim: "Free & local",
    daisydisk: "$9.99",
    sensei: "$29/yr or $59",
    cleanmymac: "~$40/yr",
    grandperspective: "Free / $2.99",
  },
];

export interface FaqItem {
  question: string;
  answer: string;
}

export const FAQ_ITEMS: FaqItem[] = [
  {
    question: "Does Reclaim upload file paths or analytics?",
    answer:
      "Never. Scanning, SHA-256/dHash matching, rules, and path explanations run 100% locally on your Mac.",
  },
  {
    question: "Does it auto-scan on launch or use 100% CPU?",
    answer:
      "No. Scans wait for you to pick a target on Home, cap worker threads (2–4 cores at Utility QoS), and let you tune CPU/RAM limits in Settings → Scanning.",
  },
  {
    question: "How does System Data avoid double-counting?",
    answer:
      "Buckets caches, dev tools, containers, Mail/Messages attachments, logs, iOS backups, snapshots, and purgeable space separately while respecting APFS clones and firmlinks.",
  },
  {
    question: "Can I undo a cleanup?",
    answer:
      "Yes. Deletions preview in a Dry-Run plan, move to macOS Trash by default, and store a local Trash Receipt for one-click restore.",
  },
  {
    question: "Does Reclaim work without Full Disk Access?",
    answer:
      "Yes. Limited Mode scans your Home folder and shows TCC-restricted paths as transparent unreadable gaps.",
  },
  {
    question: "Does Reclaim require a license key or subscription?",
    answer:
      "No. Reclaim is free to build and run locally with all features enabled—no account, license key, or subscription required.",
  },
];
