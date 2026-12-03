import type {FC} from 'react';
import {BatteryFull, Search, SlidersHorizontal, Wifi} from 'lucide-react';
import {BAR_HEIGHT, NOTCH_WIDTH, STAGE, black, white} from '../theme';

export type WallpaperMood = 'default' | 'hero' | 'ai' | 'flow' | 'everyday' | 'creative' | 'desktop' | 'settings';

type MoodPalette = {
  base: string;
  keyLight: string;
  fillLight: string;
};

// Deterministic micro-grain texture encoded as a static SVG data URI to break up
// 8-bit H.264 dark-gradient banding without extra SVG nodes or frame flicker.
const FILM_GRAIN_TEXTURE = `url("data:image/svg+xml,${encodeURIComponent(
  "<svg xmlns='http://www.w3.org/2000/svg' width='140' height='140'><filter id='g'><feTurbulence type='fractalNoise' baseFrequency='0.82' numOctaves='2' seed='7' stitchTiles='stitch'/></filter><rect width='140' height='140' filter='url(#g)' opacity='0.55'/></svg>",
)}")`;

// Clean, restrained Apple studio gradients — calm and cohesive behind UI so it never looks busy or distracting,
// while keeping enough luminous depth for the pure-black Dynamic Island to stand out crisply.
const MOOD_PALETTES: Record<WallpaperMood, MoodPalette> = {
  default: {
    base: 'linear-gradient(160deg, #0b1224 0%, #0d111e 55%, #080b14 100%)',
    keyLight: 'rgba(64,132,238,0.24)',
    fillLight: 'rgba(118,96,214,0.14)',
  },
  hero: {
    base: 'linear-gradient(150deg, #0d1834 0%, #12132a 52%, #0a0c16 100%)',
    keyLight: 'rgba(62,152,255,0.34)',
    fillLight: 'rgba(156,92,232,0.20)',
  },
  ai: {
    base: 'linear-gradient(160deg, #10131e 0%, #0c101b 55%, #080a12 100%)',
    keyLight: 'rgba(228,122,92,0.18)',
    fillLight: 'rgba(54,136,212,0.14)',
  },
  flow: {
    base: 'linear-gradient(158deg, #121322 0%, #0e1120 55%, #090b15 100%)',
    keyLight: 'rgba(224,130,96,0.20)',
    fillLight: 'rgba(104,112,216,0.15)',
  },
  everyday: {
    base: 'linear-gradient(160deg, #0b1524 0%, #0d1220 55%, #080b14 100%)',
    keyLight: 'rgba(66,164,228,0.20)',
    fillLight: 'rgba(92,108,204,0.13)',
  },
  creative: {
    base: 'linear-gradient(160deg, #121022 0%, #0d101e 55%, #080a14 100%)',
    keyLight: 'rgba(156,96,226,0.20)',
    fillLight: 'rgba(64,138,224,0.14)',
  },
  desktop: {
    base: 'linear-gradient(160deg, #0b161e 0%, #0c121e 55%, #080b13 100%)',
    keyLight: 'rgba(56,172,142,0.18)',
    fillLight: 'rgba(64,126,212,0.14)',
  },
  settings: {
    base: 'linear-gradient(160deg, #0c1426 0%, #0d1220 55%, #080b14 100%)',
    keyLight: 'rgba(72,134,236,0.22)',
    fillLight: 'rgba(116,104,210,0.14)',
  },
};

export const Wallpaper: FC<{dim?: number; mood?: WallpaperMood; frame?: number}> = ({dim = 0, mood = 'default', frame = 0}) => {
  const palette = MOOD_PALETTES[mood];
  const driftX = Math.sin(frame * 0.012) * 3;
  const driftY = Math.cos(frame * 0.01) * 2;
  const effectiveDim = Math.min(0.28, dim * 0.55);
  return (
    <div className="absolute inset-0 overflow-hidden" style={{background: palette.base}}>
      <div
        className="absolute inset-0"
        style={{
          background: [
            `radial-gradient(64% 52% at ${50 + driftX}% ${18 + driftY}%, ${palette.keyLight} 0%, transparent 72%)`,
            `radial-gradient(56% 48% at ${76 - driftX}% ${86 - driftY}%, ${palette.fillLight} 0%, transparent 72%)`,
            `linear-gradient(118deg, transparent 24%, ${palette.keyLight} 46%, transparent 66%)`,
          ].join(', '),
        }}
      />
      <div
        className="absolute inset-0"
        style={{background: 'radial-gradient(125% 95% at 50% 42%, rgba(0,0,0,0) 48%, rgba(4,6,12,0.46) 100%)'}}
      />
      <div className="absolute inset-0" style={{backgroundImage: FILM_GRAIN_TEXTURE, opacity: 0.045, mixBlendMode: 'overlay'}} />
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
    data-menubar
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

// Physical display notch: always pure black above the island with concave shoulder fillets.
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
