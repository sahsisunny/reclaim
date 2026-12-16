"use client";

import { useId, useState } from "react";
import { ChevronDown } from "lucide-react";
import { FAQ_ITEMS, type FaqItem } from "@/lib/site-data";

export function FaqAccordion({ items = FAQ_ITEMS }: { items?: FaqItem[] }) {
  const baseId = useId();
  const [openIndices, setOpenIndices] = useState<number[]>([0]);

  function toggleIndex(idx: number) {
    setOpenIndices((prev) =>
      prev.includes(idx) ? prev.filter((item) => item !== idx) : [...prev, idx]
    );
  }

  return (
    <div className="divide-y divide-border rounded-2xl border border-border bg-surface">
      {items.map((item, idx) => {
        const isOpen = openIndices.includes(idx);
        const triggerId = `${baseId}-faq-trigger-${idx}`;
        const panelId = `${baseId}-faq-panel-${idx}`;

        return (
          <div key={item.question} className="px-5 py-1 sm:px-6">
            <h3>
              <button
                id={triggerId}
                type="button"
                aria-expanded={isOpen}
                aria-controls={panelId}
                onClick={() => toggleIndex(idx)}
                className="flex w-full items-center justify-between gap-4 py-4 text-left text-sm font-semibold text-foreground transition-colors hover:text-accent-cyan focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-accent-cyan sm:text-base"
              >
                <span>{item.question}</span>
                <ChevronDown
                  aria-hidden="true"
                  className={`h-4 w-4 shrink-0 text-muted transition-transform duration-200 motion-reduce:transition-none ${
                    isOpen ? "rotate-180 text-accent-cyan" : "rotate-0"
                  }`}
                />
              </button>
            </h3>
            <div
              id={panelId}
              role="region"
              aria-labelledby={triggerId}
              className={`grid transition-[grid-template-rows,opacity] duration-200 ease-out motion-reduce:transition-none ${
                isOpen ? "grid-rows-[1fr] opacity-100" : "invisible grid-rows-[0fr] opacity-0"
              }`}
            >
              <div className="overflow-hidden">
                <p className="pb-4 pr-8 text-sm leading-relaxed text-muted">
                  {item.answer}
                </p>
              </div>
            </div>
          </div>
        );
      })}
    </div>
  );
}
