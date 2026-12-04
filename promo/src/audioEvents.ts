import {CROSSFADE, SCENES, TOTAL_FRAMES} from './timeline';
import type {SceneId} from './timeline';
import {AI_ACTIONS, AI_DURATION} from './scenes/Scene2AICenter';
import {MAIL_DURATION, MAIL_TIMING} from './scenes/SceneMail';
import {LAYOUTS_DURATION, LAYOUT_ACTIONS} from './scenes/layoutsState';

export type SfxId = 'whoosh-soft' | 'island-open' | 'click-crisp' | 'shutter-soft' | 'chime-resolve';

export type SfxEvent = {
  id: string;
  sfx: SfxId;
  frame: number;
  volume: number;
};

export const SFX_FILES: Record<SfxId, string> = {
  'whoosh-soft': 'audio/sfx/whoosh-soft.wav',
  'island-open': 'audio/sfx/island-open.wav',
  'click-crisp': 'audio/sfx/click-crisp.wav',
  'shutter-soft': 'audio/sfx/shutter-soft.wav',
  'chime-resolve': 'audio/sfx/chime-resolve.wav',
};

// Map a scene's nominal local frame to its global film frame under CROSSFADE scaling.
const sceneFrameToGlobal = (scene: SceneId, localFrame: number, nominalDuration: number): number => {
  const entry = SCENES[scene];
  const lead = entry.from === 0 ? 0 : CROSSFADE;
  const actualDuration = entry.duration + lead;
  const scaled = Math.round((localFrame * actualDuration) / nominalDuration);
  return Math.max(0, Math.min(TOTAL_FRAMES - 1, entry.from - lead + scaled));
};

// Chapter-beat windows where BGM gently dips so transitions and titles breathe.
export const CHAPTER_DUCK_WINDOWS: readonly (readonly [start: number, end: number])[] = [
  [SCENES.layouts.from - CROSSFADE, SCENES.layouts.from + 34],
  [SCENES.aiCenter.from - CROSSFADE, SCENES.aiCenter.from + 40],
  [SCENES.flow.from - CROSSFADE, SCENES.flow.from + 42],
  [SCENES.everyday.from - CROSSFADE, SCENES.everyday.from + 34],
  [SCENES.creative.from - CROSSFADE, SCENES.creative.from + 40],
  [SCENES.desktop.from - CROSSFADE, SCENES.desktop.from + 36],
  [SCENES.settings.from - CROSSFADE, SCENES.settings.from + 26],
];

// Declarative audio event map derived directly from scene timeline constants.
export const SFX_EVENTS: readonly SfxEvent[] = [
  // Opening Dynamic Island awakening
  {id: 'awakening-island-open', sfx: 'island-open', frame: Math.round((168 * SCENES.awakening.duration) / 480), volume: 0.28},
  // Layouts chapter transition + edge dock confirm
  {id: 'layouts-transition', sfx: 'whoosh-soft', frame: SCENES.layouts.from - 8, volume: 0.22},
  {id: 'layouts-dock-confirm', sfx: 'chime-resolve', frame: sceneFrameToGlobal('layouts', LAYOUT_ACTIONS.confirmed, LAYOUTS_DURATION), volume: 0.2},
  // AI Command chapter transition + island expand + Excel export saved
  {id: 'ai-transition', sfx: 'whoosh-soft', frame: SCENES.aiCenter.from - 8, volume: 0.22},
  {id: 'ai-island-open', sfx: 'island-open', frame: sceneFrameToGlobal('aiCenter', AI_ACTIONS.expand, AI_DURATION), volume: 0.26},
  {id: 'ai-export-saved', sfx: 'chime-resolve', frame: sceneFrameToGlobal('aiCenter', AI_ACTIONS.saved, AI_DURATION), volume: 0.2},
  // Seamless Flow transition + file drop settle + download completion
  {id: 'flow-transition', sfx: 'whoosh-soft', frame: SCENES.flow.from - 8, volume: 0.22},
  {id: 'flow-download-done', sfx: 'chime-resolve', frame: SCENES.flow.from - CROSSFADE + Math.round((438 * (SCENES.flow.duration + CROSSFADE)) / 1080), volume: 0.22},
  // Mail transition + send click + sent confirmation
  {id: 'mail-transition', sfx: 'whoosh-soft', frame: SCENES.mail.from - 8, volume: 0.18},
  {id: 'mail-send-click', sfx: 'click-crisp', frame: sceneFrameToGlobal('mail', MAIL_TIMING.send, MAIL_DURATION), volume: 0.24},
  {id: 'mail-sent-chime', sfx: 'chime-resolve', frame: sceneFrameToGlobal('mail', MAIL_TIMING.sent, MAIL_DURATION), volume: 0.2},
  // Daily Flow chapter transition
  {id: 'everyday-transition', sfx: 'whoosh-soft', frame: SCENES.everyday.from - 8, volume: 0.22},
  // Local Studio chapter transition + screenshot capture shutter
  {id: 'creative-transition', sfx: 'whoosh-soft', frame: SCENES.creative.from - 8, volume: 0.22},
  {id: 'creative-capture-shutter', sfx: 'shutter-soft', frame: SCENES.creative.from + 40, volume: 0.25},
  // Mac Control chapter transition
  {id: 'desktop-transition', sfx: 'whoosh-soft', frame: SCENES.desktop.from - 8, volume: 0.22},
  // Tailored chapter transition
  {id: 'settings-transition', sfx: 'whoosh-soft', frame: SCENES.settings.from - 8, volume: 0.22},
  // Final brand settle harmonic resolve
  {id: 'outro-brand-resolve', sfx: 'chime-resolve', frame: SCENES.outro.from - CROSSFADE + 12, volume: 0.22},
];

// Gentle BGM breathing curve: base 0.94 with smooth cosine dips during chapter beats.
export const bgmVolumeAt = (frame: number): number => {
  const base = 0.94;
  const dip = 0.14;
  let attenuation = 0;
  for (const [start, end] of CHAPTER_DUCK_WINDOWS) {
    if (frame >= start && frame <= end && end > start) {
      const progress = (frame - start) / (end - start);
      attenuation = Math.max(attenuation, Math.sin(progress * Math.PI) * dip);
    }
  }
  return Number((base - attenuation).toFixed(4));
};
