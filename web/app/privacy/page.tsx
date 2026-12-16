import type { Metadata } from "next";
import {
  EyeOff,
  FileSpreadsheet,
  HardDrive,
  KeyRound,
  Lock,
  Mail,
  ShieldCheck,
} from "lucide-react";
import { JsonLd } from "@/components/JsonLd";
import { PageHero } from "@/components/PageHero";
import { UtilityPagesNav } from "@/components/UtilityPagesNav";
import { buildPageMetadata, breadcrumbJsonLd } from "@/lib/seo";
import { APP_NAME, SITE_URL, SUPPORT_EMAIL } from "@/lib/site-data";

export const metadata: Metadata = buildPageMetadata({
  title: "Privacy Policy — 100% Local Processing, Zero Telemetry",
  description:
    "All scans, SHA-256 hashes, dHash photo comparisons, and cleanup receipts run 100% locally on your Mac with zero telemetry.",
  path: "/privacy",
});

const PRIVACY_ITEMS = [
  {
    icon: HardDrive,
    title: "1. Zero Path or File Uploads",
    detail:
      "Directory traversal, size accounting, SHA-256/dHash matching, and rules run 100% on your Mac. No file names or folder trees leave your device.",
  },
  {
    icon: EyeOff,
    title: "2. Zero Analytics or Tracking",
    detail:
      "The macOS app bundles zero advertising or behavioral SDKs. The website serves static pages without cross-site tracking cookies.",
  },
  {
    icon: ShieldCheck,
    title: "3. Full Disk Access Usage",
    detail:
      "Used strictly to read local metadata and move confirmed items to Trash. Optional at all times via Limited Mode.",
  },
  {
    icon: FileSpreadsheet,
    title: "4. Local Receipts & Redacted Exports",
    detail:
      "Trash Receipts and CSV/JSON audit logs stay in your user Application Support folder. Diagnostic exports redact personal paths.",
  },
  {
    icon: KeyRound,
    title: "5. Rule Packs & Update Checks",
    detail:
      "Optional signature-verified update checks never send volume IDs, file paths, or personal hardware profiles.",
  },
  {
    icon: Mail,
    title: "6. Privacy Contact",
    detail: `Questions or security disclosures can be sent directly to ${SUPPORT_EMAIL}.`,
    email: true,
  },
] as const;

export default function PrivacyPage() {
  const breadcrumb = breadcrumbJsonLd([
    { name: "Home", path: "/" },
    { name: "Privacy Policy", path: "/privacy" },
  ]);

  return (
    <main className="flex-1">
      <JsonLd data={breadcrumb} />

      <PageHero
        badge={
          <>
            <Lock className="h-3.5 w-3.5" aria-hidden="true" />
            Privacy Policy · December 2026
          </>
        }
        badgeTone="emerald"
        title="Your disk data stays strictly on your Mac."
        description={`${APP_NAME} (${SITE_URL.replace("https://", "")}) performs all analysis locally without accounts or telemetry.`}
        scrollTarget={{ href: "#content", label: "Read Privacy Details" }}
        aside={
          <div className="rounded-2xl border border-border bg-surface p-6">
            <h2 className="text-sm font-semibold uppercase tracking-wider text-foreground">
              At a Glance
            </h2>
            <dl className="mt-4 space-y-2.5 text-sm">
              <div className="flex items-center justify-between border-b border-border pb-2">
                <dt className="text-muted">File paths uploaded</dt>
                <dd className="font-mono text-xs font-semibold text-accent-emerald">None (0 bytes)</dd>
              </div>
              <div className="flex items-center justify-between border-b border-border pb-2">
                <dt className="text-muted">Telemetry &amp; tracking</dt>
                <dd className="font-mono text-xs font-semibold text-accent-emerald">Disabled / Zero</dd>
              </div>
              <div className="flex items-center justify-between">
                <dt className="text-muted">Diagnostic exports</dt>
                <dd className="font-mono text-xs font-medium text-foreground">Manual &amp; path-redacted</dd>
              </div>
            </dl>
          </div>
        }
      />

      <section id="content" className="section-screen py-12 sm:py-16">
        <div className="mx-auto w-full max-w-6xl px-4 sm:px-6">
          <div className="grid gap-5 md:grid-cols-2 lg:grid-cols-3">
            {PRIVACY_ITEMS.map((item) => {
              const Icon = item.icon;
              return (
                <article
                  key={item.title}
                  className="rounded-2xl border border-border bg-surface p-6"
                >
                  <span className="inline-flex h-10 w-10 items-center justify-center rounded-xl border border-border bg-surface-elevated text-accent-emerald">
                    <Icon className="h-5 w-5" aria-hidden="true" />
                  </span>
                  <h2 className="mt-4 text-base font-semibold text-foreground">
                    {item.title}
                  </h2>
                  <p className="mt-1.5 text-sm leading-relaxed text-muted">
                    {item.detail}
                  </p>
                  {"email" in item && item.email && (
                    <a
                      href={`mailto:${SUPPORT_EMAIL}`}
                      className="mt-3 inline-flex font-mono text-xs text-foreground underline decoration-border underline-offset-4 hover:decoration-accent-cyan"
                    >
                      {SUPPORT_EMAIL}
                    </a>
                  )}
                </article>
              );
            })}
          </div>
        </div>
      </section>

      <UtilityPagesNav current="privacy" />
    </main>
  );
}
