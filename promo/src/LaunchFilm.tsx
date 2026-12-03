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
import type {SceneId} from './timeline';
import {SFX_EVENTS, SFX_FILES, bgmVolumeAt} from './audioEvents';
import {ease} from './motion';
import {soundtracks} from './soundtrack';
import type {SoundtrackVariant} from './soundtrack';
import {sceneTransitionAt} from './transitions';
import {STAGE, alpha, white} from './theme';

type Entry = {
  id: SceneId;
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
  const transition = sceneTransitionAt(entry.id, frame, lead);
  const transform = transition.active
    ? `translateX(${transition.translateX}px) scale(${transition.scale})`
    : undefined;

  return (
    <CursorOpacityContext.Provider value={frame < lead ? 0 : 1}>
      <Stage opacity={opacity}>
        <div
          data-scene-transition={transition.active ? transition.grammar : 'none'}
          className="absolute inset-0"
          style={
            transition.active
              ? {
                  transform,
                  transformOrigin: '50% 42%',
                  filter: transition.blur > 0.15 ? `blur(${transition.blur}px)` : undefined,
                }
              : undefined
          }
        >
          <entry.Scene duration={lead + entry.duration} globalFrom={entry.from - lead} music={music} />
        </div>
        {transition.washOpacity > 0.008 ? (
          <>
            {/* Theme-tinted soft light-leak wash across the cut */}
            <div
              className="pointer-events-none absolute inset-0"
              style={{
                width: STAGE.width,
                height: STAGE.height,
                background: `linear-gradient(${transition.washAngle}deg, transparent ${transition.washPos - 26}%, ${alpha(transition.accent, transition.washOpacity * 0.72)} ${transition.washPos}%, transparent ${transition.washPos + 26}%)`,
              }}
            />
            {/* Crisp specular highlight core */}
            <div
              className="pointer-events-none absolute inset-0"
              style={{
                width: STAGE.width,
                height: STAGE.height,
                background: `linear-gradient(${transition.washAngle}deg, transparent ${transition.washPos - 5}%, ${white(transition.washOpacity * 1.1)} ${transition.washPos}%, transparent ${transition.washPos + 5}%)`,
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
    {/* Scene compositions remain silent so the soundtrack and SFX are never duplicated. */}
    <Audio src={staticFile(soundtracks[music].audio)} volume={(frame) => bgmVolumeAt(frame)} />
    {SFX_EVENTS.map((event) => (
      <Sequence key={event.id} from={event.frame} durationInFrames={60} layout="none">
        <Audio src={staticFile(SFX_FILES[event.sfx])} volume={event.volume} />
      </Sequence>
    ))}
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
