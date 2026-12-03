import {useCurrentFrame, useVideoConfig} from 'remotion';
import {Blackout} from '../components/Caption';
import {Cursor} from '../components/Cursor';
import {MenuBar, Notch} from '../components/Desktop';
import {GLASS_BLUR, Waveform, waveLevels} from '../components/Glass';
import {Island, modulePhase} from '../components/Island';
import {AlbumArt, IslandBody, NowPlayingHeader, TABS, lyricAt} from '../components/IslandChrome';
import {Camera} from '../components/Stage';
import {HomeModule} from '../modules/HomeModule';
import {aiTasks, copy, track} from '../content';
import {FilmMotion, ZislaMotion, ease, easeOutAt, expoOutAt, linear, springAt} from '../motion';
import {BAR_HEIGHT, MODULE_HEIGHT, STAGE, black, clamp01, color, islandHeightFor, lerp, white} from '../theme';

const CENTER = STAGE.width / 2;

// Show one full enter, expand, leave and collapse interaction in the opening.
const REVEAL_START = 168;
const COLLAPSE_START = 396;

export const Scene1Awakening = ({duration = 360}: {duration?: number}) => {
  const frame = Math.min(479, useCurrentFrame() * 480 / duration);
  const {fps} = useVideoConfig();

  const enter = springAt(frame, fps, REVEAL_START, ZislaMotion.islandReveal, 42);
  const exit = springAt(frame, fps, COLLAPSE_START, ZislaMotion.islandRecycle, 34);
  const reveal = Math.max(0, enter - exit);

  // Compact artwork and waves appear only after playback starts.
  const playing = frame >= 404;
  const wing = easeOutAt(frame, [410, 438], [0, 74]);
  const levels = waveLevels(frame, 1, 0);

  // Apple-style macro camera push-in on the Dynamic Island as it awakens, then smooth pull-out on collapse.
  const camZoom = 1 + ease(frame, [REVEAL_START - 24, REVEAL_START + 60], [0, 0.11]) - ease(frame, [COLLAPSE_START - 12, COLLAPSE_START + 44], [0, 0.11]);
  const rimGlow = clamp01(Math.min(linear(frame, [REVEAL_START - 18, REVEAL_START + 22], [0, 1]), linear(frame, [COLLAPSE_START + 8, COLLAPSE_START + 40], [1, 0.3])));

  const approach = easeOutAt(frame, [34, 150], [0, 1]);
  const leave = ease(frame, [384, 452], [0, 1]);
  const cursorX = lerp(lerp(548, CENTER, approach), 792, leave);
  const cursorY = lerp(lerp(486, 44, approach), 298, leave);
  const cursorOpacity = Math.min(linear(frame, [20, 44], [0, 1]), linear(frame, [448, 472], [1, 0]));

  const hint = clamp01(Math.min(linear(frame, [58, 80], [0, 1]), linear(frame, [172, 196], [1, 0]))) * (0.82 + 0.18 * Math.sin(frame * 0.14));
  const hintLabel = Math.min(linear(frame, [96, 116], [0, 1]), linear(frame, [160, 180], [1, 0]));

  const wordmark = springAt(frame, fps, 206, FilmMotion.pop, 32);
  const slogan = springAt(frame, fps, 236, FilmMotion.gentle, 34);
  const sloganSecond = springAt(frame, fps, 416, FilmMotion.gentle, 32);
  const wordmarkBlur = (1 - clamp01(wordmark)) * 5;
  const sloganBlur = (1 - clamp01(slogan)) * 4;
  const sloganSecondBlur = (1 - clamp01(sloganSecond)) * 4;
  const wordmarkSheen = linear(frame, [232, 278], [0, 1]);
  const wordmarkSheenAlpha = wordmarkSheen > 0 && wordmarkSheen < 1 ? Math.sin(wordmarkSheen * Math.PI) * 0.34 : 0;

  const moduleIn = clamp01((frame - 176) / 24);
  const downloadProgress = linear(frame, [206, 330], [0.42, 0.72]);

  return (
    <>
      {/* Pure monochrome obsidian Apple-style studio backdrop kept outside Camera so MenuBar never crops on zoom. */}
      <div className="absolute inset-0" style={{background: 'linear-gradient(180deg, #0b0c10 0%, #060709 52%, #000000 100%)'}} />
      <div
        className="pointer-events-none absolute"
        style={{
          left: CENTER - 440,
          top: -110,
          width: 880,
          height: 420,
          opacity: rimGlow * 0.26,
          background: `radial-gradient(ellipse at 50% 24%, ${white(0.55)} 0%, ${white(0.14)} 42%, transparent 72%)`,
        }}
      />
      <MenuBar />

      <Camera scale={camZoom} x={CENTER} y={40}>
        {/* Highlight the 6 pt trigger before entry; the expanded island covers it. */}
        <div className="absolute" style={{left: CENTER - 110, top: BAR_HEIGHT, width: 220, height: 6, opacity: hint}}>
          <div className="absolute inset-0" style={{background: `linear-gradient(to bottom, ${white(0.65)}, ${white(0)})`}} />
          <div
            className="absolute inset-x-0 top-0"
            style={{height: 1.5, background: white(0.95), boxShadow: `0 0 20px ${white(0.85)}`}}
          />
        </div>
        <div className="absolute inset-x-0 flex justify-center" style={{top: 58, opacity: hintLabel}}>
          <div
            className="rounded-full px-[13px] py-[5px] text-[12px] font-medium"
            style={{background: black(0.56), border: `1px solid ${white(0.16)}`, color: white(0.94), backdropFilter: GLASS_BLUR, WebkitBackdropFilter: GLASS_BLUR, boxShadow: '0 8px 24px rgba(0,0,0,0.45)'}}
          >
            {copy.trigger}
          </div>
        </div>

        <Island
          reveal={reveal}
          height={islandHeightFor(MODULE_HEIGHT.home + 72 * clamp01(springAt(frame, fps, 252, ZislaMotion.surfaceResize, 24)))}
          wing={wing}
          left={<AlbumArt size={26} radius={5} />}
          right={<Waveform width={34} height={18} levels={levels} />}
          progress={playing ? {value: clamp01((track.elapsed + frame / fps) / track.duration), tint: color.coverTint} : undefined}
        >
          <IslandBody
            header={<NowPlayingHeader elapsed={track.elapsed + frame / fps} levels={levels} lyric={lyricAt(frame)} />}
            active={TABS.home}
          >
            <div style={modulePhase(moduleIn, 1, true)}>
              <HomeModule
                cards={['media', 'ai']}
                downloadProgress={downloadProgress}
                tasks={aiTasks.slice(0, frame >= 252 ? 3 : 1)}
                aiProgress={0.74}
                extraCardEnter={clamp01(springAt(frame, fps, 252, ZislaMotion.surfaceResize, 24))}
              />
            </div>
          </IslandBody>
        </Island>

        <Notch />
        <Cursor x={cursorX} y={cursorY} opacity={cursorOpacity} />
      </Camera>

      <div className="absolute inset-x-0 flex flex-col items-center" style={{top: 416}}>
        <div
          className="relative font-rounded"
          style={{
            fontSize: 64,
            lineHeight: '68px',
            fontWeight: 700,
            letterSpacing: '-0.04em',
            opacity: clamp01(wordmark),
            transform: `translateY(${(1 - wordmark) * 18}px) scale(${0.92 + 0.08 * clamp01(wordmark)})`,
            backgroundImage: wordmarkSheenAlpha > 0.004
              ? `linear-gradient(108deg, transparent ${-20 + wordmarkSheen * 140 - 22}%, ${white(wordmarkSheenAlpha * 1.6)} ${-20 + wordmarkSheen * 140}%, transparent ${-20 + wordmarkSheen * 140 + 22}%), linear-gradient(180deg, #ffffff 15%, rgba(218,222,230,0.88) 100%)`
              : 'linear-gradient(180deg, #ffffff 15%, rgba(218,222,230,0.88) 100%)',
            WebkitBackgroundClip: 'text',
            WebkitTextFillColor: 'transparent',
            filter: wordmarkBlur > 0.2 ? `blur(${wordmarkBlur}px)` : `drop-shadow(0 8px 34px ${white(0.18)})`,
          }}
        >
          zisla
        </div>
        <div
          className="text-center"
          style={{
            marginTop: 14,
            fontSize: 23,
            lineHeight: '29px',
            fontWeight: 500,
            letterSpacing: '-0.015em',
            color: white(0.84),
            opacity: clamp01(slogan),
            transform: `translateY(${(1 - slogan) * 12}px)`,
            filter: sloganBlur > 0.2 ? `blur(${sloganBlur}px)` : undefined,
          }}
        >
          {copy.slogan}
        </div>
        <div
          className="text-center"
          style={{
            marginTop: 6,
            fontSize: 23,
            lineHeight: '29px',
            fontWeight: 500,
            letterSpacing: '-0.015em',
            color: white(0.66),
            opacity: clamp01(sloganSecond),
            transform: `translateY(${(1 - sloganSecond) * 12}px)`,
            filter: sloganSecondBlur > 0.2 ? `blur(${sloganSecondBlur}px)` : undefined,
          }}
        >
          {copy.sloganSecond}
        </div>
      </div>

      {/* Crisp cold-open veil so motion is visible immediately without a sluggish black fade. */}
      <Blackout opacity={expoOutAt(frame, [0, 14], [1, 0])} />
    </>
  );
};
