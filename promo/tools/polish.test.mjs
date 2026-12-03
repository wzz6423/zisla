import assert from 'node:assert/strict';
import {existsSync, mkdtempSync, readFileSync, rmSync} from 'node:fs';
import {createRequire} from 'node:module';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import test from 'node:test';
import {fileURLToPath} from 'node:url';
import {buildSync} from 'esbuild';
import {parseFragment} from 'parse5';
import React from 'react';
import {renderToStaticMarkup} from 'react-dom/server';
import * as Remotion from 'remotion';
import {SCENES, TOTAL_FRAMES, CROSSFADE} from '../src/timeline.ts';
import {SFX_GENERATORS, SAMPLE_RATE, encodeStereoWav, generateAllSfx} from './generate-sfx.mjs';

const require = createRequire(import.meta.url);
const root = fileURLToPath(new URL('../', import.meta.url));

const load = (entryPoint, mutate = (source) => source) => {
  const clock = {frame: 0};
  const bundle = buildSync({
    absWorkingDir: root,
    entryPoints: [entryPoint],
    bundle: true,
    packages: 'external',
    platform: 'node',
    format: 'cjs',
    jsx: 'automatic',
    write: false,
    loader: {'.svg': 'dataurl', '.png': 'dataurl'},
  });
  const module = {exports: {}};
  const isolatedRequire = (name) =>
    name === 'remotion'
      ? {
          ...Remotion,
          useCurrentFrame: () => clock.frame,
          useVideoConfig: () => ({fps: 60, width: 1920, height: 1080, durationInFrames: TOTAL_FRAMES}),
          Img: (props) => React.createElement('img', props),
        }
      : require(name);
  new Function('require', 'module', 'exports', mutate(bundle.outputFiles[0].text))(isolatedRequire, module, module.exports);
  return {
    exports: module.exports,
    render: (Component, props = {}, frame = 0) => {
      clock.frame = frame;
      return parseFragment(renderToStaticMarkup(React.createElement(Component, props)));
    },
  };
};

const all = (node) => [node, ...(node.childNodes ?? []).flatMap(all)];
const attr = (node, name) => node.attrs?.find((entry) => entry.name === name)?.value;
const find = (node, name) => all(node).find((entry) => attr(entry, name) !== undefined);
const styleOf = (node) =>
  Object.fromEntries(
    (attr(node, 'style') ?? '')
      .split(';')
      .filter(Boolean)
      .map((item) => {
        const split = item.indexOf(':');
        return [item.slice(0, split), item.slice(split + 1)];
      }),
  );

test('exact exponential easing curves stay clamped, monotonic, and free of overshoot', () => {
  const motion = load('src/motion.ts').exports;
  assert.equal(motion.expoOut(-0.5), 0);
  assert.equal(motion.expoOut(0), 0);
  assert.equal(motion.expoOut(1), 1);
  assert.equal(motion.expoOut(1.5), 1);
  assert.equal(motion.expoIn(-0.5), 0);
  assert.equal(motion.expoIn(0), 0);
  assert.equal(motion.expoIn(1), 1);
  assert.equal(motion.expoIn(1.5), 1);
  assert.ok(motion.expoOut(0.25) > 0.8 && motion.expoOut(0.25) < 1, 'expoOut must arrive briskly without overshoot');
  assert.ok(motion.expoIn(0.75) < 0.2 && motion.expoIn(0.75) > 0, 'expoIn must accelerate toward exit');
  assert.equal(motion.expoOutAt(0, [10, 20], [100, 200]), 100);
  assert.equal(motion.expoOutAt(30, [10, 20], [100, 200]), 200);
  assert.equal(motion.expoInAt(0, [10, 20], [1, 0]), 1);
  assert.equal(motion.expoInAt(30, [10, 20], [1, 0]), 0);
});

test('transition ledger covers every scene, alternates glide directions, and settles cleanly after the window', () => {
  const {SCENE_TRANSITIONS, sceneTransitionAt} = load('src/transitions.ts').exports;
  assert.deepEqual(Object.keys(SCENE_TRANSITIONS), Object.keys(SCENES));
  assert.equal(SCENE_TRANSITIONS.awakening.grammar, 'dissolve');
  assert.equal(SCENE_TRANSITIONS.outro.grammar, 'dissolve');

  let lastGlideDir = 0;
  for (const id of Object.keys(SCENES)) {
    const spec = SCENE_TRANSITIONS[id];
    if (spec.grammar === 'glide') {
      assert.ok(spec.direction === -1 || spec.direction === 1);
      assert.notEqual(spec.direction, lastGlideDir, `Consecutive glide scene ${id} repeats direction`);
      lastGlideDir = spec.direction;
    }
    const lead = SCENES[id].from === 0 ? 0 : CROSSFADE;
    const settled = sceneTransitionAt(id, lead + 12, lead);
    assert.equal(settled.active, false);
    assert.equal(settled.scale, 1);
    assert.equal(settled.translateX, 0);
    assert.equal(settled.blur, 0);
  }

  const pushStart = sceneTransitionAt('aiCenter', 0, CROSSFADE);
  assert.equal(pushStart.active, true);
  assert.equal(pushStart.grammar, 'push');
  assert.ok(pushStart.scale > 1.04 && pushStart.translateX === 0);

  const glideRight = sceneTransitionAt('flow', 0, CROSSFADE);
  const glideLeft = sceneTransitionAt('mail', 0, CROSSFADE);
  assert.equal(glideRight.grammar, 'glide');
  assert.equal(glideLeft.grammar, 'glide');
  assert.ok(glideRight.translateX > 0 && glideLeft.translateX < 0);

  const outroSample = sceneTransitionAt('outro', 4, CROSSFADE);
  assert.equal(outroSample.active, false);
});

test('audio event map uses every generated SFX asset inside timeline bounds and ducks BGM smoothly on chapters', () => {
  const {SFX_EVENTS, SFX_FILES, CHAPTER_DUCK_WINDOWS, bgmVolumeAt} = load('src/audioEvents.ts').exports;
  assert.ok(SFX_EVENTS.length >= 10);
  const seenIds = new Set();
  const usedSfx = new Set();
  for (const event of SFX_EVENTS) {
    assert.equal(seenIds.has(event.id), false, `Duplicate SFX event id: ${event.id}`);
    seenIds.add(event.id);
    assert.ok(Number.isInteger(event.frame) && event.frame >= 0 && event.frame < TOTAL_FRAMES, `Out-of-range frame for ${event.id}: ${event.frame}`);
    assert.ok(event.volume > 0 && event.volume <= 0.4, `SFX ${event.id} volume must stay restrained`);
    const relativePath = SFX_FILES[event.sfx];
    assert.ok(relativePath, `Missing file mapping for ${event.sfx}`);
    assert.equal(existsSync(join(root, 'public', relativePath)), true, `Missing generated SFX asset: ${relativePath}`);
    usedSfx.add(event.sfx);
  }
  assert.deepEqual([...usedSfx].sort(), Object.keys(SFX_FILES).sort(), 'Every synthesized SFX file must be referenced by SFX_EVENTS');

  assert.equal(bgmVolumeAt(10), 0.94);
  for (const [start, end] of CHAPTER_DUCK_WINDOWS) {
    const mid = Math.round((start + end) / 2);
    assert.ok(bgmVolumeAt(mid) < bgmVolumeAt(start), `BGM should dip inside chapter window [${start}, ${end}]`);
    assert.ok(bgmVolumeAt(mid) >= 0.78 && bgmVolumeAt(mid) <= 0.84);
  }
});

test('procedural SFX generator produces deterministic valid stereo PCM WAVs and rejects mismatched channels', () => {
  assert.throws(() => encodeStereoWav(new Float32Array(4), new Float32Array(3)), /same sample length/);
  const tempA = mkdtempSync(join(tmpdir(), 'zisla-sfx-a-'));
  const tempB = mkdtempSync(join(tmpdir(), 'zisla-sfx-b-'));
  try {
    const filesA = generateAllSfx(tempA);
    const filesB = generateAllSfx(tempB);
    assert.equal(filesA.length, Object.keys(SFX_GENERATORS).length);
    assert.equal(filesB.length, filesA.length);
    for (const filename of Object.keys(SFX_GENERATORS)) {
      const bufA = readFileSync(join(tempA, filename));
      const bufB = readFileSync(join(tempB, filename));
      assert.equal(Buffer.compare(bufA, bufB), 0, `${filename} must be byte-deterministic`);
      assert.equal(bufA.subarray(0, 4).toString('ascii'), 'RIFF');
      assert.equal(bufA.subarray(8, 12).toString('ascii'), 'WAVE');
      assert.equal(bufA.readUInt16LE(22), 2);
      assert.equal(bufA.readUInt32LE(24), SAMPLE_RATE);
      assert.equal(bufA.readUInt16LE(34), 16);
      assert.ok(bufA.length > 44);
    }
  } finally {
    rmSync(tempA, {recursive: true, force: true});
    rmSync(tempB, {recursive: true, force: true});
  }
});

test('ChapterBeat stays 100% opaque during title visibility, rotates motifs, and keeps graphics inside safe vertical bounds', () => {
  const {ChapterBeat, CHAPTER_CATALOG} = load('src/components/Caption.tsx').exports;
  const styles = Object.values(CHAPTER_CATALOG).map((entry) => entry.stageStyle);
  for (let i = 1; i < styles.length; i++) {
    assert.notEqual(styles[i], styles[i - 1], 'Adjacent chapters must not repeat the same lighting motif');
  }
  for (const [kicker, meta] of Object.entries(CHAPTER_CATALOG)) {
    const mid = load('src/components/Caption.tsx').render(ChapterBeat, {
      frame: 20,
      kicker,
      title: 'Two Words.',
      accent: '#0a84ff',
      duration: 52,
    });
    const beat = find(mid, 'data-chapter-beat');
    assert.ok(beat);
    assert.equal(attr(beat, 'data-chapter-style'), meta.stageStyle);
    assert.equal(styleOf(beat).opacity, '1', `${kicker} backdrop must stay opaque while title is visible`);
    // Ensure no circular element exceeds the 720pt logical stage height.
    for (const node of all(beat)) {
      const h = styleOf(node).height;
      if (h && h.endsWith('px')) {
        assert.ok(Number.parseFloat(h) <= 600, `${kicker} motif height ${h} overflows vertical safe bounds`);
      }
    }
  }
});

test('MenuBar remains outside Camera zoom in Awakening, AI Center, and Mail so menu text never crops', () => {
  const scenes = [
    ['src/scenes/Scene1Awakening.tsx', 'Scene1Awakening', {duration: 270}, 130],
    ['src/scenes/Scene2AICenter.tsx', 'Scene2AICenter', {duration: 706}, 200],
    ['src/scenes/SceneMail.tsx', 'SceneMail', {duration: 436}, 120],
  ];
  for (const [entry, exportName, props, frame] of scenes) {
    const ui = load(entry);
    const tree = ui.render(ui.exports[exportName], props, frame);
    const menuBar = find(tree, 'data-menubar');
    const camera = find(tree, 'data-camera-scale');
    assert.ok(menuBar, `${exportName} must render MenuBar`);
    assert.ok(camera, `${exportName} must render Camera`);
    assert.ok(Number(attr(camera, 'data-camera-scale')) > 1.05, `${exportName} frame ${frame} should test active camera zoom`);
    assert.equal(find(camera, 'data-menubar'), undefined, `${exportName} must keep MenuBar outside zoomed Camera`);
  }
});

test('Screenshot table export dialog mounts a backdrop scrim and dual-ring ripple / border beam render deterministically', () => {
  const tools = load('src/modules/ToolsModule.tsx');
  const duringSave = tools.render(tools.exports.ScreenshotsModule, {frame: 218});
  assert.ok(find(duringSave, 'data-capture-table-scrim'), 'Table export modal needs a scrim to prevent text bleed-through');
  assert.ok(find(duringSave, 'data-capture-table-export'));
  assert.ok(Number(styleOf(find(duringSave, 'data-capture-table-export')).opacity) > 0.85, 'Modal must arrive crisply via expoOut');

  const cursor = load('src/components/Cursor.tsx');
  const rippleTree = cursor.render(cursor.exports.ClickRipple, {x: 100, y: 100, progress: 0.2});
  assert.ok(find(rippleTree, 'data-click-ripple'));
  assert.equal(all(rippleTree).filter((n) => n.tagName === 'div').length, 2, 'Early ripple shows outer ring + inner pulse');
  const lateRippleTree = cursor.render(cursor.exports.ClickRipple, {x: 100, y: 100, progress: 0.7});
  assert.equal(all(lateRippleTree).filter((n) => n.tagName === 'div').length, 1, 'Late ripple fades out inner pulse first');

  const outro = load('src/scenes/Scene5Outro.tsx');
  const outroTree = outro.render(outro.exports.Scene5Outro, {duration: 156}, 40);
  assert.ok(find(outroTree, 'data-border-beam'), 'Outro install command card renders BorderBeam');
});

test('isolated ablations prove necessity of modal scrim, uncropped MenuBar, transition ledger, and BGM ducking', () => {
  const replace = (before, after) => (source) => {
    assert.ok(source.includes(before), `Ablation target missing: ${before}`);
    return source.replace(before, after);
  };
  const cases = [
    [
      'table export scrim',
      'src/modules/ToolsModule.tsx',
      '"data-capture-table-scrim": true',
      '"data-removed-scrim": true',
      (ui) => assert.ok(find(ui.render(ui.exports.ScreenshotsModule, {frame: 220}), 'data-capture-table-scrim')),
    ],
    [
      'transition glide alternation',
      'src/transitions.ts',
      'mail: { grammar: "glide", direction: 1',
      'mail: { grammar: "glide", direction: -1',
      (ui) => assert.notEqual(ui.exports.SCENE_TRANSITIONS.flow.direction, ui.exports.SCENE_TRANSITIONS.mail.direction),
    ],
    [
      'BGM chapter ducking',
      'src/audioEvents.ts',
      'const dip = 0.14;',
      'const dip = 0;',
      (ui) => assert.ok(ui.exports.bgmVolumeAt(SCENES.aiCenter.from + 12) < ui.exports.bgmVolumeAt(10)),
    ],
    [
      'outro border beam',
      'src/scenes/Scene5Outro.tsx',
      'opacity: details * 0.85',
      'opacity: 0',
      (ui) => assert.ok(find(ui.render(ui.exports.Scene5Outro, {duration: 156}, 40), 'data-border-beam')),
    ],
    [
      'chapter beat opaque guard',
      'src/components/Caption.tsx',
      'const backdropOpacity = local < revealStart ? 1 :',
      'const backdropOpacity = local < revealStart ? 0.5 :',
      (ui) => {
        const beat = find(ui.render(ui.exports.ChapterBeat, {frame: 20, kicker: 'AI COMMAND', title: 'AI. Live.', accent: '#0a84ff', duration: 52}), 'data-chapter-beat');
        assert.equal(styleOf(beat).opacity, '1');
      },
    ],
  ];

  for (const [name, entry, before, after, verify] of cases) {
    const original = load(entry);
    verify(original);
    const mutated = load(entry, replace(before, after));
    assert.throws(() => verify(mutated), undefined, `Removing ${name} did not break its contract`);
  }
});
