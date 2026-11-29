import type {FC} from 'react';
import {BatteryFull, Search, SlidersHorizontal, Wifi} from 'lucide-react';
import {BAR_HEIGHT, NOTCH_WIDTH, STAGE, black, white} from '../theme';

export type WallpaperMood = 'default' | 'hero' | 'ai' | 'flow' | 'everyday' | 'creative' | 'desktop' | 'settings';

type MoodPalette = {
  base: string;
  ribbon1: string;
  ribbon2: string;
  bloom1: string;
  bloom2: string;
  bloom3: string;
};

// Vibrant Apple macOS Sequoia / M4 Pro studio silk-wave palettes — luminous color depth so the pure-black Dynamic Island pops.
const MOOD_PALETTES: Record<WallpaperMood, MoodPalette> = {
  default: {
    base: 'linear-gradient(145deg, #0d1b3e 0%, #141236 48%, #0a1428 100%)',
    ribbon1: 'rgba(56,162,255,0.52)',
    ribbon2: 'rgba(176,92,255,0.44)',
    bloom1: 'rgba(64,196,255,0.42)',
    bloom2: 'rgba(255,134,92,0.30)',
    bloom3: 'rgba(116,96,255,0.38)',
  },
  hero: {
    base: 'linear-gradient(140deg, #0c1f4a 0%, #1d1548 46%, #13112a 100%)',
    ribbon1: 'rgba(54,178,255,0.62)',
    ribbon2: 'rgba(255,122,162,0.46)',
    bloom1: 'rgba(84,214,255,0.48)',
    bloom2: 'rgba(255,152,96,0.38)',
    bloom3: 'rgba(148,88,255,0.44)',
  },
  ai: {
    base: 'linear-gradient(140deg, #241422 0%, #131b36 52%, #0c1e26 100%)',
    ribbon1: 'rgba(255,126,86,0.56)',
    ribbon2: 'rgba(56,220,136,0.44)',
    bloom1: 'rgba(255,168,92,0.46)',
    bloom2: 'rgba(72,216,255,0.36)',
    bloom3: 'rgba(196,94,255,0.34)',
  },
  flow: {
    base: 'linear-gradient(142deg, #28142e 0%, #181a44 50%, #101d38 100%)',
    ribbon1: 'rgba(255,132,88,0.60)',
    ribbon2: 'rgba(182,84,244,0.50)',
    bloom1: 'rgba(255,186,104,0.44)',
    bloom2: 'rgba(82,172,255,0.42)',
    bloom3: 'rgba(255,96,154,0.36)',
  },
  everyday: {
    base: 'linear-gradient(142deg, #0b243e 0%, #141c46 50%, #0d2236 100%)',
    ribbon1: 'rgba(64,210,255,0.58)',
    ribbon2: 'rgba(120,104,255,0.48)',
    bloom1: 'rgba(56,232,196,0.42)',
    bloom2: 'rgba(92,164,255,0.44)',
    bloom3: 'rgba(192,126,255,0.34)',
  },
  creative: {
    base: 'linear-gradient(140deg, #22103c 0%, #1a1444 48%, #0e1e3e 100%)',
    ribbon1: 'rgba(206,86,255,0.58)',
    ribbon2: 'rgba(64,174,255,0.52)',
    bloom1: 'rgba(255,92,168,0.44)',
    bloom2: 'rgba(92,226,255,0.42)',
    bloom3: 'rgba(156,112,255,0.40)',
  },
  desktop: {
    base: 'linear-gradient(142deg, #0a252e 0%, #101f42 50%, #141a34 100%)',
    ribbon1: 'rgba(52,222,158,0.52)',
    ribbon2: 'rgba(64,158,255,0.52)',
    bloom1: 'rgba(104,226,255,0.42)',
    bloom2: 'rgba(255,178,76,0.32)',
    bloom3: 'rgba(84,132,255,0.38)',
  },
  settings: {
    base: 'linear-gradient(142deg, #0d1e48 0%, #181a4a 48%, #101a38 100%)',
    ribbon1: 'rgba(72,156,255,0.58)',
    ribbon2: 'rgba(146,112,255,0.50)',
    bloom1: 'rgba(116,214,255,0.44)',
    bloom2: 'rgba(218,136,255,0.34)',
    bloom3: 'rgba(64,126,255,0.42)',
  },
};

export const Wallpaper: FC<{dim?: number; mood?: WallpaperMood; frame?: number}> = ({dim = 0, mood = 'default', frame = 0}) => {
  const palette = MOOD_PALETTES[mood];
  const driftX = Math.sin(frame * 0.018) * 5;
  const driftY = Math.cos(frame * 0.014) * 4;
  const waveShift = Math.sin(frame * 0.012) * 32;
  // Soften dim so scenes keep Apple's luminous studio richness instead of turning pitch black.
  const effectiveDim = Math.min(0.24, dim * 0.45);
  return (
    <div className="absolute inset-0 overflow-hidden" style={{background: palette.base}}>
      {/* Flowing luminous silk ribbons inspired by macOS Sequoia / M4 Pro studio wallpapers */}
      <div
        className="absolute"
        style={{
          left: -160 + waveShift,
          top: -120,
          width: STAGE.width + 320,
          height: 520,
          transform: 'rotate(-11deg)',
          background: `radial-gradient(64% 48% at ${32 + driftX}% ${54 + driftY}%, ${palette.ribbon1} 0%, transparent 72%)`,
          filter: 'blur(26px)',
        }}
      />
      <div
        className="absolute"
        style={{
          left: -140 - waveShift,
          top: 220,
          width: STAGE.width + 280,
          height: 520,
          transform: 'rotate(9deg)',
          background: `radial-gradient(62% 52% at ${72 - driftX}% ${48 - driftY}%, ${palette.ribbon2} 0%, transparent 72%)`,
          filter: 'blur(30px)',
        }}
      />
      <div
        className="absolute inset-0"
        style={{
          background: [
            `radial-gradient(62% 50% at ${16 + driftX}% ${92 + driftY}%, ${palette.bloom1} 0%, transparent 68%)`,
            `radial-gradient(54% 46% at ${84 - driftX}% ${18 - driftY}%, ${palette.bloom2} 0%, transparent 66%)`,
            `radial-gradient(48% 40% at ${52 + driftX * 0.6}% ${34 + driftY * 0.5}%, ${palette.bloom3} 0%, transparent 70%)`,
          ].join(', '),
        }}
      />
      {/* Subtle studio vignette to keep edges refined without crushing the vibrant center */}
      <div
        className="absolute inset-0"
        style={{background: 'radial-gradient(125% 95% at 50% 42%, rgba(0,0,0,0) 46%, rgba(4,6,14,0.48) 100%)'}}
      />
      <div className="absolute inset-0" style={{backgroundColor: black(effectiveDim)}} />
    </div>
  );
};

const DEFAULT_MENUS = ['File', 'Edit', 'View', 'Go', 'Window', 'Help'];

export const MenuBar: FC<{appName?: string; menus?: readonly string[]; opacity?: number}> = ({
  appName = 'Finder',
  menus = DEFAULT_MENUS,
  opacity = 1,
}) => (
  <div
    className="absolute left-0 top-0 flex items-center justify-between px-5 text-[13px]"
    style={{
      width: STAGE.width,
      height: BAR_HEIGHT,
      opacity,
      backgroundColor: black(0.22),
      backdropFilter: 'blur(24px) saturate(160%)',
      color: white(0.95),
    }}
  >
    <div className="flex items-center gap-[18px]">
      <span className="font-bold">{appName}</span>
      {menus.map((menu) => (
        <span key={menu} className="font-medium">
          {menu}
        </span>
      ))}
    </div>
    <div className="flex items-center gap-[14px] font-medium">
      <BatteryFull size={19} strokeWidth={1.7} />
      <Wifi size={15} strokeWidth={2} />
      <Search size={14} strokeWidth={2.2} />
      <SlidersHorizontal size={14} strokeWidth={2.2} />
      <span className="tabular">Wed Nov 11&nbsp;&nbsp;9:41 AM</span>
    </div>
  </div>
);

// 屏幕上的物理刘海：始终是黑色，盖在岛体之上，带细腻的顶边凹弧过渡
export const Notch: FC<{opacity?: number}> = ({opacity = 1}) => {
  const left = (STAGE.width - NOTCH_WIDTH) / 2;
  const shoulder = 8;
  return (
    <>
      <svg width={shoulder} height={shoulder} viewBox={`0 0 ${shoulder} ${shoulder}`} style={{position: 'absolute', top: 0, left: left - shoulder + 0.5, opacity, pointerEvents: 'none'}}>
        <path d={`M0 0 H${shoulder} V${shoulder} A${shoulder} ${shoulder} 0 0 0 0 0 Z`} fill="#000" />
      </svg>
      <svg width={shoulder} height={shoulder} viewBox={`0 0 ${shoulder} ${shoulder}`} style={{position: 'absolute', top: 0, left: left + NOTCH_WIDTH - 0.5, opacity, pointerEvents: 'none'}}>
        <path d={`M0 0 H${shoulder} A${shoulder} ${shoulder} 0 0 0 0 ${shoulder} Z`} fill="#000" />
      </svg>
      <div
        className="absolute top-0 bg-black"
        style={{
          left,
          width: NOTCH_WIDTH,
          height: BAR_HEIGHT - 2,
          borderRadius: '0 0 11px 11px',
          opacity,
        }}
      />
    </>
  );
};
