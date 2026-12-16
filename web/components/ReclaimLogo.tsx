import { useId } from "react";

interface ReclaimLogoProps {
  size?: number;
  className?: string;
}

export function ReclaimLogo({ size = 32, className = "" }: ReclaimLogoProps) {
  const uid = useId().replace(/:/g, "");
  const bgGradId = `reclaim-bg-${uid}`;
  const centerGradId = `reclaim-center-${uid}`;

  return (
    <svg
      width={size}
      height={size}
      viewBox="0 0 128 128"
      fill="none"
      xmlns="http://www.w3.org/2000/svg"
      className={className}
      aria-hidden="true"
    >
      <defs>
        <linearGradient id={bgGradId} x1="64" y1="4" x2="64" y2="124" gradientUnits="userSpaceOnUse">
          <stop offset="0%" stopColor="#1B4B91" />
          <stop offset="55%" stopColor="#122B59" />
          <stop offset="100%" stopColor="#0A1730" />
        </linearGradient>
        <linearGradient id={centerGradId} x1="64" y1="44" x2="64" y2="84" gradientUnits="userSpaceOnUse">
          <stop offset="0%" stopColor="#172F5E" />
          <stop offset="100%" stopColor="#0B1933" />
        </linearGradient>
      </defs>

      {/* macOS Squircle */}
      <rect
        x="4"
        y="4"
        width="120"
        height="120"
        rx="28"
        fill={`url(#${bgGradId})`}
        stroke="rgba(255,255,255,0.16)"
        strokeWidth="1.5"
      />

      {/* Subtle Ring Guide */}
      <circle cx="64" cy="64" r="41" stroke="rgba(255,255,255,0.08)" strokeWidth="1.5" />

      {/* Outer Sunburst Arcs (r=41, strokeWidth=13) */}
      {/* Top-Right Cyan */}
      <path
        d="M 55.2 23.9 A 41 41 0 0 1 103.8 54.0"
        stroke="#34CEF3"
        strokeWidth="12.5"
        strokeLinecap="butt"
      />
      {/* Bottom-Right Coral/Rose */}
      <path
        d="M 104.8 59.8 A 41 41 0 0 1 90.0 95.8"
        stroke="#E05F69"
        strokeWidth="12.5"
        strokeLinecap="butt"
      />
      {/* Bottom Amber */}
      <path
        d="M 85.4 99.0 A 41 41 0 0 1 46.8 101.2"
        stroke="#EB9D2F"
        strokeWidth="12.5"
        strokeLinecap="butt"
      />
      {/* Bottom-Left Indigo */}
      <path
        d="M 41.6 98.4 A 41 41 0 0 1 23.1 66.2"
        stroke="#837AEF"
        strokeWidth="12.5"
        strokeLinecap="butt"
      />
      {/* Top-Left Emerald */}
      <path
        d="M 23.2 60.4 A 41 41 0 0 1 49.4 25.7"
        stroke="#2DC78E"
        strokeWidth="12.5"
        strokeLinecap="butt"
      />

      {/* Inner Sunburst Arcs (r=26, strokeWidth=10) */}
      {/* Top Light Cyan */}
      <path
        d="M 41.2 51.4 A 26 26 0 0 1 85.6 49.6"
        stroke="#6EDDF8"
        strokeWidth="10"
        strokeLinecap="butt"
      />
      {/* Right Small Lavender */}
      <path
        d="M 88.2 54.6 A 26 26 0 0 1 89.6 66.8"
        stroke="#9A92F2"
        strokeWidth="10"
        strokeLinecap="butt"
      />
      {/* Bottom-Right Gold */}
      <path
        d="M 88.4 72.4 A 26 26 0 0 1 58.8 89.5"
        stroke="#E6B64E"
        strokeWidth="10"
        strokeLinecap="butt"
      />
      {/* Left Mint */}
      <path
        d="M 53.0 87.6 A 26 26 0 0 1 39.4 55.6"
        stroke="#4BD1A0"
        strokeWidth="10"
        strokeLinecap="butt"
      />

      {/* Center Core Circle */}
      <circle
        cx="64"
        cy="64"
        r="16.5"
        fill={`url(#${centerGradId})`}
        stroke="rgba(186,210,255,0.36)"
        strokeWidth="1.5"
      />

      {/* Funnel / Filter Bars */}
      <rect x="54.5" y="57.5" width="19" height="3.2" rx="1.6" fill="#F8FAFC" />
      <rect x="57.5" y="62.6" width="13" height="3.2" rx="1.6" fill="#E2E8F0" />
      <rect x="60.5" y="67.7" width="7" height="3.2" rx="1.6" fill="#CBD5E1" />
    </svg>
  );
}
