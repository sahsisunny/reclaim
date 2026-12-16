import type { Metadata } from "next";
import {
  CheckCircle2,
  Cpu,
  Download,
  ExternalLink,
  Eye,
  FolderOpen,
  HardDrive,
  Lock,
  ShieldCheck,
  Sparkles,
  Terminal,
} from "lucide-react";
import { JsonLd } from "@/components/JsonLd";
import { PageHero } from "@/components/PageHero";
import { buildPageMetadata, breadcrumbJsonLd } from "@/lib/seo";
import {
  APPCAST_URL,
  APP_VERSION,
  GITHUB_REPO_URL,
  MACOS_15_DMG_URL,
  MACOS_15_ZIP_URL,
  MACOS_26_DMG_URL,
  MACOS_26_ZIP_URL,
  RELEASES_URL,
  RULES_FEED_URL,
} from "@/lib/site-data";

export const metadata: Metadata = buildPageMetadata({
  title: "Download & Setup — macOS 15+ App, Local Build & Full Disk Access",
  description:
    "Build Reclaim locally for macOS 15+ with scripts/build-app.sh, run reclaim-bench CLI benchmarks, and configure Full Disk Access or Limited Mode.",
  path: "/download",
  keywords: [
    "download Reclaim Mac",
    "macOS 15 disk analyzer download",
    "Full Disk Access macOS guide",
    "reclaim-bench CLI",
  ],
});

const INSTALL_STEPS = [
  {
    step: "01",
    title: "Download or Build Reclaim.app",
    detail:
      "Pick Reclaim-macOS-26.dmg (Apple Intelligence) or Reclaim-macOS-15.dmg from GitHub Releases, or compile locally.",
  },
  {
    step: "02",
    title: "Pick Access Mode",
    detail:
      "Scan your Home folder immediately in Limited Mode, or enable Full Disk Access for system folders.",
  },
  {
    step: "03",
    title: "Tune CPU & Scan",
    detail:
      "Stays idle on launch until you click Scan. Uses offline rules on macOS 15+ and unlocks Apple Intelligence on macOS 26+.",
  },
] as const;

export default function DownloadPage() {
  const breadcrumb = breadcrumbJsonLd([
    { name: "Home", path: "/" },
    { name: "Download & Setup", path: "/download" },
  ]);

  return (
    <main className="flex-1">
      <JsonLd data={breadcrumb} />

      <PageHero
        badge={
          <>
            <Download className="h-3.5 w-3.5" aria-hidden="true" />
            v{APP_VERSION} · macOS 26+ AI &amp; macOS 15+
          </>
        }
        title="Get Reclaim for macOS."
        description="Two dedicated builds: macOS 26+ (Tahoe) compiled with on-device Apple Intelligence, and macOS 15+ (Sequoia) with offline Smart Review."
        scrollTarget={{ href: "#content", label: "Setup & CLI Guide" }}
        actions={
          <>
            <a
              href={MACOS_26_DMG_URL}
              className="inline-flex items-center gap-2 rounded-full bg-foreground px-5 py-2.5 text-sm font-medium text-background transition-opacity hover:opacity-90"
            >
              <Download className="h-4 w-4" aria-hidden="true" />
              macOS 26+ (AI) .dmg
            </a>
            <a
              href={MACOS_15_DMG_URL}
              className="inline-flex items-center gap-2 rounded-full border border-border bg-surface-elevated px-5 py-2.5 text-sm font-medium text-foreground transition-colors hover:bg-surface"
            >
              <Download className="h-4 w-4 text-accent-cyan" aria-hidden="true" />
              macOS 15+ .dmg
            </a>
            <a
              href={RELEASES_URL}
              target="_blank"
              rel="noopener noreferrer"
              className="inline-flex items-center gap-2 rounded-full border border-border bg-surface px-5 py-2.5 text-sm font-medium text-foreground transition-colors hover:bg-surface-elevated"
            >
              GitHub Releases
              <ExternalLink className="h-3.5 w-3.5 text-muted" aria-hidden="true" />
            </a>
            <a
              href="#build-locally"
              className="inline-flex items-center gap-2 rounded-full border border-border bg-surface-elevated px-4 py-2.5 text-sm font-medium text-foreground transition-colors hover:bg-surface"
            >
              <Terminal className="h-4 w-4 text-accent-cyan" aria-hidden="true" />
              Build from Source
            </a>
          </>
        }
        aside={
          <aside className="rounded-2xl border border-border bg-surface p-6">
            <h2 className="text-sm font-semibold uppercase tracking-wider text-foreground">
              Release Compatibility
            </h2>
            <dl className="mt-4 space-y-3 text-sm">
              <div className="flex items-center justify-between gap-4 border-b border-border pb-2.5">
                <dt className="flex items-center gap-2 text-muted">
                  <Sparkles className="h-4 w-4 text-accent-amber" aria-hidden="true" />
                  macOS 26+ Build
                </dt>
                <dd className="font-mono text-xs font-medium text-foreground">
                  Tahoe · Apple Intelligence
                </dd>
              </div>
              <div className="flex items-center justify-between gap-4 border-b border-border pb-2.5">
                <dt className="flex items-center gap-2 text-muted">
                  <HardDrive className="h-4 w-4 text-accent-cyan" aria-hidden="true" />
                  macOS 15+ Build
                </dt>
                <dd className="font-mono text-xs font-medium text-foreground">
                  Sequoia · Offline Rules
                </dd>
              </div>
              <div className="flex items-center justify-between gap-4 border-b border-border pb-2.5">
                <dt className="flex items-center gap-2 text-muted">
                  <Cpu className="h-4 w-4 text-accent-indigo" aria-hidden="true" />
                  macOS 26+ AI
                </dt>
                <dd className="font-mono text-xs font-medium text-foreground">
                  Native FoundationModels
                </dd>
              </div>
              <div className="flex items-center justify-between gap-4 border-b border-border pb-2.5">
                <dt className="flex items-center gap-2 text-muted">
                  <Lock className="h-4 w-4 text-accent-emerald" aria-hidden="true" />
                  Direct .zip
                </dt>
                <dd className="flex flex-wrap justify-end gap-x-3 gap-y-1">
                  <a
                    href={MACOS_26_ZIP_URL}
                    className="font-mono text-xs font-medium text-accent-cyan underline decoration-border underline-offset-4"
                  >
                    macOS-26.zip
                  </a>
                  <a
                    href={MACOS_15_ZIP_URL}
                    className="font-mono text-xs font-medium text-accent-cyan underline decoration-border underline-offset-4"
                  >
                    macOS-15.zip
                  </a>
                </dd>
              </div>
              <div className="flex items-center justify-between gap-4 border-b border-border pb-2.5">
                <dt className="flex items-center gap-2 text-muted">
                  <Sparkles className="h-4 w-4 text-accent-cyan" aria-hidden="true" />
                  In-App Feeds
                </dt>
                <dd className="flex flex-wrap justify-end gap-x-3 gap-y-1">
                  <a
                    href={APPCAST_URL}
                    className="font-mono text-xs font-medium text-accent-cyan underline decoration-border underline-offset-4"
                  >
                    appcast.xml
                  </a>
                  <a
                    href={RULES_FEED_URL}
                    className="font-mono text-xs font-medium text-accent-cyan underline decoration-border underline-offset-4"
                  >
                    rules.json
                  </a>
                </dd>
              </div>
              <div className="flex items-center justify-between gap-4">
                <dt className="flex items-center gap-2 text-muted">
                  <CheckCircle2 className="h-4 w-4 text-accent-emerald" aria-hidden="true" />
                  Source Repo
                </dt>
                <dd>
                  <a
                    href={GITHUB_REPO_URL}
                    target="_blank"
                    rel="noopener noreferrer"
                    className="font-mono text-xs font-medium text-foreground underline decoration-border underline-offset-4 hover:decoration-accent-cyan"
                  >
                    sahsisunny/reclaim
                  </a>
                </dd>
              </div>
            </dl>
          </aside>
        }
      />

      {/* Setup Steps + Build Commands */}
      <section id="content" className="section-screen py-12 sm:py-16">
        <div className="mx-auto w-full max-w-6xl px-4 sm:px-6">
          <h2 className="text-2xl font-bold tracking-tight text-foreground sm:text-3xl">
            Setup in 3 Steps
          </h2>

          <div className="mt-6 grid gap-5 md:grid-cols-3">
            {INSTALL_STEPS.map((item) => (
              <div
                key={item.step}
                className="rounded-2xl border border-border bg-surface p-6"
              >
                <span className="font-mono text-xs font-semibold text-accent-cyan">
                  STEP {item.step}
                </span>
                <h3 className="mt-2 text-base font-semibold text-foreground">
                  {item.title}
                </h3>
                <p className="mt-1.5 text-sm leading-relaxed text-muted">
                  {item.detail}
                </p>
              </div>
            ))}
          </div>

          <div id="build-locally" className="mt-8 grid gap-6 lg:grid-cols-2">
            <div className="rounded-2xl border border-border bg-surface p-6">
              <div className="flex items-center gap-2 text-sm font-semibold text-foreground">
                <FolderOpen className="h-4 w-4 text-accent-cyan" aria-hidden="true" />
                Local Release Bundle
              </div>
              <p className="mt-1.5 text-xs text-muted">
                Ad-hoc signed for local testing. <code className="font-mono">SMAppService</code>{" "}
                daemon approval and <code className="font-mono">WidgetKit</code> extensions require
                a Developer ID profile in Xcode.
              </p>
              <pre className="mt-4 overflow-x-auto rounded-xl border border-border bg-background p-4 font-mono text-xs leading-relaxed text-foreground">
{`./scripts/build-app.sh release
./scripts/build-app.sh release --package --target=macos26
./scripts/build-app.sh release --package --target=macos15
open build/Reclaim.app`}
              </pre>
            </div>

            <div className="rounded-2xl border border-border bg-surface p-6">
              <div className="flex items-center gap-2 text-sm font-semibold text-foreground">
                <Terminal className="h-4 w-4 text-accent-emerald" aria-hidden="true" />
                CLI Benchmark (<code className="font-mono">reclaim-bench</code>)
              </div>
              <p className="mt-1.5 text-xs text-muted">
                Measure scan throughput, RSS memory, APFS volumes, and rule matches in Terminal.
              </p>
              <pre className="mt-4 overflow-x-auto rounded-xl border border-border bg-background p-4 font-mono text-xs leading-relaxed text-foreground">
{`swift run reclaim-bench scan ~
swift run reclaim-bench volumes
swift run reclaim-bench rules ~`}
              </pre>
            </div>
          </div>
        </div>
      </section>

      {/* Access Modes */}
      <section className="section-screen border-t border-border bg-surface/40 py-12 sm:py-16">
        <div className="mx-auto w-full max-w-6xl px-4 sm:px-6">
          <h2 className="text-2xl font-bold tracking-tight text-foreground sm:text-3xl">
            Full Disk Access vs. Limited Mode
          </h2>

          <div className="mt-6 grid gap-6 md:grid-cols-2">
            <div className="rounded-2xl border border-emerald-500/30 bg-surface p-6">
              <div className="flex items-center gap-2 font-semibold text-foreground">
                <ShieldCheck className="h-5 w-5 text-accent-emerald" aria-hidden="true" />
                Full Disk Access (Recommended)
              </div>
              <ol className="mt-3 list-decimal space-y-1.5 pl-5 text-sm text-muted">
                <li>
                  Open <strong className="text-foreground">System Settings → Privacy &amp; Security → Full Disk Access</strong>.
                </li>
                <li>
                  Enable <strong className="text-foreground">Reclaim</strong> and relaunch.
                </li>
                <li>
                  Unlocks Mail/Messages attachments, Safari caches, local snapshots, and <code className="font-mono text-xs">/Library</code> sizes.
                </li>
              </ol>
            </div>

            <div className="rounded-2xl border border-border bg-surface p-6">
              <div className="flex items-center gap-2 font-semibold text-foreground">
                <Eye className="h-5 w-5 text-accent-amber" aria-hidden="true" />
                Limited Mode (No Permission Required)
              </div>
              <ul className="mt-3 space-y-1.5 text-sm text-muted">
                <li>• Scans Home folders, Downloads, Developer trees, and external drives.</li>
                <li>• Surfaces any TCC-restricted folders as clear unreadable gaps in the map.</li>
              </ul>
            </div>
          </div>
        </div>
      </section>
    </main>
  );
}
