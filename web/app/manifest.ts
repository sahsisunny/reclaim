import type { MetadataRoute } from "next";
import { APP_NAME, APP_TAGLINE } from "@/lib/site-data";

export default function manifest(): MetadataRoute.Manifest {
  return {
    name: `${APP_NAME} — macOS Storage Analyzer & Safe Cleanup`,
    short_name: APP_NAME,
    description: APP_TAGLINE,
    start_url: "/",
    display: "standalone",
    background_color: "#060b16",
    theme_color: "#0d1d3b",
    icons: [
      {
        src: "/icon.png",
        sizes: "128x128",
        type: "image/png",
      },
      {
        src: "/apple-icon.png",
        sizes: "180x180",
        type: "image/png",
      },
    ],
  };
}
