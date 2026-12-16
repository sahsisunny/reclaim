# PRD: macOS Storage Analyzer & Cleanup App

**Working name:** Sift (placeholder, final name TBD) · **Version:** 0.1 · **Date:** 16 Dec 2026 · **Author:** Sunny · **Platform:** macOS first (Swift), Linux later

---

## 1. Overview

### 1.1 Vision

A native, fast, trustworthy Mac app that answers two questions in seconds: **"Where did my storage go?"** and **"What can I safely get back, and how?"** It combines a best-in-class visual explorer (like DaisyDisk) with an explainable, risk-rated cleanup engine (like the best cleaners), without the bloat, scare tactics or subscription fatigue.

### 1.2 One-line pitch

See every byte, understand it, and clean it safely, with an undo.

### 1.3 Why now

Macs ship with fixed SSDs, apps and AI/dev tooling keep growing, and Apple's built-in Storage screen cannot manage "macOS" or "System Data". Existing tools are either great visualizers with no guidance, or cleaners with weak visualization and trust concerns.

---

## 2. Market Research (checked Dec 2026)

| App | Strength | Weakness | Price (as reported) |
| --- | --- | --- | --- |
| **DaisyDisk** | Best-known sunburst map, manual "collector" for deletion, cloud and external disks | No cleanup suggestions, uninstaller, duplicates or health tools; App Store edition is sandboxed with limited access | $9.99 one-time |
| **GrandPerspective** | Free, open-source, configurable treemap with filters | Dense UI, fully manual decisions, no guidance | Free (or $2.99 App Store) |
| **Sensei (Cindori)** | Category and item lists for large files, dev data, caches; uninstaller, duplicates, drive health, monitoring | No visual map; costs more | $29/yr or $59 one-time |
| **CleanMyMac (MacPaw)** | All-in-one: Space Lens bubble map, Smart Care, uninstaller, duplicates, malware scan | Subscription; reviewers call it clunky and split into several apps; "cleaner" trust concerns | Subscription, roughly $40/yr entry (sources vary, verify) |
| **Disk Space Analyzer: Inspector (Nektony)** | Free, Quick Look, large-file lists | Limited depth, upsells to paid tools | Free + in-app purchases |
| **OmniDiskSweeper** | Simple, free, size-sorted list | No visualization, no guidance | Free |
| **macOS Storage settings** | Zero install, first stop for most users | Cannot manage macOS or System Data; little folder-level detail | Included |

### 2.1 Gaps we can win

1. **No one pairs a great visual explorer with explainable cleanup suggestions.** Visualizers leave decisions to the user; cleaners hide the detail.
2. **Trust is the weak spot of the category.** Users fear deleting the wrong thing. A tool that shows *why* something is safe, *what recreates it*, and offers *undo* stands out.
3. **Developer and creator clutter is underserved**: Xcode DerivedData and simulators, node\_modules, Docker images, Homebrew, Gradle, Cargo, video render caches.
4. **System Data is a black box** to most users. Explaining it in plain language is a headline feature.
5. **Pricing:** one-time purchase or generous free tier beats subscription cleaners.

### 2.2 Positioning

*"DaisyDisk's clarity, plus cleanup intelligence you can trust, built for normal users and developers."*

---

## 3. Users and Use Cases

| Persona | Need | Example |
| --- | --- | --- |
| **Everyday user (Asha)** | Disk is full, wants one clear path to free space safely | "Why is my 256 GB Mac full?" |
| **Developer (Dev)** | Reclaim GBs from build and package caches without breaking projects | Xcode simulators, node\_modules in old repos |
| **Creator (Kabir)** | Find huge video, photo, render files; move to external drive | 4K footage, project archives |
| **Power user** | Fast, keyboard-driven exploration with filters and exports | Sort by size, age, type |

### Top jobs to be done

- Find the biggest space hogs fast and drill down to a file.
- Get ranked, safe suggestions with the exact reclaimable size.
- Clean with confidence: preview, trash, undo.
- Track what grew over time.

---

## 4. Goals, Non-Goals, Metrics

### 4.1 Goals (v1.0)

- First useful result (top-level breakdown) within seconds of starting a scan; full scan of a typical 1 TB SSD in about a minute on Apple silicon (target, to validate).
- Three ways to navigate: sunburst, treemap, sortable outline list.
- Rule-based cleanup suggestions with risk levels, explanations and undo.
- Zero data leaves the machine.

### 4.2 Non-Goals (v1.0)

- Antivirus or malware scanning.
- RAM "boosters", registry-style "optimizers" or fake performance claims.
- Photo similarity or AI image analysis (maybe later).
- Windows support; Linux UI (core made portable, UI later).
- iOS/iPadOS companion.

### 4.3 Success metrics

| Metric | Target |
| --- | --- |
| Scan completion rate | > 98% without crash or hang |
| Time to first visualization | < 5 s |
| Median space reclaimed per cleaning session | > 5 GB |
| Suggestions accepted (in part or whole) | > 40% |
| Wrongful-deletion reports | \~0 (safety is a hard requirement) |
| App Store-style rating (direct-site reviews) | ≥ 4.7 |
| 30-day retention of monitoring users | > 25% |

---

## 5. Product Principles

1. **Safe by default.** Nothing is deleted without review. Trash first, permanent delete is a deliberate extra step.
2. **Explain everything.** Every suggestion says what it is, why it's safe or risky, and what happens afterward.
3. **Native and fast.** Feels like a first-party Mac app: SwiftUI/AppKit, keyboard-first, 60 fps.
4. **Private.** All scanning is local. No file names or paths are uploaded, ever.
5. **Honest.** No scare tactics, no inflated numbers. Show real allocated sizes and call out uncertainty (clones, purgeable).

---

## 6. Functional Requirements

Priority: **P0** = must ship in v1.0, **P1** = v1.x soon after, **P2** = later.

### 6.1 Onboarding and Permissions

| ID | Requirement | Pri |
| --- | --- | --- |
| ON-1 | Welcome flow explaining what the app does and does not do | P0 |
| ON-2 | Guide the user to grant **Full Disk Access** with a deep link to System Settings > Privacy & Security, detect when granted, and explain why | P0 |
| ON-3 | Work in degraded mode without FDA (clearly list unreadable areas, show "gaps" in the map) | P0 |
| ON-4 | Optional administrator helper for protected deletes and snapshot removal (explained, opt-in) | P1 |

### 6.2 Scanning Engine

| ID | Requirement | Pri |
| --- | --- | --- |
| SC-1 | Scan whole startup volume, any folder, and external/other mounted volumes | P0 |
| SC-2 | Parallel, low-level traversal (bulk attribute APIs); progressive results streamed to the UI while scanning | P0 |
| SC-3 | Report **allocated (on-disk) size** and logical size; handle hard links (count once), symlinks (don't follow), sparse files, and package bundles (.app, .photoslibrary) as single items that can be expanded | P0 |
| SC-4 | Handle APFS firmlinks (avoid double counting `/System/Volumes/Data`), local snapshots, and show **purgeable** space separately | P0 |
| SC-5 | Detect iCloud/cloud placeholder (dataless) files and show them as "in cloud, 0 bytes local" rather than inflating size | P0 |
| SC-6 | Cancel/pause instantly; scan never blocks the UI | P0 |
| SC-7 | Exclusion list (user-defined paths, patterns) | P0 |
| SC-8 | Incremental re-scan using file system events so refreshes take seconds | P1 |
| SC-9 | Note APFS clones: sizes may be shared; show an "approximate, shared data" badge where detected | P1 |
| SC-10 | Save/load scan results; export to CSV/JSON | P1 |

### 6.3 Visualization and Navigation

| ID | Requirement | Pri |
| --- | --- | --- |
| NV-1 | **Sunburst view**: concentric rings, click to drill in, center shows current folder and size | P0 |
| NV-2 | **Treemap view** (squarified), color by type, age or folder | P0 |
| NV-3 | **Outline/list view**: sortable columns (name, size, % of parent, items, modified, last opened, kind); handles millions of rows via lazy loading | P0 |
| NV-4 | Synchronized selection across all three views; breadcrumb bar; back/forward history | P0 |
| NV-5 | Sidebar: volumes with free/used bar, smart categories (Large files, Old, Downloads, Dev, Caches, Apps, Trash), saved scans | P0 |
| NV-6 | Inspector panel: full path, sizes, dates, owner app, kind, Quick Look preview, "Why is this here?" | P0 |
| NV-7 | Reveal in Finder, Open, Quick Look (Space bar), Copy path, Open in Terminal | P0 |
| NV-8 | Search and filters: name, size range, type, age, last opened, hidden files | P0 |
| NV-9 | Keyboard navigation (arrows, Return to drill in, Delete to add to Collector) | P0 |
| NV-10 | Hover tooltips with size and percentage; smooth animated transitions | P1 |
| NV-11 | Compare two scans ("what changed") | P1 |
| NV-12 | Multi-window and tabs for comparing folders | P2 |

### 6.4 Insights and Smart Categories

The app groups findings into categories, each with total reclaimable size:

- **Large files** (default > 500 MB, configurable)
- **Old and unused** (not opened for > N months, using last-used metadata)
- **Downloads** (old installers .dmg/.pkg/.zip, duplicates of installed apps)
- **Duplicates** (size, then partial hash, then full hash; never auto-select originals)
- **Caches and logs** (user-level)
- **Developer data** (Xcode, simulators, node\_modules, Docker, Homebrew, Gradle, Cargo, Python envs; see Appendix A)
- **App leftovers** (support files of apps no longer installed)
- **Mail and Messages attachments, iOS device backups**
- **Trash**
- **Local Time Machine snapshots**
- **System Data explainer** (breaks down what makes up this bucket in plain language)

Priority: categories above Duplicates and System Data explainer are **P0**; Duplicates and App leftovers are **P0/P1**; similar-photo detection is **P2**.

### 6.5 Cleanup Recommendation Engine

| ID | Requirement | Pri |
| --- | --- | --- |
| CR-1 | Rule-based engine: each rule has id, matcher (path/glob/predicate), **risk level**, explanation text, regeneration info, recommended action, owner-app hint | P0 |
| CR-2 | **Risk levels:** 🟢 *Safe* (regenerates automatically), 🟡 *Review* (user data possible, e.g. old downloads), 🔴 *Advanced* (may break something, hidden by default) | P0 |
| CR-3 | Each suggestion shows: reclaimable size, what it is, why it's suggested, what happens after cleaning ("apps will rebuild this cache"), and a list of the items inside | P0 |
| CR-4 | **Smart Review** screen: ranked list of suggestions by reclaimable size and safety, with checkboxes, and a total "you will free X GB" | P0 |
| CR-5 | Actions: **Move to Trash** (default), **Delete permanently** (extra confirmation), **Move to...** (external drive), **Compress/Archive**, **Ignore forever**, **Reveal in Finder** | P0 / Move & Archive P1 |
| CR-6 | **Owner-aware cleanup**: where a tool has its own safe command (e.g. `xcrun simctl delete unavailable`, `brew cleanup`, `docker system prune`, `tmutil deletelocalsnapshots`), offer it instead of raw deletion, after showing the command | P1 |
| CR-7 | Rule packs are data files (JSON), versioned, signed, and updatable without an app release | P1 |
| CR-8 | Optional on-device AI helper (Apple's local models where available) to explain an unfamiliar path in plain language; never sends paths off-device, never auto-deletes | P2 |
| CR-9 | "Why not suggested?" transparency page listing protected areas the app will never touch | P1 |

### 6.6 The Collector (Safe Deletion Workflow)

| ID | Requirement | Pri |
| --- | --- | --- |
| CL-1 | Persistent tray at the bottom of the window: user (or Smart Review) adds items; shows count and total size | P0 |
| CL-2 | Review sheet before any action: grouped list, risk badges, remove-from-list, full paths | P0 |
| CL-3 | Dry-run preview ("nothing will be changed") | P0 |
| CL-4 | After cleaning: summary (freed space, items, failures) and **Undo** (restore from Trash with original locations) | P0 |
| CL-5 | Local action log (what, when, size, outcome), exportable | P1 |
| CL-6 | Handle failures gracefully (permissions, in use, read-only volumes) with clear messages | P0 |

### 6.7 Safety Rules (non-negotiable)

- **Protected-path denylist** compiled in: system volume, `/System`, `/usr`, `/bin`, `/sbin`, core `/Library` items, the app's own bundle, and anything SIP-protected. Never offered for deletion.
- Never delete inside **Photos, Music/Apple TV, Mail** libraries directly; link to the owning app instead.
- Never delete user documents automatically; user documents are only ever suggested under "Review" and need explicit selection.
- Never delete files currently open (best-effort detection) or recently modified (< 24 h by default) without extra warning.
- Warn when no recent backup is detected (Time Machine status) before first permanent deletion.
- Deleting a `.app` bundle routes through an uninstall flow that also lists leftovers.
- Every release is tested against a safety suite (Section 10).

### 6.8 Monitoring and History

| ID | Requirement | Pri |
| --- | --- | --- |
| MH-1 | Menu bar item showing free space; click for mini breakdown | P1 |
| MH-2 | Low-disk-space notification with one-click "Review suggestions" | P1 |
| MH-3 | Scheduled background scan (quick scan of known hotspots) | P1 |
| MH-4 | Storage timeline chart ("what grew in the last 7/30 days") | P1 |
| MH-5 | Widgets for the desktop / Notification Center | P2 |

### 6.9 Settings and Account

- Appearance (light/dark/auto), size units (SI vs binary), thresholds for large/old files, exclusions, notification preferences, language.
- License activation/restore, update channel (stable/beta), privacy statement, diagnostics export (opt-in, paths redacted).

### 6.10 Accessibility and Localization

- Full VoiceOver support (visualizations need list-based equivalents), keyboard-only operation, Reduce Motion, high-contrast and color-blind-safe palettes. **P0**.
- English at launch; string catalogs ready for Hindi and other languages. **P1**.

---

## 7. UX Design

### 7.1 Main window layout

- **Left sidebar:** volumes (with usage bars), smart categories, recent scans.
- **Center:** visualization canvas with a segmented control: *Sunburst / Treemap / List*. Breadcrumb on top, filter bar below it.
- **Right inspector (toggle):** details and preview of the selected item, risk and explanation if it matches a rule.
- **Bottom Collector tray:** selected items, total size, **Review & Clean** button.
- **Toolbar:** Scan, Rescan, Search, View mode, Smart Review, Settings.

### 7.2 Key screens

1. **Home / Volume picker:** big used/free bar, "Scan" button, "Quick wins" teaser after first scan.
2. **Scanning:** live-updating map that fills in progressively; running counters (files, size); cancel button.
3. **Explorer:** the three views above.
4. **Smart Review:** ranked suggestion cards with risk badges and expandable item lists.
5. **Review & Clean sheet:** final confirmation with dry-run and undo explanation.
6. **Results:** "You freed 18.4 GB" with Undo and share-less summary.
7. **System Data explainer**, **Settings**, **Safety "what we never touch"** pages.

### 7.3 Core flows

**A. Find and remove a big file:** Scan → Explorer → drill into a large ring/rectangle → Inspector → Add to Collector → Review & Clean → Trash → Undo available. **B. One-click smart cleanup:** Scan → Smart Review → tick 🟢 items (pre-selected) → Review → Clean. **C. Developer cleanup:** Sidebar > Developer data → see Xcode, node\_modules (by project, last modified), Docker; choose; clean. **D. Understand System Data:** Sidebar > System Data → plain-language breakdown with sizes and "what you can do".

### 7.4 Visual language

Native macOS look (materials, SF Symbols, system accents), restrained color palette keyed to file kind, calm tone in copy, no red alarm screens or fake urgency.

---

## 8. Technical Architecture

### 8.1 Stack

- **Language:** Swift 6 (strict concurrency). Xcode with Swift Package Manager modules.
- **UI:** SwiftUI shell with AppKit where needed (e.g. `NSOutlineView` for million-row lists, custom drawing for visualizations via Canvas/Metal).
- **Concurrency:** structured concurrency, actors for scan state, `AsyncStream` for progressive results.
- **Persistence:** SQLite (e.g. GRDB) for scan snapshots, history, exclusions; compact in-memory tree for the live scan.
- **Updates:** Sparkle for direct distribution.

### 8.2 Modules (designed for portability)

```
App (macOS UI)
 ├─ Core (pure Swift, no AppKit)
 │   ├─ ScannerCore       – traversal, size accounting, tree model
 │   ├─ RulesEngine       – rule packs, matching, risk scoring
 │   ├─ CleanupPlanner    – plans actions, dry-run, safety checks
 │   ├─ Snapshots         – history, diffs
 │   └─ PlatformAbstraction (protocols: FileSystemProvider, TrashProvider, VolumeInfoProvider, PermissionsProvider)
 ├─ Platform-macOS (implementations of the protocols: APFS, FSEvents, NSWorkspace trash, FDA checks)
 └─ Platform-Linux (later: ext4/btrfs/xfs, inotify, freedesktop Trash spec)
```

**Rule:** `Core` must compile on Linux (Foundation only, no Darwin-only APIs). Platform-specific code lives behind protocols. This keeps the future Linux port to a new UI plus a platform module.

### 8.3 Scanner design

- Walk directories with bulk attribute calls per directory; parallelize across directories with a bounded task pool sized to cores and I/O.
- Node model optimized for memory: interned names, compact structs in arrays, parent/child indices; target < 100 bytes per file overhead.
- Aggregate sizes bottom-up as results stream; publish partial aggregates to the UI at \~10 Hz.
- Track device/inode to avoid hard link double counting; skip other mounts unless selected.
- Use allocated size as the primary metric; compute "purgeable" from volume capacity keys; list local snapshots separately.
- Mark cloud placeholders via file flags; do not trigger downloads.

### 8.4 Visualization layout

- Treemap: squarified algorithm computed off the main thread, cached per zoom level.
- Sunburst: arc layout with minimum visible angle and an "N smaller items" aggregate wedge.
- Hit-testing via precomputed geometry; Metal or Canvas rendering with level-of-detail for very large trees.

### 8.5 Distribution and sandboxing (key decision)

- A full-disk analyzer/cleaner is **not practical inside the Mac App Store sandbox** (limited access to protected locations, no privileged deletes). Competitors with both editions note the App Store edition is more limited.
- **Decision:** primary distribution is **direct download** (Developer ID signed, hardened runtime, **notarized**) with Sparkle updates. A reduced, sandboxed **App Store edition** is a later option.
- Privileged operations (admin-only deletes, snapshot removal) use a small, signed **helper registered via SMAppService**, XPC with strict client validation, only after explicit user consent.

### 8.6 Rules and data

- Rule packs: JSON, schema-validated, signed; bundled baseline plus optional updates.
- Each rule is unit-testable with fixture trees. Ship with a test corpus of real-world directory layouts.

### 8.7 Performance targets (to be validated on real hardware)

| Scenario | Target |
| --- | --- |
| First breakdown visible | < 5 s |
| 1 TB SSD, \~2M files, M-series | full scan ≤ 60 s |
| Memory at 5M files | < 600 MB |
| UI interactions | 60 fps, no main-thread stalls > 16 ms |
| Cancel latency | < 200 ms |
| Incremental rescan | < 10 s typical |

### 8.8 OS support

Target the latest macOS and the previous two major versions (confirm minimum when setting the deployment target; the current Xcode in use is Xcode 27.x). Native on Apple silicon and Intel (universal) if market share justifies.

---

## 9. Privacy, Security and Trust

- Fully local processing; no network calls except update checks and license validation.
- No analytics containing paths or file names. Optional anonymous usage counters (opt-in), no content.
- Diagnostics export redacts user names and paths.
- Hardened runtime, notarization, minimal entitlements, signed rule packs, XPC client validation.
- Public "What we touch and what we never touch" page and open changelog of rule updates to build trust.

---

## 10. Quality and Testing

- **Unit tests:** size accounting (hard links, clones, sparse), rules matching, denylist.
- **Safety suite:** attempt to plan deletion of protected paths, open files, system apps, libraries; all must be refused. Runs in CI and before every release.
- **Fixture trees:** synthetic filesystems with millions of nodes (generated), plus real-world samples (Xcode, node projects, Docker).
- **Integration tests:** disk images (APFS) mounted in CI/VM; Trash/undo round trips; permission-denied scenarios.
- **Performance benchmarks** tracked per commit.
- **Manual QA matrix:** macOS versions, Intel/Apple silicon, external volumes (APFS, HFS+, exFAT, network share), iCloud Drive heavy accounts, low-disk-space states.
- **Beta program** via TestFlight-like direct channel before 1.0.

---

## 11. Business Model (proposal, to decide)

| Option | Description |
| --- | --- |
| **Free tier** | Full scan, all three views, inspector, manual Collector with limit (e.g. up to 2 GB cleaned/month or only manual deletes) |
| **Pro (one-time, \~$19–29)** | Smart Review, developer cleanup, duplicates, monitoring, history, owner-aware actions; one license for 2–3 Macs |
| **Optional Pro Annual** | Includes rule-pack updates and priority support (rules updates continue for lifetime licenses at a basic level) |

Price points are placeholders; validate with early users against DaisyDisk ($9.99) and Sensei ($59 one-time).

---

## 12. Roadmap and Milestones

| Milestone | Scope | Exit criteria |
| --- | --- | --- |
| **M0 Spike (1 wk)** | Prototype scanner on a large folder, prove speed and memory; choose rendering approach | Scan 500k files < 20 s, memory budget met |
| **M1 Scanner Core** | `ScannerCore` module, tree model, hard links, firmlinks, cloud placeholders, cancel/progress, tests | Correct sizes vs `du`/Finder within tolerance; CI green |
| **M2 Explorer UI** | App shell, sidebar, list view, breadcrumbs, inspector, Quick Look, Finder actions | Navigate full disk smoothly |
| **M3 Visualizations** | Sunburst and treemap, synced selection, filters, search | 60 fps on 2M-node tree |
| **M4 Collector and Safe Delete** | Collector tray, review sheet, Trash, Undo, denylist, action log | Safety suite passes |
| **M5 Smart Categories and Rules** | Large/Old/Downloads/Caches/Dev/Trash/Snapshots, rule packs, Smart Review | Suggestions on test Macs reviewed as correct and safe |
| **M6 Permissions, Settings, Polish** | FDA onboarding, settings, accessibility, empty/error states, notarization pipeline, Sparkle | Beta-ready build |
| **M7 Beta** | 50–200 testers, telemetry-free feedback, bug bash, rule tuning | No P0 bugs for 2 weeks |
| **v1.0 Launch** | Website, docs, licensing, support | Metrics tracking live |
| **v1.1** | Monitoring, history/compare, duplicates, owner-aware cleanup, helper tool |  |
| **v1.2+** | Rule-pack updates, on-device AI explainer, App Store edition (if desired) |  |
| **v2.0 Linux** | Platform-Linux module and UI (decision on toolkit), freedesktop trash, ext4/btrfs/xfs handling |  |

---

## 13. Risks and Mitigations

| Risk | Impact | Mitigation |
| --- | --- | --- |
| Wrongful deletion harms user data | Critical | Denylist, Trash-first, dry-run, undo, safety suite, conservative rules, risk levels |
| Inaccurate sizes (clones, snapshots, firmlinks) | High | Allocated-size model, badges for shared data, validation against system tools |
| Full Disk Access friction at onboarding | High | Clear guided flow, degraded mode, explain value |
| Apple changes (macOS updates, privacy rules) | Medium | Platform abstraction, beta testing on new macOS early |
| Performance at tens of millions of files | Medium | Compact data structures, streaming UI, benchmarks from M0 |
| Crowded market with trusted incumbents | Medium | Focus on explainable safety, dev data, fair pricing, public trust pages |
| Rule maintenance burden | Medium | Data-driven rule packs, community feedback loop, automated tests |
| Linux port complexity later | Medium | Portable `Core`, CI building Core on Linux from day one |

---

## 14. Open Questions

1. Final product name and domain.
2. Minimum supported macOS version and whether to ship universal binary.
3. Pricing model: free tier limits vs one-time vs subscription.
4. Sunburst vs treemap as the default view (A/B with early testers).
5. How aggressive should Smart Review's default pre-selection be (only 🟢 items)?
6. Mac App Store edition: worth the maintenance cost?
7. Linux UI toolkit (GTK/Adwaita via Swift bindings, Qt, or web-based shell).
8. Include on-device AI explanations in v1 or later?

---

## Appendix A: Initial Cleanup Rule Catalog (macOS)

| Category | Typical location | Risk | Notes |
| --- | --- | --- | --- |
| User app caches | `~/Library/Caches/*` | 🟢/🟡 | Rebuilt by apps; some apps slow down once; list per app |
| User logs | `~/Library/Logs` | 🟢 | Old logs only (> 30 days) |
| Trash | `~/.Trash`, volume trash folders | 🟢 | Offer "Empty Trash" with size |
| Xcode DerivedData | `~/Library/Developer/Xcode/DerivedData` | 🟢 | Rebuilt on next build |
| Xcode Archives | `~/Library/Developer/Xcode/Archives` | 🟡 | May be needed for symbolication/App Store |
| iOS DeviceSupport | `~/Library/Developer/Xcode/iOS DeviceSupport` | 🟡 | Re-downloaded when device reconnects |
| iOS Simulators | `~/Library/Developer/CoreSimulator` | 🟡 | Prefer `xcrun simctl delete unavailable` |
| node\_modules | in project folders with `package.json` | 🟢/🟡 | Reinstallable; show last-modified of project; skip active projects |
| Package manager caches | `~/.npm/_cacache`, `~/Library/Caches/Yarn`, pnpm store | 🟢 |  |
| Homebrew cache | `~/Library/Caches/Homebrew` | 🟢 | Prefer `brew cleanup` |
| Gradle / Maven / Cargo caches | `~/.gradle/caches`, `~/.m2/repository`, `~/.cargo/registry` | 🟡 | Large re-download cost |
| Python envs and caches | `.venv`, `__pycache__`, `~/Library/Caches/pip` | 🟢/🟡 |  |
| Docker Desktop data | `~/Library/Containers/com.docker.docker/Data` | 🔴 | Use Docker's own prune commands only |
| iOS device backups | `~/Library/Application Support/MobileSync/Backup` | 🟡 | May be the only backup; show device and date |
| Old installers | `~/Downloads/*.dmg, *.pkg` | 🟡 | Suggest when app already installed |
| Mail downloads | `~/Library/Containers/com.apple.mail/Data/Library/Mail Downloads` | 🟡 | Don't touch Mail's database |
| Local TM snapshots | volume snapshots | 🟡 | Via `tmutil`, needs admin helper |
| App leftovers | `~/Library/Application Support`, `Preferences`, `Containers` of uninstalled apps | 🟡 | Match by bundle ID; never auto-select |
| Language packs inside apps | `*.lproj` in `.app` | 🔴 | Can break code signature; excluded by default |
| Photos/Music/Mail libraries | `*.photoslibrary`, etc. | 🔴 | Show size only; open owning app |

## Appendix B: Competitor feature checklist (target vs. market)

| Feature | Sift v1.0 target | DaisyDisk | Sensei | CleanMyMac | GrandPerspective |
| --- | --- | --- | --- | --- | --- |
| Sunburst | ✔ | ✔ | ✘ | ✘ (bubbles) | ✘ |
| Treemap | ✔ | ✘ | ✘ | ✘ | ✔ |
| Sortable list view | ✔ | partial | ✔ | partial | ✘ |
| Explainable suggestions with risk levels | ✔ | ✘ | partial | partial | ✘ |
| Developer-data cleanup | ✔ | ✘ | ✔ | limited | ✘ |
| Undo after cleanup | ✔ | via Trash | via Trash | partial | via Trash |
| System Data explainer | ✔ | ✘ | partial | ✘ | ✘ |
| Fully local, no subscription required | ✔ | ✔ | ✔ | ✘ | ✔ |

*Competitor details are based on public reviews and vendor pages read in Dec 2026; re-verify before external use.*
