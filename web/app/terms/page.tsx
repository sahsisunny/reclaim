import type { Metadata } from "next";
import {
  CheckCircle2,
  Eye,
  FileCheck2,
  FileText,
  KeyRound,
  Mail,
  Scale,
} from "lucide-react";
import { JsonLd } from "@/components/JsonLd";
import { PageHero } from "@/components/PageHero";
import { UtilityPagesNav } from "@/components/UtilityPagesNav";
import { buildPageMetadata, breadcrumbJsonLd } from "@/lib/seo";
import { APP_NAME, DEVELOPER_INFO, SITE_URL, SUPPORT_EMAIL } from "@/lib/site-data";

export const metadata: Metadata = buildPageMetadata({
  title: "Terms of Use — Permitted Use & User Review Responsibility",
  description:
    "Terms of Use for Reclaim for macOS covering free local use, pre-deletion review responsibility, and warranty disclaimers.",
  path: "/terms",
});

const TERMS_ITEMS = [
  {
    icon: CheckCircle2,
    title: "1. Free & Permitted Use",
    detail:
      "Free to build and run on Macs you own or administer—personal or commercial—with every feature unlocked and no key required.",
  },
  {
    icon: Eye,
    title: "2. Review Before Deletion",
    detail:
      "Always inspect staged Collector items (especially Review and Advanced tiers) before confirming cleanup.",
  },
  {
    icon: FileCheck2,
    title: "3. Trash & Backups",
    detail:
      "Reclaim defaults to macOS Trash with restore receipts, but you remain responsible for maintaining verified Time Machine backups.",
  },
  {
    icon: KeyRound,
    title: "4. Binary & Rule Integrity",
    detail:
      "Do not redistribute tampered binaries or unsigned spoofed rule packs under the Reclaim name.",
  },
  {
    icon: Scale,
    title: "5. Warranty Disclaimer",
    detail:
      "Provided \"as is\" without warranties to the fullest extent permitted by law; authors are not liable for user-confirmed deletions.",
  },
  {
    icon: Mail,
    title: "6. Support & Inquiries",
    detail: `Published by ${DEVELOPER_INFO.name}. Reach out anytime via email for support or legal inquiries.`,
    email: true,
  },
] as const;

export default function TermsPage() {
  const breadcrumb = breadcrumbJsonLd([
    { name: "Home", path: "/" },
    { name: "Terms of Use", path: "/terms" },
  ]);

  return (
    <main className="flex-1">
      <JsonLd data={breadcrumb} />

      <PageHero
        badge={
          <>
            <FileText className="h-3.5 w-3.5" aria-hidden="true" />
            Terms of Use · December 2026
          </>
        }
        badgeTone="neutral"
        title="Clear terms for local macOS utility use."
        description={`Applies to ${APP_NAME} for macOS and ${SITE_URL.replace("https://", "")}.`}
        scrollTarget={{ href: "#content", label: "Read Terms Summary" }}
        aside={
          <div className="rounded-2xl border border-border bg-surface p-6">
            <h2 className="text-sm font-semibold uppercase tracking-wider text-foreground">
              Summary
            </h2>
            <dl className="mt-4 space-y-2.5 text-sm">
              <div className="flex items-center justify-between border-b border-border pb-2">
                <dt className="text-muted">Cost &amp; Account</dt>
                <dd className="font-mono text-xs font-semibold text-foreground">Free · No account</dd>
              </div>
              <div className="flex items-center justify-between border-b border-border pb-2">
                <dt className="text-muted">Default Delete Mode</dt>
                <dd className="font-mono text-xs font-semibold text-accent-emerald">macOS Trash + Undo</dd>
              </div>
              <div className="flex items-center justify-between">
                <dt className="text-muted">Maintainer</dt>
                <dd className="font-mono text-xs font-medium text-foreground">{DEVELOPER_INFO.name}</dd>
              </div>
            </dl>
          </div>
        }
      />

      <section id="content" className="section-screen py-12 sm:py-16">
        <div className="mx-auto w-full max-w-6xl px-4 sm:px-6">
          <div className="grid gap-5 md:grid-cols-2 lg:grid-cols-3">
            {TERMS_ITEMS.map((item) => {
              const Icon = item.icon;
              return (
                <article
                  key={item.title}
                  className="rounded-2xl border border-border bg-surface p-6"
                >
                  <span className="inline-flex h-10 w-10 items-center justify-center rounded-xl border border-border bg-surface-elevated text-accent-cyan">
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

      <UtilityPagesNav current="terms" />
    </main>
  );
}
