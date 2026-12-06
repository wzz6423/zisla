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
  let nextFrameId = 0;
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
        setSize() {}
        setPixelRatio() {}
        render(scene, camera) { renders.push({ scene, camera }); }
      },
    },
    en,
    window: {
      innerWidth: 1280,
      innerHeight: 800,
      devicePixelRatio: 1,
      addEventListener() {},
      matchMedia: () => motionQuery,
    },
    document,
    performance: { now: () => 0 },
    requestAnimationFrame: (callback) => {
      const id = ++nextFrameId;
      frames.push(callback);
      pendingFrames.set(id, callback);
      return id;
    },
    cancelAnimationFrame: (id) => pendingFrames.delete(id),
  });
  vm.runInContext(introSource, context);
  const page = vm.runInContext('({ scene, camera, island, modules, state, animate, updateIslandMorph, playPauseBtn })', context);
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
  assert.equal(shapeHeight(island.geometry), 34);
  assert.equal(disposals.get(expandedGeometry), 1);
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
  runFrame(2400);
  assert.equal(shapeHeight(island.geometry), 34);
  assert.ok(modules.every((module) => !module.visible));
  assert.equal(renders.length, 6);
  assert.ok(renders.every(({ scene: renderedScene }) => renderedScene === scene));
  assert.equal(scene.getObjectById(island.id), island);
  assert.equal(island.rotation.y, Math.cos(2400 * 0.0002) * 0.1);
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
