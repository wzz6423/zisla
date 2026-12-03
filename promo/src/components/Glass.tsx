import type {CSSProperties, ReactNode} from 'react';
import type {LucideIcon} from 'lucide-react';
import {alpha, clamp01, color, white} from '../theme';

export const GLASS_BLUR = 'blur(24px) saturate(180%)';

type GlassPanelProps = {
  children?: ReactNode;
  radius?: number;
  tint?: string;
  opacity?: number;
  // 0–1 diagonal Apple glass specular light sweep progress on entrance
  sheen?: number;
  className?: string;
  style?: CSSProperties;
};

// backdrop-filter only samples underlying pixels when no ancestor sets opacity or filter,
// so fades must live on the glass surface itself rather than an outer wrapper.
export const GlassPanel = ({
  children,
  radius = 18,
  tint = 'rgba(28,28,32,0.52)',
  opacity = 1,
  sheen,
  className,
  style,
}: GlassPanelProps) => {
  const sheenPos = sheen !== undefined ? -45 + clamp01(sheen) * 190 : -100;
  const sheenAlpha = sheen !== undefined && sheen > 0 && sheen < 1 ? Math.sin(clamp01(sheen) * Math.PI) * 0.14 : 0;
  return (
    <div
      className={className}
      style={{
        position: 'absolute',
        borderRadius: radius,
        background: tint,
        backdropFilter: GLASS_BLUR,
        WebkitBackdropFilter: GLASS_BLUR,
        border: `1px solid ${color.strokeCard}`,
        boxShadow: `inset 0 1px 0 ${white(0.14)}, inset 0 0 28px ${white(0.04)}, 0 28px 74px rgba(0,0,0,0.56)`,
        overflow: 'hidden',
        opacity,
        ...style,
      }}
    >
      {children}
      {sheenAlpha > 0.002 ? (
        <div
          className="pointer-events-none absolute inset-0"
          style={{
            background: `linear-gradient(112deg, transparent ${sheenPos - 18}%, ${white(sheenAlpha)} ${sheenPos}%, transparent ${sheenPos + 18}%)`,
          }}
        />
      ) : null}
    </div>
  );
};

// Frame-driven border beam tracing a rounded panel perimeter (no CSS keyframes).
export const BorderBeam = ({
  id,
  progress,
  radius = 14,
  colorFrom = color.blue,
  colorTo = color.purple,
  beamLength = 0.24,
  opacity = 1,
}: {
  id: string;
  progress: number;
  radius?: number;
  colorFrom?: string;
  colorTo?: string;
  beamLength?: number;
  opacity?: number;
}) => {
  if (opacity <= 0.005) return null;
  const normalized = ((progress % 1) + 1) % 1;
  const gap = Math.max(0.05, 1 - beamLength);
  return (
    <svg
      data-border-beam={id}
      className="pointer-events-none absolute inset-0 h-full w-full"
      style={{opacity}}
    >
      <defs>
        <linearGradient id={id} x1="0%" y1="0%" x2="100%" y2="100%">
          <stop offset="0%" stopColor={colorFrom} />
          <stop offset="50%" stopColor="#ffffff" />
          <stop offset="100%" stopColor={colorTo} />
        </linearGradient>
      </defs>
      <rect
        x="0.75"
        y="0.75"
        width="calc(100% - 1.5px)"
        height="calc(100% - 1.5px)"
        rx={radius}
        ry={radius}
        fill="none"
        stroke={`url(#${id})`}
        strokeWidth="1.5"
        strokeLinecap="round"
        pathLength={1}
        strokeDasharray={`${beamLength} ${gap}`}
        strokeDashoffset={1 - normalized}
      />
    </svg>
  );
};

export const Hairline = ({vertical = false, style}: {vertical?: boolean; style?: CSSProperties}) => (
  <div
    className="shrink-0 self-stretch"
    style={{background: white(0.08), ...(vertical ? {width: 1} : {height: 1}), ...style}}
  />
);

type IconButtonProps = {
  icon: LucideIcon;
  compact?: boolean;
  active?: boolean;
  activeColor?: string;
  filled?: boolean;
};

export const IconButton = ({
  icon: Icon,
  compact = false,
  active = false,
  activeColor = color.blue,
  filled = false,
}: IconButtonProps) => {
  const size = compact ? 24 : 28;
  return (
    <div
      className="flex shrink-0 items-center justify-center rounded-full"
      style={{
        width: size,
        height: size,
        background: active ? alpha(activeColor, 0.16) : color.fillControl,
        color: active ? activeColor : color.label,
      }}
    >
      <Icon size={compact ? 11 : 13} strokeWidth={2.5} fill={filled ? 'currentColor' : 'none'} />
    </div>
  );
};

type TextButtonProps = {
  icon: LucideIcon;
  label: string;
  // 0–1 highlight cue indicating the interactive target in the film.
  highlight?: number;
};

export const TextButton = ({icon: Icon, label, highlight = 0}: TextButtonProps) => (
  <div
    className="flex shrink-0 items-center gap-1 rounded-[6px] px-[5px] py-[3px] text-[10px] font-medium"
    style={{
      color: highlight > 0.01 ? color.label : color.secondary,
      background: white(0.14 * highlight),
    }}
  >
    <Icon size={11} strokeWidth={2.2} />
    <span>{label}</span>
  </div>
);

// Seven spectrum bar levels matching the native Core Audio tap aesthetic via deterministic sine sums.
export const waveLevels = (frame: number, energy = 1, seed = 0): number[] =>
  Array.from({length: 7}, (_, index) => {
    const phase = seed * 1.7 + index * 1.31;
    const value =
      0.5 +
      0.28 * Math.sin(frame * 0.21 + phase) +
      0.2 * Math.sin(frame * 0.093 + phase * 2.3) +
      0.12 * Math.sin(frame * 0.37 + phase * 0.7);
    return clamp01(value * energy);
  });

type WaveformProps = {width: number; height: number; levels: readonly number[]; tint?: string};

export const Waveform = ({width, height, levels, tint = color.coverTint}: WaveformProps) => {
  const spacing = Math.min(2.4, width * 0.055);
  const barWidth = Math.max(2, (width - spacing * 6) / 7);
  return (
    <div className="flex shrink-0 items-center" style={{width, height, gap: spacing}}>
      {levels.map((level, index) => (
        <div
          key={index}
          style={{
            width: barWidth,
            height: Math.max(3, height * (0.16 + level * 0.84)),
            borderRadius: barWidth / 2,
            background: alpha(tint, 0.94),
          }}
        />
      ))}
    </div>
  );
};

type ProgressTrackProps = {value: number; tint: string; width: number | string; height?: number};

export const ProgressTrack = ({value, tint, width, height = 4}: ProgressTrackProps) => (
  <div className="shrink-0 overflow-hidden" style={{width, height, borderRadius: height / 2, background: white(0.14)}}>
    <div style={{width: `${clamp01(value) * 100}%`, height: '100%', borderRadius: height / 2, background: tint}} />
  </div>
);
