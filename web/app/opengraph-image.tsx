import { ImageResponse } from "next/og";

export const alt = "Reclaim — See every byte. Clean it safely. Undo anytime.";

export const size = {
  width: 1200,
  height: 630,
};

export const contentType = "image/png";

const TRUST_PILLS = [
  { label: "100% Local Processing", color: "#10B981" },
  { label: "Trash-First Undo", color: "#22D3EE" },
  { label: "APFS Clone Accurate", color: "#F59E0B" },
  { label: "macOS 15+", color: "#818CF8" },
];

export default function OpenGraphImage() {
  return new ImageResponse(
    (
      <div
        style={{
          width: "100%",
          height: "100%",
          display: "flex",
          flexDirection: "column",
          justifyContent: "space-between",
          padding: "60px 68px",
          background: "linear-gradient(135deg, #060B16 0%, #0D1B35 55%, #091326 100%)",
          color: "#F8FAFC",
          fontFamily: "system-ui, -apple-system, sans-serif",
          position: "relative",
        }}
      >
        {/* Top Row: Brand & URL */}
        <div
          style={{
            display: "flex",
            alignItems: "center",
            justifyContent: "space-between",
            width: "100%",
          }}
        >
          <div style={{ display: "flex", alignItems: "center", gap: "20px" }}>
            <svg
              width="76"
              height="76"
              viewBox="0 0 128 128"
              fill="none"
              xmlns="http://www.w3.org/2000/svg"
            >
              <rect
                x="4"
                y="4"
                width="120"
                height="120"
                rx="28"
                fill="#132B54"
                stroke="#3B68B0"
                strokeWidth="2"
              />
              <path
                d="M 55.2 23.9 A 41 41 0 0 1 103.8 54.0"
                stroke="#34CEF3"
                strokeWidth="12.5"
                strokeLinecap="butt"
              />
              <path
                d="M 104.8 59.8 A 41 41 0 0 1 90.0 95.8"
                stroke="#E05F69"
                strokeWidth="12.5"
                strokeLinecap="butt"
              />
              <path
                d="M 85.4 99.0 A 41 41 0 0 1 46.8 101.2"
                stroke="#EB9D2F"
                strokeWidth="12.5"
                strokeLinecap="butt"
              />
              <path
                d="M 41.6 98.4 A 41 41 0 0 1 23.1 66.2"
                stroke="#837AEF"
                strokeWidth="12.5"
                strokeLinecap="butt"
              />
              <path
                d="M 23.2 60.4 A 41 41 0 0 1 49.4 25.7"
                stroke="#2DC78E"
                strokeWidth="12.5"
                strokeLinecap="butt"
              />
              <path
                d="M 41.2 51.4 A 26 26 0 0 1 85.6 49.6"
                stroke="#6EDDF8"
                strokeWidth="10"
                strokeLinecap="butt"
              />
              <path
                d="M 88.2 54.6 A 26 26 0 0 1 89.6 66.8"
                stroke="#9A92F2"
                strokeWidth="10"
                strokeLinecap="butt"
              />
              <path
                d="M 88.4 72.4 A 26 26 0 0 1 58.8 89.5"
                stroke="#E6B64E"
                strokeWidth="10"
                strokeLinecap="butt"
              />
              <path
                d="M 53.0 87.6 A 26 26 0 0 1 39.4 55.6"
                stroke="#4BD1A0"
                strokeWidth="10"
                strokeLinecap="butt"
              />
              <circle
                cx="64"
                cy="64"
                r="16.5"
                fill="#0D1D3B"
                stroke="#6488C4"
                strokeWidth="2"
              />
              <rect x="54.5" y="57.5" width="19" height="3.2" rx="1.6" fill="#F8FAFC" />
              <rect x="57.5" y="62.6" width="13" height="3.2" rx="1.6" fill="#E2E8F0" />
              <rect x="60.5" y="67.7" width="7" height="3.2" rx="1.6" fill="#CBD5E1" />
            </svg>
            <div style={{ display: "flex", flexDirection: "column" }}>
              <span
                style={{
                  fontSize: "34px",
                  fontWeight: 700,
                  letterSpacing: "-0.02em",
                  color: "#FFFFFF",
                }}
              >
                Reclaim
              </span>
              <span style={{ fontSize: "18px", color: "#94A3B8" }}>
                Native macOS Storage Analyzer
              </span>
            </div>
          </div>

          <div
            style={{
              display: "flex",
              alignItems: "center",
              padding: "10px 20px",
              borderRadius: "999px",
              border: "1px solid rgba(148, 163, 184, 0.25)",
              background: "rgba(15, 23, 42, 0.7)",
              color: "#CBD5E1",
              fontSize: "18px",
            }}
          >
            reclaim.sunnysahsi.com
          </div>
        </div>

        {/* Main Headline */}
        <div
          style={{
            display: "flex",
            flexDirection: "column",
            gap: "20px",
            maxWidth: "980px",
          }}
        >
          <div
            style={{
              fontSize: "62px",
              fontWeight: 700,
              lineHeight: 1.08,
              letterSpacing: "-0.03em",
              color: "#FFFFFF",
            }}
          >
            See every byte. Clean it safely. Undo anytime.
          </div>
          <div
            style={{
              fontSize: "26px",
              lineHeight: 1.4,
              color: "#CBD5E1",
            }}
          >
            Synchronized Sunburst, Squarified Treemap, and List views with explainable Smart Review, System Data breakdown, and Trash Receipts.
          </div>
        </div>

        {/* Bottom Trust Pills */}
        <div style={{ display: "flex", alignItems: "center", gap: "14px" }}>
          {TRUST_PILLS.map((pill) => (
            <div
              key={pill.label}
              style={{
                display: "flex",
                alignItems: "center",
                gap: "10px",
                padding: "10px 18px",
                borderRadius: "999px",
                background: "rgba(15, 23, 42, 0.85)",
                border: "1px solid rgba(148, 163, 184, 0.24)",
                fontSize: "18px",
                fontWeight: 600,
                color: "#E2E8F0",
              }}
            >
              <div
                style={{
                  width: "10px",
                  height: "10px",
                  borderRadius: "999px",
                  background: pill.color,
                }}
              />
              <span>{pill.label}</span>
            </div>
          ))}
        </div>
      </div>
    ),
    {
      ...size,
    }
  );
}
