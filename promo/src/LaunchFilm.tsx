import type {FC} from 'react';
import {Audio, Sequence, staticFile, useCurrentFrame} from 'remotion';
import {Stage} from './components/Stage';
import {CursorOpacityContext} from './components/Cursor';
import {Scene1Awakening} from './scenes/Scene1Awakening';
import {SceneLayouts} from './scenes/SceneLayouts';
import {Scene2AICenter} from './scenes/Scene2AICenter';
import {Scene3Flow} from './scenes/Scene3Flow';
import {SceneMail} from './scenes/SceneMail';
import {SceneEveryday} from './scenes/SceneEveryday';
import {SceneCreativeTools} from './scenes/SceneCreativeTools';
import {SceneDesktopTools} from './scenes/SceneDesktopTools';
import {SceneSettings} from './scenes/SceneSettings';
import {Scene5Outro} from './scenes/Scene5Outro';
import {CROSSFADE, SCENES} from './timeline';
import {ease, easeOutAt, linear} from './motion';
import {soundtracks} from './soundtrack';
import type {SoundtrackVariant} from './soundtrack';
import {STAGE, white} from './theme';

type Entry = {
  id: string;
  Scene: FC<{duration?: number; globalFrom?: number; music?: SoundtrackVariant}>;
  from: number;
  duration: number;
};

// Keep the outgoing scene opaque until the incoming scene finishes its crossfade.
export const ENTRIES: readonly Entry[] = [
  {id: 'awakening', Scene: Scene1Awakening, ...SCENES.awakening},
  {id: 'layouts', Scene: SceneLayouts, ...SCENES.layouts},
  {id: 'aiCenter', Scene: Scene2AICenter, ...SCENES.aiCenter},
  {id: 'flow', Scene: Scene3Flow, ...SCENES.flow},
  {id: 'mail', Scene: SceneMail, ...SCENES.mail},
  {id: 'everyday', Scene: SceneEveryday, ...SCENES.everyday},
  {id: 'creative', Scene: SceneCreativeTools, ...SCENES.creative},
  {id: 'desktop', Scene: SceneDesktopTools, ...SCENES.desktop},
  {id: 'settings', Scene: SceneSettings, ...SCENES.settings},
  {id: 'outro', Scene: Scene5Outro, ...SCENES.outro},
];

export const SceneLayer: FC<{entry: Entry; lead: number; music: SoundtrackVariant}> = ({entry, lead, music}) => {
  const frame = useCurrentFrame();
  const opacity = lead > 0 ? ease(frame + 1, [0, lead + 1], [0, 1]) : 1;
  // Energetic Apple-style optical light-wipe + motion-blur zoom-punch on incoming scene transitions.
  const activeTransition = lead > 0 && entry.id !== 'outro' && frame <= lead + 10;
  const zoom = activeTransition ? easeOutAt(frame, [0, lead + 10], [1.08, 1]) : 1;
  const motionBlur = activeTransition ? easeOutAt(frame, [0, lead + 6], [5, 0]) : 0;
  const sweepProgress = activeTransition ? linear(frame, [0, lead + 10], [0, 1]) : -1;
  const sweepPeak = sweepProgress > 0 && sweepProgress < 1 ? Math.sin(sweepProgress * Math.PI) : 0;
  const sweepPos = -25 + sweepProgress * 150;
  return (
    <CursorOpacityContext.Provider value={frame < lead ? 0 : 1}>
      <Stage opacity={opacity}>
        <div
          className="absolute inset-0"
          style={
            activeTransition
              ? {
                  transform: `scale(${zoom})`,
                  transformOrigin: '50% 38%',
                  filter: motionBlur > 0.15 ? `blur(${motionBlur}px)` : undefined,
                }
              : undefined
          }
        >
          <entry.Scene duration={lead + entry.duration} globalFrom={entry.from - lead} music={music} />
        </div>
        {sweepPeak > 0.01 ? (
          <>
            {/* Wide soft studio light-wash */}
            <div
              className="pointer-events-none absolute inset-0"
              style={{
                width: STAGE.width,
                height: STAGE.height,
                background: `linear-gradient(106deg, transparent ${sweepPos - 22}%, ${white(sweepPeak * 0.24)} ${sweepPos}%, transparent ${sweepPos + 22}%)`,
              }}
            />
            {/* Crisp Apple glass-refraction specular core */}
            <div
              className="pointer-events-none absolute inset-0"
              style={{
                width: STAGE.width,
                height: STAGE.height,
                background: `linear-gradient(106deg, transparent ${sweepPos - 4}%, ${white(sweepPeak * 0.44)} ${sweepPos}%, transparent ${sweepPos + 4}%)`,
              }}
            />
          </>
        ) : null}
      </Stage>
    </CursorOpacityContext.Provider>
  );
};

export const LaunchFilm: FC<{music?: SoundtrackVariant}> = ({music = 'funk'}) => (
  <>
    {/* Scene compositions remain silent so the soundtrack is never duplicated. */}
    <Audio src={staticFile(soundtracks[music].audio)} />
    {ENTRIES.map((entry, index) => {
      const lead = index > 0 ? CROSSFADE : 0;
      return (
        <Sequence key={entry.id} from={entry.from - lead} durationInFrames={lead + entry.duration} layout="none">
          <SceneLayer entry={entry} lead={lead} music={music} />
        </Sequence>
      );
    })}
  </>
);
