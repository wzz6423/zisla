import type {ReactNode} from 'react';
import {GLASS_BLUR} from './Glass';
import {easeOutAt, linear} from '../motion';
import {alpha, black, clamp01, white} from '../theme';

type CaptionProps = {
  text: string;
  opacity?: number;
  bottom?: number;
  size?: number;
};

export const Caption = ({text, opacity = 1, bottom = 52, size = 20}: CaptionProps) => (
  <div className="absolute inset-x-0 flex justify-center" style={{bottom, opacity}}>
    <div
      className="rounded-full px-[18px] py-[9px] font-medium"
      style={{
        fontSize: size,
        lineHeight: `${size + 6}px`,
        background: black(0.54),
        backdropFilter: GLASS_BLUR,
        WebkitBackdropFilter: GLASS_BLUR,
        border: `1px solid ${white(0.13)}`,
        boxShadow: '0 10px 28px rgba(0,0,0,0.45)',
      }}
    >
      {text}
    </div>
  </div>
);

type HeadlineProps = {
  lines: readonly string[];
  opacity?: number;
  // 距画面顶部的距离
  top?: number;
  size?: number;
  weight?: number;
  align?: 'center' | 'left';
  children?: ReactNode;
};

export const Headline = ({lines, opacity = 1, top, size = 52, weight = 600, align = 'center', children}: HeadlineProps) => (
  <div
    className="absolute inset-x-0 flex flex-col"
    style={{top, opacity, alignItems: align === 'center' ? 'center' : 'flex-start', paddingLeft: align === 'left' ? 96 : 0}}
  >
    {lines.map((line) => (
      <div
        key={line}
        className="font-semibold"
        style={{
          fontSize: size,
          lineHeight: `${Math.round(size * 1.14)}px`,
          fontWeight: weight,
          letterSpacing: '-0.028em',
          background: 'linear-gradient(180deg, #ffffff 0%, rgba(235,240,255,0.82) 100%)',
          WebkitBackgroundClip: 'text',
          WebkitTextFillColor: 'transparent',
          filter: 'drop-shadow(0 4px 26px rgba(0,0,0,0.72))',
        }}
      >
        {line}
      </div>
    ))}
    {children}
  </div>
);

// Apple Keynote-style kinetic chapter slam: punches in on obsidian black with a radial light bloom
// for ~26 frames (~0.43s) and dissolves cleanly into the live scene without blocking any interaction.
export const ChapterBeat = ({
  frame,
  kicker,
  title,
  accent,
  start = 0,
  duration = 28,
}: {
  frame: number;
  kicker: string;
  title: string;
  accent: string;
  start?: number;
  duration?: number;
}) => {
  const local = frame - start;
  if (local < 0 || local >= duration) return null;
  const enter = easeOutAt(local, [0, 8], [0, 1]);
  const exit = linear(local, [duration - 9, duration], [1, 0]);
  const opacity = clamp01(enter * exit);
  const scale = 1.12 - 0.12 * enter + (1 - exit) * 0.08;
  const blur = (1 - enter) * 8 + (1 - exit) * 6;
  return (
    <div
      data-chapter-beat
      className="pointer-events-none absolute inset-0 flex items-center justify-center"
      style={{
        opacity,
        background: `radial-gradient(62% 54% at 50% 48%, ${alpha(accent, 0.28)} 0%, rgba(4,5,9,0.94) 68%, #000 100%)`,
        zIndex: 40,
      }}
    >
      <div
        className="flex flex-col items-center gap-3 text-center"
        style={{
          transform: `scale(${scale})`,
          filter: blur > 0.2 ? `blur(${blur}px)` : undefined,
        }}
      >
        <div
          className="rounded-full px-4 py-1 text-[12px] font-semibold tracking-[0.18em] uppercase"
          style={{
            color: accent,
            background: alpha(accent, 0.14),
            border: `1px solid ${alpha(accent, 0.34)}`,
            boxShadow: `0 0 24px ${alpha(accent, 0.3)}`,
          }}
        >
          {kicker}
        </div>
        <div
          className="font-rounded"
          style={{
            fontSize: 74,
            lineHeight: '80px',
            fontWeight: 700,
            letterSpacing: '-0.04em',
            background: `linear-gradient(180deg, #ffffff 10%, ${alpha(accent, 0.85)} 135%)`,
            WebkitBackgroundClip: 'text',
            WebkitTextFillColor: 'transparent',
            filter: `drop-shadow(0 10px 44px ${alpha(accent, 0.38)})`,
          }}
        >
          {title}
        </div>
      </div>
    </div>
  );
};

// 场景之间的黑场遮罩。场景自身保持不透明，靠这一层做进出场，玻璃材质才不会失效。
export const Blackout = ({opacity}: {opacity: number}) => (
  <div className="pointer-events-none absolute inset-0 bg-black" style={{opacity}} />
);
