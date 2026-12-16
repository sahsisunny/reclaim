<div align="center">
  <img src="Sources/SiftApp/Resources/AppIcon.png" alt="Reclaim Logo" width="96" height="96" />
  <h1>Reclaim</h1>
  <p><strong>See every byte, understand it, and clean it safely, with an undo.</strong></p>
  <p>Native Swift 6 storage analyzer &amp; safe cleanup app for macOS 15+ and macOS 26+ Apple Intelligence.</p>
  <p>
    <a href="https://reclaim.sunnysahsi.com">Website</a> ·
    <a href="https://github.com/sahsisunny/reclaim/releases/latest/download/Reclaim-macOS-Universal.dmg">Download .dmg</a> ·
    <a href="https://github.com/sahsisunny/reclaim/releases">Releases</a> ·
    <a href="https://reclaim.sunnysahsi.com/safety">Safety Rules</a> ·
    <a href="https://reclaim.sunnysahsi.com/privacy">Privacy</a>
  </p>
</div>

---

## Compatibility

- **macOS 15.0+ (Sequoia & later):** Universal binary (`arm64` + `x86_64`) with offline storage maps, Smart Review, and Trash Undo.
- **macOS 26.0+ (Tahoe & Apple Intelligence):** Weak-linked `FoundationModels` unlocks strictly on-device path explanations when available, with automatic offline fallback below macOS 26.

---

## Features

- **Low-Impact APFS Scanner:** Parallel `getattrlistbulk` enumeration (`56`-byte `ScanNode`), hard-link deduplication, firmlink protection, and `0`-byte iCloud placeholder awareness.
- **Polite Defaults:** Stays idle on launch until you click **Scan**, caps threads (`2–4` at Utility QoS), and bounds live-map RAM refreshes.
- **Three Synced Views:** **Sunburst**, squarified **Treemap**, and virtualized AppKit **Outline List** with breadcrumbs, Quick Look (`Space`), Finder, and Terminal actions.
- **Explainable Cleanup:** **Safe / Review / Advanced** tiers, 30-day active `node_modules` guard, System Data buckets, Dry-Run staging, and **Trash-First Undo** receipts.
- **Compiled-In `SafetyGuard`:** Hard-blocks OS/SIP roots, system libraries, Photos/Music/TV/Mail/Messages DBs, open files, and `Reclaim.app`.
- **Duplicates & History:** 3-stage SHA-256 duplicates, `dHash` similar photos, FSEvents live deltas, 7/30-day snapshots, Menu Bar monitor, and EN/HI UI.

---

## Quick Start

### Install Release

Download **`Reclaim-macOS-Universal.dmg`** from [GitHub Releases](https://github.com/sahsisunny/reclaim/releases/latest):

```bash
shasum -a 256 -c SHA256SUMS.txt
```

### Build Locally

```bash
./scripts/build-app.sh release
open build/Reclaim.app
```

Package Universal `.dmg` + `.zip` + CLI into `dist/`:

```bash
./scripts/build-app.sh release --universal --package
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
| `Sources/ScannerCore` | APFS scanner, layouts, SHA-256, query & diff engine |
| `Sources/RulesEngine` | Signed rule packs, System Data & local explainer |
| `Sources/CleanupPlanner` | `SafetyGuard`, Dry-Run collector, Trash receipts, Appcast |
| `Sources/Snapshots` | Scan history store, diff comparator & CSV/JSON export |
| `Sources/SiftPlatformMacOS` | macOS `getattrlistbulk`, FSEvents, FDA & `FoundationModels` |
| `Sources/SiftApp` / `SiftCLI` / `SiftHelper` / `SiftWidget` | macOS app, CLI, XPC helper & WidgetKit target |
| `web/` | Next.js landing & docs (`reclaim.sunnysahsi.com`) |

---

## Author

**Sunny Sahsi** — Full Stack & Systems Engineer  
[sunnysahsi.com](https://sunnysahsi.com) · [sahsisunny@gmail.com](mailto:sahsisunny@gmail.com) · [GitHub](https://github.com/sahsisunny) · [LinkedIn](https://www.linkedin.com/in/sahsisunny/) · [X](https://twitter.com/sahsisunny)
