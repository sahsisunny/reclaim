import type { Metadata } from "next";
import Link from "next/link";
import {
  ArrowRight,
  Code2,
  Film,
  FolderGit2,
  ShieldAlert,
  Terminal,
  Zap,
} from "lucide-react";
import { JsonLd } from "@/components/JsonLd";
import { PageHero } from "@/components/PageHero";
import { buildPageMetadata, breadcrumbJsonLd } from "@/lib/seo";
import { DEVELOPER_CLEANUP_ITEMS } from "@/lib/site-data";

export const metadata: Metadata = buildPageMetadata({
  title: "Developers & Creators — Clean Xcode, Simulators, node_modules & 4K Caches",
  description:
    "Reclaim gigabytes of Xcode DerivedData, unavailable iOS Simulators, stale node_modules (30-day guard), Homebrew, Docker, and 4K render caches safely.",
  path: "/developers",
  keywords: [
    "clean Xcode DerivedData Mac",
    "delete unavailable iOS simulators",
    "find old node_modules Mac",
    "docker system prune Mac",
    "4K video render cache cleanup Mac",
  ],
});

const RISK_STYLES = {
  Safe: "border-emerald-500/30 bg-emerald-500/10 text-emerald-700 dark:text-emerald-300",
  Review: "border-amber-500/30 bg-amber-500/10 text-amber-700 dark:text-amber-300",
  Advanced: "border-indigo-500/30 bg-indigo-500/10 text-indigo-700 dark:text-indigo-300",
} as const;

const CREATOR_WORKFLOWS = [
  {
    icon: Film,
    title: "Final Cut & DaVinci Render Caches",
    detail:
      "Locate large render files, optical flow caches, and proxy folders visually—leaving source camera media untouched.",
  },
  {
    icon: Zap,
    title: "Visual dHash Similar Photos",
    detail:
      "Cluster burst shots and re-exports with 64-bit dHash while skipping iCloud dataless placeholders.",
  },
  {
    icon: Code2,
    title: "Quick Look & Open in Terminal",
    detail:
      "Preview assets inline via Spacebar Quick Look or jump straight into any repository folder in Terminal.",
  },
] as const;

export default function DevelopersPage() {
  const breadcrumb = breadcrumbJsonLd([
    { name: "Home", path: "/" },
    { name: "Developers & Creators", path: "/developers" },
  ]);

  return (
    <main className="flex-1">
      <JsonLd data={breadcrumb} />

      <PageHero
        badge={
          <>
            <Terminal className="h-3.5 w-3.5" aria-hidden="true" />
            Engineers &amp; Media Creators
          </>
        }
        badgeTone="indigo"
        title="Clean 30–120 GB of build clutter without breaking active repos."
        description="Detects Xcode, Simulators, node_modules, Homebrew, Cargo/Gradle, and Docker—handing off to native owner commands when safer."
        scrollTarget={{ href: "#content", label: "Inspect Cleanup Targets" }}
      />

      {/* Developer Cleanup Matrix */}
      <section id="content" className="section-screen py-12 sm:py-16">
        <div className="mx-auto w-full max-w-6xl px-4 sm:px-6">
          <div className="mb-8 max-w-2xl">
            <h2 className="text-2xl font-bold tracking-tight text-foreground sm:text-3xl">
              Targeted Developer Clutter
            </h2>
            <p className="mt-1.5 text-sm text-muted">
              Exact paths, typical sizes, risk tier, and owner CLI commands.
            </p>
          </div>

          <div className="grid gap-5 md:grid-cols-2 lg:grid-cols-3">
            {DEVELOPER_CLEANUP_ITEMS.map((item) => (
              <article
                key={item.category}
                className="flex flex-col justify-between gap-4 rounded-2xl border border-border bg-surface p-6"
              >
                <div>
                  <div className="flex items-start justify-between gap-3">
                    <div>
                      <h3 className="text-base font-semibold text-foreground">
                        {item.category}
                      </h3>
                      <p className="mt-0.5 font-mono text-xs font-medium text-muted">
                        Typical: {item.typicalSize}
                      </p>
                    </div>
                    <span
                      className={`shrink-0 rounded-full border px-2.5 py-0.5 font-mono text-[11px] font-semibold ${RISK_STYLES[item.risk]}`}
                    >
                      {item.risk}
                    </span>
                  </div>

                  <ul
                    aria-label={`${item.category} target paths`}
                    className="mt-4 flex flex-wrap gap-1.5"
                  >
                    {item.paths.map((path) => (
                      <li key={path}>
                        <code className="inline-block break-all rounded-lg border border-border bg-surface-elevated px-2.5 py-1 font-mono text-[11px] text-foreground">
                          {path}
                        </code>
                      </li>
                    ))}
                  </ul>

                  <p className="mt-3.5 text-sm leading-relaxed text-muted">
                    {item.note}
                  </p>
                </div>

                <div className="border-t border-border/80 pt-3">
                  {item.command ? (
                    <div className="flex items-center justify-between gap-2 rounded-xl border border-border bg-background px-3 py-2">
                      <code className="truncate font-mono text-xs text-accent-cyan">
                        $ {item.command}
                      </code>
                      <span className="shrink-0 font-mono text-[10px] uppercase text-muted">
                        Owner CLI
                      </span>
                    </div>
                  ) : (
                    <div className="flex items-center justify-between gap-2 rounded-xl border border-border/70 bg-surface-elevated/60 px-3 py-2">
                      <span className="font-mono text-xs text-foreground">
                        {item.handlingLabel ?? "Trash-First Collector"}
                      </span>
                      <span className="shrink-0 font-mono text-[10px] uppercase text-accent-emerald">
                        Safe Flow
                      </span>
                    </div>
                  )}
                </div>
              </article>
            ))}
          </div>

          {/* 30-Day Guard Callout */}
          <div className="mt-8 flex flex-col justify-between gap-4 rounded-2xl border border-emerald-500/30 bg-emerald-500/5 p-6 sm:flex-row sm:items-center">
            <div className="flex items-start gap-3">
              <FolderGit2
                className="mt-0.5 h-5 w-5 shrink-0 text-accent-emerald"
                aria-hidden="true"
              />
              <div>
                <h3 className="text-base font-semibold text-foreground">
                  30-Day Active Project Guard for <code className="font-mono text-sm">node_modules</code>
                </h3>
                <p className="mt-1 text-sm text-muted">
                  Checks sibling <code className="font-mono text-xs">package.json</code> and repo
                  modification times—repos active in the last 30 days are skipped automatically.
                </p>
              </div>
            </div>
            <span className="inline-flex shrink-0 items-center gap-1.5 self-start rounded-full border border-emerald-500/30 bg-emerald-500/15 px-3 py-1 font-mono text-xs font-medium text-emerald-700 dark:text-emerald-300">
              <ShieldAlert className="h-3.5 w-3.5" aria-hidden="true" />
              Active repos protected
            </span>
          </div>
        </div>
      </section>

      {/* Creator Media Section */}
      <section className="section-screen border-t border-border bg-surface/40 py-12 sm:py-16">
        <div className="mx-auto w-full max-w-6xl px-4 sm:px-6">
          <div className="mb-8 max-w-2xl">
            <h2 className="text-2xl font-bold tracking-tight text-foreground sm:text-3xl">
              Creator &amp; Photo Workflows
            </h2>
            <p className="mt-1.5 text-sm text-muted">
              Isolate multi-gigabyte caches and burst photos without pulling cloud files.
            </p>
          </div>

          <div className="grid gap-5 md:grid-cols-3">
            {CREATOR_WORKFLOWS.map((wf) => {
              const Icon = wf.icon;
              return (
                <article
                  key={wf.title}
                  className="rounded-2xl border border-border bg-surface p-6"
                >
                  <span className="inline-flex h-10 w-10 items-center justify-center rounded-xl border border-border bg-surface-elevated text-accent-amber">
                    <Icon className="h-5 w-5" aria-hidden="true" />
                  </span>
                  <h3 className="mt-4 text-base font-semibold text-foreground">
                    {wf.title}
                  </h3>
                  <p className="mt-1.5 text-sm leading-relaxed text-muted">
                    {wf.detail}
                  </p>
                </article>
              );
            })}
          </div>

          <div className="mt-8 flex flex-wrap items-center gap-3">
            <Link
              href="/download"
              className="inline-flex items-center gap-2 rounded-full bg-foreground px-5 py-2.5 text-sm font-medium text-background transition-opacity hover:opacity-90"
            >
              Get Reclaim + CLI Benchmark
              <ArrowRight className="h-4 w-4" aria-hidden="true" />
            </Link>
            <Link
              href="/features"
              className="inline-flex items-center gap-2 rounded-full border border-border bg-surface px-5 py-2.5 text-sm font-medium text-foreground transition-colors hover:bg-surface-elevated"
            >
              View Engine Specs
            </Link>
          </div>
        </div>
      </section>
    </main>
  );
}
