import Link from "next/link";
import {
  ArrowRight,
  Check,
  CheckCircle2,
  Cpu,
  Disc,
  Download,
  Gauge,
  Globe,
  HardDrive,
  Layers,
  Lock,
  RotateCcw,
  ShieldCheck,
  Sparkles,
  Terminal,
  Undo2,
  type LucideIcon,
} from "lucide-react";
import { FaqAccordion } from "@/components/FaqAccordion";
import { InteractiveWorkbench } from "@/components/InteractiveWorkbench";
import { JsonLd } from "@/components/JsonLd";
import { PageHero } from "@/components/PageHero";
import { buildPageMetadata, faqJsonLd, softwareApplicationJsonLd } from "@/lib/seo";
import {
  COMPETITOR_COMPARISON,
  HOME_PILLARS,
  MACOS_15_DMG_URL,
  MACOS_26_DMG_URL,
  RELEASES_URL,
  type FeatureCardItem,
} from "@/lib/site-data";

export const metadata = buildPageMetadata({
  title: "Reclaim — Native macOS Storage Analyzer & Safe Cleanup with Undo",
  description:
    "See every byte, understand macOS System Data, and clean safely with Trash-First Undo. Built in Swift 6 for macOS 15+ with Sunburst, Treemap, List, and Smart Review.",
  path: "/",
});

const PILLAR_ICONS: Record<FeatureCardItem["iconName"], LucideIcon> = {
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

const TRUST_STRIP = [
  { label: "100% Local", icon: HardDrive },
  { label: "Zero Telemetry", icon: Lock },
  { label: "No Auto-Scan on Launch", icon: Cpu },
  { label: "Trash-First Undo", icon: RotateCcw },
];

const HERO_HIGHLIGHTS = [
  { label: "Node Footprint", value: "56-byte ScanNode", note: "Parallel getattrlistbulk" },
  { label: "Visual Views", value: "Sunburst · Treemap · List", note: "Synced breadcrumbs" },
  { label: "Compatibility", value: "macOS 15+ & 26+ AI", note: "Separate native builds" },
  { label: "Recovery", value: "Trash-First Undo", note: "One-click receipts" },
] as const;

export default function HomePage() {
  return (
    <main className="flex-1">
      <JsonLd data={softwareApplicationJsonLd()} />
      <JsonLd data={faqJsonLd()} />

      <PageHero
        centered
        badge={
          <>
            <Sparkles className="h-3.5 w-3.5" aria-hidden="true" />
            macOS 15+ · Built in Swift 6
          </>
        }
        title="See every byte. Clean safely, with an undo."
        description="Map your APFS drive, decode macOS System Data, protect system folders, and undo any cleanup via macOS Trash."
        actions={
          <>
            <a
              href={MACOS_26_DMG_URL}
              className="inline-flex items-center gap-2 rounded-full bg-foreground px-6 py-3 text-sm font-semibold text-background shadow-sm transition-opacity hover:opacity-90"
            >
              <Download className="h-4 w-4" aria-hidden="true" />
              Download macOS 26+ (AI)
            </a>
            <a
              href={MACOS_15_DMG_URL}
              className="inline-flex items-center gap-2 rounded-full border border-border bg-surface-elevated px-6 py-3 text-sm font-semibold text-foreground transition-colors hover:bg-surface"
            >
              <Download className="h-4 w-4 text-accent-cyan" aria-hidden="true" />
              Download macOS 15+
            </a>
            <Link
              href="/download"
              className="inline-flex items-center gap-2 rounded-full border border-border bg-surface px-6 py-3 text-sm font-semibold text-foreground transition-colors hover:bg-surface-elevated"
            >
              Setup &amp; Releases
              <ArrowRight className="h-4 w-4 text-accent-cyan" aria-hidden="true" />
            </Link>
          </>
        }
        bottomContent={
          <div className="grid grid-cols-2 gap-3 lg:grid-cols-4">
            {HERO_HIGHLIGHTS.map((item) => (
              <div
                key={item.label}
                className="rounded-2xl border border-border bg-surface/85 px-4 py-3.5 text-left backdrop-blur-sm"
              >
                <div className="font-mono text-[11px] uppercase tracking-wider text-muted">
                  {item.label}
                </div>
                <div className="mt-1 text-sm font-semibold text-foreground sm:text-base">
                  {item.value}
                </div>
                <div className="mt-0.5 text-xs text-muted">{item.note}</div>
              </div>
            ))}
          </div>
        }
        scrollTarget={{ href: "#workbench", label: "Explore Interactive Workbench" }}
      >
        <ul className="mt-7 flex flex-wrap items-center justify-center gap-x-6 gap-y-2 text-xs font-medium text-muted">
          {TRUST_STRIP.map((item) => {
            const Icon = item.icon;
            return (
              <li key={item.label} className="inline-flex items-center gap-1.5">
                <Icon className="h-3.5 w-3.5 text-accent-cyan" aria-hidden="true" />
                <span>{item.label}</span>
              </li>
            );
          })}
        </ul>
      </PageHero>

      {/* Interactive Workbench */}
      <section id="workbench" className="section-screen py-12 sm:py-16">
        <div className="mx-auto w-full max-w-6xl px-4 sm:px-6">
          <div className="mb-6 flex flex-col justify-between gap-2 sm:flex-row sm:items-end">
            <div>
              <h2 className="text-2xl font-bold tracking-tight text-foreground sm:text-3xl">
                Interactive Workbench Preview
              </h2>
              <p className="mt-1 text-sm text-muted">
                Switch views, tune CPU threads, or test Dry-Run &amp; Undo on simulated Macintosh HD data.
              </p>
            </div>
          </div>

          <InteractiveWorkbench />
        </div>
      </section>

      {/* 4 Concise Pillars */}
      <section
        id="pillars"
        aria-labelledby="pillars-heading"
        className="section-screen border-y border-border bg-surface/40 py-12 sm:py-16"
      >
        <div className="mx-auto w-full max-w-6xl px-4 sm:px-6">
          <div className="flex flex-col justify-between gap-3 sm:flex-row sm:items-end">
            <div>
              <h2
                id="pillars-heading"
                className="text-2xl font-bold tracking-tight text-foreground sm:text-3xl"
              >
                Built for clarity, control, and recovery
              </h2>
              <p className="mt-1.5 text-sm text-muted">
                Every core system works locally with zero background bloat.
              </p>
            </div>
            <Link
              href="/features"
              className="inline-flex items-center gap-1.5 text-sm font-semibold text-accent-cyan hover:opacity-80"
            >
              Explore all features
              <ArrowRight className="h-4 w-4" aria-hidden="true" />
            </Link>
          </div>

          <div className="mt-8 grid gap-5 sm:grid-cols-2 lg:grid-cols-4">
            {HOME_PILLARS.map((pillar) => {
              const Icon = PILLAR_ICONS[pillar.iconName];
              return (
                <article
                  key={pillar.title}
                  className="flex flex-col justify-between rounded-2xl border border-border bg-surface p-5"
                >
                  <div>
                    <span className="inline-flex h-9 w-9 items-center justify-center rounded-xl border border-border bg-surface-elevated text-accent-cyan">
                      <Icon className="h-4 w-4" aria-hidden="true" />
                    </span>
                    <h3 className="mt-4 text-base font-semibold text-foreground">
                      {pillar.title}
                    </h3>
                    <ul className="mt-3 space-y-2 text-xs leading-relaxed text-muted">
                      {pillar.points.map((pt) => (
                        <li key={pt} className="flex items-start gap-2">
                          <Check
                            className="mt-0.5 h-3.5 w-3.5 shrink-0 text-accent-emerald"
                            aria-hidden="true"
                          />
                          <span>{pt}</span>
                        </li>
                      ))}
                    </ul>
                  </div>

                  <Link
                    href={pillar.href}
                    className="mt-5 inline-flex items-center gap-1.5 border-t border-border pt-3.5 text-xs font-semibold text-foreground transition-colors hover:text-accent-cyan"
                  >
                    {pillar.linkLabel}
                    <ArrowRight className="h-3.5 w-3.5" aria-hidden="true" />
                  </Link>
                </article>
              );
            })}
          </div>
        </div>
      </section>

      {/* Comparison Table */}
      <section
        id="compare"
        aria-labelledby="comparison-heading"
        className="section-screen py-12 sm:py-16"
      >
        <div className="mx-auto w-full max-w-6xl px-4 sm:px-6">
          <div className="max-w-2xl">
            <h2
              id="comparison-heading"
              className="text-2xl font-bold tracking-tight text-foreground sm:text-3xl"
            >
              How Reclaim compares
            </h2>
            <p className="mt-1.5 text-sm text-muted">
              Synced visual maps, explainable cleanup, System Data clarity, and Trash Undo with
              no subscription.
            </p>
          </div>

          <div
            tabIndex={0}
            role="region"
            aria-labelledby="comparison-heading"
            className="mt-6 overflow-x-auto rounded-2xl border border-border bg-surface"
          >
            <table className="w-full min-w-[720px] border-collapse text-left text-sm">
              <caption className="sr-only">
                Feature comparison between Reclaim, DaisyDisk, Sensei, CleanMyMac, and
                GrandPerspective
              </caption>
              <thead>
                <tr className="border-b border-border bg-surface-elevated/70 text-xs font-semibold uppercase tracking-wider text-muted">
                  <th scope="col" className="px-5 py-3.5">
                    Capability
                  </th>
                  <th
                    scope="col"
                    className="bg-cyan-500/8 px-5 py-3.5 text-accent-cyan"
                  >
                    Reclaim
                  </th>
                  <th scope="col" className="px-5 py-3.5">
                    DaisyDisk
                  </th>
                  <th scope="col" className="px-5 py-3.5">
                    Sensei
                  </th>
                  <th scope="col" className="px-5 py-3.5">
                    CleanMyMac
                  </th>
                  <th scope="col" className="px-5 py-3.5">
                    GrandPerspective
                  </th>
                </tr>
              </thead>
              <tbody className="divide-y divide-border">
                {COMPETITOR_COMPARISON.map((row) => (
                  <tr key={row.feature} className="hover:bg-surface-elevated/40">
                    <th scope="row" className="px-5 py-3.5 font-medium text-foreground">
                      {row.feature}
                    </th>
                    <td className="bg-cyan-500/5 px-5 py-3.5 font-semibold text-accent-cyan">
                      <span className="inline-flex items-center gap-1.5">
                        <CheckCircle2 className="h-4 w-4 shrink-0" aria-hidden="true" />
                        {row.reclaim}
                      </span>
                    </td>
                    <td className="px-5 py-3.5 text-muted">{row.daisydisk}</td>
                    <td className="px-5 py-3.5 text-muted">{row.sensei}</td>
                    <td className="px-5 py-3.5 text-muted">{row.cleanmymac}</td>
                    <td className="px-5 py-3.5 text-muted">{row.grandperspective}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
          <p className="mt-2.5 text-xs text-muted">
            Competitor details summarized from public documentation checked in December 2026.
          </p>
        </div>
      </section>

      {/* FAQ + Final CTA */}
      <section
        id="faq"
        aria-labelledby="faq-heading"
        className="section-screen border-t border-border bg-surface/40 py-12 sm:py-16"
      >
        <div className="mx-auto w-full max-w-4xl px-4 sm:px-6">
          <div className="mb-8 text-center">
            <h2
              id="faq-heading"
              className="text-2xl font-bold tracking-tight text-foreground sm:text-3xl"
            >
              Frequently Asked Questions
            </h2>
          </div>

          <FaqAccordion />

          <div className="mt-10 flex flex-col items-start justify-between gap-4 rounded-2xl border border-border bg-surface p-6 sm:flex-row sm:items-center">
            <div>
              <h2 className="text-lg font-semibold text-foreground">
                Ready to reclaim disk space safely?
              </h2>
              <p className="mt-1 text-sm text-muted">
                Separate native builds for macOS 26+ (Apple Intelligence) and macOS 15+ · No telemetry.
              </p>
            </div>
            <div className="flex flex-wrap gap-3">
              <a
                href={MACOS_26_DMG_URL}
                className="inline-flex items-center gap-2 rounded-full bg-foreground px-5 py-2.5 text-sm font-medium text-background transition-opacity hover:opacity-90"
              >
                <Download className="h-4 w-4" aria-hidden="true" />
                macOS 26+ (.dmg)
              </a>
              <a
                href={MACOS_15_DMG_URL}
                className="inline-flex items-center gap-2 rounded-full border border-border bg-surface-elevated px-5 py-2.5 text-sm font-medium text-foreground transition-colors hover:bg-surface"
              >
                <Download className="h-4 w-4 text-accent-cyan" aria-hidden="true" />
                macOS 15+ (.dmg)
              </a>
              <a
                href={RELEASES_URL}
                target="_blank"
                rel="noopener noreferrer"
                className="inline-flex items-center gap-2 rounded-full border border-border bg-surface-elevated px-5 py-2.5 text-sm font-medium text-foreground transition-colors hover:bg-surface"
              >
                GitHub Releases
              </a>
            </div>
          </div>
        </div>
      </section>
    </main>
  );
}
