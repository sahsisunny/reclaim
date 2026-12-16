<div align="center">
  <img src="Sources/ReclaimApp/Resources/AppIcon.png" alt="Reclaim Logo" width="96" height="96" />
  <h1>Reclaim</h1>
  <p><strong>See every byte, understand it, and clean it safely, with an undo.</strong></p>
  <p>Native Swift 6 storage analyzer &amp; safe cleanup app for macOS 15+ and macOS 26+ Apple Intelligence.</p>
  <p>
    <a href="https://reclaim.sunnysahsi.com">Website</a> ·
    <a href="https://github.com/sahsisunny/reclaim/releases/latest/download/Reclaim-macOS-26.dmg">Download macOS 26+ (AI)</a> ·
    <a href="https://github.com/sahsisunny/reclaim/releases/latest/download/Reclaim-macOS-15.dmg">Download macOS 15+</a> ·
    <a href="https://github.com/sahsisunny/reclaim/releases">Releases</a> ·
    <a href="https://reclaim.sunnysahsi.com/safety">Safety Rules</a> ·
    <a href="https://reclaim.sunnysahsi.com/privacy">Privacy</a>
  </p>
</div>

---

## Compatibility

Reclaim ships **two separate native builds** tailored per macOS release:

- **macOS 26.0+ (Tahoe · Apple Intelligence — [`Reclaim-macOS-26.dmg`](https://github.com/sahsisunny/reclaim/releases/latest/download/Reclaim-macOS-26.dmg)):** Compiled natively with `FoundationModels` for strictly on-device Apple Intelligence path explanations alongside offline Smart Review.
- **macOS 15.0+ (Sequoia — [`Reclaim-macOS-15.dmg`](https://github.com/sahsisunny/reclaim/releases/latest/download/Reclaim-macOS-15.dmg)):** Dedicated Sequoia build with offline storage maps, Smart Review rules, System Data breakdown, and Trash-First Undo.

---

## Features

- **Low-Impact APFS Scanner:** Parallel `getattrlistbulk` enumeration (`56`-byte `ScanNode`), hard-link deduplication, firmlink protection, and `0`-byte iCloud placeholder awareness.
- **Home Target Picker & Polite Defaults:** Stays idle on launch until you choose a target (`Full Drive`, `Home Folder`, `User Library`, `Downloads`, `Developer Data`, or custom folder), caps threads (`2–4` at Utility QoS), and bounds live-map RAM refreshes.
- **Three Synced Views:** **Sunburst**, squarified **Treemap**, and virtualized AppKit **Outline List** with color-coded `% of Parent` background percentage bars, breadcrumbs, Quick Look (`Space`), Finder, and Terminal actions.
- **Explainable Cleanup:** **Safe / Review / Advanced** tiers, 30-day active `node_modules` guard, System Data buckets, Dry-Run staging, and **Trash-First Undo** receipts.
- **Compiled-In `SafetyGuard`:** Hard-blocks OS/SIP roots, system libraries, Photos/Music/TV/Mail/Messages DBs, open files, and `Reclaim.app`.
- **Duplicates & Native macOS Design:** 3-stage SHA-256 duplicates, `dHash` similar photos, FSEvents live deltas, CSV/JSON export, Menu Bar monitor, 5-tab Settings (`Appearance`, `Scanning`, `Rules`, `Monitoring`, `Security & Updates`), Liquid Glass controls on macOS 26+, and system-locale EN/HI strings.

---

## Quick Start

### Install Release

Download the matching build for your Mac from [GitHub Releases](https://github.com/sahsisunny/reclaim/releases/latest):

- **macOS 26+ (Apple Intelligence):** `Reclaim-macOS-26.dmg` (or `Reclaim-macOS-26.zip`)
- **macOS 15+ (Sequoia):** `Reclaim-macOS-15.dmg` (or `Reclaim-macOS-15.zip`)

Verify checksums in `dist/`:

```bash
shasum -a 256 -c SHA256SUMS-macos26.txt   # or SHA256SUMS-macos15.txt
```

### Build Locally

```bash
./scripts/build-app.sh release
open build/Reclaim.app
```

Package a native `.dmg`, `.zip`, CLI binary, and checksums into `dist/`:

```bash
./scripts/build-app.sh release --package --target=macos26   # macOS 26+ (Apple Intelligence)
./scripts/build-app.sh release --package --target=macos15   # macOS 15+ (Sequoia)
```

### CLI & Tests

```bash
swift run reclaim-bench scan ~
swift run reclaim-bench volumes
swift test -Xswiftc -warnings-as-errors
```

### Website (`web/`)

```bash
cd web && npm install && npm run dev
```

---

## Repository Structure

| Path | Description |
| --- | --- |
| `Sources/PlatformAbstraction` | Core protocols & models |
| `Sources/ScannerCore` | APFS scanner, layouts, SHA-256 & query engine |
| `Sources/RulesEngine` | Signed rule packs, System Data & local explainer |
| `Sources/CleanupPlanner` | `SafetyGuard`, Dry-Run collector, Trash receipts, Appcast |
| `Sources/Snapshots` | Active scan CSV & JSON exporter |
| `Sources/ReclaimPlatformMacOS` | macOS `getattrlistbulk`, FSEvents, FDA & `FoundationModels` |
| `Sources/ReclaimApp` | SwiftUI & AppKit UI, shared design tokens (`ReclaimDesignSystem`), Liquid Glass helpers (`ReclaimGlass`), & List bars |
| `Sources/ReclaimCLI` / `ReclaimHelper` / `ReclaimWidget` | `reclaim-bench` CLI, privileged helper, & WidgetKit extension |
| `web/` | Next.js landing & docs (`reclaim.sunnysahsi.com`) |

---

## Author

**Sunny Sahsi** — Full Stack & Systems Engineer  
[sunnysahsi.com](https://sunnysahsi.com) · [sahsisunny@gmail.com](mailto:sahsisunny@gmail.com) · [GitHub](https://github.com/sahsisunny) · [LinkedIn](https://www.linkedin.com/in/sahsisunny/) · [X](https://twitter.com/sahsisunny)
