import type { Metadata } from "next";
import Link from "next/link";
import {
  ArrowRight,
  CheckCircle2,
  Cpu,
  Disc,
  Gauge,
  Globe,
  HardDrive,
  Layers,
  ShieldCheck,
  Sparkles,
  Terminal,
  Undo2,
  type LucideIcon,
} from "lucide-react";
import { JsonLd } from "@/components/JsonLd";
import { PageHero } from "@/components/PageHero";
import { buildPageMetadata, breadcrumbJsonLd } from "@/lib/seo";
import { CORE_CAPABILITIES, type FeatureCardItem } from "@/lib/site-data";

export const metadata: Metadata = buildPageMetadata({
  title: "Features — APFS Scanner, Sunburst, Smart Review & FSEvents",
  description:
    "Parallel getattrlistbulk macOS scanner, synchronized Sunburst/Treemap/List views with percentage level bars, FSEvents incremental rescans, CPU/RAM controls, SHA-256 duplicates, and system EN/HI.",
  path: "/features",
  keywords: [
    "getattrlistbulk macOS scanner",
    "FSEvents incremental disk scan",
    "SHA-256 duplicate finder Mac",
    "dHash similar photos Mac",
    "Sunburst Treemap Mac app",
  ],
});

const ICON_MAP: Record<FeatureCardItem["iconName"], LucideIcon> = {
  gauge: Gauge,
  disc: Disc,
  shieldCheck: ShieldCheck,
  terminal: Terminal,
  sparkles: Sparkles,
  undo: Undo2,
  cpu: Cpu,
  layers: Layers,
  globe: Globe,
};

const WORKBENCH_DETAILS = [
  {
    label: "APFS Block Accuracy",
    points: [
      "Reports allocated disk blocks instead of misleading logical size",
      "Deduplicates hard links cleanly by device + inode",
      "Calls out shared clone/sparse APFS space honestly",
    ],
  },
  {
    label: "Live FSEvents & Exports",
    points: [
      "Incremental FSEvents subtree rescanning updates changed paths without full rescans",
      "Export active scan trees to RFC 4180 CSV, structured JSON, and redacted diagnostics",
      "Includes ReclaimWidget target (Xcode signing for .appex)",
    ],
  },
  {
    label: "Polite Resource Limits",
    points: [
      "Stays idle on launch until you click Scan (opt-in in Settings)",
      "Configurable worker thread cap (2–4 cores default) & Utility QoS",
      "Adjustable live-map RAM snapshot interval",
    ],
  },
  {
    label: "Inspector & Native Craft",
    points: [
      "Home target picker & color-coded % level bars in List view",
      "Spacebar Quick Look, Reveal in Finder, and Open in Terminal",
      "macOS 26+ Liquid Glass controls & macOS system locale (EN/HI)",
    ],
  },
] as const;

export default function FeaturesPage() {
  const breadcrumb = breadcrumbJsonLd([
    { name: "Home", path: "/" },
    { name: "Features", path: "/features" },
  ]);

  return (
    <main className="flex-1">
      <JsonLd data={breadcrumb} />

      <PageHero
        badge={
          <>
            <HardDrive className="h-3.5 w-3.5" aria-hidden="true" />
            Engineered for macOS 15+ &amp; APFS
          </>
        }
        title="Every byte accounted for. Zero guesswork."
        description="Parallel Swift 6 scanner, synced Sunburst/Treemap/List views, explainable risk tiers, and bounded CPU/RAM impact."
        scrollTarget={{ href: "#content", label: "Explore Core Capabilities" }}
        actions={
          <>
            <Link
              href="/download"
              className="inline-flex items-center gap-2 rounded-full bg-foreground px-5 py-2.5 text-sm font-medium text-background transition-opacity hover:opacity-90"
            >
              Download for macOS
              <ArrowRight className="h-4 w-4" aria-hidden="true" />
            </Link>
            <Link
              href="/developers"
              className="inline-flex items-center gap-2 rounded-full border border-border bg-surface px-5 py-2.5 text-sm font-medium text-foreground transition-colors hover:bg-surface-elevated"
            >
              Developer Workflows
            </Link>
          </>
        }
      />

      {/* Core Capabilities */}
      <section id="content" className="section-screen py-12 sm:py-16">
        <div className="mx-auto w-full max-w-6xl px-4 sm:px-6">
          <div className="mb-8 max-w-2xl">
            <h2 className="text-2xl font-bold tracking-tight text-foreground sm:text-3xl">
              Core Capabilities
            </h2>
            <p className="mt-1.5 text-sm text-muted">
              Six focused systems working together locally on your Mac.
            </p>
          </div>

          <div className="grid gap-5 md:grid-cols-2 lg:grid-cols-3">
            {CORE_CAPABILITIES.map((item) => {
              const Icon = ICON_MAP[item.iconName];
              return (
                <article
                  key={item.id}
                  className="flex flex-col justify-between rounded-2xl border border-border bg-surface p-6"
                >
                  <div>
                    <div className="flex items-center justify-between gap-3">
                      <span className="inline-flex h-10 w-10 items-center justify-center rounded-xl border border-border bg-surface-elevated text-accent-cyan">
                        <Icon className="h-5 w-5" aria-hidden="true" />
                      </span>
                      <span className="rounded-full border border-border bg-surface-elevated px-2.5 py-0.5 font-mono text-[11px] font-medium text-muted">
                        {item.badge}
                      </span>
                    </div>
                    <h3 className="mt-4 text-base font-semibold tracking-tight text-foreground">
                      {item.title}
                    </h3>
                    <p className="mt-1.5 text-sm leading-relaxed text-muted">
                      {item.summary}
                    </p>
                  </div>

                  <ul className="mt-4 space-y-2 border-t border-border pt-4 text-xs text-foreground/90">
                    {item.highlights.map((highlight) => (
                      <li key={highlight} className="flex items-start gap-2">
                        <CheckCircle2
                          className="mt-0.5 h-3.5 w-3.5 shrink-0 text-accent-emerald"
                          aria-hidden="true"
                        />
                        <span>{highlight}</span>
                      </li>
                    ))}
                  </ul>
                </article>
              );
            })}
          </div>
        </div>
      </section>

      {/* Architecture Highlights */}
      <section className="section-screen border-t border-border bg-surface/40 py-12 sm:py-16">
        <div className="mx-auto w-full max-w-6xl px-4 sm:px-6">
          <div className="mb-8 max-w-2xl">
            <h2 className="text-2xl font-bold tracking-tight text-foreground sm:text-3xl">
              Technical Specifications
            </h2>
            <p className="mt-1.5 text-sm text-muted">
              Built with Swift 6 Foundation cores and AppKit virtualization for huge directories.
            </p>
          </div>

          <div className="grid gap-5 md:grid-cols-2">
            {WORKBENCH_DETAILS.map((spec) => (
              <article
                key={spec.label}
                className="rounded-2xl border border-border bg-surface p-6"
              >
                <h3 className="text-base font-semibold text-foreground">{spec.label}</h3>
                <ul className="mt-3 space-y-2 text-sm text-muted">
                  {spec.points.map((pt) => (
                    <li key={pt} className="flex items-start gap-2">
                      <CheckCircle2
                        className="mt-0.5 h-4 w-4 shrink-0 text-accent-cyan"
                        aria-hidden="true"
                      />
                      <span>{pt}</span>
                    </li>
                  ))}
                </ul>
              </article>
            ))}
          </div>
        </div>
      </section>
    </main>
  );
}
