import type {ReactNode} from 'react';
import {GLASS_BLUR} from './Glass';
import {ease, easeOutAt, linear} from '../motion';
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

// Apple Keynote-style chapter transition card:
// Backdrop stays 100% opaque while the title is visible so underlying scene UI/text NEVER bleeds through.
// Title fades out completely BEFORE the solid backdrop dissolves to reveal the live scene.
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

  const revealStart = Math.max(18, duration - 12);
  const titleFadeStart = Math.max(12, revealStart - 6);

  // Backdrop is 100% opaque during the entire title lifetime, then dissolves cleanly after title is gone.
  const backdropOpacity = local < revealStart ? 1 : ease(local, [revealStart, duration], [1, 0]);
  const titleEnter = easeOutAt(local, [3, 11], [0, 1]);
  const titleExit = linear(local, [titleFadeStart, revealStart], [1, 0]);
  const titleOpacity = clamp01(titleEnter * titleExit);

  const progress = clamp01(local / revealStart);
  const scale = 1.08 - 0.08 * titleEnter + (1 - titleExit) * 0.06;
  const blur = (1 - titleEnter) * 6 + (1 - titleExit) * 5;
  const flareX = -220 + progress * 1720;

  return (
    <div
      data-chapter-beat
      className="pointer-events-none absolute inset-0 flex items-center justify-center overflow-hidden"
      style={{
        opacity: backdropOpacity,
        backgroundColor: '#060810',
        backgroundImage: `radial-gradient(62% 54% at 50% 48%, ${alpha(accent, 0.26)} 0%, #090d1a 56%, #05070e 100%)`,
        zIndex: 40,
      }}
    >
      {/* Subtle horizontal anamorphic light flare gliding across while title holds */}
      {titleOpacity > 0.01 ? (
        <div
          className="absolute"
          style={{
            left: flareX - 240,
            top: '50%',
            width: 480,
            height: 2,
            borderRadius: 9999,
            background: `linear-gradient(90deg, transparent, ${white(0.88)}, ${alpha(accent, 0.82)}, transparent)`,
            boxShadow: `0 0 24px 4px ${alpha(accent, 0.52)}`,
            opacity: titleOpacity * Math.sin(progress * Math.PI) * 0.85,
          }}
        />
      ) : null}
      <div
        className="relative flex flex-col items-center gap-4 text-center"
        style={{
          opacity: titleOpacity,
          transform: `scale(${scale})`,
          filter: blur > 0.2 ? `blur(${blur}px)` : undefined,
        }}
      >
        <div
          className="rounded-full px-4 py-[5px] text-[12px] font-semibold tracking-[0.2em] uppercase"
          style={{
            color: '#fff',
            background: alpha(accent, 0.22),
            border: `1px solid ${alpha(accent, 0.5)}`,
            boxShadow: `0 0 26px ${alpha(accent, 0.36)}, inset 0 1px 0 ${white(0.26)}`,
          }}
        >
          {kicker}
        </div>
        <div
          className="font-rounded"
          style={{
            fontSize: 76,
            lineHeight: '82px',
            fontWeight: 700,
            letterSpacing: '-0.04em',
            background: `linear-gradient(180deg, #ffffff 22%, ${alpha(accent, 0.88)} 145%)`,
            WebkitBackgroundClip: 'text',
            WebkitTextFillColor: 'transparent',
            filter: `drop-shadow(0 10px 40px ${alpha(accent, 0.42)})`,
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
