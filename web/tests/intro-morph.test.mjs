import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import test from 'node:test';
import vm from 'node:vm';
import * as THREE from 'three';
import { en } from '../src/intro/copy/en.ts';

const source = readFileSync(new URL('../src/intro/main.ts', import.meta.url), 'utf8');
const introSource = stripTypeScriptTypes(source.replace(/^import .*;$/gm, ''));
const introStyles = readFileSync(new URL('../src/intro/styles.css', import.meta.url), 'utf8');

function createIntroPage(reducedMotion = false) {
  const geometries = [];
  const materials = [];
  const meshes = [];
  const disposals = new Map();
  const renders = [];
  const frames = [];
  const pendingFrames = new Map();
  const documentListeners = new Map();
  const windowListeners = new Map();
  let nextFrameId = 0;
  let now = 0;
  const track = (resource, collection) => {
    collection.push(resource);
    resource.addEventListener('dispose', () => {
      disposals.set(resource, (disposals.get(resource) ?? 0) + 1);
    });
  };
  const node = () => ({
    classList: { add() {}, remove() {}, toggle() {} },
    dataset: {},
    listeners: new Map(),
    innerHTML: '',
    appendChild() {},
    addEventListener(event, callback) { this.listeners.set(event, callback); },
    querySelector: () => null,
    querySelectorAll: () => [],
  });
  const document = {
    hidden: false,
    listeners: documentListeners,
    getElementById: node,
    createElement: node,
    addEventListener(event, callback) { documentListeners.set(event, callback); },
  };
  const motionListeners = new Set();
  const motionQuery = {
    matches: reducedMotion,
    addEventListener(event, callback) { if (event === 'change') motionListeners.add(callback); },
  };
  const context = vm.createContext({
    THREE: {
      ...THREE,
      ExtrudeGeometry: class extends THREE.ExtrudeGeometry {
        constructor(...args) {
          super(...args);
          track(this, geometries);
        }
      },
      MeshStandardMaterial: class extends THREE.MeshStandardMaterial {
        constructor(...args) {
          super(...args);
          track(this, materials);
        }
      },
      Mesh: class extends THREE.Mesh {
        constructor(...args) {
          super(...args);
          meshes.push(this);
        }
      },
      WebGLRenderer: class {
        domElement = node();
        displayedFrame = null;
        size = [];
        setSize(width, height) {
          this.size = [width, height];
          this.displayedFrame = null;
        }
        setPixelRatio() {}
        render(scene, camera) {
          this.displayedFrame = { scene, camera };
          renders.push(this.displayedFrame);
        }
      },
    },
    en,
    window: {
      innerWidth: 1280,
      innerHeight: 800,
      devicePixelRatio: 1,
      addEventListener(event, callback) { windowListeners.set(event, callback); },
      matchMedia: () => motionQuery,
    },
    document,
    performance: { now: () => now },
    requestAnimationFrame: (callback) => {
      const id = ++nextFrameId;
      frames.push(callback);
      pendingFrames.set(id, callback);
      return id;
    },
    cancelAnimationFrame: (id) => pendingFrames.delete(id),
  });
  vm.runInContext(introSource, context);
  const page = vm.runInContext('({ scene, camera, renderer, island, modules, state, animate, updateIslandMorph, playPauseBtn })', context);
  return {
    ...page,
    document,
    geometries,
    materials,
    meshes,
    disposals,
    renders,
    frames,
    pendingFrames,
    motionQuery,
    resize(width, height) {
      context.window.innerWidth = width;
      context.window.innerHeight = height;
      windowListeners.get('resize')();
    },
    setNow(value) {
      now = value;
    },
    setHidden(value) {
      document.hidden = value;
      documentListeners.get('visibilitychange')();
    },
    setReducedMotion(value) {
      motionQuery.matches = value;
      for (const listener of motionListeners) listener();
    },
    hasAnimationFrame: () => [...pendingFrames.values()].includes(page.animate),
    runFrame(time) {
      const [id, callback] = [...pendingFrames.entries()].find(([, candidate]) => candidate === page.animate) ?? [];
      assert.ok(callback, 'an animation frame must be scheduled');
      pendingFrames.delete(id);
      callback(time);
    },
  };
}

function shapeHeight(geometry) {
  const points = geometry.parameters.shapes.getPoints();
  return Math.max(...points.map(({ y }) => y)) - Math.min(...points.map(({ y }) => y));
}

test('reduced-motion disables chapter text transitions', () => {
  assert.match(introStyles, /@media \(prefers-reduced-motion: reduce\)[\s\S]*?\.chapter-text\s*\{[\s\S]*?transition:\s*none;/);
});

test('the introduction renders its first frame with the original scene mesh', () => {
  const { scene, camera, island, modules, geometries, materials, meshes, renders, frames, animate } = createIntroPage();
  assert.equal(renders.length, 1);
  assert.equal(renders[0].scene, scene);
  assert.equal(renders[0].camera, camera);
  assert.equal(scene.children.filter((child) => child.isMesh).length, 5);
  assert.equal(geometries.length, 5);
  assert.equal(materials.length, 5);
  assert.equal(meshes.length, 5);
  assert.equal(island.parent, scene);
  assert.ok(scene.children.includes(island));
  assert.ok(modules.every((module) => !module.visible));
  assert.equal(shapeHeight(island.geometry), 34);
  assert.ok(frames.includes(animate));
});

test('morphing reuses the scene mesh and material and disposes each replaced geometry once', () => {
  const { scene, island, modules, state, updateIslandMorph, geometries, materials, meshes, disposals } = createIntroPage();
  const originalGeometry = island.geometry;
  const originalMaterial = island.material;
  island.position.set(7, 11, 13);
  island.rotation.set(0.1, 0.2, 0.3);
  const position = island.position.clone();
  const rotation = island.rotation.clone();

  state.phase = 1;
  updateIslandMorph(0.1);
  const intermediateGeometry = island.geometry;
  assert.notEqual(intermediateGeometry, originalGeometry);
  assert.ok(Math.abs(shapeHeight(intermediateGeometry) - 95.2) < 1e-8);
  assert.equal(disposals.get(originalGeometry), 1);
  assert.ok(modules.every((module) => module.visible));

  updateIslandMorph(0.5);
  const expandedGeometry = island.geometry;
  assert.equal(shapeHeight(expandedGeometry), 340);
  assert.equal(disposals.get(intermediateGeometry), 1);

  state.phase = 'outro';
  updateIslandMorph(0);
  assert.equal(shapeHeight(island.geometry), 340);
  assert.equal(island.geometry, expandedGeometry);
  assert.ok(modules.every((module) => module.visible));

  updateIslandMorph(0.25);
  const collapsingGeometry = island.geometry;
  assert.ok(Math.abs(shapeHeight(collapsingGeometry) - 187) < 1e-8);
  assert.equal(disposals.get(expandedGeometry), 1);
  assert.ok(modules.every((module) => module.visible));

  updateIslandMorph(0.5);
  assert.equal(shapeHeight(island.geometry), 34);
  assert.equal(disposals.get(collapsingGeometry), 1);
  assert.ok(modules.every((module) => !module.visible));
  assert.equal(island.parent, scene);
  assert.ok(scene.children.includes(island));
  assert.ok(island.position.equals(position));
  assert.ok(island.rotation.equals(rotation));
  assert.equal(island.material, originalMaterial);
  assert.equal(meshes.length, 5);
  assert.equal(materials.length, 5);
  assert.ok(materials.every((material) => !disposals.has(material)));
  assert.equal(geometries.filter((geometry) => !disposals.has(geometry)).length, 5);
  assert.ok([...disposals.values()].every((count) => count === 1));
});

test('unchanged collapsed and expanded heights allocate no resources over repeated frames', () => {
  const { scene, island, state, updateIslandMorph, geometries, materials, meshes } = createIntroPage();
  const collapsedGeometry = island.geometry;
  for (let frame = 0; frame < 60; frame++) updateIslandMorph(frame / 60);
  assert.ok(island.geometry === collapsedGeometry, 'collapsed frames retain the same geometry');
  assert.equal(geometries.length, 5);

  state.phase = 1;
  updateIslandMorph(0.5);
  const expandedGeometry = island.geometry;
  const geometryCount = geometries.length;
  for (let frame = 0; frame < 60; frame++) updateIslandMorph(0.5 + frame / 120);
  state.phase = 2;
  updateIslandMorph(1);
  assert.ok(island.geometry === expandedGeometry, 'expanded frames retain the same geometry');
  assert.equal(geometries.length, geometryCount);
  assert.equal(materials.length, 5);
  assert.equal(meshes.length, 5);
  assert.equal(scene.children.filter((child) => child.isMesh).length, 5);
});

test('playback pauses rendering and visibility changes stop and resume the animation loop', () => {
  const { scene, island, modules, state, playPauseBtn, document, runFrame, hasAnimationFrame, renders } = createIntroPage();
  state.phase = 1;
  state.progress = 0;
  runFrame(150);
  assert.ok(modules.every((module) => !module.visible));
  runFrame(300);
  assert.ok(modules.every((module) => module.visible));
  runFrame(1500);
  assert.equal(shapeHeight(island.geometry), 340);
  assert.equal(island.rotation.x, Math.sin(1500 * 0.0003) * 0.05);
  assert.equal(island.rotation.y, Math.cos(1500 * 0.0002) * 0.1);

  playPauseBtn.listeners.get('click')();
  const pausedGeometry = island.geometry;
  const pausedProgress = state.progress;
  const pausedRotation = island.rotation.clone();
  const pausedRenders = renders.length;
  assert.equal(hasAnimationFrame(), false);
  assert.match(playPauseBtn.innerHTML, />Play<\/span>/);
  assert.equal(renders.length, pausedRenders);
  assert.equal(state.progress, pausedProgress);
  assert.equal(island.geometry, pausedGeometry);
  assert.ok(island.rotation.equals(pausedRotation));
  assert.ok(modules.every((module) => module.visible));

  document.hidden = true;
  document.listeners.get('visibilitychange')();
  document.hidden = false;
  document.listeners.get('visibilitychange')();
  assert.equal(hasAnimationFrame(), false);
  assert.equal(renders.length, pausedRenders);

  playPauseBtn.listeners.get('click')();
  assert.equal(hasAnimationFrame(), true);
  assert.match(playPauseBtn.innerHTML, />Pause<\/span>/);
  document.hidden = true;
  document.listeners.get('visibilitychange')();
  assert.equal(hasAnimationFrame(), false);
  const hiddenRenders = renders.length;
  document.hidden = false;
  document.listeners.get('visibilitychange')();
  assert.equal(hasAnimationFrame(), true);
  runFrame(2100);
  assert.equal(renders.length, hiddenRenders + 1);

  state.isPlaying = true;
  state.phase = 'outro';
  state.progress = 0;
  runFrame(3600);
  assert.equal(shapeHeight(island.geometry), 34);
  assert.ok(modules.every((module) => !module.visible));
  assert.equal(renders.length, 6);
  assert.ok(renders.every(({ scene: renderedScene }) => renderedScene === scene));
  assert.equal(scene.getObjectById(island.id), island);
  assert.equal(island.rotation.y, Math.cos(3600 * 0.0002) * 0.1);
});

test('chapters keep the expanded island geometry without reallocating and outro collapses smoothly', () => {
  const { island, modules, state, geometries, runFrame } = createIntroPage();
  runFrame(3000);
  assert.equal(state.phase, 1);
  assert.equal(shapeHeight(island.geometry), 34);
  assert.ok(modules.every((module) => !module.visible));

  runFrame(3300);
  assert.ok(Math.abs(shapeHeight(island.geometry) - 95.2) < 1e-8);
  assert.ok(modules.every((module) => module.visible));

  runFrame(4500);
  assert.equal(shapeHeight(island.geometry), 340);
  const expandedGeometry = island.geometry;
  const expandedGeometryCount = geometries.length;

  for (const [time, expectedPhase] of [
    [6000, 2],
    [6300, 2],
    [7500, 2],
    [9000, 3],
    [9300, 3],
    [10500, 3],
    [12000, 4],
    [12300, 4],
    [13500, 4],
  ]) {
    runFrame(time);
    assert.equal(state.phase, expectedPhase, `at ${time}ms phase must be ${expectedPhase}`);
    assert.equal(shapeHeight(island.geometry), 340, `at ${time}ms island must stay expanded`);
    assert.equal(island.geometry, expandedGeometry, `at ${time}ms geometry instance must be reused`);
    assert.equal(geometries.length, expandedGeometryCount, `at ${time}ms no geometry may be allocated`);
    assert.ok(modules.every((module) => module.visible), `at ${time}ms modules must stay visible`);
  }

  runFrame(15000);
  assert.equal(state.phase, 'outro');
  assert.equal(shapeHeight(island.geometry), 340);
  assert.equal(island.geometry, expandedGeometry);
  assert.equal(geometries.length, expandedGeometryCount);
  assert.ok(modules.every((module) => module.visible));

  runFrame(15300);
  assert.ok(Math.abs(shapeHeight(island.geometry) - 278.8) < 1e-8);
  assert.ok(modules.every((module) => module.visible));

  runFrame(16200);
  assert.ok(Math.abs(shapeHeight(island.geometry) - 95.2) < 1e-8);
  assert.ok(modules.every((module) => module.visible));

  runFrame(16350);
  assert.ok(Math.abs(shapeHeight(island.geometry) - 64.6) < 1e-8);
  assert.ok(modules.every((module) => !module.visible));

  runFrame(16500);
  const collapsedGeometry = island.geometry;
  const collapsedGeometryCount = geometries.length;
  assert.equal(shapeHeight(collapsedGeometry), 34);
  assert.ok(modules.every((module) => !module.visible));

  runFrame(18000);
  assert.equal(state.phase, 'intro');
  assert.equal(shapeHeight(island.geometry), 34);
  assert.equal(island.geometry, collapsedGeometry);
  assert.equal(geometries.length, collapsedGeometryCount);
  assert.ok(modules.every((module) => !module.visible));
});

test('negative frame delta after resume and out-of-range morph progress stay clamped', () => {
  const { island, state, playPauseBtn, setNow, setHidden, runFrame, updateIslandMorph } = createIntroPage();
  state.phase = 1;
  state.progress = 0;

  playPauseBtn.listeners.get('click')();
  setNow(100);
  playPauseBtn.listeners.get('click')();
  runFrame(90);
  assert.equal(state.progress, 0);
  assert.equal(shapeHeight(island.geometry), 34);

  runFrame(690);
  assert.equal(state.progress, 0.2);
  const resumedHeight = shapeHeight(island.geometry);
  assert.ok(Math.abs(resumedHeight - 156.4) < 1e-8);

  setHidden(true);
  setNow(800);
  setHidden(false);
  runFrame(790);
  assert.equal(state.progress, 0.2);
  assert.ok(Math.abs(shapeHeight(island.geometry) - resumedHeight) < 1e-8);

  state.phase = 1;
  updateIslandMorph(-0.1);
  assert.equal(shapeHeight(island.geometry), 34);
  updateIslandMorph(0.8);
  assert.equal(shapeHeight(island.geometry), 340);

  state.phase = 'outro';
  updateIslandMorph(-0.1);
  assert.equal(shapeHeight(island.geometry), 340);
  updateIslandMorph(0.8);
  assert.equal(shapeHeight(island.geometry), 34);
});

test('reduced-motion preference starts the introduction paused and stops active playback', () => {
  const reduced = createIntroPage(true);
  assert.equal(reduced.state.isPlaying, false);
  assert.match(reduced.playPauseBtn.innerHTML, />Play<\/span>/);
  assert.equal(reduced.pendingFrames.size, 0);
  assert.equal(reduced.renders.length, 1);

  const playing = createIntroPage();
  assert.equal(playing.state.isPlaying, true);
  assert.equal(playing.hasAnimationFrame(), true);
  playing.setReducedMotion(true);
  assert.equal(playing.state.isPlaying, false);
  assert.equal(playing.hasAnimationFrame(), false);
  assert.match(playing.playPauseBtn.innerHTML, />Play<\/span>/);
});

test('resizing a reduced-motion introduction redraws its first scene without starting playback', () => {
  const page = createIntroPage(true);
  assert.ok(page.renderer.displayedFrame.scene === page.scene);
  const geometry = page.island.geometry;
  const rotation = page.island.rotation.clone();
  const projection = page.camera.projectionMatrix.clone();

  page.resize(390, 844);

  assert.ok(page.renderer.displayedFrame?.scene === page.scene, 'resizing the canvas must not leave a paused scene blank');
  assert.ok(page.renderer.displayedFrame.camera === page.camera);
  assert.deepEqual(page.renderer.size, [390, 844]);
  assert.equal(page.camera.aspect, 390 / 844);
  assert.ok(!page.camera.projectionMatrix.equals(projection));
  assert.equal(page.renders.length, 2);
  assert.equal(page.state.isPlaying, false);
  assert.equal(page.state.progress, 0);
  assert.equal(page.island.geometry, geometry);
  assert.ok(page.island.rotation.equals(rotation));
  assert.equal(page.pendingFrames.size, 0);
});

test('repeated resizes preserve a manually paused chapter and keep scene resources bounded', () => {
  const page = createIntroPage();
  page.state.phase = 2;
  page.runFrame(900);
  page.playPauseBtn.listeners.get('click')();
  const geometry = page.island.geometry;
  const rotation = page.island.rotation.clone();
  const progress = page.state.progress;
  const geometryCount = page.geometries.length;
  const pendingFrames = page.pendingFrames.size;

  for (const [width, height] of [[390, 844], [1440, 900], [390, 844], [390, 844]]) {
    page.resize(width, height);
    assert.ok(page.renderer.displayedFrame?.scene === page.scene, 'every resize must restore the paused frame');
    assert.equal(page.state.isPlaying, false);
    assert.equal(page.state.phase, 2);
    assert.equal(page.state.progress, progress);
    assert.equal(page.island.geometry, geometry);
    assert.ok(page.island.rotation.equals(rotation));
    assert.ok(page.modules.every((module) => module.visible));
    assert.equal(page.pendingFrames.size, pendingFrames);
    assert.equal(page.geometries.length, geometryCount);
    assert.equal(page.materials.length, 5);
    assert.equal(page.meshes.length, 5);
  }
});

test('resizing during playback keeps the next frame and does not advance the timeline', () => {
  const page = createIntroPage();
  const progress = page.state.progress;
  const pendingFrames = page.pendingFrames.size;

  page.resize(2560, 1440);

  assert.equal(page.state.isPlaying, true);
  assert.equal(page.state.progress, progress);
  assert.equal(page.pendingFrames.size, pendingFrames);
  assert.equal(page.hasAnimationFrame(), true);
  const rendersBeforeFrame = page.renders.length;
  page.runFrame(150);
  assert.ok(page.renderer.displayedFrame?.scene === page.scene, 'the next animation frame must draw the resized scene');
  assert.deepEqual(page.renderer.size, [2560, 1440]);
  assert.equal(page.state.progress, 0.05);
  assert.equal(page.renders.length, rendersBeforeFrame + 1);
  assert.equal(page.geometries.length, 5);
  assert.equal(page.materials.length, 5);
  assert.equal(page.meshes.length, 5);
});

for (const playing of [false, true]) {
  test(`hidden resizes defer drawing and restore the latest size once when ${playing ? 'playing' : 'paused'}`, () => {
    const page = createIntroPage(!playing);
    page.setHidden(true);
    const hiddenRenders = page.renders.length;
    const progress = page.state.progress;
    const geometryCount = page.geometries.length;

    for (const [width, height] of [[390, 844], [1440, 900], [390, 844]]) {
      page.resize(width, height);
      assert.ok(page.renderer.displayedFrame === null, 'hidden resizes must leave drawing deferred');
      assert.equal(page.renders.length, hiddenRenders, 'a hidden tab must not render resize frames');
      assert.equal(page.hasAnimationFrame(), false);
      assert.equal(page.geometries.length, geometryCount);
    }

    page.setHidden(false);

    if (playing) page.runFrame(0);
    assert.ok(page.renderer.displayedFrame?.scene === page.scene, 'returning to a resized tab must restore its scene');
    assert.deepEqual(page.renderer.size, [390, 844]);
    if (!playing) assert.equal(page.renders.length, hiddenRenders + 1);
    assert.equal(page.state.isPlaying, playing);
    assert.equal(page.state.progress, progress);
    assert.equal(page.hasAnimationFrame(), playing);

    const restoredRenders = page.renders.length;
    page.setHidden(true);
    page.setHidden(false);
    assert.equal(page.renders.length, restoredRenders, 'visibility changes without a resize must not redraw a clean frame');
    assert.equal(page.hasAnimationFrame(), playing);
  });
}
