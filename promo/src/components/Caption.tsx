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

// Apple Keynote-style optical light-arc chapter transition:
// Backdrop stays 100% solid opaque while the title is visible so underlying scene UI/text NEVER bleeds through.
// Features an expanding glass-refraction light arc, twin anamorphic specular beams, kinetic tracking snap,
// and an optical flash-wipe reveal after the title cleanly clears.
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

  // Backdrop stays 100% opaque during the entire title lifetime, then dissolves cleanly after title is gone.
  const backdropOpacity = local < revealStart ? 1 : ease(local, [revealStart, duration], [1, 0]);
  const titleEnter = easeOutAt(local, [3, 12], [0, 1]);
  const titleExit = linear(local, [titleFadeStart, revealStart], [1, 0]);
  const titleOpacity = clamp01(titleEnter * titleExit);

  const progress = clamp01(local / revealStart);
  const scale = 1.1 - 0.1 * titleEnter + (1 - titleExit) * 0.08;
  const tracking = -0.014 - 0.03 * titleEnter;
  const blur = (1 - titleEnter) * 7 + (1 - titleExit) * 6;
  const flareX = -240 + progress * 1760;
  const arcScale = 0.72 + progress * 0.56;
  const revealFlash = local >= revealStart - 2 ? Math.sin(clamp01((local - (revealStart - 2)) / 12) * Math.PI) * 0.34 : 0;

  return (
    <div
      data-chapter-beat
      className="pointer-events-none absolute inset-0 flex items-center justify-center overflow-hidden"
      style={{
        opacity: backdropOpacity,
        backgroundColor: '#05070e',
        backgroundImage: `radial-gradient(68% 58% at 50% 48%, ${alpha(accent, 0.32)} 0%, #090e1c 56%, #04060c 100%)`,
        zIndex: 40,
      }}
    >
      {/* Expanding Apple glass-refraction light arc */}
      <div
        className="absolute rounded-full"
        style={{
          width: 680,
          height: 680,
          transform: `scale(${arcScale})`,
          border: `1.5px solid ${white(0.22 * titleOpacity)}`,
          boxShadow: `0 0 60px ${alpha(accent, 0.42 * titleOpacity)}, inset 0 0 50px ${white(0.12 * titleOpacity)}`,
          opacity: titleOpacity * 0.8,
        }}
      />
      {/* Twin anamorphic optical light beams gliding across */}
      {titleOpacity > 0.01 ? (
        <>
          <div
            className="absolute"
            style={{
              left: flareX - 280,
              top: '50%',
              width: 560,
              height: 2.5,
              borderRadius: 9999,
              background: `linear-gradient(90deg, transparent, ${white(0.96)}, ${alpha(accent, 0.88)}, transparent)`,
              boxShadow: `0 0 32px 6px ${alpha(accent, 0.6)}, 0 0 64px 12px ${white(0.22)}`,
              opacity: titleOpacity * Math.sin(progress * Math.PI) * 0.92,
            }}
          />
          <div
            className="absolute"
            style={{
              left: 1280 - flareX - 200,
              top: '50%',
              width: 400,
              height: 1.5,
              borderRadius: 9999,
              background: `linear-gradient(90deg, transparent, ${white(0.7)}, transparent)`,
              opacity: titleOpacity * Math.sin(progress * Math.PI) * 0.5,
            }}
          />
        </>
      ) : null}
      {/* Crisp optical sheen flash as backdrop wipes open into the scene */}
      {revealFlash > 0.005 ? (
        <div
          className="absolute inset-0"
          style={{
            background: `radial-gradient(80% 60% at 50% 50%, ${white(revealFlash)} 0%, ${alpha(accent, revealFlash * 0.5)} 45%, transparent 78%)`,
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
          className="rounded-full px-4 py-[5px] text-[12px] font-semibold tracking-[0.22em] uppercase"
          style={{
            color: '#fff',
            background: alpha(accent, 0.24),
            border: `1px solid ${alpha(accent, 0.56)}`,
            boxShadow: `0 0 30px ${alpha(accent, 0.42)}, inset 0 1px 0 ${white(0.3)}`,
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
            letterSpacing: `${tracking}em`,
            background: `linear-gradient(180deg, #ffffff 22%, ${alpha(accent, 0.9)} 145%)`,
            WebkitBackgroundClip: 'text',
            WebkitTextFillColor: 'transparent',
            filter: `drop-shadow(0 12px 44px ${alpha(accent, 0.46)})`,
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
