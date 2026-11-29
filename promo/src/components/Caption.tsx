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
        background: black(0.52),
        backdropFilter: GLASS_BLUR,
        WebkitBackdropFilter: GLASS_BLUR,
        border: `1px solid ${white(0.16)}`,
        boxShadow: '0 10px 28px rgba(0,0,0,0.42)',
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
          background: 'linear-gradient(180deg, #ffffff 0%, rgba(235,244,255,0.88) 100%)',
          WebkitBackgroundClip: 'text',
          WebkitTextFillColor: 'transparent',
          filter: 'drop-shadow(0 4px 24px rgba(0,0,0,0.62))',
        }}
      >
        {line}
      </div>
    ))}
    {children}
  </div>
);

// Apple Keynote-style optical light-wave chapter slam:
// 100% opaque luminous studio backdrop during hold (no bleed-through), sweeping prismatic light flare,
// comfortably readable ~0.85s pacing, and a crisp zoom-through optical light-wipe exit.
export const ChapterBeat = ({
  frame,
  kicker,
  title,
  accent,
  start = 0,
  duration = 52,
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
  const enter = easeOutAt(local, [0, 10], [0, 1]);
  const exit = linear(local, [duration - 11, duration], [1, 0]);
  const opacity = clamp01(enter * exit);
  const progress = clamp01(local / duration);
  const scale = 1.1 - 0.1 * enter + (1 - exit) * 0.14;
  const blur = (1 - enter) * 8 + (1 - exit) * 8;
  const flareX = -260 + progress * 1800;
  const ringScale = 0.85 + progress * 0.35;
  return (
    <div
      data-chapter-beat
      className="pointer-events-none absolute inset-0 flex items-center justify-center overflow-hidden"
      style={{
        opacity,
        background: `radial-gradient(76% 68% at 50% 48%, ${alpha(accent, 0.42)} 0%, #0d1226 52%, #070a14 100%)`,
        zIndex: 40,
      }}
    >
      {/* Sweeping luminous Apple silk wave */}
      <div
        className="absolute"
        style={{
          left: -180,
          top: '30%',
          width: 1640,
          height: 280,
          transform: `rotate(-8deg) scale(${ringScale})`,
          background: `linear-gradient(90deg, transparent 0%, ${alpha(accent, 0.36)} 32%, ${white(0.28)} 50%, ${alpha(accent, 0.36)} 68%, transparent 100%)`,
          filter: 'blur(38px)',
          opacity: 0.78,
        }}
      />
      {/* Crisp anamorphic horizontal light flare gliding across the title */}
      <div
        className="absolute"
        style={{
          left: flareX - 240,
          top: '48%',
          width: 480,
          height: 3,
          borderRadius: 9999,
          background: `linear-gradient(90deg, transparent, ${white(0.92)}, ${alpha(accent, 0.9)}, transparent)`,
          boxShadow: `0 0 28px 6px ${alpha(accent, 0.65)}, 0 0 60px 14px ${alpha(accent, 0.32)}`,
          opacity: Math.sin(progress * Math.PI) * 0.9,
        }}
      />
      <div
        className="relative flex flex-col items-center gap-4 text-center"
        style={{
          transform: `scale(${scale})`,
          filter: blur > 0.2 ? `blur(${blur}px)` : undefined,
        }}
      >
        <div
          className="rounded-full px-4 py-[5px] text-[12px] font-semibold tracking-[0.2em] uppercase"
          style={{
            color: '#fff',
            background: alpha(accent, 0.26),
            border: `1px solid ${alpha(accent, 0.58)}`,
            boxShadow: `0 0 32px ${alpha(accent, 0.48)}, inset 0 1px 0 ${white(0.32)}`,
          }}
        >
          {kicker}
        </div>
        <div
          className="font-rounded"
          style={{
            fontSize: 78,
            lineHeight: '84px',
            fontWeight: 700,
            letterSpacing: '-0.04em',
            background: `linear-gradient(180deg, #ffffff 18%, ${alpha(accent, 0.92)} 140%)`,
            WebkitBackgroundClip: 'text',
            WebkitTextFillColor: 'transparent',
            filter: `drop-shadow(0 12px 48px ${alpha(accent, 0.52)})`,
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
