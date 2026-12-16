import type { Metadata } from "next";
import {
  AlertTriangle,
  Clock,
  FileCheck2,
  FolderLock,
  KeyRound,
  PackageX,
  ShieldAlert,
  ShieldCheck,
  Undo2,
} from "lucide-react";
import { JsonLd } from "@/components/JsonLd";
import { PageHero } from "@/components/PageHero";
import { UtilityPagesNav } from "@/components/UtilityPagesNav";
import { buildPageMetadata, breadcrumbJsonLd } from "@/lib/seo";
import { PROTECTED_AREAS } from "@/lib/site-data";

export const metadata: Metadata = buildPageMetadata({
  title: "Safety & Trust — What Reclaim Touches & Never Touches",
  description:
    "Compiled-in SIP & system path protection, Collector Dry-Run plans, Trash Receipts for Undo, Ed25519-signed rule packs, Time Machine checks, and safe app uninstalls.",
  path: "/safety",
  keywords: [
    "safe Mac cleaner",
    "Mac cleaner with undo",
    "SIP protected folders Mac",
    "Ed25519 signed cleanup rules",
    "Time Machine safety check",
  ],
});

const SAFETY_MECHANISMS = [
  {
    icon: FileCheck2,
    title: "Dry-Run Collector Preview",
    description:
      "Items stage in Collector first, showing exact paths, total bytes, and recency/open-file warnings before execution.",
  },
  {
    icon: Undo2,
    title: "Trash-First Undo Receipts",
    description:
      "Moves items to macOS Trash by default and saves a local Trash Receipt for one-click path restoration.",
  },
  {
    icon: KeyRound,
    title: "Ed25519-Signed Rule Packs",
    description:
      "Declarative JSON cleanup rules are signature-verified before loading and carry explicit risk tiers.",
  },
  {
    icon: Clock,
    title: "24h Recency & Time Machine Check",
    description:
      "Warns on files modified in the last 24 hours and checks local Time Machine status prior to permanent delete.",
  },
  {
    icon: PackageX,
    title: "Safe App Uninstall Leftovers",
    description:
      "Finds orphaned Containers, Caches, and Preferences by bundle ID for explicit user review.",
  },
  {
    icon: ShieldCheck,
    title: "Exportable Local Audit Log",
    description:
      "Saves cleanup history locally and exports CSV/JSON logs on demand with zero telemetry.",
  },
] as const;

export default function SafetyPage() {
  const breadcrumb = breadcrumbJsonLd([
    { name: "Home", path: "/" },
    { name: "Safety & Trust", path: "/safety" },
  ]);

  return (
    <main className="flex-1">
      <JsonLd data={breadcrumb} />

      <PageHero
        badge={
          <>
            <ShieldCheck className="h-3.5 w-3.5" aria-hidden="true" />
            Compiled-In Safety Architecture
          </>
        }
        badgeTone="emerald"
        title="What Reclaim touches — and never touches."
        description="Hard boundaries in CleanupPlanner, mandatory Dry-Run previews, and reversible macOS Trash receipts."
        scrollTarget={{ href: "#content", label: "Inspect Protected Paths" }}
      />

      {/* Hard-Blocked Protected Areas */}
      <section id="content" className="section-screen py-12 sm:py-16">
        <div className="mx-auto w-full max-w-6xl px-4 sm:px-6">
          <div className="mb-8 flex flex-col justify-between gap-4 sm:flex-row sm:items-end">
            <div>
              <h2 className="text-2xl font-bold tracking-tight text-foreground sm:text-3xl">
                Protected Paths &amp; Guards
              </h2>
              <p className="mt-1.5 text-sm text-muted">
                Enforced directly inside <code className="font-mono text-xs">SafetyGuard</code>.
              </p>
            </div>
            <span className="inline-flex items-center gap-1.5 self-start rounded-full border border-rose-500/30 bg-rose-500/10 px-3 py-1 font-mono text-xs font-medium text-rose-700 dark:text-rose-300">
              <FolderLock className="h-3.5 w-3.5" aria-hidden="true" />
              Hard-Blocked in Code
            </span>
          </div>

          <div className="grid gap-5 md:grid-cols-2">
            {PROTECTED_AREAS.map((area) => {
              const isHardBlocked = area.enforcement === "Hard-Blocked";
              return (
                <article
                  key={area.title}
                  className={`flex flex-col justify-between gap-4 rounded-2xl border p-6 ${
                    isHardBlocked
                      ? "border-border bg-surface"
                      : "border-amber-500/30 bg-amber-500/[0.04] md:col-span-2"
                  }`}
                >
                  <div>
                    <div className="flex flex-wrap items-center justify-between gap-3">
                      <div className="flex items-center gap-3">
                        <span
                          className={`inline-flex h-9 w-9 shrink-0 items-center justify-center rounded-xl border ${
                            isHardBlocked
                              ? "border-rose-500/25 bg-rose-500/10 text-accent-rose"
                              : "border-amber-500/30 bg-amber-500/12 text-accent-amber"
                          }`}
                        >
                          {isHardBlocked ? (
                            <ShieldAlert className="h-4 w-4" aria-hidden="true" />
                          ) : (
                            <AlertTriangle className="h-4 w-4" aria-hidden="true" />
                          )}
                        </span>
                        <h3 className="text-base font-semibold text-foreground">
                          {area.title}
                        </h3>
                      </div>

                      <span
                        className={`rounded-full border px-2.5 py-0.5 font-mono text-[10px] font-semibold uppercase tracking-wide ${
                          isHardBlocked
                            ? "border-rose-500/30 bg-rose-500/10 text-rose-700 dark:text-rose-300"
                            : "border-amber-500/30 bg-amber-500/10 text-amber-800 dark:text-amber-300"
                        }`}
                      >
                        {area.enforcement}
                      </span>
                    </div>

                    <ul
                      aria-label={`${area.title} protected paths`}
                      className="mt-4 flex flex-wrap gap-1.5"
                    >
                      {area.paths.map((path) => (
                        <li key={path}>
                          <code className="inline-block rounded-lg border border-border bg-surface-elevated px-2.5 py-1 font-mono text-xs text-foreground">
                            {path}
                          </code>
                        </li>
                      ))}
                    </ul>
                  </div>

                  <p className="border-t border-border/80 pt-3 text-sm leading-relaxed text-muted">
                    {area.reason}
                  </p>
                </article>
              );
            })}
          </div>
        </div>
      </section>

      {/* Risk Tiers + 6 Safety Layers */}
      <section className="section-screen border-t border-border bg-surface/40 py-12 sm:py-16">
        <div className="mx-auto w-full max-w-6xl px-4 sm:px-6">
          <h2 className="text-2xl font-bold tracking-tight text-foreground sm:text-3xl">
            Risk Tiers &amp; Execution Safeguards
          </h2>

          <div className="mt-6 grid gap-4 md:grid-cols-3">
            <div className="rounded-2xl border border-emerald-500/30 bg-emerald-500/5 p-5">
              <span className="inline-block rounded-full bg-emerald-500/15 px-2.5 py-0.5 font-mono text-xs font-semibold text-emerald-700 dark:text-emerald-300">
                Safe
              </span>
              <p className="mt-2 text-sm text-muted">
                Regenerates automatically (DerivedData, Homebrew caches).
              </p>
            </div>
            <div className="rounded-2xl border border-amber-500/30 bg-amber-500/5 p-5">
              <span className="inline-block rounded-full bg-amber-500/15 px-2.5 py-0.5 font-mono text-xs font-semibold text-amber-700 dark:text-amber-300">
                Review
              </span>
              <p className="mt-2 text-sm text-muted">
                Requires confirmation (old iOS Simulators, stale package registries).
              </p>
            </div>
            <div className="rounded-2xl border border-indigo-500/30 bg-indigo-500/5 p-5">
              <span className="inline-block rounded-full bg-indigo-500/15 px-2.5 py-0.5 font-mono text-xs font-semibold text-indigo-700 dark:text-indigo-300">
                Advanced
              </span>
              <p className="mt-2 text-sm text-muted">
                Hidden by default; hands off to owner CLIs (Docker prune).
              </p>
            </div>
          </div>

          <div className="mt-8 grid gap-5 md:grid-cols-2 lg:grid-cols-3">
            {SAFETY_MECHANISMS.map((item) => {
              const Icon = item.icon;
              return (
                <article
                  key={item.title}
                  className="rounded-2xl border border-border bg-surface p-6"
                >
                  <span className="inline-flex h-10 w-10 items-center justify-center rounded-xl border border-border bg-surface-elevated text-accent-emerald">
                    <Icon className="h-5 w-5" aria-hidden="true" />
                  </span>
                  <h3 className="mt-4 text-base font-semibold text-foreground">
                    {item.title}
                  </h3>
                  <p className="mt-1.5 text-sm leading-relaxed text-muted">
                    {item.description}
                  </p>
                </article>
              );
            })}
          </div>
        </div>
      </section>

      <UtilityPagesNav current="safety" />
    </main>
  );
}
