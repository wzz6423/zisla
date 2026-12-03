import {expoOutAt, linear} from './motion';
import {color} from './theme';
import type {SceneId} from './timeline';

export type TransitionGrammar = 'push' | 'glide' | 'dissolve';

export type SceneTransitionSpec = {
  grammar: TransitionGrammar;
  // Direction sign for lateral glide cuts (-1 enters from right, +1 enters from left).
  direction: -1 | 0 | 1;
  accent: string;
};

// Constrained two-grammar transition ledger: optical Z-push for major chapters,
// alternating directional glide cuts for workflow scenes, and pure dissolve for the outro.
export const SCENE_TRANSITIONS: Record<SceneId, SceneTransitionSpec> = {
  awakening: {grammar: 'dissolve', direction: 0, accent: '#ffffff'},
  layouts: {grammar: 'push', direction: 0, accent: color.blue},
  aiCenter: {grammar: 'push', direction: 0, accent: color.claude},
  flow: {grammar: 'glide', direction: -1, accent: color.coverTint},
  mail: {grammar: 'glide', direction: 1, accent: color.blue},
  everyday: {grammar: 'glide', direction: -1, accent: color.cyan},
  creative: {grammar: 'push', direction: 0, accent: color.purple},
  desktop: {grammar: 'glide', direction: 1, accent: color.green},
  settings: {grammar: 'push', direction: 0, accent: color.blue},
  outro: {grammar: 'dissolve', direction: 0, accent: color.blue},
};

export type SceneTransitionSample = {
  active: boolean;
  grammar: TransitionGrammar;
  scale: number;
  translateX: number;
  blur: number;
  washOpacity: number;
  washPos: number;
  washAngle: number;
  accent: string;
};

export const sceneTransitionAt = (id: SceneId, frame: number, lead: number): SceneTransitionSample => {
  const spec = SCENE_TRANSITIONS[id];
  const windowEnd = lead + 10;
  const active = lead > 0 && spec.grammar !== 'dissolve' && frame >= 0 && frame <= windowEnd;
  if (!active) {
    return {
      active: false,
      grammar: spec.grammar,
      scale: 1,
      translateX: 0,
      blur: 0,
      washOpacity: 0,
      washPos: -30,
      washAngle: 108,
      accent: spec.accent,
    };
  }

  const progress = linear(frame, [0, windowEnd], [0, 1]);
  const peak = progress > 0 && progress < 1 ? Math.sin(progress * Math.PI) : 0;

  if (spec.grammar === 'push') {
    return {
      active: true,
      grammar: 'push',
      scale: expoOutAt(frame, [0, windowEnd], [1.045, 1]),
      translateX: 0,
      blur: expoOutAt(frame, [0, lead + 4], [3.2, 0]),
      washOpacity: peak * 0.24,
      washPos: -22 + progress * 144,
      washAngle: 106,
      accent: spec.accent,
    };
  }

  // Directional glide cut: crisp lateral deceleration with matched warm/cool light ribbon.
  const travel = spec.direction === 1 ? -28 : 28;
  return {
    active: true,
    grammar: 'glide',
    scale: expoOutAt(frame, [0, windowEnd], [1.018, 1]),
    translateX: expoOutAt(frame, [0, windowEnd], [travel, 0]),
    blur: expoOutAt(frame, [0, lead + 2], [2.4, 0]),
    washOpacity: peak * 0.22,
    washPos: spec.direction === 1 ? 122 - progress * 144 : -22 + progress * 144,
    washAngle: spec.direction === 1 ? 74 : 106,
    accent: spec.accent,
  };
};
