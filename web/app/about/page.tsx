import type { Metadata } from "next";
import Link from "next/link";
import {
  ArrowRight,
  Box,
  Cpu,
  ExternalLink,
  HardDrive,
  HeartHandshake,
  Lock,
  Mail,
  ShieldCheck,
  Sparkles,
  Undo2,
  User,
} from "lucide-react";
import { JsonLd } from "@/components/JsonLd";
import { PageHero } from "@/components/PageHero";
import { ReclaimLogo } from "@/components/ReclaimLogo";
import { UtilityPagesNav } from "@/components/UtilityPagesNav";
import { buildPageMetadata, breadcrumbJsonLd } from "@/lib/seo";
import {
  APP_NAME,
  APP_VERSION,
  DEVELOPER_INFO,
  SITE_URL,
  SUPPORT_EMAIL,
} from "@/lib/site-data";

export const metadata: Metadata = buildPageMetadata({
  title: "About Reclaim — Principles, Swift 6 Architecture & Developer",
  description:
    "Why Reclaim was built: native APFS storage clarity, explainable cleanup, zero telemetry, modular Swift 6 architecture, and developer Sunny Sahsi.",
  path: "/about",
  keywords: [
    "About Reclaim Mac app",
    "Swift 6 macOS disk analyzer",
    "local-first Mac utility",
    "Sunny Sahsi",
  ],
});

const PRINCIPLES = [
  {
    icon: Undo2,
    title: "Safe by default",
    detail: "Collector stages items first, previews Dry-Run plans, and moves to Trash with restore receipts.",
  },
  {
    icon: Sparkles,
    title: "Explain everything",
    detail: "Every suggestion states what it is, its risk tier, and what recreates it afterward.",
  },
  {
    icon: Cpu,
    title: "Polite resource limits",
    detail: "Idle on launch by default, capped worker threads, Utility QoS, and bounded RAM snapshots.",
  },
  {
    icon: Lock,
    title: "Private by design",
    detail: "All scanning, hashing, and rules run on-device. Zero analytics SDKs or path uploads.",
  },
  {
    icon: HardDrive,
    title: "Honest accounting",
    detail: "Counts real allocated blocks, dedupes hard links, respects firmlinks, and marks iCloud files as 0 local bytes.",
  },
] as const;

const MODULES = [
  {
    name: "PlatformAbstraction",
    detail: "Pure-Swift protocols decoupling scanning, Trash receipts, volumes, and permissions.",
  },
  {
    name: "ScannerCore",
    detail: "56-byte ScanNode tree, parallel scan, FSEvents splicing, Treemap/Sunburst layouts, SHA-256 & dHash.",
  },
  {
    name: "RulesEngine",
    detail: "Ed25519-signed rule packs, 30-day repo guard, System Data explainer, and local path explainer.",
  },
  {
    name: "CleanupPlanner",
    detail: "Hard-blocked SafetyGuard, Dry-Run planner, Trash Undo receipts, and CSV/JSON audit logs.",
  },
  {
    name: "Snapshots & ReclaimPlatformMacOS",
    detail: "CSV/JSON scan export, getattrlistbulk traversal, SF_DATALESS checks, and tmutil snapshot inspection.",
  },
] as const;

export default function AboutPage() {
  const breadcrumb = breadcrumbJsonLd([
    { name: "Home", path: "/" },
    { name: "About", path: "/about" },
  ]);

  return (
    <main className="flex-1">
      <JsonLd data={breadcrumb} />

      <PageHero
        badge={
          <>
            <HeartHandshake className="h-3.5 w-3.5" aria-hidden="true" />
            About {APP_NAME} · v{APP_VERSION}
          </>
        }
        title="Storage clarity built on trust."
        description="Combines an accurate APFS visual map with plain-language cleanup guidance and reversible Trash receipts."
        scrollTarget={{ href: "#content", label: "Principles & Architecture" }}
        aside={
          <div className="flex items-center gap-4 rounded-2xl border border-border bg-surface p-6">
            <ReclaimLogo size={56} />
            <div>
              <div className="text-base font-semibold text-foreground">{APP_NAME}</div>
              <div className="font-mono text-xs text-muted">
                {SITE_URL.replace("https://", "")}
              </div>
              <div className="mt-1.5 inline-flex items-center gap-1.5 text-xs font-medium text-accent-emerald">
                <ShieldCheck className="h-3.5 w-3.5" aria-hidden="true" />
                macOS 15+ · Swift 6 · Local-only
              </div>
            </div>
          </div>
        }
      />

      {/* Five Principles */}
      <section id="content" className="section-screen py-12 sm:py-16">
        <div className="mx-auto w-full max-w-6xl px-4 sm:px-6">
          <h2 className="text-2xl font-bold tracking-tight text-foreground sm:text-3xl">
            Core Principles
          </h2>

          <div className="mt-6 grid gap-5 md:grid-cols-2 lg:grid-cols-3">
            {PRINCIPLES.map((item) => {
              const Icon = item.icon;
              return (
                <article
                  key={item.title}
                  className="rounded-2xl border border-border bg-surface p-6"
                >
                  <span className="inline-flex h-10 w-10 items-center justify-center rounded-xl border border-border bg-surface-elevated text-accent-cyan">
                    <Icon className="h-5 w-5" aria-hidden="true" />
                  </span>
                  <h3 className="mt-4 text-base font-semibold text-foreground">
                    {item.title}
                  </h3>
                  <p className="mt-1.5 text-sm leading-relaxed text-muted">
                    {item.detail}
                  </p>
                </article>
              );
            })}
          </div>
        </div>
      </section>

      {/* Modular Swift 6 Architecture & Developer */}
      <section className="section-screen border-t border-border bg-surface/40 py-12 sm:py-16">
        <div className="mx-auto w-full max-w-6xl px-4 sm:px-6">
          <div className="flex flex-col justify-between gap-4 sm:flex-row sm:items-end">
            <div>
              <h2 className="text-2xl font-bold tracking-tight text-foreground sm:text-3xl">
                Modular Swift 6 Targets
              </h2>
              <p className="mt-1.5 text-sm text-muted">
                Foundation-only core packages separated cleanly from macOS platform APIs.
              </p>
            </div>
            <Link
              href="/features"
              className="inline-flex shrink-0 items-center gap-1.5 text-sm font-semibold text-accent-cyan hover:opacity-80"
            >
              Engine specs
              <ArrowRight className="h-4 w-4" aria-hidden="true" />
            </Link>
          </div>

          <div className="mt-6 grid gap-4 md:grid-cols-2">
            {MODULES.map((mod) => (
              <div
                key={mod.name}
                className="flex items-start gap-3 rounded-2xl border border-border bg-surface p-5"
              >
                <Box
                  className="mt-0.5 h-5 w-5 shrink-0 text-accent-indigo"
                  aria-hidden="true"
                />
                <div>
                  <h3 className="font-mono text-sm font-semibold text-foreground">
                    {mod.name}
                  </h3>
                  <p className="mt-1 text-sm leading-relaxed text-muted">
                    {mod.detail}
                  </p>
                </div>
              </div>
            ))}
          </div>

          {/* Developer Card */}
          <div className="mt-8 flex flex-col justify-between gap-6 rounded-2xl border border-border bg-surface p-6 sm:flex-row sm:items-center">
            <div className="flex items-start gap-4">
              <span className="inline-flex h-11 w-11 shrink-0 items-center justify-center rounded-xl border border-border bg-surface-elevated text-accent-cyan">
                <User className="h-5 w-5" aria-hidden="true" />
              </span>
              <div>
                <div className="flex flex-wrap items-center gap-2">
                  <h3 className="text-base font-semibold text-foreground">
                    Built by {DEVELOPER_INFO.name}
                  </h3>
                  <span className="rounded-full border border-border bg-surface-elevated px-2.5 py-0.5 font-mono text-[11px] text-muted">
                    {DEVELOPER_INFO.role} · {DEVELOPER_INFO.location}
                  </span>
                </div>
                <div className="mt-2.5 flex flex-wrap items-center gap-x-4 gap-y-2 text-xs">
                  <a
                    href={`mailto:${SUPPORT_EMAIL}`}
                    className="inline-flex items-center gap-1.5 font-mono text-foreground underline decoration-border underline-offset-4 hover:decoration-accent-cyan"
                  >
                    <Mail className="h-3.5 w-3.5 text-accent-cyan" aria-hidden="true" />
                    {SUPPORT_EMAIL}
                  </a>
                  <a
                    href={DEVELOPER_INFO.website}
                    target="_blank"
                    rel="noopener noreferrer"
                    className="inline-flex items-center gap-1 text-foreground underline decoration-border underline-offset-4 hover:decoration-accent-cyan"
                  >
                    sunnysahsi.com
                    <ExternalLink className="h-3 w-3" aria-hidden="true" />
                  </a>
                  <a
                    href={DEVELOPER_INFO.github}
                    target="_blank"
                    rel="noopener noreferrer"
                    className="text-muted underline decoration-border underline-offset-4 hover:text-foreground"
                  >
                    GitHub
                  </a>
                  <a
                    href={DEVELOPER_INFO.linkedin}
                    target="_blank"
                    rel="noopener noreferrer"
                    className="text-muted underline decoration-border underline-offset-4 hover:text-foreground"
                  >
                    LinkedIn
                  </a>
                  <a
                    href={DEVELOPER_INFO.twitter}
                    target="_blank"
                    rel="noopener noreferrer"
                    className="text-muted underline decoration-border underline-offset-4 hover:text-foreground"
                  >
                    X
                  </a>
                </div>
              </div>
            </div>

            <Link
              href="/download"
              className="inline-flex shrink-0 items-center gap-2 self-start rounded-full bg-foreground px-5 py-2.5 text-sm font-medium text-background transition-opacity hover:opacity-90 sm:self-center"
            >
              Get Reclaim
              <ArrowRight className="h-4 w-4" aria-hidden="true" />
            </Link>
          </div>
        </div>
      </section>

      <UtilityPagesNav current="about" />
    </main>
  );
}
