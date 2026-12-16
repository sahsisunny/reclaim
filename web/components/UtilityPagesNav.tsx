import Link from "next/link";
import { ArrowRight, FileText, Info, Lock, ShieldCheck } from "lucide-react";

export type UtilityPageKey = "about" | "safety" | "privacy" | "terms";

const UTILITY_LINKS: Array<{
  key: UtilityPageKey;
  href: string;
  label: string;
  summary: string;
  icon: typeof Info;
}> = [
  {
    key: "about",
    href: "/about",
    label: "About",
    summary: "Principles, Swift 6 modules, author",
    icon: Info,
  },
  {
    key: "safety",
    href: "/safety",
    label: "Safety & Trust",
    summary: "Hard-blocked paths & Trash Undo",
    icon: ShieldCheck,
  },
  {
    key: "privacy",
    href: "/privacy",
    label: "Privacy Policy",
    summary: "100% local scan, zero telemetry",
    icon: Lock,
  },
  {
    key: "terms",
    href: "/terms",
    label: "Terms of Use",
    summary: "Free local use & user review",
    icon: FileText,
  },
];

export function UtilityPagesNav({ current }: { current: UtilityPageKey }) {
  return (
    <section
      aria-label="Utility pages"
      className="border-t border-border bg-surface/40 py-10"
    >
      <div className="mx-auto max-w-6xl px-4 sm:px-6">
        <div className="mb-4 flex items-center justify-between">
          <h2 className="text-xs font-semibold uppercase tracking-wider text-muted">
            Trust, Legal &amp; Info
          </h2>
        </div>

        <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
          {UTILITY_LINKS.map((item) => {
            const Icon = item.icon;
            const isCurrent = item.key === current;
            return (
              <Link
                key={item.key}
                href={item.href}
                aria-current={isCurrent ? "page" : undefined}
                className={`group flex items-center justify-between gap-3 rounded-2xl border p-4 transition-colors ${
                  isCurrent
                    ? "border-accent-cyan/40 bg-accent-cyan/10"
                    : "border-border bg-surface hover:border-foreground/25 hover:bg-surface-elevated/60"
                }`}
              >
                <div className="flex items-center gap-3 min-w-0">
                  <span className="inline-flex h-8 w-8 shrink-0 items-center justify-center rounded-xl border border-border bg-surface-elevated text-accent-cyan">
                    <Icon className="h-4 w-4" aria-hidden="true" />
                  </span>
                  <div className="min-w-0">
                    <div className="text-sm font-semibold text-foreground">
                      {item.label}
                    </div>
                    <div className="truncate text-xs text-muted">
                      {item.summary}
                    </div>
                  </div>
                </div>
                {!isCurrent && (
                  <ArrowRight
                    className="h-4 w-4 shrink-0 text-muted transition-transform group-hover:translate-x-0.5 group-hover:text-foreground"
                    aria-hidden="true"
                  />
                )}
              </Link>
            );
          })}
        </div>
      </div>
    </section>
  );
}
