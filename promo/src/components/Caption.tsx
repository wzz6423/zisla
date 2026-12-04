import type {ReactNode} from 'react';
import {GLASS_BLUR} from './Glass';
import {ease, expoInAt, expoOutAt, linear} from '../motion';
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
        letterSpacing: '-0.01em',
        background: black(0.56),
        backdropFilter: GLASS_BLUR,
        WebkitBackdropFilter: GLASS_BLUR,
        border: `1px solid ${white(0.18)}`,
        boxShadow: `inset 0 1px 0 ${white(0.2)}, 0 12px 30px rgba(0,0,0,0.46)`,
      }}
    >
      {text}
    </div>
  </div>
);

type HeadlineProps = {
  lines: readonly string[];
  opacity?: number;
  // Distance from the top edge of the stage.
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

type ChapterMeta = {
  number: string;
  stageStyle: 'beams' | 'horizon' | 'aperture';
};

// Stable chapter numbering and rotating studio lighting motifs so adjacent beats never look identical.
export const CHAPTER_CATALOG: Record<string, ChapterMeta> = {
  ADAPTIVE: {number: '01', stageStyle: 'beams'},
  'AI COMMAND': {number: '02', stageStyle: 'horizon'},
  'SEAMLESS FLOW': {number: '03', stageStyle: 'aperture'},
  'DAILY FLOW': {number: '04', stageStyle: 'beams'},
  'LOCAL STUDIO': {number: '05', stageStyle: 'horizon'},
  'MAC CONTROL': {number: '06', stageStyle: 'aperture'},
  TAILORED: {number: '07', stageStyle: 'beams'},
};

// Studio chapter transition:
// Backdrop stays 100% opaque while the title is visible so underlying scene UI never bleeds through.
// Uses per-word staggered BlurFade, exact exponential tracking snap, chapter-specific lighting motifs
// that fit safely inside the 1280×720 frame, and a clean dissolve after the title exits.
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
  const meta = CHAPTER_CATALOG[kicker] ?? {number: '00', stageStyle: 'beams'};
  const words = title.split(' ');

  // Backdrop stays 100% opaque throughout the title lifetime, then dissolves cleanly.
  const backdropOpacity = local < revealStart ? 1 : ease(local, [revealStart, duration], [1, 0]);
  const kickerIn = expoOutAt(local, [1, 11], [0, 1]);
  const titleExit = expoInAt(local, [titleFadeStart, revealStart], [1, 0]);
  const contentOpacity = clamp01(kickerIn * titleExit);
  const progress = clamp01(local / revealStart);
  const tracking = -0.012 - 0.026 * kickerIn;
  const lineWidth = expoOutAt(local, [4, 18], [0, 168]) * titleExit;
  const sweepProgress = linear(local, [10, Math.max(18, titleFadeStart + 2)], [0, 1]);
  const sweepAlpha = sweepProgress > 0 && sweepProgress < 1 ? Math.sin(sweepProgress * Math.PI) * 0.42 * titleExit : 0;
  const sweepPos = -20 + sweepProgress * 140;
  const revealFlash = local >= revealStart - 2 ? Math.sin(clamp01((local - (revealStart - 2)) / 12) * Math.PI) * 0.24 : 0;

  return (
    <div
      data-chapter-beat
      data-chapter-style={meta.stageStyle}
      className="pointer-events-none absolute inset-0 flex items-center justify-center overflow-hidden"
      style={{
        opacity: backdropOpacity,
        backgroundColor: '#05070e',
        backgroundImage: `radial-gradient(66% 54% at 50% 46%, ${alpha(accent, 0.28)} 0%, #090e1b 58%, #04060c 100%)`,
        zIndex: 40,
      }}
    >
      {/* Chapter-specific lighting motif contained inside the 720pt vertical safe zone */}
      {meta.stageStyle === 'beams' ? (
        <>
          <div
            className="absolute"
            style={{
              left: '28%',
              top: -90,
              width: 240,
              height: 540,
              transform: `rotate(${-14 + progress * 3}deg)`,
              background: `linear-gradient(180deg, ${alpha(accent, 0.26 * contentOpacity)} 0%, ${white(0.06 * contentOpacity)} 48%, transparent 100%)`,
              filter: 'blur(34px)',
            }}
          />
          <div
            className="absolute"
            style={{
              right: '26%',
              top: -110,
              width: 220,
              height: 520,
              transform: `rotate(${15 - progress * 3}deg)`,
              background: `linear-gradient(180deg, ${white(0.14 * contentOpacity)} 0%, ${alpha(accent, 0.14 * contentOpacity)} 50%, transparent 100%)`,
              filter: 'blur(36px)',
            }}
          />
        </>
      ) : null}

      {meta.stageStyle === 'horizon' ? (
        <div
          className="absolute"
          style={{
            left: 110,
            right: 110,
            top: '50%',
            height: 2,
            transform: `translateY(-1px) scaleX(${expoOutAt(local, [3, 18], [0.25, 1])})`,
            background: `linear-gradient(90deg, transparent 0%, ${alpha(accent, 0.42 * contentOpacity)} 30%, ${white(0.46 * contentOpacity)} 50%, ${alpha(accent, 0.42 * contentOpacity)} 70%, transparent 100%)`,
            boxShadow: `0 0 32px 2px ${alpha(accent, 0.34 * contentOpacity)}`,
          }}
        />
      ) : null}

      {meta.stageStyle === 'aperture' ? (
        <div
          className="absolute rounded-full"
          style={{
            width: 440,
            height: 440,
            transform: `scale(${0.86 + progress * 0.24})`,
            border: `1px solid ${white(0.16 * contentOpacity)}`,
            boxShadow: `0 0 48px ${alpha(accent, 0.28 * contentOpacity)}, inset 0 0 36px ${white(0.06 * contentOpacity)}`,
            opacity: contentOpacity * 0.85,
          }}
        />
      ) : null}

      {/* Soft optical veil as backdrop dissolves into the scene */}
      {revealFlash > 0.005 ? (
        <div
          className="absolute inset-0"
          style={{
            background: `radial-gradient(76% 56% at 50% 50%, ${white(revealFlash)} 0%, ${alpha(accent, revealFlash * 0.42)} 48%, transparent 78%)`,
          }}
        />
      ) : null}

      <div
        className="relative flex flex-col items-center gap-[18px] text-center"
        style={{
          opacity: titleExit,
          transform: `translateY(${(1 - titleExit) * -10}px) scale(${1 + (1 - titleExit) * 0.04})`,
        }}
      >
        <div
          className="flex items-center gap-[8px] rounded-full px-[14px] py-[5px] text-[11px] font-semibold tracking-[0.22em] uppercase"
          style={{
            color: '#fff',
            background: alpha(accent, 0.2),
            border: `1px solid ${alpha(accent, 0.52)}`,
            boxShadow: `0 0 26px ${alpha(accent, 0.34)}, inset 0 1px 0 ${white(0.28)}`,
            opacity: kickerIn,
            transform: `translateY(${(1 - kickerIn) * 8}px)`,
          }}
        >
          <span className="font-mono tabular" style={{color: white(0.72)}}>{meta.number}</span>
          <span style={{width: 3, height: 3, borderRadius: 9999, background: white(0.5)}} />
          <span>{kicker}</span>
        </div>

        <div
          className="relative flex flex-wrap justify-center gap-x-[18px] font-rounded"
          style={{
            fontSize: 78,
            lineHeight: '86px',
            fontWeight: 700,
            letterSpacing: `${tracking}em`,
            maxWidth: 960,
          }}
        >
          {words.map((word, index) => {
            const wordIn = expoOutAt(local, [3 + index * 3, 14 + index * 3], [0, 1]);
            const wordBlur = (1 - wordIn) * 5;
            // Clip the specular highlight inside glyph strokes via layered background-clip:text gradients.
            const localSweep = sweepPos - index * 22;
            const textGradient = sweepAlpha > 0.004
              ? `linear-gradient(108deg, transparent ${localSweep - 22}%, ${white(sweepAlpha * 1.4)} ${localSweep}%, transparent ${localSweep + 22}%), linear-gradient(180deg, #ffffff 24%, ${alpha(accent, 0.92)} 150%)`
              : `linear-gradient(180deg, #ffffff 24%, ${alpha(accent, 0.92)} 150%)`;
            return (
              <span
                key={`${word}-${index}`}
                style={{
                  display: 'inline-block',
                  opacity: wordIn,
                  transform: `translateY(${(1 - wordIn) * 16}px)`,
                  filter: wordBlur > 0.2 ? `blur(${wordBlur}px)` : `drop-shadow(0 12px 38px ${alpha(accent, 0.4)})`,
                  backgroundImage: textGradient,
                  WebkitBackgroundClip: 'text',
                  WebkitTextFillColor: 'transparent',
                }}
              >
                {word}
              </span>
            );
          })}
        </div>

        <div
          style={{
            width: lineWidth,
            height: 2,
            borderRadius: 9999,
            background: `linear-gradient(90deg, transparent, ${accent}, ${white(0.85)}, ${accent}, transparent)`,
            opacity: contentOpacity * 0.85,
          }}
        />
      </div>
    </div>
  );
};

// Full-screen blackout mask between scenes so scenes keep opacity 1 and preserve backdrop-filter.
export const Blackout = ({opacity}: {opacity: number}) => (
  <div className="pointer-events-none absolute inset-0 bg-black" style={{opacity}} />
);
