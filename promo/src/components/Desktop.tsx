import type {FC} from 'react';
import {BatteryFull, Search, SlidersHorizontal, Wifi} from 'lucide-react';
import {BAR_HEIGHT, NOTCH_WIDTH, STAGE, black, white} from '../theme';

export type WallpaperMood = 'default' | 'hero' | 'ai' | 'flow' | 'everyday' | 'creative' | 'desktop' | 'settings';

const MOOD_PALETTES: Record<WallpaperMood, readonly [string, string, string, string]> = {
  default: ['rgba(46,84,158,0.62)', 'rgba(124,58,150,0.50)', 'rgba(24,74,108,0.50)', 'rgba(214,112,72,0.20)'],
  hero: ['rgba(42,102,218,0.68)', 'rgba(148,70,210,0.54)', 'rgba(24,116,158,0.52)', 'rgba(255,138,92,0.28)'],
  ai: ['rgba(242,122,87,0.56)', 'rgba(48,209,88,0.38)', 'rgba(32,78,136,0.50)', 'rgba(255,180,100,0.24)'],
  flow: ['rgba(255,126,78,0.58)', 'rgba(154,68,186,0.52)', 'rgba(34,92,164,0.48)', 'rgba(255,204,112,0.24)'],
  everyday: ['rgba(36,128,196,0.58)', 'rgba(96,76,204,0.50)', 'rgba(24,148,144,0.42)', 'rgba(100,210,255,0.24)'],
  creative: ['rgba(164,62,214,0.60)', 'rgba(42,124,228,0.52)', 'rgba(218,74,132,0.42)', 'rgba(100,210,255,0.26)'],
  desktop: ['rgba(34,158,112,0.52)', 'rgba(38,108,198,0.54)', 'rgba(186,124,42,0.34)', 'rgba(100,210,255,0.22)'],
  settings: ['rgba(38,104,228,0.60)', 'rgba(98,84,214,0.50)', 'rgba(44,132,172,0.44)', 'rgba(168,196,255,0.22)'],
};

export const Wallpaper: FC<{dim?: number; mood?: WallpaperMood; frame?: number}> = ({dim = 0, mood = 'default', frame = 0}) => {
  const [c1, c2, c3, c4] = MOOD_PALETTES[mood];
  const driftX = Math.sin(frame * 0.015) * 4;
  const driftY = Math.cos(frame * 0.012) * 3;
  return (
    <div className="absolute inset-0" style={{backgroundColor: '#040509'}}>
      <div
        className="absolute inset-0"
        style={{
          background: [
            `radial-gradient(72% 58% at ${18 + driftX}% ${106 + driftY}%, ${c1} 0%, transparent 70%)`,
            `radial-gradient(62% 52% at ${86 - driftX}% ${102 - driftY}%, ${c2} 0%, transparent 68%)`,
            `radial-gradient(50% 42% at ${52 + driftX * 0.5}% ${30 + driftY * 0.5}%, ${c3} 0%, transparent 72%)`,
            `radial-gradient(34% 28% at ${72 - driftX * 0.5}% ${20 + driftY * 0.5}%, ${c4} 0%, transparent 74%)`,
          ].join(', '),
        }}
      />
      <div
        className="absolute inset-0"
        style={{background: 'radial-gradient(115% 88% at 50% 38%, rgba(0,0,0,0) 34%, rgba(0,0,0,0.68) 100%)'}}
      />
      <div className="absolute inset-0" style={{backgroundColor: black(dim)}} />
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
      backgroundColor: black(0.16),
      backdropFilter: 'blur(24px) saturate(160%)',
      color: white(0.92),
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
