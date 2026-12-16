import Link from "next/link";
import { Lock, ShieldCheck, Undo2 } from "lucide-react";
import {
  APP_NAME,
  APP_TAGLINE,
  APP_VERSION,
  DEVELOPER_INFO,
  GITHUB_REPO_URL,
  RELEASES_URL,
  SITE_URL,
  SUPPORT_EMAIL,
} from "@/lib/site-data";
import { ReclaimLogo } from "./ReclaimLogo";

export function Footer() {
  const year = new Date().getFullYear();

  return (
    <footer className="border-t border-border bg-surface/70">
      <div className="mx-auto max-w-6xl px-4 py-12 sm:px-6 lg:py-14">
        <div className="grid gap-10 md:grid-cols-2 lg:grid-cols-4">
          {/* Brand & Privacy Promise */}
          <div className="lg:col-span-1">
            <Link href="/" className="inline-flex items-center gap-2.5">
              <ReclaimLogo size={30} />
              <span className="text-base font-semibold tracking-tight text-foreground">
                {APP_NAME}
              </span>
            </Link>
            <p className="mt-3 text-sm leading-relaxed text-muted">
              {APP_TAGLINE}
            </p>
            <div className="mt-4 inline-flex items-center gap-2 rounded-full border border-emerald-500/25 bg-emerald-500/10 px-3 py-1 text-xs font-medium text-emerald-700 dark:text-emerald-300">
              <Lock className="h-3.5 w-3.5" aria-hidden="true" />
              Local-only · Zero telemetry
            </div>
          </div>

          {/* Product */}
          <div>
            <h2 className="text-xs font-semibold uppercase tracking-wider text-foreground">
              Product
            </h2>
            <ul className="mt-4 space-y-2.5 text-sm text-muted">
              <li>
                <Link href="/" className="transition-colors hover:text-foreground">
                  Overview &amp; Workbench
                </Link>
              </li>
              <li>
                <Link href="/features" className="transition-colors hover:text-foreground">
                  Features &amp; Engine
                </Link>
              </li>
              <li>
                <Link href="/developers" className="transition-colors hover:text-foreground">
                  Developers &amp; Creators
                </Link>
              </li>
              <li>
                <Link href="/download" className="transition-colors hover:text-foreground">
                  Download &amp; Setup
                </Link>
              </li>
            </ul>
          </div>

          {/* Trust & Legal */}
          <div>
            <h2 className="text-xs font-semibold uppercase tracking-wider text-foreground">
              Trust &amp; Legal
            </h2>
            <ul className="mt-4 space-y-2.5 text-sm text-muted">
              <li>
                <Link href="/about" className="transition-colors hover:text-foreground">
                  About Reclaim
                </Link>
              </li>
              <li>
                <Link href="/safety" className="transition-colors hover:text-foreground">
                  What We Touch &amp; Never Touch
                </Link>
              </li>
              <li>
                <Link href="/privacy" className="transition-colors hover:text-foreground">
                  Privacy Policy
                </Link>
              </li>
              <li>
                <Link href="/terms" className="transition-colors hover:text-foreground">
                  Terms of Use
                </Link>
              </li>
            </ul>
          </div>

          {/* System & Contact */}
          <div>
            <h2 className="text-xs font-semibold uppercase tracking-wider text-foreground">
              macOS Compatibility
            </h2>
            <ul className="mt-4 space-y-2.5 text-sm text-muted">
              <li className="flex items-center gap-2">
                <ShieldCheck className="h-4 w-4 text-accent-cyan" aria-hidden="true" />
                <span>macOS 15+ · 26+ Apple Intelligence</span>
              </li>
              <li className="flex items-center gap-2">
                <Undo2 className="h-4 w-4 text-accent-emerald" aria-hidden="true" />
                <span>Trash-first Undo Receipts</span>
              </li>
              <li className="flex items-center gap-3 text-xs">
                <a
                  href={RELEASES_URL}
                  target="_blank"
                  rel="noopener noreferrer"
                  className="font-medium text-foreground underline decoration-border underline-offset-4 hover:decoration-accent-cyan"
                >
                  GitHub Releases
                </a>
                <a
                  href={GITHUB_REPO_URL}
                  target="_blank"
                  rel="noopener noreferrer"
                  className="text-muted underline decoration-border underline-offset-4 hover:text-foreground"
                >
                  Source Code
                </a>
              </li>
              <li>
                <a
                  href={`mailto:${SUPPORT_EMAIL}`}
                  className="font-mono text-xs text-foreground underline decoration-border underline-offset-4 hover:decoration-accent-cyan"
                >
                  {SUPPORT_EMAIL}
                </a>
              </li>
              <li>
                Built by{" "}
                <a
                  href={DEVELOPER_INFO.website}
                  target="_blank"
                  rel="noopener noreferrer"
                  className="font-medium text-foreground underline decoration-border underline-offset-4 hover:decoration-accent-cyan"
                >
                  {DEVELOPER_INFO.name}
                </a>
              </li>
              <li className="flex items-center gap-3 text-xs">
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
              </li>
              <li className="font-mono text-xs text-muted">
                {SITE_URL.replace("https://", "")} · v{APP_VERSION}
              </li>
            </ul>
          </div>
        </div>

        <div className="mt-10 flex flex-col items-start justify-between gap-4 border-t border-border pt-6 text-xs text-muted sm:flex-row sm:items-center">
          <p>
            &copy; {year} {DEVELOPER_INFO.name} ({APP_NAME} for macOS). All scanning and cleanup happen on your Mac.
          </p>
          <p className="font-mono">
            Signed rules · APFS-aware · No subscriptions required
          </p>
        </div>
      </div>
    </footer>
  );
}
