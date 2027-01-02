import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import test from 'node:test';
import vm from 'node:vm';
import * as THREE from 'three';
import * as locales from '../src/locales.ts';

import { registerViteSourceResolver } from './helpers/vite-source-resolver.mjs';
import { registerPageModules } from './helpers/page-modules.mjs';

// Match Vite's catalog resolution while executing the actual page and scene functions.
registerViteSourceResolver(new URL('../src/', import.meta.url));
const site = await import('../src/content.ts');
for (const locale of locales.siteLocales) await site.loadSiteContent(locale);
const source = readFileSync(new URL('../src/main.ts', import.meta.url), 'utf8');
const iconNames = source.match(/const siteIcons = \{([\s\S]*?)\};/)[1].match(/\w+/g);
const pageSource = stripTypeScriptTypes(source.slice(source.indexOf('const app = ')))
  .replace("await import('./heroScene')", 'await loadHeroScene()')
  .replaceAll("import('./helpPage')", "loadPageModule('helpPage')")
  .replaceAll("import('./homePage')", "loadPageModule('homePage')")
  .replaceAll("import('./changelog')", "loadPageModule('changelog')")
  .replace('void showLocale(currentLocale);', '');

function createPage(t, {
  available = true,
  reducedMotion = true,
  hidden = false,
  setupError,
  renderError,
  importError,
  deferImport = false,
  deferPageModuleImport = false,
  failedCatalogs = [],
  pageKind = 'home',
  storedLocale,
  initialScroll = 0,
  heroHeight = 800,
  revealItems = [],
  targets = {},
} = {}) {
  class Events extends EventTarget {
    listeners = new Map();
    addEventListener(type, callback, options) {
      const callbacks = this.listeners.get(type) ?? new Set();
      callbacks.add(callback);
      this.listeners.set(type, callbacks);
      super.addEventListener(type, callback, options);
    }
    removeEventListener(type, callback, options) {
      this.listeners.get(type)?.delete(callback);
      super.removeEventListener(type, callback, options);
    }
    count(type) { return this.listeners.get(type)?.size ?? 0; }
  }
  const node = () => Object.assign(new Events(), {
    style: {}, dataset: {}, children: [],
    classList: { add() {}, remove() {}, toggle() {} },
    setAttribute(name, value) { this[name] = value; },
    append(...children) {
      children.forEach((child) => {
        this.children.push(child);
        child.parentNode = this;
      });
    },
    replaceChildren(...children) {
      this.children = [];
      this.innerHTML = '';
      children.forEach((child) => this.append(child));
    },
    prepend(child) { this.children.unshift(child); child.parentNode = this; },
    remove() {
      if (this.parentNode) this.parentNode.children = this.parentNode.children.filter((child) => child !== this);
      this.parentNode = null;
    },
  });
  let appMarkup = '';
  let languageSelect;
  const app = node();
  Object.defineProperty(app, 'innerHTML', {
    get: () => appMarkup,
    set: (markup) => {
      appMarkup = markup;
      const selectedLocale = markup
        .match(/<select id="languageSelect"[\s\S]*?<\/select>/)?.[0]
        ?.match(/<option value="([^"]+)" selected>/)?.[1];
      languageSelect = selectedLocale ? Object.assign(node(), { value: selectedLocale }) : undefined;
    },
  });
  const hero = Object.assign(node(), {
    isConnected: true,
    getBoundingClientRect: () => ({ top: -window.scrollY, bottom: heroHeight - window.scrollY }),
  });
  const heroObservers = new Set();
  const observers = [];
  const header = { getBoundingClientRect: () => ({ height: 82 }) };
  const media = Object.assign(new Events(), { matches: reducedMotion });
  const pointerMedia = Object.assign(new Events(), { matches: true });
  const frames = new Map();
  const cancelledFrames = [];
  let nextFrame = 0;
  let now = 0;
  let reloadCount = 0;
  const localePreferences = new Map(storedLocale ? [[locales.localeStorageKey, storedLocale]] : []);
  const window = Object.assign(new Events(), {
    innerWidth: 1280, innerHeight: 800, devicePixelRatio: 1, scrollY: initialScroll,
    location: new URL(`https://example.test/zisla/${pageKind === 'help' ? 'help.html' : ''}`),
    localStorage: {
      getItem: (key) => localePreferences.get(key) ?? null,
      setItem: (key, value) => localePreferences.set(key, value),
    },
    history: {
      replaceState(_state, _title, address) { window.location = new URL(address); },
    },
    matchMedia: (query) => query.includes('reduced-motion') ? media
      : query.includes('(hover: hover)') ? pointerMedia : Object.assign(new Events(), { matches: false }),
    requestAnimationFrame(callback) { frames.set(++nextFrame, callback); return nextFrame; },
    cancelAnimationFrame: (id) => { cancelledFrames.push(id); frames.delete(id); },
    scrollTo: ({ top }) => { window.scrollY = top; },
  });
  window.location.reload = () => { reloadCount++; };
  const images = [];
  const document = Object.assign(new Events(), {
    hidden,
    documentElement: Object.assign(node(), { scrollHeight: 12000, dataset: { page: pageKind } }),
    body: node(),
    head: Object.assign(node(), { querySelector: () => null }),
    querySelector(selector) {
      if (selector === '#app') return app;
      if (selector === '#languageSelect') return languageSelect;
      if (selector === '.hero') return app.innerHTML.includes('class="hero"') ? hero : null;
      if (selector === '.site-header') return header;
      return null;
    },
    querySelectorAll: (selector) => selector === '.reveal, .reveal-sequence' ? revealItems : [],
    createElement(tag) {
      const element = node();
      if (tag === 'canvas') {
        element.getContext = () => ({
          createRadialGradient: () => ({ addColorStop() {} }),
          beginPath() {}, arc() {}, fill() {}, drawImage() {},
          getImageData: () => {
            const data = new Uint8ClampedArray(1024 * 1024 * 4);
            data[3] = 255;
            return { data };
          },
        });
      }
      if (tag === 'img') images.push(element);
      return element;
    },
    getElementById: (id) => targets[id] ?? null,
  });
  const resources = new Map();
  const tracked = (Base) => class extends Base {
    constructor(...args) {
      super(...args);
      resources.set(this, 0);
      this.addEventListener('dispose', () => resources.set(this, resources.get(this) + 1));
    }
  };
  const renderers = [];
  const timers = [];
  const denied = new Error('Error creating WebGL context.');
  let attempts = 0;
  const warnings = [];
  const capability = { available };
  const pendingThreeImports = [];
  const importWaiters = [];
  let threeImportCount = 0;
  const pendingPageModuleImports = [];
  const pageModuleImportWaiters = [];
  const pageModuleImports = [];
  let failPageModuleImports = false;
  const pageModuleSource = {
    changelog: '({ setupChangelogPagination })',
    helpPage: '({ renderHelp })',
    homePage: '({ getZislactlCommand, renderHome })',
  };
  const waitForThreeImport = (count = 1) => threeImportCount >= count
    ? Promise.resolve()
    : new Promise((resolve) => importWaiters.push({ count, resolve }));
  const three = {
    ...THREE,
    Timer: class {
      constructor() { this.reset(); timers.push(this); }
      reset() { this.last = now; this.delta = 0; }
      update() {
        const delta = (now - this.last) / 1000;
        this.last = now;
        this.delta = delta;
      }
      getDelta() { return this.delta; }
    },
    BufferGeometry: tracked(THREE.BufferGeometry),
    PointsMaterial: tracked(THREE.PointsMaterial),
    CanvasTexture: tracked(THREE.CanvasTexture),
    WebGLRenderer: class {
      renders = [];
      disposals = 0;
      contextLosses = 0;
      constructor({ canvas }) {
        attempts++;
        if (!capability.available) throw denied;
        this.canvas = canvas;
        renderers.push(this);
      }
      setClearColor() {}
      setSize(width, height) {
        if (setupError) throw setupError;
        this.size = [width, height];
      }
      setPixelRatio(ratio) { this.pixelRatio = ratio; }
      render(scene, camera) {
        if (renderError) throw renderError;
        assert.equal(this.disposals, 0, 'a disposed renderer must never draw');
        this.renders.push({ scene, camera });
      }
      dispose() { this.disposals++; }
      forceContextLoss() { this.contextLosses++; }
    },
  };
  const context = vm.createContext({
    ...site, ...locales,
    loadSiteContent: (locale) => failedCatalogs.includes(locale)
      ? Promise.reject(new Error('catalog chunk request failed'))
      : site.loadSiteContent(locale),
    ...Object.fromEntries(iconNames.map((name) => [name, {}])),
    createIcons() {},
    THREE: three,
    loadHeroScene: () => {
      threeImportCount++;
      for (const waiter of importWaiters.filter(({ count }) => threeImportCount >= count)) waiter.resolve();
      for (let index = importWaiters.length - 1; index >= 0; index--) {
        if (threeImportCount >= importWaiters[index].count) importWaiters.splice(index, 1);
      }
      const module = { createHeroScene };
      if (deferImport) return new Promise((resolve) => { pendingThreeImports.push(() => resolve(module)); });
      if (importError) return Promise.reject(importError);
      return Promise.resolve(module);
    },
    loadPageModule: (specifier) => {
      pageModuleImports.push(specifier);
      for (let index = pageModuleImportWaiters.length - 1; index >= 0; index--) {
        if (pageModuleImports.length >= pageModuleImportWaiters[index].count) {
          pageModuleImportWaiters[index].resolve();
          pageModuleImportWaiters.splice(index, 1);
        }
      }
      if (failPageModuleImports) return Promise.reject(new Error('page chunk request failed'));
      const module = vm.runInContext(pageModuleSource[specifier], context);
      if (deferPageModuleImport) {
        return new Promise((resolve, reject) => {
          pendingPageModuleImports.push({
            resolve: () => resolve(module),
            reject,
          });
        });
      }
      return Promise.resolve(module);
    },
    document, window, navigator: { languages: [] }, Event, URL, URLSearchParams,
    Math: Object.assign(Object.create(Math), { random: () => 0.5 }),
    requestAnimationFrame: window.requestAnimationFrame,
    cancelAnimationFrame: window.cancelAnimationFrame,
    IntersectionObserver: class {
      constructor(callback, options) {
        this.callback = callback;
        this.options = options;
        this.observed = [];
        this.observedHistory = [];
        this.disconnected = false;
        observers.push(this);
      }
      observe(target) {
        this.observed.push(target);
        this.observedHistory.push(target);
        if (target === hero) heroObservers.add(this.callback);
      }
      unobserve(target) {
        this.observed = this.observed.filter((item) => item !== target);
      }
      disconnect() {
        this.disconnected = true;
        heroObservers.delete(this.callback);
      }
    },
    getComputedStyle: () => ({ getPropertyValue: (name) => name === '--particle-color' ? '#fafafa' : '0.5' }),
    console: { error: (...args) => warnings.push(args), warn() {} },
  });
  registerPageModules(context, new URL('../src/', import.meta.url));
  const createHeroScene = vm.runInContext('createHeroScene', context);
  vm.runInContext(pageSource, context);
  const dispose = () => vm.runInContext('introScene?.dispose()', context);
  t.after(dispose);
  return {
    app, document, window, media, renderers, timers, resources, images, frames, cancelledFrames, warnings, capability,
    hero, heroObservers, observers, pointerMedia,
    progressBar: () => document.body.children.find((element) => element.className === 'scroll-progress'),
    bindReveals: () => vm.runInContext('bindReveals()', context),
    attempts: () => attempts,
    reloadCount: () => reloadCount,
    selectedLocale: () => languageSelect?.value,
    savedLocale: () => localePreferences.get(locales.localeStorageKey),
    startupLocale: () => vm.runInContext('currentLocale', context),
    async changeLocale(locale) {
      languageSelect.value = locale;
      languageSelect.dispatchEvent(new Event('change'));
      await new Promise((resolve) => setImmediate(resolve));
    },
    waitForThreeImport,
    waitForPageModuleImports: (count = 1) => pageModuleImports.length >= count
      ? Promise.resolve()
      : new Promise((resolve) => pageModuleImportWaiters.push({ count, resolve })),
    threeImportCount: () => threeImportCount,
    pageModuleImports: () => [...pageModuleImports],
    completeThreeImport(index = 0) { pendingThreeImports[index](); },
    completePageModuleImport(index = 0) { pendingPageModuleImports[index].resolve(); },
    failPendingPageModuleImport(index = 0) {
      pendingPageModuleImports[index].reject(new Error('page chunk request failed'));
    },
    failPageModuleImports() { failPageModuleImports = true; },
    clickRetry() { this.app.children[0]?.children[1]?.dispatchEvent(new Event('click')); },
    disconnectHero: () => { hero.isConnected = false; },
    show(locale, preserveScroll = false) {
      return vm.runInContext(`showLocale(${JSON.stringify(locale)}, ${preserveScroll})`, context);
    },
    start(locale) {
      vm.runInContext(`void showLocale(${JSON.stringify(locale)})`, context);
    },
    dispose,
    flushFrame() {
      now += 16;
      const pending = [...frames];
      frames.clear();
      for (const [, callback] of pending) callback(now);
    },
    setHidden(value) { document.hidden = value; document.dispatchEvent(new Event('visibilitychange')); },
    setHeroVisible(...values) {
      const entries = values.map((isIntersecting) => ({ target: hero, isIntersecting }));
      for (const callback of heroObservers) callback(entries);
    },
    setScroll(value) {
      window.scrollY = value;
      window.dispatchEvent(new Event('scroll'));
    },
    setReducedMotion(value) { media.matches = value; media.dispatchEvent(new Event('change')); },
  };
}

const heroCanvases = (page) => page.document.body.children.filter((node) => node.className === 'hero-canvas');
const liveResources = (page) => [...page.resources.values()].filter((disposals) => disposals === 0).length;
const assertStaticPage = (page, locale) => {
  assert.equal(page.document.documentElement.lang, locale);
  assert.equal(page.document.documentElement.dir, locales.localeDirection(locale));
  assert.equal(page.document.title, site.getSiteContent(locale).meta.documentTitle);
  assert.ok(page.app.innerHTML.includes(site.getSiteContent(locale).header.languageLabel));
  assert.ok(page.app.innerHTML.includes(`href="${site.latestRelease.dmg}" download`), 'the main download remains available');
};

test('help language switches render guides without starting the homepage scene or reporting a missing hero', async (t) => {
  const page = createPage(t, { pageKind: 'help' });
  for (const locale of ['en', 'zh-Hans', 'ar']) {
    await page.show(locale);
    assert.equal(page.document.documentElement.lang, locale);
    assert.equal(page.document.documentElement.dir, locales.localeDirection(locale));
    assert.equal(page.document.title, site.getSiteContent(locale).help.title + ' · zisla');
    assert.ok(page.app.innerHTML.includes('id="guide-clipboard"'));
    assert.ok(page.app.innerHTML.includes(`href="./?lang=${locale}#download"`));
    assert.equal(page.warnings.length, 0, `${locale}: a help page has no hero by design`);
    assert.equal(page.attempts(), 0);
    assert.equal(heroCanvases(page).length, 0);
    assert.equal(liveResources(page), 0);
    assert.equal(page.frames.size, 0);
  }
});

test('each route loads only the page modules it renders', async (t) => {
  const home = createPage(t);
  await home.show('en');
  assert.deepEqual(home.pageModuleImports(), ['homePage', 'changelog']);
  assert.ok(home.app.innerHTML.includes('class="hero"'));

  const help = createPage(t, { pageKind: 'help' });
  await help.show('en');
  assert.deepEqual(help.pageModuleImports(), ['helpPage']);
  assert.ok(help.app.innerHTML.includes('class="help-page"'));
});

test('rapid locale switches discard stale page module imports', async (t) => {
  const page = createPage(t, { deferPageModuleImport: true });
  const staleRender = page.show('en');
  await page.waitForPageModuleImports(2);
  const latestRender = page.show('ar');
  await page.waitForPageModuleImports(4);

  page.completePageModuleImport(2);
  page.completePageModuleImport(3);
  await latestRender;
  assertStaticPage(page, 'ar');

  page.completePageModuleImport(0);
  page.completePageModuleImport(1);
  await staleRender;
  assertStaticPage(page, 'ar');
  assert.equal(page.pageModuleImports().length, 4);
});

test('a stale page import failure cannot replace the newer pending route', async (t) => {
  const page = createPage(t, { deferPageModuleImport: true });
  const staleRender = page.show('en');
  await page.waitForPageModuleImports(2);
  const latestRender = page.show('ar');
  await page.waitForPageModuleImports(4);

  page.completePageModuleImport(1);
  page.failPendingPageModuleImport(0);
  await staleRender;
  assert.equal(page.app.children.length, 0);

  page.completePageModuleImport(2);
  page.completePageModuleImport(3);
  await latestRender;
  assertStaticPage(page, 'ar');
});

test('a failed page chunk leaves the currently rendered page mounted', async (t) => {
  const page = createPage(t);
  await page.show('en');
  const currentMarkup = page.app.innerHTML;
  page.failPageModuleImports();

  await assert.doesNotReject(page.show('ar'));
  assert.equal(page.app.innerHTML, currentMarkup);
  assert.equal(page.document.documentElement.lang, 'en');
});

test('a failed initial page chunk shows a recoverable error state', async (t) => {
  const page = createPage(t);
  page.failPageModuleImports();

  for (const locale of locales.siteLocales) {
    await assert.doesNotReject(page.show(locale));
    const errorPage = page.app.children[0];
    const copy = site.getSiteContent(locale).pageLoadError;

    assert.equal(errorPage?.className, 'page-load-error');
    assert.equal(errorPage.children[0].textContent, copy.message, locale);
    assert.equal(errorPage.children[1].textContent, copy.reloadLabel, locale);
    assert.equal(page.document.documentElement.lang, locale);
  }

  page.clickRetry();
  assert.equal(page.reloadCount(), 1);
});

test('a failed initial help page chunk shows a recoverable error state', async (t) => {
  const page = createPage(t, { pageKind: 'help' });
  page.failPageModuleImports();

  await assert.doesNotReject(page.show('en'));

  const errorPage = page.app.children[0];
  const copy = site.getSiteContent('en').pageLoadError;
  assert.deepEqual(page.pageModuleImports(), ['helpPage']);
  assert.equal(errorPage?.className, 'page-load-error');
  assert.equal(errorPage.children[0].textContent, copy.message);
  assert.equal(errorPage.children[1].textContent, copy.reloadLabel);
  assert.equal(page.document.documentElement.lang, 'en');

  page.clickRetry();
  assert.equal(page.reloadCount(), 1);
});

test('a failed default catalog shows a recoverable fallback without rejecting', async (t) => {
  for (const [locale, failedCatalogs] of [
    [locales.defaultLocale, [locales.defaultLocale]],
    ['ar', ['ar', locales.defaultLocale]],
  ]) {
    const page = createPage(t, { failedCatalogs });
    await assert.doesNotReject(page.show(locale));

    const errorPage = page.app.children[0];
    assert.equal(errorPage?.className, 'page-load-error');
    assert.equal(errorPage.children[0].textContent, '页面无法加载。请重新加载。');
    assert.equal(errorPage.children[1].textContent, '重新加载');
    assert.equal(page.document.documentElement.lang, locales.defaultLocale);
  }
});

test('a failed non-default catalog renders the available default locale', async (t) => {
  const page = createPage(t, { failedCatalogs: ['ar'] });
  await assert.doesNotReject(page.show('ar'));

  assertStaticPage(page, locales.defaultLocale);
  assert.match(page.app.innerHTML, /class="hero"/);
  assert.doesNotMatch(page.app.innerHTML, /class="page-load-error"/);
});

test('a failed language selection keeps the rendered locale and its preference', async (t) => {
  const page = createPage(t, { failedCatalogs: [locales.defaultLocale] });
  await page.show('en');

  await page.changeLocale(locales.defaultLocale);

  assertStaticPage(page, 'en');
  assert.equal(page.selectedLocale(), 'en');
  assert.equal(page.savedLocale(), undefined);
  assert.equal(page.window.location.search, '');
});

test('a failed non-default selection persists the rendered fallback locale', async (t) => {
  const page = createPage(t, { failedCatalogs: ['ar'] });
  await page.show('en');

  await page.changeLocale('ar');

  assertStaticPage(page, locales.defaultLocale);
  assert.equal(page.selectedLocale(), locales.defaultLocale);
  assert.equal(page.savedLocale(), locales.defaultLocale);
  assert.equal(page.window.location.search, `?lang=${locales.defaultLocale}`);
});

test('a successful locale selection persists and restores the preference', async (t) => {
  const page = createPage(t);
  await page.show('en');

  await page.changeLocale('ja');

  assertStaticPage(page, 'ja');
  assert.equal(page.selectedLocale(), 'ja');
  assert.equal(page.savedLocale(), 'ja');
  assert.equal(page.window.location.search, '?lang=ja');

  const restarted = createPage(t, { storedLocale: page.savedLocale() });
  assert.equal(restarted.startupLocale(), 'ja');
  await restarted.show(restarted.startupLocale());
  assertStaticPage(restarted, 'ja');
});

test('unavailable WebGL preserves localized content and downloads without attaching a canvas', async (t) => {
  const page = createPage(t, { available: false });
  await assert.doesNotReject(page.show('ar'));
  assertStaticPage(page, 'ar');
  assert.equal(heroCanvases(page).length, 0);
  assert.equal(liveResources(page), 0);
  assert.equal(page.images.length, 0);
  assert.equal(page.frames.size, 0);
  assert.equal(page.document.count('visibilitychange'), 0);
  assert.equal(page.window.count('resize'), 1);
  assert.equal(page.media.count('change'), 1);
});

test('a failed Three.js chunk leaves the localized homepage usable', async (t) => {
  const page = createPage(t, { importError: new Error('chunk request failed') });
  await assert.doesNotReject(page.show('zh-Hans'));
  assertStaticPage(page, 'zh-Hans');
  assert.equal(heroCanvases(page).length, 0);
  assert.equal(liveResources(page), 0);
  assert.equal(page.attempts(), 0);
});

test('a scene whose hero was replaced during the lazy load is discarded', async (t) => {
  const page = createPage(t, { deferImport: true });
  const render = page.show('ar');
  await page.waitForThreeImport();
  page.disconnectHero();
  page.completeThreeImport();
  await render;
  assertStaticPage(page, 'ar');
  assert.equal(page.attempts(), 0);
  assert.equal(heroCanvases(page).length, 0);
  assert.equal(liveResources(page), 0);
});

test('rapid locale switches discard stale scene imports and create only the latest scene', async (t) => {
  const page = createPage(t, { deferImport: true });
  const staleRender = page.show('zh-Hans');
  await page.waitForThreeImport(1);
  const latestRender = page.show('ar');
  await page.waitForThreeImport(2);

  page.completeThreeImport(0);
  await staleRender;
  assert.equal(page.attempts(), 0);
  assert.equal(heroCanvases(page).length, 0);
  assert.equal(liveResources(page), 0);

  page.completeThreeImport(1);
  await latestRender;
  assertStaticPage(page, 'ar');
  assert.equal(page.attempts(), 1);
  assert.equal(heroCanvases(page).length, 1);
});

test('switching to the help route disposes the active scene and invalidates a pending import', async (t) => {
  const page = createPage(t);
  await page.show('en');
  assert.equal(heroCanvases(page).length, 1);
  assert.ok(liveResources(page) > 0);

  page.document.documentElement.dataset.page = 'help';
  await page.show('fr');
  assert.equal(page.document.title, site.getSiteContent('fr').help.title + ' · zisla');
  assert.match(page.app.innerHTML, /class="help-page"/);
  assert.equal(heroCanvases(page).length, 0);
  assert.equal(liveResources(page), 0);
  assert.equal(page.renderers[0].disposals, 1);
  assert.equal(page.renderers[0].contextLosses, 1);
});

test('a pending home import cannot attach a scene after switching to the help route', async (t) => {
  const page = createPage(t, { deferImport: true });
  const homeRender = page.show('en');
  await page.waitForThreeImport();

  page.document.documentElement.dataset.page = 'help';
  await page.show('fr');
  page.completeThreeImport();
  await homeRender;

  assert.equal(page.document.title, site.getSiteContent('fr').help.title + ' · zisla');
  assert.match(page.app.innerHTML, /class="help-page"/);
  assert.equal(page.attempts(), 0);
  assert.equal(heroCanvases(page).length, 0);
  assert.equal(liveResources(page), 0);
});

test('repeated denied language switches do not accumulate surfaces, listeners, or animation work', async (t) => {
  const page = createPage(t, { available: false });
  for (const locale of [...locales.siteLocales, ...locales.siteLocales].reverse()) {
    await page.show(locale);
    assertStaticPage(page, locale);
    assert.equal(heroCanvases(page).length, 0, locale);
    assert.equal(liveResources(page), 0, locale);
    assert.equal(page.frames.size, 0, locale);
    assert.equal(page.document.count('visibilitychange'), 0, locale);
    assert.equal(page.window.count('site-theme-change'), 0, locale);
  }
  assert.equal(page.attempts(), 34);
});

test('a later available context recovers one scene and its disposal releases every resource once', async (t) => {
  const page = createPage(t, { available: false, reducedMotion: false });
  await page.show('zh-Hans');
  await page.show('ar');
  page.capability.available = true;
  await page.show('en');
  page.flushFrame();
  assertStaticPage(page, 'en');
  assert.equal(page.renderers.length, 1);
  assert.equal(heroCanvases(page).length, 1);
  assert.equal(liveResources(page), 5);
  assert.equal(page.frames.size, 1);
  const renderer = page.renderers[0];
  assert.ok(renderer.renders.length > 0);
  assert.ok(renderer.renders.at(-1).scene.children.some((child) => child.isPoints));
  const image = page.images[0];
  image.onload();
  page.dispose();
  page.flushFrame();
  assert.equal(heroCanvases(page).length, 0);
  assert.equal(page.frames.size, 0);
  assert.equal(renderer.disposals, 1);
  assert.equal(renderer.contextLosses, 1);
  assert.equal(renderer.renders.at(-1).scene.children.length, 0);
  assert.equal(image.onload, null);
  assert.equal(image.onerror, null);
  assert.ok([...page.resources.values()].every((count) => count === 1));
  assert.equal(page.document.count('visibilitychange'), 0);
  assert.equal(page.window.count('resize'), 1);
  assert.equal(page.window.count('site-theme-change'), 0);
  assert.equal(page.media.count('change'), 1);
});

test('denial after an active locale removes the old scene and permits a fresh recovery', async (t) => {
  const page = createPage(t);
  await page.show('en');
  const first = page.renderers[0];
  page.capability.available = false;
  await page.show('ar');
  assertStaticPage(page, 'ar');
  assert.equal(first.disposals, 1);
  assert.equal(heroCanvases(page).length, 0);
  assert.equal(liveResources(page), 0);
  page.capability.available = true;
  await page.show('zh-Hans');
  assert.equal(page.renderers.length, 2);
  assert.equal(heroCanvases(page).length, 1);
  assert.equal(liveResources(page), 5);
  assert.equal(page.document.count('visibilitychange'), 1);
  assert.equal(page.media.count('change'), 2);
});

test('initialization errors after context creation clean up the renderer and keep the page usable', async (t) => {
  const setupError = new Error('renderer size setup failed');
  const page = createPage(t, { setupError });
  const unhandledRejections = [];
  const onUnhandledRejection = (reason) => unhandledRejections.push(reason);
  process.on('unhandledRejection', onUnhandledRejection);
  try {
    page.start('en');
    await new Promise((resolve) => setImmediate(resolve));
  } finally {
    process.off('unhandledRejection', onUnhandledRejection);
  }
  assertStaticPage(page, 'en');
  assert.deepEqual(unhandledRejections, []);
  assert.equal(page.warnings.length, 0);
  assert.equal(page.renderers.length, 1);
  assert.equal(page.renderers[0].disposals, 1);
  assert.equal(page.renderers[0].contextLosses, 1);
  assert.equal(heroCanvases(page).length, 0);
  assert.equal(liveResources(page), 0);
});

test('a late scene initialization error releases allocated resources and listeners without an unhandled rejection', async (t) => {
  const page = createPage(t, { renderError: new Error('initial scene render failed') });
  const unhandledRejections = [];
  const onUnhandledRejection = (reason) => unhandledRejections.push(reason);
  process.on('unhandledRejection', onUnhandledRejection);
  try {
    page.start('en');
    await new Promise((resolve) => setImmediate(resolve));
  } finally {
    process.off('unhandledRejection', onUnhandledRejection);
  }

  assertStaticPage(page, 'en');
  assert.deepEqual(unhandledRejections, []);
  assert.equal(page.warnings.length, 0);
  assert.equal(page.renderers.length, 1);
  assert.equal(page.renderers[0].disposals, 1);
  assert.equal(page.renderers[0].contextLosses, 1);
  assert.equal(heroCanvases(page).length, 0);
  assert.equal(page.resources.size, 5);
  assert.equal(liveResources(page), 0);
  assert.deepEqual([...page.resources.values()], [1, 1, 1, 1, 1]);
  assert.equal(page.images[0].onload, null);
  assert.equal(page.images[0].onerror, null);
  assert.equal(page.window.count('resize'), 1);
  assert.equal(page.window.count('site-theme-change'), 0);
  assert.equal(page.document.count('visibilitychange'), 0);
  assert.equal(page.media.count('change'), 1);
});

test('normal scenes keep a single animation task across hidden and reduced-motion transitions', async (t) => {
  const page = createPage(t, { reducedMotion: false });
  await page.show('en');
  page.flushFrame();
  assert.equal(page.frames.size, 1);
  const renderer = page.renderers[0];
  const timer = page.timers[0];
  page.setHidden(true);
  const hiddenRenders = renderer.renders.length;
  page.setHidden(true);
  page.setReducedMotion(true);
  page.window.dispatchEvent(new Event('site-theme-change'));
  page.window.innerWidth = 640;
  page.window.dispatchEvent(new Event('resize'));
  page.images[0].onload();
  page.flushFrame();
  assert.equal(renderer.renders.length, hiddenRenders);
  assert.equal(page.frames.size, 0);
  assert.deepEqual(renderer.size, [640, 800]);
  page.setHidden(false);
  assert.equal(timer.delta, 0, 'resuming a hidden page must not inherit its elapsed time');
  assert.equal(renderer.renders.length, hiddenRenders + 1);
  assert.equal(page.frames.size, 0);
  page.setReducedMotion(false);
  page.flushFrame();
  assert.equal(page.frames.size, 1);
  assert.equal(liveResources(page), 5);
});

test('a fully faded hero skips logo particle updates and buffer uploads', async (t) => {
  const page = createPage(t, { reducedMotion: false, initialScroll: 800, heroHeight: 1000 });
  await page.show('en');
  page.images[0].onload();
  page.flushFrame();

  const logoParticles = page.renderers[0].renders.at(-1).scene.children
    .find((child) => child.isPoints && child.geometry.attributes.position.array.length === 3);
  assert.ok(logoParticles, 'the fixture contains a sampled logo particle');
  assert.equal(logoParticles.material.opacity, 0);
  assert.equal(logoParticles.visible, false, 'the renderer skips drawing a transparent logo');
  assert.equal(logoParticles.position.y, 0, 'a faded logo skips scroll displacement');
  const initialVersion = logoParticles.geometry.attributes.position.version;
  page.flushFrame();
  assert.equal(logoParticles.geometry.attributes.position.version, initialVersion,
    'an invisible logo does not upload its position buffer');

  page.setScroll(100);
  page.flushFrame();
  assert.equal(logoParticles.visible, true);
  assert.ok(logoParticles.position.y > 0);
  assert.ok(logoParticles.geometry.attributes.position.version > initialVersion,
    'visible logo particles resume position updates');
});

test('a reduced-motion logo loaded while faded is complete when scrolled back into view', async (t) => {
  const page = createPage(t, { initialScroll: 800, heroHeight: 1000 });
  await page.show('en');
  page.images[0].onload();
  const logo = page.renderers[0].renders.at(-1).scene.children.find((child) => child.geometry.attributes.position.count === 1);
  const positions = logo.geometry.attributes.position;
  assert.equal(positions.version, 0);
  page.setScroll(0);
  assert.ok(positions.getX(0) > 0 && positions.getY(0) > 0, 'static positions reach the sampled logo without an animation');
  const version = positions.version;
  page.setScroll(20);
  assert.equal(positions.version, version, 'scrolling does not rebuild static geometry');
  assert.equal(page.frames.size, 0);
});

test('an offscreen hero cancels rendering and restores its first frame when visible', async (t) => {
  const page = createPage(t, { reducedMotion: false });
  await page.show('en');
  page.images[0].onload();
  page.flushFrame();
  const renderer = page.renderers[0];
  page.setHeroVisible(true);
  assert.equal(page.frames.size, 1, 'initial observer delivery must not start a second loop');
  const visibleRenders = renderer.renders.length;

  page.setHeroVisible(true, false);
  assert.equal(page.frames.size, 0, 'an offscreen hero owns no animation frame');
  page.flushFrame();
  page.window.dispatchEvent(new Event('site-theme-change'));
  page.window.innerWidth = 640;
  page.window.dispatchEvent(new Event('resize'));
  page.setHidden(true);
  page.setHidden(false);
  assert.equal(renderer.renders.length, visibleRenders, 'offscreen events do not draw the hero');
  assert.equal(page.frames.size, 0);

  page.setHeroVisible(true);
  assert.equal(renderer.renders.length, visibleRenders + 1, 're-entry draws immediately without a blank frame');
  assert.equal(page.frames.size, 1, 'visible motion resumes with one scheduled frame');
  assert.equal(page.timers[0].delta, 0);
  const [lateObserver] = page.heroObservers;
  page.dispose();
  assert.equal(page.heroObservers.size, 0);
  lateObserver([{ isIntersecting: true }]);
  assert.equal(page.frames.size, 0);
  assert.equal(page.hero.count('pointermove'), 0);
  assert.equal(page.hero.count('pointerleave'), 0);
  assert.equal(page.pointerMedia.count('change'), 0);
});

test('a page opened below the hero waits for both viewport and tab visibility', async (t) => {
  const page = createPage(t, { reducedMotion: false, initialScroll: 1200 });
  await page.show('en');
  page.images[0].onload();
  page.flushFrame();
  assert.equal(page.frames.size, 0);
  const renderer = page.renderers[0];
  assert.equal(renderer.renders.length, 0);
  page.setHidden(true);
  page.setScroll(0);
  page.setHeroVisible(true);
  assert.equal(renderer.renders.length, 0);
  page.setHidden(false);
  assert.equal(renderer.renders.length, 1);
  assert.equal(page.frames.size, 1);
});

test('hero pointer parallax ignores reduced motion and coarse pointers', async (t) => {
  const page = createPage(t, { reducedMotion: false });
  await page.show('en');
  const camera = page.renderers[0].renders.at(-1).camera;
  const move = (pointerType = 'mouse') => {
    page.hero.dispatchEvent(Object.assign(new Event('pointermove'), { clientX: 1280, clientY: 0, pointerType }));
    page.flushFrame();
  };
  move('touch');
  assert.equal(camera.position.x, 0, 'touch input on a hybrid device does not tilt the scene');
  move();
  assert.ok(camera.position.x > 0 && camera.position.x < 12 && camera.position.y > 0 && camera.position.y < 8,
    'a fine pointer eases towards a small offset');
  page.hero.dispatchEvent(new Event('pointerleave'));
  page.flushFrame();
  assert.equal(camera.position.x, 0);
  move();
  page.setReducedMotion(true);
  assert.equal(camera.position.x, 0);
  assert.equal(camera.position.y, 0);
  move();
  page.window.dispatchEvent(new Event('resize'));
  assert.equal(camera.position.x, 0, 'static redraws ignore pointer input during reduced motion');
  page.setReducedMotion(false);
  page.flushFrame();
  assert.equal(camera.position.x, 0, 'pointer input during reduced motion is not replayed');
  move();
  page.pointerMedia.matches = false;
  page.pointerMedia.dispatchEvent(new Event('change'));
  move();
  assert.equal(camera.position.x, 0, 'switching to a coarse pointer resets parallax');
  page.pointerMedia.matches = true;
  page.pointerMedia.dispatchEvent(new Event('change'));
  move();
  assert.ok(camera.position.x > 0, 'a fine pointer can be reconnected');
});

test('seeded capability failures and browser event churn keep scene resources and tasks bounded', async (t) => {
  const page = createPage(t, { reducedMotion: false });
  let seed = 0x1a1c9211;
  const random = () => { seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0; return seed; };
  for (let step = 0; step < 256; step++) {
    page.capability.available = random() % 4 !== 0;
    page.setHidden(random() % 3 === 0);
    page.setReducedMotion(random() % 3 === 0);
    const locale = locales.siteLocales[random() % locales.siteLocales.length];
    await page.show(locale, true);
    page.window.innerWidth = 320 + random() % 1600;
    page.window.dispatchEvent(new Event('resize'));
    page.window.dispatchEvent(new Event('site-theme-change'));
    page.flushFrame();
    const active = page.capability.available ? 1 : 0;
    const label = `seed 0x1a1c9211, step ${step}`;
    assertStaticPage(page, locale);
    assert.equal(heroCanvases(page).length, active, label);
    assert.equal(liveResources(page), active * 5, label);
    assert.equal(page.renderers.filter((renderer) => renderer.disposals === 0).length, active, label);
    assert.equal(page.window.count('resize'), 1 + active, label);
    assert.equal(page.document.count('visibilitychange'), active, label);
    assert.equal(page.media.count('change'), 1 + active, label);
    assert.equal(page.frames.size, active && !page.document.hidden && !page.media.matches ? 1 : 0, label);
    assert.ok([...page.resources.values()].every((count) => count <= 1), label);
  }
});

const createRevealElement = ({ top, height, isConnected = true }) => {
  const classes = new Set();
  return {
    isConnected,
    classList: {
      add(name) { classes.add(name); },
      remove(name) { classes.delete(name); },
      contains(name) { return classes.has(name); },
    },
    getBoundingClientRect: () => ({ top, height, bottom: top + height }),
  };
};

test('same-locale popstate preserves the WebGL renderer while cross-locale popstate re-renders', async (t) => {
  const scrollCalls = [];
  let page;
  const downloadTarget = {
    scrollIntoView(options) {
      scrollCalls.push(options ? { ...options } : options);
      page.window.scrollY = 2400;
    },
  };
  page = createPage(t, { reducedMotion: false, targets: { download: downloadTarget } });
  await page.show('en');
  assert.equal(page.renderers.length, 1);
  assert.equal(page.renderers[0].disposals, 0);
  assert.equal(page.threeImportCount(), 1);

  page.window.location = new URL('https://example.test/zisla/?lang=en#download');
  page.window.dispatchEvent(new Event('popstate'));
  await new Promise((resolve) => setImmediate(resolve));
  assert.equal(page.document.documentElement.lang, 'en');
  assert.deepEqual(scrollCalls, [{ behavior: 'instant' }]);
  assert.equal(page.progressBar().style.transform, `scaleX(${2400 / (12000 - 800)})`);
  assert.equal(page.renderers.length, 1);
  assert.equal(page.renderers[0].disposals, 0);
  assert.equal(page.threeImportCount(), 1);

  page.window.location = new URL('https://example.test/zisla/?lang=en');
  page.window.dispatchEvent(new Event('popstate'));
  await new Promise((resolve) => setImmediate(resolve));
  assert.equal(scrollCalls.length, 1);
  assert.equal(page.renderers.length, 1);
  assert.equal(page.renderers[0].disposals, 0);

  page.window.location = new URL('https://example.test/zisla/?lang=ja#download');
  page.window.dispatchEvent(new Event('popstate'));
  await page.waitForThreeImport(2);
  await new Promise((resolve) => setImmediate(resolve));
  assert.equal(page.document.documentElement.lang, 'ja');
  assert.deepEqual(scrollCalls, [{ behavior: 'instant' }, { behavior: 'instant' }]);
  assert.equal(page.renderers.length, 2);
  assert.equal(page.renderers[0].disposals, 1);
});

test('tall reveal containers become visible with threshold 0 on short viewports', async (t) => {
  const extensionList = createRevealElement({ top: 750, height: 7000 });
  const page = createPage(t, { available: false, reducedMotion: false, revealItems: [extensionList] });
  page.window.innerHeight = 390;
  await page.show('en');
  page.flushFrame();

  const revealObserver = page.observers.find((observer) => observer.options?.rootMargin === '0px 0px -60px 0px');
  assert.ok(revealObserver, 'reveal observer should be created');
  assert.equal(revealObserver.options.threshold, 0);
  assert.deepEqual(revealObserver.observed, [extensionList]);

  // Simulate the -60px bottom rootMargin on a 390px viewport (visible ratio 130 / 7000 ~= 0.019 < 0.08).
  const rootHeight = 390 - 60;
  const top = 200;
  const height = 7000;
  const visibleHeight = Math.max(0, Math.min(rootHeight, top + height) - Math.max(0, top));
  const ratio = visibleHeight / height;
  if (ratio > 0 && ratio >= revealObserver.options.threshold) {
    revealObserver.callback([{
      target: extensionList,
      isIntersecting: true,
      boundingClientRect: { top, height, bottom: top + height },
    }]);
  }
  assert.equal(extensionList.classList.contains('visible'), true);
});

test('bindReveals cancels queued frames on rapid re-renders and skips detached elements', async (t) => {
  const firstItem = createRevealElement({ top: 1200, height: 200 });
  const secondItem = createRevealElement({ top: 1200, height: 200 });
  const revealItems = [firstItem];
  const page = createPage(t, { available: false, reducedMotion: false, revealItems });

  page.bindReveals();
  assert.equal(page.frames.size, 1);
  const [firstFrameId] = page.frames.keys();

  firstItem.isConnected = false;
  revealItems.splice(0, revealItems.length, secondItem);
  page.bindReveals();
  assert.equal(page.frames.size, 1);
  assert.ok(page.cancelledFrames.includes(firstFrameId));

  page.flushFrame();
  const revealObservers = page.observers.filter((observer) => observer.options?.rootMargin === '0px 0px -60px 0px');
  assert.ok(revealObservers.every((observer) => !observer.observedHistory.includes(firstItem)));
  assert.deepEqual(revealObservers.at(-1).observedHistory, [secondItem]);

  const detachedItem = createRevealElement({ top: 1200, height: 200, isConnected: true });
  revealItems.splice(0, revealItems.length, detachedItem);
  page.bindReveals();
  detachedItem.isConnected = false;
  page.flushFrame();
  assert.deepEqual(page.observers.at(-1).observedHistory, []);
  assert.equal(detachedItem.classList.contains('visible'), false);
});
