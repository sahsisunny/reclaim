import type { ReactNode } from "react";
import { ArrowDown } from "lucide-react";

type BadgeTone = "cyan" | "emerald" | "indigo" | "neutral";

const TONE_CLASSES: Record<BadgeTone, string> = {
  cyan: "border-cyan-500/30 bg-cyan-500/10 text-cyan-700 dark:text-cyan-300",
  emerald: "border-emerald-500/30 bg-emerald-500/10 text-emerald-700 dark:text-emerald-300",
  indigo: "border-indigo-500/30 bg-indigo-500/10 text-indigo-700 dark:text-indigo-300",
  neutral: "border-border bg-surface-elevated text-muted",
};

interface PageHeroProps {
  badge: ReactNode;
  badgeTone?: BadgeTone;
  title: string;
  description: string;
  actions?: ReactNode;
  aside?: ReactNode;
  centered?: boolean;
  bottomContent?: ReactNode;
  scrollTarget?: {
    href: string;
    label: string;
  };
  children?: ReactNode;
}

export function PageHero({
  badge,
  badgeTone = "cyan",
  title,
  description,
  actions,
  aside,
  centered = false,
  bottomContent,
  scrollTarget,
  children,
}: PageHeroProps) {
  return (
    <section className="section-screen relative overflow-x-clip border-b border-border bg-gradient-to-b from-surface/85 via-background to-background py-12 sm:py-16 lg:py-20">
      {/* Layered subtle backdrop glow matching the full-screen canvas */}
      <div
        aria-hidden="true"
        className="pointer-events-none absolute inset-x-0 top-0 -z-10 h-full bg-[radial-gradient(ellipse_75%_55%_at_50%_0%,rgba(14,165,233,0.16),transparent_68%)] dark:bg-[radial-gradient(ellipse_75%_55%_at_50%_0%,rgba(56,189,248,0.14),transparent_68%)]"
      />
      <div
        aria-hidden="true"
        className="pointer-events-none absolute inset-x-0 bottom-0 -z-10 h-48 bg-[radial-gradient(ellipse_60%_80%_at_50%_100%,rgba(16,185,129,0.08),transparent_70%)] dark:bg-[radial-gradient(ellipse_60%_80%_at_50%_100%,rgba(16,185,129,0.07),transparent_70%)]"
      />

      <div className="mx-auto flex w-full max-w-6xl flex-1 flex-col justify-between gap-10 px-4 sm:px-6">
        <div className="my-auto w-full">
          {centered ? (
            <div className="mx-auto max-w-4xl text-center">
              <span
                className={`inline-flex items-center gap-2 rounded-full border px-3.5 py-1 font-mono text-xs font-medium ${TONE_CLASSES[badgeTone]}`}
              >
                {badge}
              </span>
              <h1 className="hero-title-fluid mt-5 text-balance font-bold tracking-tight text-foreground">
                {title}
              </h1>
              <p className="mx-auto mt-5 max-w-2xl text-pretty text-base leading-relaxed text-muted sm:text-lg lg:text-xl">
                {description}
              </p>
              {actions && (
                <div className="mt-8 flex flex-wrap items-center justify-center gap-3.5">
                  {actions}
                </div>
              )}
              {children}
            </div>
          ) : aside ? (
            <div className="grid items-center gap-8 lg:grid-cols-12 lg:gap-12">
              <div className="lg:col-span-7">
                <span
                  className={`inline-flex items-center gap-2 rounded-full border px-3.5 py-1 font-mono text-xs font-medium ${TONE_CLASSES[badgeTone]}`}
                >
                  {badge}
                </span>
                <h1 className="hero-title-fluid mt-5 text-balance font-bold tracking-tight text-foreground">
                  {title}
                </h1>
                <p className="mt-4 max-w-2xl text-pretty text-base leading-relaxed text-muted sm:text-lg">
                  {description}
                </p>
                {actions && (
                  <div className="mt-7 flex flex-wrap items-center gap-3">
                    {actions}
                  </div>
                )}
                {children}
              </div>
              <div className="lg:col-span-5">{aside}</div>
            </div>
          ) : (
            <div className="max-w-3xl">
              <span
                className={`inline-flex items-center gap-2 rounded-full border px-3.5 py-1 font-mono text-xs font-medium ${TONE_CLASSES[badgeTone]}`}
              >
                {badge}
              </span>
              <h1 className="hero-title-fluid mt-5 text-balance font-bold tracking-tight text-foreground">
                {title}
              </h1>
              <p className="mt-4 max-w-2xl text-pretty text-base leading-relaxed text-muted sm:text-lg">
                {description}
              </p>
              {actions && (
                <div className="mt-7 flex flex-wrap items-center gap-3">
                  {actions}
                </div>
              )}
              {children}
            </div>
          )}

          {bottomContent && <div className="mt-10 sm:mt-12">{bottomContent}</div>}
        </div>

        {scrollTarget && (
          <div className="flex justify-center pt-2">
            <a
              href={scrollTarget.href}
              className="group inline-flex items-center gap-2 rounded-full border border-border bg-surface/90 px-4 py-2 text-xs font-medium text-muted backdrop-blur-sm transition-colors hover:border-foreground/25 hover:text-foreground"
            >
              <span>{scrollTarget.label}</span>
              <ArrowDown
                className="h-3.5 w-3.5 text-accent-cyan transition-transform duration-200 group-hover:translate-y-0.5 motion-reduce:transform-none"
                aria-hidden="true"
              />
            </a>
          </div>
        )}
      </div>
    </section>
  );
}
