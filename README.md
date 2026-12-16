# Reclaim for macOS

**See every byte, understand it, and clean it safely, with an undo.**

Reclaim is a native macOS storage analyzer and safe cleanup app written in **Swift 6** (`SwiftUI` + `AppKit`), paired with its website in [`web/`](./web) for [`reclaim.sunnysahsi.com`](https://reclaim.sunnysahsi.com).

- **Website:** https://reclaim.sunnysahsi.com
- **Releases:** https://github.com/sahsisunny/reclaim/releases
- **Latest Universal `.dmg`:** https://github.com/sahsisunny/reclaim/releases/latest/download/Reclaim-macOS-Universal.dmg

---

## Compatibility

- **macOS 15.0+ (Sequoia and later):** Runs natively as a Universal binary (`arm64` Apple Silicon + `x86_64` Intel) with offline storage mapping, Smart Review, Collector Dry-Run, and Trash-First Undo.
- **macOS 26.0+ (Tahoe & Apple Intelligence):** Uses weak-linked `FoundationModels` (`LC_LOAD_WEAK_DYLIB`) to unlock strictly on-device path explanations when Apple Intelligence is enabled, while falling back cleanly to the offline knowledge base on macOS 15+ and non-AI Macs.

---

## Key Capabilities

- **Low-Overhead Parallel Scanner:** Enumerates APFS volumes via `getattrlistbulk` into compact `56`-byte `ScanNode` structs, deduplicates hard links, skips firmlinks without double-counting, and reports `0` local bytes for iCloud dataless placeholders.
- **Polite Resource Defaults:** Stays idle on launch until you click **Scan** (opt-in in Settings), caps worker threads (`2–4` default at Utility QoS), and spaces live map updates to keep CPU and RAM low.
- **Three Synchronized Views:** Concentric **Sunburst**, squarified **Treemap** (colored by File Type, Age, or Folder), and virtualized AppKit **Outline List**, complete with breadcrumbs, back/forward history, multi-window tabs, Quick Look (`Space`), Reveal in Finder, and Open in Terminal.
- **Plain-Language System Data Breakdown:** Non-overlapping attribution across user/system caches, Xcode & developer tools, containers/VMs, Mail/Messages attachments, logs, iOS backups, local Time Machine snapshots, and purgeable space.
- **Explainable Smart Review & Collector Undo:**
  - Three clear risk tiers: **Safe** (auto-regenerates), **Review** (confirm first), and **Advanced** (hidden by default; owner CLI handoffs such as `xcrun simctl delete unavailable`, `brew cleanup`, `docker system prune`).
  - **30-day active repo guard** protects active `node_modules` projects.
  - Mandatory **Dry-Run** preview, **24-hour recency warnings**, **Time Machine check** before permanent deletion, **Trash-First Undo receipts**, and exportable CSV/JSON audit logs.
- **Compiled-In `SafetyGuard`:** Hard-blocks OS/SIP roots (`/System`, `/usr`, `/bin`, `/sbin`, `/etc`, `/private/var/db`, `/private/var/vm`, `/dev`, `/cores`), system libraries, Photos/Music/TV/Mail/Messages databases, open files, and `Reclaim.app` itself.
- **Duplicates, Similar Photos & Incremental Rescans:** 3-stage SHA-256 exact duplicate finder, 64-bit perceptual `dHash` similar-photo clustering (never auto-selected), FSEvents incremental subtree updates, scan history with 7/30-day timelines & two-scan diffs, Menu Bar monitor, `SiftWidget` timeline provider target, and English / Hindi localization.

---

## Modular Architecture

| Target | Purpose |
| --- | --- |
| `PlatformAbstraction` | Pure-Swift protocols decoupling scanning, permissions, Trash receipts, volumes, and watchers |
| `ScannerCore` | `ScanTree` (`ScanNode`, `StringPool`), parallel `DiskScanner`, `FSEvents` splicing, `SunburstLayout`, `TreemapLayout`, `PureSHA256`, `ScanQueryEngine` |
| `RulesEngine` | Ed25519-signed rule pack loader/updater (`default_rules.json`), `RuleEvaluator`, `SystemDataExplainer`, `LocalPathExplainer` |
| `CleanupPlanner` | Compiled-in `SafetyGuard`, `CollectorManager` Dry-Run & Trash Undo receipts, app leftover finder, Sparkle Appcast update checker |
| `Snapshots` | Persistent scan history (`SnapshotStore`), two-scan diff comparator (`ScanComparator`), CSV/JSON `ScanExporter` |
| `SiftPlatformMacOS` | macOS `getattrlistbulk`, `FSEvents`, `NSWorkspace` Trash, Full Disk Access probes, `tmutil` snapshots, `SF_DATALESS`, `FoundationModels` AI bridge |
| `SiftHelper` | Optional privileged XPC LaunchDaemon helper (`ReclaimHelper`) |
| `SiftPlatformLinux` | POSIX / `inotify` / XDG Trash providers for non-macOS core builds |
| `SiftWidget` | WidgetKit timeline provider (`WidgetSnapshotStore`) — requires Developer ID Xcode signing for `.appex` registration |
| `SiftApp` | Native `SwiftUI` + `AppKit` application (`Reclaim.app`) |
| `SiftCLI` | CLI benchmark & diagnostic tool (`reclaim-bench`) |
| `web/` | Next.js 16 + Tailwind CSS v4 landing, interactive workbench walkthrough, utility pages, and SEO metadata |

---

## Quick Start

### 1. Download Release
Download `Reclaim-macOS-Universal.dmg` or `Reclaim-macOS-Universal.zip` from [GitHub Releases](https://github.com/sahsisunny/reclaim/releases/latest) and verify checksums with:

```bash
shasum -a 256 -c SHA256SUMS.txt
```

### 2. Build & Run Locally (macOS 15+ / Swift 6)

```bash
# Build native release app bundle at build/Reclaim.app
./scripts/build-app.sh release
open build/Reclaim.app

# Build Universal (arm64 + x86_64) app + .dmg + .zip + reclaim-bench in dist/
./scripts/build-app.sh release --universal --package
```

### 3. CLI Benchmarks (`reclaim-bench`)

```bash
swift run reclaim-bench scan ~
swift run reclaim-bench volumes
swift run reclaim-bench rules ~
```

### 4. Run Test Suite

```bash
swift test -Xswiftc -warnings-as-errors
```

Covers 48 tests across `ScannerCoreTests` (16), `SiftPlatformMacOSTests` (15), `RulesEngineTests` (8), `CleanupPlannerTests` (6), and `SnapshotsTests` (3).

### 5. Website (`web/`)

```bash
cd web
npm install
npm run dev      # http://localhost:3000
npm run lint && npx tsc --noEmit && npm run build
```

---

## CI & Release Pipeline

- **[`.github/workflows/ci.yml`](.github/workflows/ci.yml):** Runs `swift test -Xswiftc -warnings-as-errors` and release builds on both `macos-15` and `macos-26`, plus Next.js lint/typecheck/build in `web/`.
- **[`.github/workflows/release.yml`](.github/workflows/release.yml):** Triggered on `v*.*.*` tags or `workflow_dispatch`:
  1. Builds Universal (`arm64` + `x86_64`) on `macos-26` (linking `FoundationModels` weakly for macOS 26+ Apple Intelligence).
  2. Verifies on `macos-15` (`codesign --verify`, `lipo -info`, `minos 15.0`, weak `FoundationModels`, and running `reclaim-bench volumes`).
  3. Generates Sparkle-compatible `appcast.xml`, checksums, `.dmg`, and `.zip` assets on GitHub Releases.

---

## Author & Contact

**Sunny Sahsi** — Full Stack & Systems Engineer  
- Website: https://sunnysahsi.com  
- Email: sahsisunny@gmail.com  
- GitHub: https://github.com/sahsisunny  
- LinkedIn: https://www.linkedin.com/in/sahsisunny/  
- X: https://twitter.com/sahsisunny
