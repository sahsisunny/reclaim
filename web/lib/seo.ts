import type { Metadata } from "next";
import {
  APP_NAME,
  APP_TAGLINE,
  APP_VERSION,
  DEVELOPER_INFO,
  FAQ_ITEMS,
  MACOS_26_DMG_URL,
  SITE_URL,
} from "./site-data";

export function buildPageMetadata({
  title,
  description,
  path = "/",
  keywords = [],
}: {
  title: string;
  description: string;
  path?: string;
  keywords?: string[];
}): Metadata {
  const canonicalUrl = `${SITE_URL}${path === "/" ? "" : path}`;
  const defaultKeywords = [
    "macOS storage analyzer",
    "Mac disk space cleaner",
    "Reclaim Mac app",
    "Sunburst disk analyzer",
    "Treemap disk visualizer",
    "macOS System Data explainer",
    "Xcode DerivedData cleaner",
    "node_modules cleaner Mac",
    "APFS disk usage analyzer",
    "safe Mac cleanup undo",
  ];

  return {
    title,
    description,
    keywords: [...defaultKeywords, ...keywords],
    alternates: {
      canonical: canonicalUrl,
    },
    openGraph: {
      type: "website",
      url: canonicalUrl,
      siteName: APP_NAME,
      title,
      description,
      locale: "en_US",
      images: [
        {
          url: `${SITE_URL}/opengraph-image`,
          width: 1200,
          height: 630,
          alt: `${APP_NAME} — macOS Storage Analyzer & Safe Cleanup`,
        },
      ],
    },
    twitter: {
      card: "summary_large_image",
      title,
      description,
      images: [`${SITE_URL}/opengraph-image`],
    },
  };
}

export function softwareApplicationJsonLd() {
  return {
    "@context": "https://schema.org",
    "@type": "SoftwareApplication",
    name: APP_NAME,
    applicationCategory: "UtilitiesApplication",
    operatingSystem: "macOS 15.0+ (macOS 26+ Apple Intelligence)",
    softwareVersion: APP_VERSION,
    url: SITE_URL,
    downloadUrl: MACOS_26_DMG_URL,
    description: APP_TAGLINE,
    author: {
      "@type": "Person",
      name: DEVELOPER_INFO.name,
      jobTitle: DEVELOPER_INFO.role,
      url: DEVELOPER_INFO.website,
      email: DEVELOPER_INFO.email,
      sameAs: [DEVELOPER_INFO.github, DEVELOPER_INFO.linkedin, DEVELOPER_INFO.twitter],
    },
    offers: {
      "@type": "Offer",
      price: "0",
      priceCurrency: "USD",
    },
    featureList: [
      "Parallel getattrlistbulk macOS storage scanner with CPU and RAM resource controls",
      "Synchronized Sunburst, Squarified Treemap, and Virtualized Outline List with % of parent color bars",
      "Explainable Smart Review with Safe, Review, and Advanced risk ratings",
      "Dry-Run Collector and Trash-First Undo restoration receipts",
      "Plain-language macOS System Data explainer and APFS firmlink/clone accuracy",
      "Developer cleanup for Xcode DerivedData, iOS Simulators, node_modules, Homebrew, and Docker",
      "3-stage SHA-256 duplicate finder and perceptual dHash similar-photo detection",
      "FSEvents incremental rescan, Menu Bar monitor, and WidgetKit timeline source target",
    ],
  };
}

export function faqJsonLd() {
  return {
    "@context": "https://schema.org",
    "@type": "FAQPage",
    mainEntity: FAQ_ITEMS.map((item) => ({
      "@type": "Question",
      name: item.question,
      acceptedAnswer: {
        "@type": "Answer",
        text: item.answer,
      },
    })),
  };
}

export function breadcrumbJsonLd(items: Array<{ name: string; path: string }>) {
  return {
    "@context": "https://schema.org",
    "@type": "BreadcrumbList",
    itemListElement: items.map((item, idx) => ({
      "@type": "ListItem",
      position: idx + 1,
      name: item.name,
      item: `${SITE_URL}${item.path === "/" ? "" : item.path}`,
    })),
  };
}
