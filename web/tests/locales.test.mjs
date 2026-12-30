import assert from 'node:assert/strict';
import test from 'node:test';
import { existsSync, readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import vm from 'node:vm';
import {
  defaultLocale,
  isSiteLocale,
  localeDirection,
  localeNativeNames,
  localeStorageKey,
  matchLocale,
  openGraphLocales,
  resolvePreferredLocale,
  siteLocales,
} from '../src/locales.ts';

import { registerViteSourceResolver } from './helpers/vite-source-resolver.mjs';
import { registerPageModules } from './helpers/page-modules.mjs';

// Catalog imports use Vite's extensionless resolution; keep the test on that same source path.
registerViteSourceResolver(new URL('../src/', import.meta.url));

const site = await import('../src/content.ts');
for (const locale of siteLocales) await site.loadSiteContent(locale);
const stylesSource = readFileSync(new URL('../src/styles.css', import.meta.url), 'utf8');
const motionStyles = [...stylesSource.matchAll(/@media \(prefers-reduced-motion: no-preference\) \{([\s\S]*?)\n\}/g)]
  .map((match) => match[1]).join('\n');

const changedFeatureIds = [
  'floatingIsland', 'dailyBriefing', 'userCare', 'contextNotes', 'recording', 'permissions', 'capture', 'pdf',
  'imageTools', 'audioTools', 'lockScreen', 'agentChat', 'orbit', 'localPlugins', 'commandPalette',
];
const english = site.getSiteContent('en');
// Read authored overrides before createCatalog can silently merge missing fields from English.
const authoredCatalogs = new Map(siteLocales.map((locale) => {
  const source = readFileSync(new URL(`../src/i18n/${locale}.ts`, import.meta.url), 'utf8');
  const name = source.match(/export const (\w+)/)[1];
  const script = stripTypeScriptTypes(source).replace(/^import .*;$/gm, '').replace('export const', 'const');
  return [locale, vm.runInNewContext(`${script}\n${name}`, { createCatalog: (value) => value })];
}));
const escapedText = (value) => value.replace(/[&<>"']/g, (character) => ({
  '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;',
}[character]));
const mainSource = readFileSync(new URL('../src/main.ts', import.meta.url), 'utf8');
const iconNames = mainSource.match(/const siteIcons = \{([\s\S]*?)\};/)[1].match(/\w+/g);
const renderSource = stripTypeScriptTypes(mainSource.slice(mainSource.indexOf('const app = ')))
  .replaceAll("import('./helpPage')", "loadPageModule('helpPage')")
  .replaceAll("import('./homePage')", "loadPageModule('homePage')")
  .replaceAll("import('./changelog')", "loadPageModule('changelog')")
  .replace('void showLocale(currentLocale);', '');

const renderInMemory = (locale, releases = site.changelogEntries, runtimeNodes = {}, options = {}) => {
  const classList = { add() {}, remove() {}, toggle() {} };
  const node = () => ({ style: {}, dataset: {}, classList, setAttribute(name, value) { this[name] = value; }, append() {} });
  const app = { ...node(), innerHTML: '' };
  const metadata = [];
  const document = {
    documentElement: { ...node(), dataset: { page: options.page }, scrollHeight: options.scrollHeight ?? 800 },
    body: node(),
    head: { querySelector: () => null, append: (element) => metadata.push(element) },
    querySelector: (selector) => selector === '#app' ? app : runtimeNodes[selector] ?? null,
    querySelectorAll: (selector) => options.selectors?.[selector] ?? [],
    getElementById: (id) => options.targets?.[id] ?? null,
    createElement: node,
    startViewTransition: options.startViewTransition,
  };
  const navigations = [];
  const location = new URL(options.url ?? `https://example.test/zisla/${options.page === 'help' ? 'help.html' : ''}`);
  location.replace = (address) => navigations.push(new URL(address, location));
  const window = {
    location,
    history: {
      replaceState(_state, _title, address) { window.location = new URL(address, window.location); },
      pushState(_state, _title, address) { window.location = new URL(address, window.location); },
    },
    localStorage: { getItem: () => options.storedLocale ?? null, setItem(key, value) { this[key] = value; } },
    matchMedia: (query) => ({
      matches: query.includes('reduced-motion') ? options.reducedMotion ?? true : query.includes('min-width') && !!options.desktop,
      addEventListener() {},
    }),
    addEventListener(event, listener) { options.windowHandlers?.set(event, listener); },
    dispatchEvent() {},
    innerHeight: 800,
    scrollY: 0,
    pageYOffset: 0,
    requestAnimationFrame(callback) { callback(); },
    scrollTo({ top }) { window.scrollY = top; },
  };
  const context = vm.createContext({
    ...site,
    defaultLocale, isSiteLocale, localeDirection, localeNativeNames, localeStorageKey,
    openGraphLocales, resolvePreferredLocale, siteLocales,
    changelogEntries: releases,
    getSiteContent: options.getSiteContent ?? site.getSiteContent,
    supportedAITools: options.supportedAITools ?? site.supportedAITools,
    document, window, navigator: { languages: [] }, Event, URL, URLSearchParams, DOMException,
    reportError: options.reportError,
    IntersectionObserver: class { observe() {} unobserve() {} disconnect() {} },
    ...Object.fromEntries(iconNames.map((name) => [name, {}])),
    createIcons() {},
  });
  registerPageModules(context, new URL('../src/', import.meta.url));
  context.loadPageModule = (specifier) => Promise.resolve(vm.runInContext({
    changelog: '({ setupChangelogPagination })',
    helpPage: '({ renderHelp })',
    homePage: '({ getZislactlCommand, renderHome })',
  }[specifier], context));
  context.pageModules = options.page === 'help'
    ? { kind: 'help', renderHelp: vm.runInContext('renderHelp', context) }
    : {
        kind: 'home',
        getZislactlCommand: vm.runInContext('getZislactlCommand', context),
        renderHome: vm.runInContext('renderHome', context),
        setupChangelogPagination: vm.runInContext('setupChangelogPagination', context),
      };
  vm.runInContext(renderSource, context);
  vm.runInContext(`renderSite(${JSON.stringify(locale)}, pageModules)`, context);
  return { html: app.innerHTML, document, metadata, window, context, navigations };
};

const renderHelpInMemory = (locale, releases = site.changelogEntries, runtimeNodes = {}, options = {}) =>
  renderInMemory(locale, releases, runtimeNodes, { ...options, page: 'help' });

const themePage = (options) => {
  const buttons = Object.fromEntries(site.themeModes.map((mode) => [mode, {
    dataset: { themeMode: mode },
    addEventListener(event, listener) { this[event] = listener; },
    setAttribute(name, value) { this[name] = value; },
  }]));
  const nodes = Object.fromEntries(site.themeModes.map((mode) => [`[data-theme-mode="${mode}"]`, buttons[mode]]));
  const page = renderInMemory('en', site.changelogEntries, nodes, {
    selectors: { '[data-theme-mode]': Object.values(buttons) }, reducedMotion: false, ...options,
  });
  return { ...page, buttons };
};

test('rapid theme changes handle a skipped transition and apply the last mode even on a late callback', async () => {
  const updates = [];
  const skipped = Promise.withResolvers();
  const page = themePage({
    startViewTransition(update) {
      updates.push(update);
      return { ready: updates.length === 1 ? skipped.promise : Promise.resolve(), finished: Promise.resolve() };
    },
  });
  assert.equal(updates.length, 0, 'no transition during initialization');
  page.buttons.light.click();
  page.buttons.dark.click();
  assert.equal(updates.length, 2);
  skipped.reject(new DOMException('Transition was skipped', 'AbortError'));
  for (const update of updates.reverse()) update();
  await new Promise((resolve) => setImmediate(resolve));
  assert.equal(page.document.documentElement.dataset.theme, 'dark');
  assert.equal(page.buttons.dark['aria-pressed'], 'true');
  assert.equal(page.buttons.light['aria-pressed'], 'false');
  assert.equal(page.window.localStorage['zisla.theme-mode'], 'dark');
});

test('theme updates are immediate without transitions and unrelated errors are not swallowed', async () => {
  for (const options of [{}, { reducedMotion: true, startViewTransition: () => assert.fail('motion is disabled') }]) {
    const page = themePage(options);
    page.buttons.dark.click();
    assert.equal(page.document.documentElement.dataset.theme, 'dark');
    assert.equal(page.buttons.dark['aria-pressed'], 'true');
  }
  const error = new TypeError('unexpected failure');
  const page = themePage({ startViewTransition() { throw error; } });
  assert.throws(() => page.buttons.dark.click(), error);
  const reported = [];
  const failed = themePage({
    startViewTransition: () => ({ ready: Promise.reject(error) }),
    reportError: (reason) => reported.push(reason),
  });
  failed.buttons.dark.click();
  await new Promise((resolve) => setImmediate(resolve));
  assert.deepEqual(reported, [error], 'unexpected snapshot failures reach the browser error handler');
});

test('card colors respond independently of staggered reveals, with mirrored arrows and motion-only presses', () => {
  const reveal = motionStyles.match(/\.reveal-ready \.reveal-step\s*\{([^}]+)\}/)[1];
  assert.match(reveal, /transition:[^;]*opacity [^;]*transform [^;]*background-color [^;]*color /);
  assert.doesNotMatch(motionStyles, /\.reveal-step\s*\{[^}]*transition-delay:/, 'hover colors should not wait for the reveal delay');
  assert.match(motionStyles, /\.doc-link:is\(:hover, :focus-visible\) svg\s*\{[^}]*translate: var\(--arrow-shift, 3px\) -3px/);
  assert.match(stylesSource, /html\[dir="rtl"\] \.doc-link svg\s*\{[^}]*scale: -1 1;[^}]*--arrow-shift: -3px;/);
  assert.match(motionStyles, /:is\(\.button, \.header-cta, button:enabled\):active\s*\{[^}]*transform: scale\(0\.\d+\)/);
  assert.doesNotMatch(stylesSource.replace(motionStyles, ''), /:active\s*\{[^}]*transform: scale/);
});

test('mobile navigation animates without removing closed links from rendering', () => {
  const mobileNav = stylesSource.match(/@media \(max-width: 1199px\) \{([\s\S]*?)\.nav-link/)[1];
  assert.match(motionStyles, /\.nav\s*\{\s*transition: opacity [^;]+transform [^;]+visibility [^;]+;/);
  assert.match(mobileNav, /visibility:\s*hidden/);
  assert.match(mobileNav, /opacity:\s*0/);
  assert.match(mobileNav, /transform:\s*translateY\(-8px\)/);
  assert.match(mobileNav, /pointer-events:\s*none/);
  assert.doesNotMatch(mobileNav, /display:\s*none/);
  assert.match(mobileNav, /\.nav\.is-open\s*\{[\s\S]*?visibility:\s*visible;[\s\S]*?pointer-events:\s*auto;/);
});

test('mobile navigation keeps aria state and restores focus on Escape', () => {
  let open = false;
  const nav = {
    classList: {
      contains: (name) => name === 'is-open' && open,
      toggle(name, value) { if (name === 'is-open') open = value; },
    },
  };
  const toggle = {
    attributes: {}, listeners: new Map(),
    classList: { toggle() {} },
    setAttribute(name, value) { this.attributes[name] = value; },
    addEventListener(event, listener) { this.listeners.set(event, listener); },
    focusCount: 0,
    focus() { this.focusCount++; },
  };
  const handlers = new Map();
  renderInMemory('ar', site.changelogEntries, { '.nav': nav, '.nav.is-open': nav, '.menu-toggle': toggle }, {
    windowHandlers: handlers,
  });

  assert.equal(nav.inert, true, 'closed menu links are outside the tab order');
  toggle.listeners.get('click')();
  assert.equal(open, true);
  assert.equal(nav.inert, false);
  assert.equal(toggle.attributes['aria-expanded'], 'true');
  handlers.get('keydown')({ key: 'Escape' });
  assert.equal(open, false);
  assert.equal(nav.inert, true, 'links leave the tab order before the exit transition finishes');
  assert.equal(toggle.attributes['aria-expanded'], 'false');
  assert.equal(toggle.focusCount, 1, 'Escape returns keyboard focus to the menu button');
  renderInMemory('en', site.changelogEntries, { '.nav': nav }, { desktop: true });
  assert.equal(nav.inert, false, 'the desktop navigation remains keyboard accessible');
});

test('help rendering skips homepage-only content and changelog generation', () => {
  const homepageOnly = new Set([
    'hero', 'showcase', 'extensions', 'ai', 'flow', 'download', 'proof', 'faq', 'changelog',
  ]);
  const content = new Proxy(site.getSiteContent(defaultLocale), {
    get(target, key, receiver) {
      assert.ok(!homepageOnly.has(key), `help page must not read homepage content: ${String(key)}`);
      return Reflect.get(target, key, receiver);
    },
  });
  const releases = new Proxy(site.changelogEntries, {
    get(target, key, receiver) {
      assert.ok(!['length', 'map'].includes(key), `help page must not generate changelog content: ${String(key)}`);
      return Reflect.get(target, key, receiver);
    },
  });
  const rendered = renderHelpInMemory(defaultLocale, releases, {}, {
    getSiteContent: () => content,
    supportedAITools: () => assert.fail('help page must not build the homepage AI tool list'),
  });

  assert.match(rendered.html, /class="help-page"/);
  assert.match(rendered.html, /class="section help-section"/);
  assert.doesNotMatch(rendered.html, /class="workflow-module reveal-step"|class="section-progress-link" href="#showcase"/);
});

test('homepage rendering skips help-page content', () => {
  const content = new Proxy(site.getSiteContent(defaultLocale), {
    get(target, key, receiver) {
      assert.notEqual(key, 'help', 'homepage must not construct help-page content');
      return Reflect.get(target, key, receiver);
    },
  });
  const rendered = renderInMemory(defaultLocale, site.changelogEntries, {}, {
    getSiteContent: () => content,
  });

  assert.match(rendered.html, /class="hero"/);
  assert.match(rendered.html, /class="section changelog-section"/);
  assert.doesNotMatch(rendered.html, /class="help-page"|class="user-guide/);
});

test('homepage reuses the supported AI tool list for both rendered sections', () => {
  let calls = 0;
  const rendered = renderInMemory(defaultLocale, site.changelogEntries, {}, {
    supportedAITools: () => {
      calls += 1;
      return site.supportedAITools();
    },
  });

  assert.equal(calls, 1);
  assert.match(rendered.html, /class="marquee marquee-tools"/);
  assert.match(rendered.html, /class="tool-list"/);
});

test('an empty release list renders no page controls or release cards', () => {
  const { html } = renderInMemory(defaultLocale, []);

  assert.match(html, /class="changelog-timeline reveal-sequence"><\/ol>/);
  assert.match(html, /<dd>00<\/dd>/);
  assert.doesNotMatch(html, /class="changelog-pager|class="changelog-release /);
});

const strings = (value, path) => {
  if (typeof value === 'string') return [[path, value]];
  return Object.entries(value).flatMap(([key, child]) => strings(child, `${path}.${key}`));
};

const updatedStrings = (content) => [
  ['showcase.summaryLede', content.showcase.summaryLede],
  ['extensions.features.aiManagement.description', content.extensions.features.aiManagement.description],
  ...changedFeatureIds.flatMap((id) => strings(content.extensions.features[id], `extensions.features.${id}`)),
  ...strings(content.showcase.modules.volumeMixer, 'showcase.modules.volumeMixer'),
  ...['aiMonitor', 'keyboardSound', 'mail', 'system', 'download', 'clipboard', 'quickNotes', 'shelf', 'agenda', 'toolbox', 'dashboard'].map((id) =>
    [`showcase.modules.${id}.caption`, content.showcase.modules[id].caption]),
  ...['shelf', 'aiMonitor', 'agenda', 'clipboard'].flatMap((id) => strings(content.showcase.modules[id].points, `showcase.modules.${id}.points`)),
  ['showcase.modules.keyboardSound.points.2', content.showcase.modules.keyboardSound.points[2]],
  ...['windowPreviews', 'capture', 'pet', 'copyAssistant'].flatMap((id) =>
    ['description', 'detail'].map((field) =>
      [`extensions.features.${id}.${field}`, content.extensions.features[id][field]])),
  ...['recording', 'permissions'].map((id) =>
    [`extensions.features.${id}.description`, content.extensions.features[id].description]),
  ...['media', 'recommendedTools', 'voice', 'browserDownloads'].map((id) =>
    [`extensions.features.${id}.description`, content.extensions.features[id].description]),
  ['meta.description', content.meta.description],
  ['meta.ogDescription', content.meta.ogDescription],
  ['extensions.lede', content.extensions.lede],
  ...['eyebrow', 'title', 'lede', 'summaryMono', 'summaryLede', 'toolsLede', 'boundariesHeading', 'privacyPoints', 'bridgeLede']
    .flatMap((field) => strings(content.ai[field], `ai.${field}`)),
  ['flow.steps.trigger.desc', content.flow.steps.trigger.desc],
  ...strings(content.developers.performancePoints, 'developers.performancePoints'),
  ['download.copy', content.download.copy],
  ['faq.items.permissions.answer', content.faq.items.permissions.answer],
  ['faq.items.storage.answer', content.faq.items.storage.answer],
  ['faq.items.network.answer', content.faq.items.network.answer],
  ['faq.items.multiDisplay.answer', content.faq.items.multiDisplay.answer],
  ...strings(content.changelog.releaseNotes['v0.1.20'], 'changelog.releaseNotes.v0.1.20'),
  ...strings(content.changelog.releaseNotes['v0.1.21'], 'changelog.releaseNotes.v0.1.21'),
  ...strings(content.changelog.releaseNotes['v0.1.22'], 'changelog.releaseNotes.v0.1.22'),
  ...strings(content.changelog.releaseNotes['v0.1.23'], 'changelog.releaseNotes.v0.1.23'),
  ...strings(content.changelog.releaseNotes['v0.1.24'], 'changelog.releaseNotes.v0.1.24'),
  ...strings(content.changelog.releaseNotes['v0.1.25'], 'changelog.releaseNotes.v0.1.25'),
  ...strings(content.changelog.releaseNotes['v0.1.26'], 'changelog.releaseNotes.v0.1.26'),
  ...strings(content.changelog.releaseNotes['v0.1.27'], 'changelog.releaseNotes.v0.1.27'),
  ...strings(content.changelog.releaseNotes[site.latestRelease.version], 'changelog.releaseNotes.' + site.latestRelease.version),
  ...strings(content.film, 'film'),
  ...strings(content.help, 'help'),
  ['header.navItems.help', content.header.navItems.help],
];

test('source coverage and advanced settings are authored across all 17 locales', () => {
  assert.match(english.showcase.summaryLede, /current source.*not yet released.*installed version.*release notes/);
  assert.match(english.help.guides.ai.steps[5], /installed CLIs with supported version checks.*Symlink.*File copy.*Sync Skills Now.*off in new configurations/);
  assert.match(english.help.preferences[6], /Separate.*Merged.*two rows.*both.*Combined Status Icon/);
  assert.match(english.help.preferences[7], /http, https, socks5 or socks5h.*AI CLI commands.*update checks.*dependency components.*recommended-tool.*media downloads.*host and port.*GPT and Codex quota requests/);
  assert.match(english.help.guides.clipboard.steps[7], /Terminal or iTerm.*silent execution.*Copying alone does not execute.*Automation/);
  assert.match(english.extensions.features.aiManagement.description, /auto-updates for installed CLIs with supported version checks.*symlink or file copy/);
  assert.match(english.showcase.modules.system.caption, /Separate, Merged and Combined Status Icon/);
  assert.match(english.showcase.modules.download.caption, /optional proxy.*media downloads.*AI CLI requests.*managed tools/);
  assert.match(english.extensions.features.copyAssistant.description, /Explicit actions.*Terminal or iTerm.*background/);
  const englishArchitecture = readFileSync(new URL('../../mac/Docs/architecture.md', import.meta.url), 'utf8');

  for (const locale of siteLocales) {
    const authored = authoredCatalogs.get(locale);
    const scope = authored.showcase?.summaryLede;
    const skills = authored.help?.guides?.ai?.steps?.[5];
    const monitor = authored.help?.preferences?.[6];
    const proxy = authored.help?.preferences?.[7];
    const shell = authored.help?.guides?.clipboard?.steps?.[7];
    for (const [name, value] of Object.entries({ scope, skills, monitor, proxy, shell })) {
      assert.equal(typeof value, 'string', `${locale}: authored ${name}`);
      assert.ok(value.trim(), `${locale}: nonempty ${name}`);
    }
    assert.ok(authored.help.lede.endsWith(scope), `${locale}: help states the same source coverage`);
    const localization = readFileSync(new URL(
      `../../mac/Resources/Localization/${locale}.lproj/Localizable.strings`, import.meta.url
    ), 'utf8');
    const recordIsland = localization.match(/^"录制 Zisla 灵动岛" = "([^"]+)";/m)?.[1];
    assert.ok(recordIsland && authored.help.guides.capture.steps[2].includes(recordIsland), `${locale}: recording guide uses the app label`);
    for (const key of ['独立', '合并', '合并状态图标']) {
      const label = localization.match(new RegExp('^"' + key + '" = "([^"]+)";', 'm'))?.[1];
      assert.ok(label && monitor.includes(label), `${locale}: uses the app's ${key} label`);
    }
    const root = locale === 'en' || locale === 'zh-Hans' ? '' : `docs/locales/${locale}/`;
    const readme = locale === 'zh-Hans' ? 'README.zh-CN.md' : 'README.md';
    for (const path of [root + readme, root + 'mac/' + readme]) {
      const markdown = readFileSync(new URL('../../' + path, import.meta.url), 'utf8');
      for (const copy of [scope, skills, monitor, proxy, shell]) {
        assert.ok(markdown.includes(copy), `${locale}: ${path} retains feature guidance`);
      }
    }
    const architecture = readFileSync(new URL('../../' + root + 'mac/Docs/' +
      (locale === 'zh-Hans' ? 'architecture.zh-CN.md' : 'architecture.md'), import.meta.url), 'utf8');
    for (const name of ['VideoDownloadFaviconStore', 'FocusModeStatusStore.Reader', 'RecordingExportGIFWriter']) {
      const paragraph = architecture.split('\n').find((line) => line.includes('`' + name + '`'));
      assert.ok(paragraph, `${locale}: documents ${name}`);
      if (locale !== 'en') {
        assert.notEqual(paragraph, englishArchitecture.split('\n').find((line) => line.includes('`' + name + '`')),
          `${locale}: translated ${name} documentation`);
      }
    }
  }
});

test('plugin guidance uses the standalone Plugins page and plugin label in all languages', () => {
  const disabledComputerUse = {
    'zh-Hans': '没有独立的 Computer Use 后端', 'zh-Hant': '沒有獨立的 Computer Use 後端',
    en: 'no separate Computer Use backend', ja: '独立した Computer Use バックエンドはありません',
    ko: '별도의 Computer Use 백엔드가 없습니다', fr: 'ne dispose pas d’un moteur Computer Use distinct',
    de: 'kein separates Computer-Use-Backend', es: 'no tiene un backend independiente de Computer Use',
    'pt-BR': 'não oferece um back-end independente de Computer Use', it: 'non dispone di un backend Computer Use separato',
    nl: 'geen aparte Computer Use-backend', ru: 'нет отдельного движка Computer Use',
    ar: 'لا يتوفر في هذا التطبيق محرك Computer Use منفصل', th: 'ไม่มีระบบ Computer Use แยกต่างหาก',
    id: 'tidak menyediakan backend Computer Use terpisah', vi: 'không có bộ máy Computer Use riêng',
    tr: 'ayrı bir Computer Use altyapısı yoktur',
  };
  const removedOrbitHandoffs = {
    'zh-Hans': '交给 Glider', 'zh-Hant': '交給 Glider', en: 'previewed handoff to Glider',
    ja: 'プレビュー引き継ぎ', ko: '미리보기 전달', fr: 'transfert avec aperçu',
    de: 'Vorschau-Übergabe', es: 'envío con vista previa', 'pt-BR': 'envio com prévia ao Glider',
    it: 'invio con anteprima', nl: 'voorbeeldoverdracht', ru: 'с предпросмотром в Glider',
    ar: 'تمرير بمعاينة', th: 'ตัวอย่างก่อนส่ง', id: 'pengiriman berpratinjau ke Glider',
    vi: 'chuyển xem trước sang Glider', tr: 'önizlemeli aktarım',
  };
  for (const locale of siteLocales) {
    const table = readFileSync(new URL(`../../mac/Resources/Localization/${locale}.lproj/Localizable.strings`, import.meta.url), 'utf8');
    const description = authoredCatalogs.get(locale).extensions.features.localPlugins.description;
    const root = ['en', 'zh-Hans'].includes(locale) ? '' : `docs/locales/${locale}/`;
    const readme = locale === 'zh-Hans' ? 'README.zh-CN.md' : 'README.md';
    const readmes = [root + readme, root + 'mac/' + readme].map(path =>
      readFileSync(new URL('../../' + path, import.meta.url), 'utf8').split('\n'));
    const guides = readmes.map(lines => lines.find(line => line.includes('mac/Resources/PluginDirectory.json')));
    const home = table.match(/^"首页" = "([^"]+)";/m)?.[1];
    const settings = table.match(/^"设置" = "([^"]+)";/m)?.[1];
    const holdHint = table.match(/^"按住快捷键 1 秒可使用语音，按住 2 秒可打字或使用语音。" = "([^"]+)";/m)?.[1];
    const agent = authoredCatalogs.get(locale).extensions.features.agentChat;
    const orbit = authoredCatalogs.get(locale).extensions.features.orbit;
    const tutorial = authoredCatalogs.get(locale).help.guides.orbit;
    const storage = table.match(/^"对话和归档保存在本机。" = "([^"]+)";/m)?.[1];
    const archived = table.match(/^"已归档的对话" = "([^"]+)";/m)?.[1];
    const title = table.match(/^"智能体对话" = "([^"]+)";/m)?.[1];
    const plugins = table.match(/^"插件" = "([^"]+)";/m)?.[1];
    const island = table.match(/^"灵动岛" = "([^"]+)";/m)?.[1];
    assert.equal(agent.title, 'Luma · ' + title, locale);
    assert.ok(island && agent.description.includes(island), locale);
    assert.ok(plugins && agent.description.includes(plugins), locale);
    assert.equal(agent.detail, storage, locale + ' must describe persistent chats');
    assert.ok(archived && agent.description.includes(archived) && agent.description.includes('Finder'), locale);
    for (const stale of [
      '退出 Zisla 时清除对话', '結束 Zisla 時清除對話', 'Chats clear when Zisla quits',
      'Zisla 終了時にチャットを消去', 'Zisla 종료 시 대화 삭제',
      'Discussions effacées à la fermeture de Zisla', 'Chats werden beim Beenden von Zisla gelöscht',
      'Los chats se borran al salir de Zisla', 'Conversas limpas ao encerrar o Zisla',
      'Le chat si cancellano alla chiusura di Zisla', 'Chats worden gewist bij afsluiten van Zisla',
      'Чаты очищаются при выходе из Zisla', 'تُمسح المحادثات عند إنهاء Zisla',
      'ล้างแชทเมื่อออกจาก Zisla', 'Chat dihapus saat Zisla ditutup',
      'Xóa cuộc trò chuyện khi thoát Zisla', 'Zisla kapatıldığında sohbetler silinir',
    ]) {
      assert.ok(!agent.detail.includes(stale) && !agent.description.includes(stale),
        `${locale} must not keep stale clear-on-quit claim: ${stale}`);
      for (const lines of readmes) {
        assert.ok(!lines.some(line => line.includes(stale)),
          `${locale} README must not keep stale clear-on-quit claim: ${stale}`);
      }
    }
    for (const token of ['15721', '3425', 'OpenAI Responses', 'Glider']) {
      assert.ok(agent.description.includes(token), `${locale} Luma card must document ${token}`);
      assert.ok(tutorial.steps.some(step => step.includes(token)), `${locale} Orbit guide must document ${token}`);
    }
    const agentReadmeLines = readmes.map(lines => lines.find(line => line.includes('dev.zisla.agent-chat')) || '');
    assert.ok([agent.description, ...agentReadmeLines].every(line => line.includes('⌃⇧N')),
      locale + ' must document the default Luma new-chat shortcut');
    const composer = tutorial.steps.find(step => step.includes('⌘D') && step.includes('+'));
    assert.ok(composer && [agent.description, ...agentReadmeLines].every(line => line.includes(composer)),
      locale + ' must keep Luma and Orbit input instructions in sync');
    for (const staleRelay of [
      'claude, codex, gemini, grok, opencode', 'official CLI', '官方账号登录', '官方帳號登入', '官方 CLI',
      'text-only', '纯文字', '純文字', 'テキスト専用', '텍스트 전용', 'texte seul', 'Nur Text', 'solo texto',
      'apenas texto', 'solo testo', 'alleen tekst', 'только текст', 'للنص فقط', 'เฉพาะข้อความ', 'hanya teks',
      'chỉ văn bản', 'yalnızca metin', 'Anthropic Messages', 'Gemini GenerateContent',
    ]) {
      assert.ok(!agent.description.includes(staleRelay), `${locale} Luma card must not keep stale relay claim: ${staleRelay}`);
      assert.ok(!tutorial.steps.some(step => step.includes(staleRelay)), `${locale} Orbit guide must not keep stale relay claim: ${staleRelay}`);
      for (const line of agentReadmeLines) {
        assert.ok(!line.includes(staleRelay), `${locale} README must not keep stale relay claim: ${staleRelay}`);
      }
    }
    assert.ok(orbit && tutorial && orbit.title === tutorial.title, locale + ' must author the Orbit card and guide');
    const desktopActions = tutorial.steps.find(step => step.includes('operate_mac'));
    assert.ok(desktopActions && !desktopActions.includes(disabledComputerUse[locale]) && desktopActions.includes('Computer Use'),
      locale + ' must document built-in Computer Use fallback when Glider is off');
    assert.ok(!orbit.description.includes(removedOrbitHandoffs[locale]),
      locale + ' Orbit card must not offer manual Glider handoff');
    assert.ok(orbit.description.includes('Orbit/bots.sqlite') && tutorial.output.includes('Orbit/bots.sqlite'),
      locale + ' must document Orbit/bots.sqlite');
    assert.ok(tutorial.entry.includes(plugins) && tutorial.entry.includes(island), locale);
    for (const keyword of ['official.json', 'third-party.json', '.md', 'HTTPS', 'Glider']) {
      assert.ok(tutorial.steps.some(step => step.includes(keyword)), locale + ' Orbit guide must include ' + keyword);
    }
    assert.ok(tutorial.shortcuts.includes('⌘D') && tutorial.shortcuts.includes('⌘N'), locale);
    for (const lines of readmes) {
      const guide = lines.find(line => line.includes('dev.zisla.agent-chat'));
      assert.ok(guide?.includes(agent.title) && guide.includes(island) && guide.includes(plugins) && guide.includes(agent.detail),
        locale + ' must document the official chat plugin and chat lifetime');
      const orbitGuide = lines.find(line => line.includes('dev.zisla.orbit'));
      assert.ok(orbitGuide?.includes(orbit.title) && orbitGuide.includes('?lang=' + locale + '#guide-orbit'),
        locale + ' must link to its Orbit guide');
    }
    assert.ok(readmes[1].some(line => line.includes('Orbit/bots') && line.includes('third-party.json')),
      locale + ' must document the local preset directory');
    const glideGuides = readmes.map(lines => lines.find(line => line.includes('Glider') && line.includes('Qwen3-VL 2B')));
    const belowIslandGuidance = {
      ar: 'يظهر حقل الإدخال في المنتصف أسفل الجزيرة الديناميكية.',
      de: 'Das Eingabefeld erscheint mittig unter der Dynamic Island.',
      en: 'The input field appears centered below the Dynamic Island.',
      es: 'El campo de texto aparece centrado debajo de la Isla dinámica.',
      fr: 'Le champ de saisie est centré sous la Dynamic Island.',
      id: 'Kolom input muncul di tengah, tepat di bawah Pulau Dinamis.',
      it: 'Il campo di testo è centrato sotto l’Isola dinamica.',
      ja: '入力欄はダイナミックアイランドの真下に中央揃えで表示されます。',
      ko: '입력란은 다이내믹 아일랜드 바로 아래 중앙에 표시됩니다.',
      nl: 'Het invoerveld staat in het midden onder het Dynamic Island.',
      'pt-BR': 'O campo de texto fica centralizado abaixo da Ilha Dinâmica.',
      ru: 'Поле ввода появляется по центру под панелью «Динамический остров».',
      th: 'ช่องป้อนข้อความจะปรากฏตรงกลางใต้ไดนามิกไอแลนด์',
      tr: 'Giriş alanı Dinamik Ada’nın hemen altında ortalanır.',
      vi: 'Ô nhập liệu nằm ngay bên dưới Đảo động và được căn giữa.',
      'zh-Hans': '输入框在灵动岛下方居中显示。',
      'zh-Hant': '輸入框會置中顯示在動態島下方。',
    };
    assert.equal(new Set(Object.values(belowIslandGuidance)).size, siteLocales.length);
    const belowIsland = belowIslandGuidance[locale];
    assert.ok(belowIsland && [description, ...glideGuides].every(text => text?.includes(belowIsland)),
      locale + ' must document the centered below-island Glider input field');
    assert.ok(renderInMemory(locale).html.includes(escapedText(belowIsland)),
      locale + ' renders centered below-island Glider guidance');
    const predictionGuidance = {
      ar: 'يتوقع حقل الإدخال الإجراء التالي من السياق المحلي والسجل، واضغط Tab لملئه.',
      de: 'Das Eingabefeld schlägt den nächsten Schritt anhand des lokalen Kontexts und Verlaufs vor; zum Übernehmen Tab drücken.',
      en: 'The input field predicts your next action from local context and history; press Tab to fill it in.',
      es: 'El campo de texto predice tu siguiente acción a partir del contexto local y el historial; pulsa Tab para rellenarlo.',
      fr: 'Le champ de saisie prédit l’action suivante à partir du contexte local et de l’historique ; appuyez sur Tab pour la remplir.',
      id: 'Kolom input memprediksi tindakan berikutnya dari konteks lokal dan riwayat; tekan Tab untuk mengisinya.',
      it: 'Il campo di testo prevede l’azione successiva dal contesto locale e dalla cronologia; premi Tab per compilarlo.',
      ja: '入力欄はローカルの状況と履歴から次の操作を予測し、Tab キーで入力できます。',
      ko: '입력란은 로컬 컨텍스트와 기록을 바탕으로 다음 동작을 예측하며 Tab 키로 입력할 수 있습니다.',
      nl: 'Het invoerveld voorspelt je volgende actie op basis van lokale context en geschiedenis; druk op Tab om in te vullen.',
      'pt-BR': 'O campo de texto prevê a próxima ação a partir do contexto local e do histórico; pressione Tab para preenchê-lo.',
      ru: 'Поле ввода предсказывает следующее действие по локальному контексту и истории; нажмите Tab, чтобы подставить его.',
      th: 'ช่องป้อนข้อความจะคาดการณ์การทำงานถัดไปจากบริบทและประวัติในเครื่อง กด Tab เพื่อกรอก',
      tr: 'Giriş alanı yerel bağlam ve geçmişe göre sonraki işlemi tahmin eder; doldurmak için Tab tuşuna basın.',
      vi: 'Ô nhập liệu dự đoán thao tác tiếp theo từ ngữ cảnh và lịch sử cục bộ; nhấn Tab để điền.',
      'zh-Hans': '输入框会根据本机上下文和历史预测下一步操作，按 Tab 填入。',
      'zh-Hant': '輸入框會依本機內容與歷史預測下一步操作，按 Tab 即可填入。',
    };
    assert.equal(new Set(Object.values(predictionGuidance)).size, siteLocales.length);
    const prediction = predictionGuidance[locale];
    assert.ok(prediction && [description, ...glideGuides].every(text => text?.includes(prediction)),
      locale + ' must document Tab next-action prediction for Glider');
    assert.ok(renderInMemory(locale).html.includes(escapedText(prediction)),
      locale + ' renders Tab next-action prediction guidance for Glider');
    assert.ok([description, ...glideGuides].every(text => text && !/每日30首|百度搜索|\bGlide\b/.test(text)),
      locale + ' must describe Glider without app-specific commands');
    const downloadPath = locale === 'ar' ? settings + ' ← Glider' : settings + ' → Glider';
    for (const guide of [description, ...glideGuides]) {
      for (const token of [downloadPath, 'Qwen3-VL 2B', 'macOS 27', home, '⌃⇧A', '⌃⇧B']) {
        assert.ok(token && guide.includes(token), locale + ' missing Glider guidance for ' + token);
      }
      assert.ok(!guide.includes('L⌃') && !guide.includes('⌃Space') && !guide.includes(holdHint),
        locale + ' must remove obsolete Glider shortcuts');
    }
    assert.ok(renderInMemory(locale).html.includes(escapedText(description)), locale + ' renders Glider downloads');
    const exitHint = table.match(/^"按 ⌘D 切换语音，按一次 Esc 关闭 Glider 并停止任务。" = "([^"]+)";/m)?.[1];
    assert.ok(exitHint && [exitHint, description, ...glideGuides].every(text => text?.includes('Esc') && text.includes('Glider')),
      `${locale} Glider must document Escape in settings, on the website and in both guides`);
    for (const key of ['AI 信息', '运行任务', '操作审批', '智能审批', '直接操作']) {
      const label = table.match(new RegExp('^"' + key + '" = "([^"]+)";', 'm'))?.[1];
      assert.ok(label && [description, ...glideGuides].every(text => text.includes(label)),
        `${locale} Glider guidance must match ${key}`);
    }
    const removedAskLabel = table.match(/^"询问" = "([^"]+)";/m)?.[1];
    const approvalLabel = table.match(/^"操作审批" = "([^"]+)";/m)?.[1];
    if (removedAskLabel && approvalLabel) {
      for (const text of [description, ...glideGuides]) {
        const index = text.indexOf(approvalLabel);
        assert.ok(index >= 0, `${locale} missing approval section`);
        const sentence = text.slice(index, index + 140);
        assert.ok(!sentence.includes(`“${removedAskLabel}”`) && !sentence.includes(`「${removedAskLabel}」`)
          && !sentence.includes(`«${removedAskLabel}»`) && !sentence.includes(`« ${removedAskLabel} »`)
          && !sentence.includes(`„${removedAskLabel}“`) && !sentence.includes(`‘${removedAskLabel}’`),
          `${locale} must not list removed Glider ask mode in approval guidance: ${sentence}`);
      }
    }
    for (const key of ['插件']) {
      const label = table.match(new RegExp('^"' + key + '" = "([^"]+)";', 'm'))?.[1];
      assert.ok(label && [description, ...guides].every(text => text?.includes(label)), `${locale}: plugin location uses ${key}`);
    }
  }
});

test('LipSense download progress, camera access and mirror guidance match both guides', () => {
  const modelLanguageGuidance = {
    "zh-Hans": "系统语音识别支持中文和英文；LipSense 提供英文和中文唇读模型。",
    "zh-Hant": "系統語音辨識支援中文和英文；LipSense 提供英文和中文唇讀模型。",
    "en": "System speech recognition supports Chinese and English. LipSense offers lip-reading models for both English and Mandarin.",
    "ja": "システム音声認識は中国語と英語に対応し、LipSense は英語と中国語の読唇モデルを提供します。",
    "ko": "시스템 음성 인식은 중국어와 영어를 지원하며 LipSense는 두 언어의 입술 읽기 모델을 제공합니다.",
    "fr": "La reconnaissance vocale système gère le chinois et l’anglais. LipSense propose un modèle de lecture labiale pour chacune de ces langues.",
    "de": "Die System-Spracherkennung unterstützt Chinesisch und Englisch. LipSense bietet Lippenlesemodelle für beide Sprachen an.",
    "es": "El reconocimiento de voz del sistema admite chino e inglés. LipSense ofrece modelos de lectura labial para ambos idiomas.",
    "pt-BR": "O reconhecimento de fala do sistema aceita chinês e inglês. O LipSense oferece modelos de leitura labial para os dois idiomas.",
    "it": "Il riconoscimento vocale di sistema supporta cinese e inglese. LipSense offre modelli di lettura labiale per entrambe le lingue.",
    "nl": "Systeemspraakherkenning ondersteunt Chinees en Engels. LipSense biedt modellen voor liplezen in beide talen.",
    "ru": "Системное распознавание речи поддерживает китайский и английский. LipSense предлагает модели чтения по губам на обоих языках.",
    "ar": "يدعم التعرف الصوتي في النظام الصينية والإنجليزية. يوفر LipSense نماذج لقراءة الشفاه باللغتين.",
    "th": "ระบบรู้จำเสียงพูดรองรับภาษาจีนและอังกฤษ LipSense มีโมเดลอ่านปากสำหรับทั้งสองภาษา",
    "id": "Pengenalan ucapan sistem mendukung bahasa Mandarin dan Inggris. LipSense menyediakan model pembaca bibir untuk kedua bahasa.",
    "vi": "Nhận dạng giọng nói hệ thống hỗ trợ tiếng Trung và tiếng Anh. LipSense có mô hình đọc khẩu hình cho cả hai ngôn ngữ.",
    "tr": "Sistem konuşma tanıma Çince ve İngilizceyi destekler. LipSense her iki dil için dudak okuma modeli sunar.",
  };
  const macLipSenseCapability = {
    "zh-Hans": "支持英文和普通话唇读",
    "zh-Hant": "提供英文和普通話唇讀模型，並在相符語音輸入時於本機執行 INT8 ONNX 推論；模型閒置時會自動卸載。",
    "en": "separate local English and Mandarin lip-reading models with INT8 ONNX inference and automatic idle unload after 30 s up to 5 min",
    "ja": "英語と中国語の読唇モデルを個別にダウンロードし、対応言語の音声入力でローカル INT8 ONNX 推論を行います。モデルはアイドル時に自動解放されます。",
    "ko": "영어와 중국어 입술 읽기 모델을 각각 다운로드해 해당 언어의 음성 입력에서 로컬 INT8 ONNX 추론을 수행합니다. 모델은 유휴 시 자동으로 언로드됩니다.",
    "fr": "des modèles locaux de lecture labiale en anglais et en mandarin, téléchargeables séparément. LipSense effectue l’inférence INT8 ONNX en local et décharge automatiquement le modèle inactif",
    "de": "separate lokale Lippenlesemodelle für Englisch und Mandarin. LipSense führt die INT8-ONNX-Inferenz lokal aus und entlädt das inaktive Modell automatisch.",
    "es": "modelos locales de lectura labial en inglés y mandarín que se descargan por separado. LipSense ejecuta la inferencia INT8 ONNX localmente y descarga automáticamente el modelo inactivo",
    "pt-BR": "modelos locais de leitura labial em inglês e mandarim, baixados separadamente. O LipSense executa a inferência INT8 ONNX localmente e descarrega o modelo inativo",
    "it": "modelli locali di lettura labiale in inglese e mandarino, scaricabili separatamente. LipSense esegue l’inferenza INT8 ONNX in locale e scarica automaticamente il modello inattivo",
    "nl": "afzonderlijke lokale lipleesmodellen voor Engels en Mandarijn. LipSense voert de INT8 ONNX-inferentie lokaal uit en ontlaadt inactieve modellen automatisch",
    "ru": "отдельная загрузка локальных моделей чтения по губам на английском и путунхуа. LipSense выполняет INT8 ONNX-инференс локально и автоматически выгружает неактивную модель",
    "ar": "تنزيل نموذجي قراءة الشفاه المحليين بالإنجليزية والصينية على حدة، مع استدلال INT8 ONNX محلي وتفريغ النموذج غير النشط تلقائياً",
    "th": "ดาวน์โหลดโมเดลอ่านปากภาษาอังกฤษและจีนกลางแยกกัน ใช้ INT8 ONNX ในเครื่องและปลดโมเดลที่ไม่ใช้งานออกโดยอัตโนมัติ",
    "id": "model pembaca gerak bibir lokal untuk bahasa Inggris dan Mandarin yang diunduh terpisah. LipSense menjalankan inferensi INT8 ONNX secara lokal dan melepas model yang tidak aktif",
    "vi": "các mô hình đọc khẩu hình cục bộ tiếng Anh và Quan thoại được tải riêng. LipSense suy luận INT8 ONNX trên máy và tự giải phóng mô hình khi không hoạt động",
    "tr": "İngilizce ve Mandarin dudak okuma modellerini ayrı ayrı indirmeyi destekler. LipSense, INT8 ONNX çıkarımını yerel olarak yapar ve boşta kalan modeli otomatik olarak bellekten kaldırır",
  };
  const mandarinModelLicensing = {
    "zh-Hans": "普通话模型约 1.1 GB，仅限非商业研究使用。",
    "zh-Hant": "普通話模型約 1.1 GB，僅限非商業研究使用。",
    "en": "The Mandarin model is about 1.1 GB and is licensed for non-commercial research only.",
    "ja": "中国語モデルは約 1.1 GB で、非営利の研究目的に限り使用できます。",
    "ko": "중국어 모델은 약 1.1GB이며 비상업적 연구 목적으로만 사용할 수 있습니다.",
    "fr": "Le modèle chinois fait environ 1,1 Go et sa licence autorise uniquement la recherche non commerciale.",
    "de": "Das chinesische Modell ist etwa 1,1 GB groß und ausschließlich für nichtkommerzielle Forschung lizenziert.",
    "es": "El modelo chino ocupa unos 1,1 GB y solo se licencia para investigación no comercial.",
    "pt-BR": "O modelo em chinês tem cerca de 1,1 GB e é licenciado apenas para pesquisa sem fins comerciais.",
    "it": "Il modello cinese occupa circa 1,1 GB ed è concesso in licenza solo per la ricerca non commerciale.",
    "nl": "Het Chinese model is ongeveer 1,1 GB groot en mag alleen voor niet-commercieel onderzoek worden gebruikt.",
    "ru": "Китайская модель занимает около 1,1 ГБ и предназначена только для некоммерческих исследований.",
    "ar": "حجم النموذج الصيني نحو 1.1 غيغابايت، ورخصته مخصصة للأبحاث غير التجارية فقط.",
    "th": "โมเดลภาษาจีนมีขนาดประมาณ 1.1 GB และอนุญาตให้ใช้เพื่อการวิจัยที่ไม่ใช่เชิงพาณิชย์เท่านั้น",
    "id": "Model bahasa Mandarin berukuran sekitar 1,1 GB dan hanya berlisensi untuk penelitian nonkomersial.",
    "vi": "Mô hình tiếng Trung có dung lượng khoảng 1,1 GB và chỉ được cấp phép cho nghiên cứu phi thương mại.",
    "tr": "Çince model yaklaşık 1,1 GB boyutundadır ve yalnızca ticari olmayan araştırmalar için lisanslanmıştır.",
  };
  const dynamicIslandVoiceIntegration = {
    "zh-Hans": "LipSense 会辅助全局语音输入、Glider 和 Luma／Orbit 的语音识别。",
    "zh-Hant": "LipSense 會輔助全域語音輸入、Glider 和 Luma／Orbit 的語音辨識。",
    "en": "LipSense combines audio and lip reading in global voice input, Glider, and Luma / Orbit.",
    "ja": "LipSense はグローバル音声入力、Glider、Luma／Orbit で音声と読唇を組み合わせて使います。",
    "ko": "LipSense가 전역 음성 입력, Glider, Luma / Orbit에서 오디오와 입술 읽기를 결합합니다.",
    "fr": "LipSense combine audio et lecture labiale dans la saisie vocale globale, Glider et Luma / Orbit.",
    "de": "kombiniert LipSense Audio und Lippenlesen bei der globalen Spracheingabe, in Glider und in Luma / Orbit.",
    "es": "LipSense combina audio y lectura labial en la entrada de voz global, Glider y Luma / Orbit.",
    "pt-BR": "o LipSense combina áudio e leitura labial na entrada global de voz, no Glider e no Luma / Orbit.",
    "it": "LipSense combina audio e lettura labiale nell’input vocale globale, in Glider e in Luma / Orbit.",
    "nl": "combineert LipSense audio en liplezen in globale spraakinvoer, Glider en Luma / Orbit.",
    "ru": "LipSense объединяет аудио и чтение по губам для глобального голосового ввода, Glider, Luma и Orbit.",
    "ar": "يدمج LipSense الصوت وقراءة الشفاه في الإدخال الصوتي العام وGlider وLuma وOrbit.",
    "th": "LipSense จะผสานเสียงกับการอ่านปากในการป้อนข้อมูลด้วยเสียงทั่วระบบ, Glider และ Luma / Orbit",
    "id": "LipSense menggabungkan audio dan baca gerak bibir pada input suara global, Glider, dan Luma / Orbit.",
    "vi": "LipSense kết hợp âm thanh và đọc khẩu hình trong nhập liệu bằng giọng nói toàn cục, Glider và Luma / Orbit.",
    "tr": "LipSense, genel sesli girişte, Glider ve Luma / Orbit içinde sesi ve dudak okumayı birleştirir.",
  };
  const notes = new Set();
  for (const locale of siteLocales) {
    const voice = authoredCatalogs.get(locale).extensions.features.voice.description;
    const table = readFileSync(new URL(`../../mac/Resources/Localization/${locale}.lproj/Localizable.strings`, import.meta.url), 'utf8');
    const aiInfo = table.match(/^"AI 信息" = "([^"]+)";/m)?.[1];
    const home = table.match(/^"首页" = "([^"]+)";/m)?.[1];
    const settings = table.match(/^"设置" = "([^"]+)";/m)?.[1];
    const voiceInput = table.match(/^"语音输入" = "([^"]+)";/m)?.[1];
    const permissions = table.match(/^"权限" = "([^"]+)";/m)?.[1];
    const downloadPath = locale === 'ar' ? settings + ' ← ' + voiceInput : settings + ' → ' + voiceInput;
    assert.ok(voiceInput && voice.includes(downloadPath) && home && voice.includes(home) && aiInfo && !voice.includes(aiInfo),
      locale + ' must locate LipSense downloads in voice input settings and progress on the home page');
    assert.ok(renderInMemory(locale).html.includes(escapedText(voice)), locale + ' renders LipSense downloads');
    assert.ok(voice.includes('dev.zisla.lip-reading'), locale);
    assert.ok(voice.includes('LipSense'), locale);
    assert.ok(voice.includes(modelLanguageGuidance[locale]), locale + ' must document both LipSense models');
    assert.ok(voice.includes(mandarinModelLicensing[locale]), locale + ' must state the Mandarin model licence');
    assert.ok(voice.includes(dynamicIslandVoiceIntegration[locale]), locale + ' must document every Dynamic Island voice path');
    assert.equal(voice, site.getSiteContent(locale).extensions.features.voice.description);
    const root = ['en', 'zh-Hans'].includes(locale) ? '' : `docs/locales/${locale}/`;
    const readme = locale === 'zh-Hans' ? 'README.zh-CN.md' : 'README.md';
    for (const path of [root + readme, root + 'mac/' + readme]) {
      const markdown = readFileSync(new URL('../../' + path, import.meta.url), 'utf8');
      const line = markdown.split('\n').find(text => text.includes('ModelScope') && text.includes('Hugging Face'));
      assert.ok(line, `${path}: missing lip-reading mirrors`);
      assert.ok(line.includes('LipSense'), path);
      assert.ok(line.includes(mandarinModelLicensing[locale]), path + ': missing the Mandarin model licence');
      assert.ok(line.includes(dynamicIslandVoiceIntegration[locale]), path + ': missing the Dynamic Island voice paths');
      if (path.includes('mac/')) {
        assert.ok(line.includes(macLipSenseCapability[locale]), path + ': missing local model details');
        const pluginLine = markdown.split('\n').find(text =>
          text.includes('dev.zisla.lip-reading') && text.includes('INT8'));
        assert.ok(pluginLine && pluginLine.includes(macLipSenseCapability[locale]),
          path + ': missing the local English and Mandarin models');
        assert.ok(permissions && markdown.split('\n').some(text => text.includes(permissions) && text.includes('LipSense')),
          path + ': the camera permission note must name LipSense');
      }
      const mirrorStart = line.indexOf('ModelScope');
      const mirrorEnd = line.indexOf('Hugging Face', mirrorStart) + 'Hugging Face'.length;
      const note = line.slice(mirrorStart, mirrorEnd);
      assert.ok(note && voice.includes(note), `${path}: mirror priority must match the website`);
      notes.add(note);
    }
  }
  assert.equal(notes.size, siteLocales.length);
});

test('Glider continuous voice guidance is authored and synced across all 17 locales and READMEs', () => {
  const voiceSentences = {
    en: 'Voice turns wait for a brief pause to finish transcription before sending, and keep listening for the next voice command after a turn finishes until you stop or close Glider.',
    'zh-Hans': '语音输入会在短暂停顿并完成最终转写后再发送，并在语音指令完成后继续监听下一句，直到手动停止或关闭 Glider。',
    'zh-Hant': '語音輸入會在短暫停頓並完成最終轉寫後再送出，並在語音指令完成後繼續聆聽下一句，直到手動停止或關閉 Glider。',
    ja: '音声入力は短い休止後に最終文字起こしを終えてから送信し、操作完了後も停止または Glider を閉じるまで次の音声コマンドを待ち受け続けます。',
    ko: '음성 입력은 짧은 멈춤 뒤 최종 받아쓰기를 마친 다음 전송하며, 작업이 끝난 뒤에도 중지하거나 Glider를 닫을 때까지 다음 음성 명령을 계속 듣습니다.',
    fr: 'La dictée vocale attend une courte pause pour finaliser la transcription avant l’envoi, puis continue d’écouter la commande suivante jusqu’à ce que vous arrêtiez ou fermiez Glider.',
    de: 'Spracheingaben warten eine kurze Pause bis zur endgültigen Transkription ab, bevor sie gesendet werden, und hören nach Abschluss weiter auf den nächsten Sprachbefehl, bis Sie Glider stoppen oder schließen.',
    es: 'Las órdenes de voz esperan una breve pausa para completar la transcripción antes de enviarse y siguen escuchando la siguiente orden al terminar hasta que detengas o cierres Glider.',
    'pt-BR': 'Os comandos de voz aguardam uma breve pausa para concluir a transcrição antes do envio e continuam ouvindo o próximo comando após o término até você parar ou fechar o Glider.',
    ru: 'Голосовой ввод ждёт короткой паузы для завершения распознавания перед отправкой и продолжает слушать следующую команду после выполнения, пока вы не остановите или не закроете Glider.',
    it: 'I comandi vocali attendono una breve pausa per completare la trascrizione prima dell’invio e restano in ascolto del comando successivo al termine finché non fermi o chiudi Glider.',
    nl: 'Spraakopdrachten wachten na een korte pauze tot de definitieve transcriptie klaar is voordat ze worden verzonden, en blijven na afloop luisteren naar de volgende opdracht totdat je Glider stopt of sluit.',
    tr: 'Sesli komutlar gönderilmeden önce yazıya aktarmanın tamamlanması için kısa bir duraklama bekler ve işlem bittikten sonra Glider’ı durdurana veya kapatana kadar sonraki komutu dinlemeye devam eder.',
    vi: 'Lệnh giọng nói chờ một khoảng ngừng ngắn để hoàn tất chuyển văn bản trước khi gửi, và tiếp tục lắng nghe lệnh tiếp theo sau khi hoàn thành cho đến khi bạn dừng hoặc đóng Glider.',
    th: 'คำสั่งเสียงจะรอให้หยุดพูดสักครู่เพื่อถอดความขั้นสุดท้ายให้เสร็จก่อนส่ง และจะฟังคำสั่งถัดไปต่อเนื่องหลังทำรายการเสร็จจนกว่าคุณจะหยุดหรือปิด Glider',
    id: 'Perintah suara menunggu jeda singkat untuk menyelesaikan transkripsi sebelum dikirim, lalu terus mendengarkan perintah berikutnya setelah selesai hingga Anda menghentikan atau menutup Glider.',
    ar: 'تنتظر الأوامر الصوتية توقفًا قصيرًا لإتمام التفريغ النصي قبل الإرسال، وتواصل الاستماع إلى الأمر التالي بعد الانتهاء حتى توقف Glider أو تغلقه.',
  };
  for (const locale of siteLocales) {
    const expected = voiceSentences[locale];
    assert.ok(expected, `${locale}: expected voice guidance sentence`);
    const authored = authoredCatalogs.get(locale).extensions?.features?.localPlugins?.description;
    assert.ok(authored?.includes(expected), `${locale}: authored catalog must include Glider voice guidance`);
    if (locale !== 'en') {
      assert.notEqual(expected, voiceSentences.en, `${locale}: voice guidance must be translated`);
      assert.ok(!authored.includes(voiceSentences.en), `${locale}: must not fall back to English voice guidance`);
    }
    const content = site.getSiteContent(locale);
    assert.ok(content.extensions.features.localPlugins.description.includes(expected));
    assert.ok(renderInMemory(locale).html.includes(escapedText(expected)), `${locale}: website renders Glider voice guidance`);
    const readmePaths = locale === 'en'
      ? ['../../README.md', '../../mac/README.md']
      : locale === 'zh-Hans'
        ? ['../../README.zh-CN.md', '../../mac/README.zh-CN.md']
        : [`../../docs/locales/${locale}/README.md`, `../../docs/locales/${locale}/mac/README.md`];
    for (const rel of readmePaths) {
      const text = readFileSync(new URL(rel, import.meta.url), 'utf8');
      assert.ok(text.includes(expected), `${locale}: ${rel} must include Glider voice guidance`);
      assert.ok(!/\bGlide\b/.test(text.split('\n').find(line => line.includes('Glider')) || ''), `${locale}: ${rel} must not contain bare Glide`);
    }
  }
});

test('the recording guide uses the local teleprompter opt-in label in every language', () => {
  for (const locale of siteLocales) {
    const table = readFileSync(new URL(`../../mac/Resources/Localization/${locale}.lproj/Localizable.strings`, import.meta.url), 'utf8');
    const label = table.match(/^"录制提词器" = "([^"]+)";/m)?.[1];
    const step = authoredCatalogs.get(locale).help.guides.capture.steps[3];
    assert.ok(label && step.includes(label), `${locale}: explain the recording opt-in using its actual label`);
    assert.ok(renderHelpInMemory(locale).html.includes(escapedText(step)), `${locale}: render the teleprompter instructions`);
    if (locale !== 'en') assert.notEqual(step, english.help.guides.capture.steps[3]);
  }
});

test('smart screenshot redaction guidance is authored and rendered in all 17 locales', () => {
  const englishFeature = english.extensions.features.capture.description;
  const englishGuide = english.help.guides.capture.steps.at(-1);
  for (const locale of siteLocales) {
    const authored = authoredCatalogs.get(locale);
    const feature = authored.extensions?.features?.capture?.description;
    const guide = authored.help?.guides?.capture?.steps?.at(-1);
    assert.equal(typeof feature, 'string', `${locale}: authored smart redaction feature copy`);
    assert.equal(typeof guide, 'string', `${locale}: authored smart redaction steps`);
    assert.ok(feature.trim() && guide.trim(), `${locale}: nonempty screenshot guidance`);
    if (locale !== 'en') {
      assert.notEqual(site.getSiteContent(locale).extensions.features.capture.description, englishFeature,
        `${locale}: capture feature avoids English fallback`);
      assert.notEqual(site.getSiteContent(locale).help.guides.capture.steps.at(-1), englishGuide,
        `${locale}: capture guide avoids English fallback`);
    }
    assert.ok(renderInMemory(locale).html.includes(escapedText(feature)), `${locale}: renders smart redaction feature copy`);
    assert.ok(renderHelpInMemory(locale).html.includes(escapedText(guide)), `${locale}: renders smart redaction help`);
    const path = locale === 'en' ? '../../mac/README.md' : locale === 'zh-Hans'
      ? '../../mac/README.zh-CN.md' : `../../docs/locales/${locale}/mac/README.md`;
    assert.ok(readFileSync(new URL(path, import.meta.url), 'utf8').includes(guide), `${locale}: documents smart redaction`);
  }
});

test('performance recorder guidance is authored and rendered in all 17 languages', () => {
  for (const locale of siteLocales) {
    const description = authoredCatalogs.get(locale)?.developers?.docs?.macos?.description;
    assert.equal(typeof description, 'string', `${locale}: authored recorder description`);
    for (const term of ['CPU/CPI', 'JSONL']) {
      assert.ok(description.includes(term), `${locale}: recorder description includes ${term}`);
    }
    assert.ok(renderInMemory(locale).html.includes(escapedText(description)), `${locale}: renders recorder guidance`);
    const reference = locale === 'en' ? '../../mac/README.md' : locale === 'zh-Hans'
      ? '../../mac/README.zh-CN.md' : `../../docs/locales/${locale}/mac/README.md`;
    const documentation = readFileSync(new URL(reference, import.meta.url), 'utf8');
    const overview = locale === 'en' ? '../../README.md' : locale === 'zh-Hans'
      ? '../../README.zh-CN.md' : `../../docs/locales/${locale}/README.md`;
    assert.ok(readFileSync(new URL(overview, import.meta.url), 'utf8').includes('JSONL'), `${locale}: overview links to recorder guidance`);
    for (const term of ['monitor-performance.py', '--variant debug', '--variant release', '--pid', '--samples', 'CPI', 'null', '0600', 'SIGTERM', 'total_fields']) {
      assert.ok(documentation.includes(term), `${locale}: recorder documentation includes ${term}`);
    }
  }
});

test('all locales document managed Agent skill directories without fallback', () => {
  for (const locale of siteLocales) {
    const guidance = authoredCatalogs.get(locale)?.help?.guides?.ai?.steps?.[6];
    assert.equal(typeof guidance, 'string', `${locale}: authors skill destination guidance`);
    for (const value of ['Grok', '~/.grok/skills', 'GLM Coding', 'Claude Code', '~/.claude/skills', '~/.config/opencode/skills', '~/.pi/agent/skills']) {
      assert.ok(guidance.includes(value), `${locale}: documents ${value}`);
    }
    assert.equal(site.getSiteContent(locale).help.guides.ai.steps[6], guidance, `${locale}: avoids English fallback`);
    if (locale !== 'en') assert.notEqual(guidance, english.help.guides.ai.steps[6], `${locale}: translates guidance`);
    assert.ok(renderHelpInMemory(locale).html.includes(escapedText(guidance)), `${locale}: renders guidance`);
    const root = ['en', 'zh-Hans'].includes(locale) ? '' : `docs/locales/${locale}/`;
    const readme = locale === 'zh-Hans' ? 'README.zh-CN.md' : 'README.md';
    for (const path of [root + readme, root + 'mac/' + readme]) {
      assert.ok(readFileSync(new URL('../../' + path, import.meta.url), 'utf8').includes(guidance), `${locale}: ${path} matches help`);
    }
  }
});

test('temporary quota alerts and explicit persistent quota are documented in every language', () => {
  const baseline = english.help.guides.ai.steps[7];
  assert.match(baseline ?? '', /temporary.*close automatically/);
  assert.match(baseline, /enable “Persistent quota information” in Settings → AI/);
  assert.match(baseline, /custom-position islands.*Notch Mode or Camera Position.*“Collapsed Floating Islands” enabled/);
  assert.match(baseline, /when AI tasks finish/);
  for (const locale of siteLocales) {
    const guidance = authoredCatalogs.get(locale)?.help?.guides?.ai?.steps?.[7];
    assert.equal(typeof guidance, 'string', `${locale}: authors quota visibility guidance`);
    assert.equal(guidance, site.getSiteContent(locale).help.guides.ai.steps[7], `${locale}: no quota guidance fallback`);
    if (locale !== 'en') assert.notEqual(guidance, baseline, `${locale}: translates quota visibility guidance`);
    const localization = readFileSync(new URL(
      `../../mac/Resources/Localization/${locale}.lproj/Localizable.strings`, import.meta.url
    ), 'utf8');
    for (const key of ['低额度提醒', '常驻额度信息', '收起态浮岛', '刘海模式', '摄像头位置']) {
      const label = localization.match(new RegExp('^"' + key + '" = "([^"]+)";', 'm'))?.[1];
      assert.ok(label && guidance.includes(label), `${locale}: uses the app's ${key} label`);
    }
    const root = locale === 'en' || locale === 'zh-Hans' ? '' : `docs/locales/${locale}/`;
    const suffix = locale === 'zh-Hans' ? '.zh-CN' : '';
    for (const path of [`${root}README${suffix}.md`, `${root}mac/README${suffix}.md`, `${root}mac/Docs/architecture${suffix}.md`]) {
      assert.ok(readFileSync(new URL('../../' + path, import.meta.url), 'utf8').includes(guidance),
        `${locale}: ${path} documents temporary alerts and opt-in persistent quota`);
    }
    assert.ok(renderHelpInMemory(locale).html.includes(escapedText(guidance)), `${locale}: renders quota visibility guidance`);
  }
});

test('color copy guidance is authored and rendered in all 17 languages', () => {
  assert.equal(siteLocales.length, 17);
  for (const locale of siteLocales) {
    const shortcuts = authoredCatalogs.get(locale)?.help?.guides?.capture?.shortcuts;
    assert.equal(typeof shortcuts, 'string', `${locale} capture shortcuts are authored`);
    assert.match(shortcuts, /HEX/, `${locale} describes the copied color value`);
    assert.equal(shortcuts, site.getSiteContent(locale).help.guides.capture.shortcuts, `${locale} avoids fallback`);
    assert.ok(renderHelpInMemory(locale).html.includes(escapedText(shortcuts)), `${locale} renders the shortcut`);
    const strings = readFileSync(new URL(`../../mac/Resources/Localization/${locale}.lproj/Localizable.strings`, import.meta.url), 'utf8');
    const copied = strings.match(/^"已复制"\s*=\s*"([^"]+)";/m)?.[1];
    assert.ok(copied && shortcuts.includes(copied), `${locale} describes the copied feedback`);
    if (locale !== 'en') {
      assert.ok(!shortcuts.includes('When selecting a screenshot, point to a color'), `${locale} translates the new guidance`);
    }
    const path = locale === 'en' ? 'mac/README.md' : locale === 'zh-Hans' ? 'mac/README.zh-CN.md'
      : `docs/locales/${locale}/mac/README.md`;
    const markdown = readFileSync(new URL(`../../${path}`, import.meta.url), 'utf8');
    assert.match(markdown, /`C`[^\n]*HEX|HEX[^\n]*`C`/, `${locale} documents the color shortcut`);
    assert.ok(markdown.includes(copied), `${locale} documents the copied feedback`);
  }
});

test('smart region annotations are authored, rendered and documented in all 17 languages', () => {
  const englishStep = english.help.guides.capture.steps.at(-2);
  assert.match(englishStep, /Rectangle or Highlighter.*Control\+C.*toggle Smart region selection.*Click a candidate.*follow the line breaks.*same row.*default is square corners.*PNG.*two endpoint handles.*adjust the range.*snap to text boundaries/);
  assert.match(english.extensions.features.capture.description, /Smart region selection.*Rectangle and Highlighter.*line breaks.*corner radius/);
  assert.equal(siteLocales.length, 17);
  for (const locale of siteLocales) {
    const authored = authoredCatalogs.get(locale);
    const content = site.getSiteContent(locale);
    const step = authored?.help?.guides?.capture?.steps?.at(-2);
    const description = authored?.extensions?.features?.capture?.description;
    assert.equal(typeof step, 'string', `${locale}: authors smart region instructions`);
    assert.equal(typeof description, 'string', `${locale}: authors smart region feature text`);
    assert.match(step, /Control\+C/, `${locale}: documents the editor shortcut`);
    assert.match(step, /PNG/, `${locale}: documents export`);
    const localization = readFileSync(new URL(`../../mac/Resources/Localization/${locale}.lproj/Localizable.strings`, import.meta.url), 'utf8');
    const label = key => localization.match(new RegExp(`^"${key}"\\s*=\\s*"([^"]+)";`, 'm'))?.[1];
    const title = label('智能框选');
    assert.ok(title && description.includes(title), `${locale}: names the localized smart selection mode`);
    for (const key of ['智能框选', '矩形', '荧光笔', '圆角']) {
      const text = label(key);
      assert.ok(text && step.includes(text), `${locale}: documents ${key} using its editor label`);
    }
    assert.equal(label('批注（可选）'), undefined, `${locale}: removes the retired comment field`);
    assert.equal(label('识别候选'), undefined, `${locale}: removes the retired region menu`);
    assert.equal(step, content.help.guides.capture.steps.at(-2), `${locale}: no help fallback`);
    assert.equal(description, content.extensions.features.capture.description, `${locale}: no feature fallback`);
    assert.ok(renderHelpInMemory(locale).html.includes(escapedText(step)), `${locale}: renders smart region guidance`);
    assert.ok(renderInMemory(locale).html.includes(escapedText(description)), `${locale}: renders feature guidance`);
    const path = locale === 'en' ? 'mac/README.md' : locale === 'zh-Hans' ? 'mac/README.zh-CN.md'
      : `docs/locales/${locale}/mac/README.md`;
    const markdown = readFileSync(new URL(`../../${path}`, import.meta.url), 'utf8');
    assert.ok(markdown.includes(`| ${title} | \`Control+C\` |`), `${locale}: documents the smart selection shortcut`);
    assert.ok(markdown.includes(step.replace('Control+C', '`Control+C`')), `${locale}: documents the same workflow`);
    if (locale !== 'en') {
      assert.notEqual(step, englishStep, `${locale}: translates smart region instructions`);
      assert.notEqual(description, english.extensions.features.capture.description, `${locale}: translates feature text`);
    }
  }
});

test('pinned screenshot snapping is authored, rendered and documented in all 17 languages', () => {
  const englishStep = 'After pinning an image, start another screenshot and hover over the pin to snap the selection to its window.';
  assert.equal(siteLocales.length, 17);
  assert.equal(english.help.guides.capture.steps.at(-3), englishStep);
  for (const locale of siteLocales) {
    const authored = authoredCatalogs.get(locale);
    const content = site.getSiteContent(locale);
    const step = authored?.help?.guides?.capture?.steps.at(-3);
    const description = authored?.extensions?.features?.capture?.description;
    assert.ok(step && description?.includes(step), `${locale}: authors pinned screenshot guidance`);
    assert.equal(step, content.help.guides.capture.steps.at(-3), `${locale}: no help fallback`);
    assert.equal(description, content.extensions.features.capture.description, `${locale}: no feature fallback`);
    assert.ok(renderHelpInMemory(locale).html.includes(escapedText(step)), `${locale}: renders capture instructions`);
    assert.ok(renderInMemory(locale).html.includes(escapedText(description)), `${locale}: renders feature instructions`);
    const base = locale === 'en' || locale === 'zh-Hans' ? '../../' : `../../docs/locales/${locale}/`;
    const readme = locale === 'zh-Hans' ? 'README.zh-CN.md' : 'README.md';
    for (const relative of [readme, `mac/${readme}`]) {
      const markdown = readFileSync(new URL(base + relative, import.meta.url), 'utf8');
      assert.ok(markdown.includes(step), `${locale}: documents pinned snapping in ${relative}`);
    }
    if (locale !== 'en') assert.notEqual(step, englishStep, `${locale}: translates pinned screenshot guidance`);
  }
});

test('studio editing shortcuts and mail scrolling guidance are translated, rendered and documented', () => {
  const commands = [
    'Delete/Forward Delete', 'Command+Delete', 'Command+A', 'Command+C', 'Command+X', 'Command+V',
    'Command+Z', 'Command+Shift+Z', 'Command+S',
  ];
  assert.match(english.help.guides.capture.shortcuts, /Editing shortcuts act on text while a text field has focus/);
  assert.match(english.help.guides.capture.steps[0], /space below the icon and on both sides/);
  assert.match(english.help.guides.capture.steps[0], /wrap long lines\. The dialog has a maximum height; longer results scroll vertically inside it\. Copy preserves the complete text/);
  assert.match(english.help.guides.capture.steps[0], /icon has rounded corners.*Scroll edges in OCR results and settings blur progressively/);
  assert.match(english.help.guides.capture.steps[0], /Dynamic Island mail lists, note lists and note editors use the same soft scroll edges/);
  assert.match(english.help.guides.capture.steps[0], /fades smoothly into the background, without a visible divider or hard clipping/);
  assert.match(english.help.guides.capture.steps[0], /Screenshot window snapping also includes the zisla Settings window/);
  assert.match(english.showcase.modules.mail.caption, /mail list scrolls vertically only/);
  for (const locale of siteLocales) {
    const authored = authoredCatalogs.get(locale);
    const content = site.getSiteContent(locale);
    const capture = authored?.help?.guides?.capture;
    const mail = authored?.showcase?.modules?.mail?.caption;
    const path = locale === 'en' ? 'mac/README.md' : locale === 'zh-Hans' ? 'mac/README.zh-CN.md'
      : `docs/locales/${locale}/mac/README.md`;
    const markdown = readFileSync(new URL(`../../${path}`, import.meta.url), 'utf8');
    for (const command of commands) {
      assert.ok(capture?.shortcuts.includes(command), `${locale}: documents ${command} in help`);
      assert.ok(markdown.includes(command), `${locale}: documents ${command} in mac README`);
    }
    assert.ok(markdown.includes(capture.shortcuts.slice(capture.shortcuts.indexOf(commands[0]))),
      `${locale}: mac README retains the shortcut scope and text-focus guidance`);
    assert.equal(capture.shortcuts, content.help.guides.capture.shortcuts, `${locale}: no shortcut fallback`);
    assert.equal(capture.steps[0], content.help.guides.capture.steps[0], `${locale}: no recognition fallback`);
    assert.ok(markdown.split('\n\n').some((paragraph) => paragraph.trim() && capture.steps[0].endsWith(paragraph.trim())),
      `${locale}: mac README retains the complete recognition layout guidance`);
    assert.equal(mail, content.showcase.modules.mail.caption, `${locale}: no mail fallback`);
    const help = renderHelpInMemory(locale).html;
    assert.ok(help.includes(escapedText(capture.shortcuts)), `${locale}: renders editing shortcuts`);
    assert.ok(help.includes(escapedText(capture.steps[0])), `${locale}: renders recognition guidance`);
    assert.ok(renderInMemory(locale).html.includes(escapedText(mail)), `${locale}: renders mail guidance`);
    if (locale !== 'en') {
      assert.notEqual(capture.shortcuts, english.help.guides.capture.shortcuts, `${locale}: translated shortcuts`);
      assert.notEqual(capture.steps[0], english.help.guides.capture.steps[0], `${locale}: translated recognition`);
      assert.notEqual(mail, english.showcase.modules.mail.caption, `${locale}: translated mail`);
    }
  }
});

test('settings sidebar and quit guidance is authored, rendered and documented in every language', () => {
  const englishQuit = english.help.preferences[8];
  assert.match(englishQuit, /When Settings opens, a thin scrollbar appears.*content exceeds the visible area.*hidden when all sidebar content fits/);
  assert.match(englishQuit, /Choose Quit.*typing statistics and Daily Briefing.*If saving fails, the app stays open/);
  for (const locale of siteLocales) {
    const authored = authoredCatalogs.get(locale)?.help?.preferences?.[8];
    assert.equal(typeof authored, 'string', `${locale}: authors quit guidance`);
    assert.equal(authored, site.getSiteContent(locale).help.preferences[8], `${locale}: no quit guidance fallback`);
    if (locale !== 'en') assert.notEqual(authored, englishQuit, `${locale}: translates quit guidance`);
    const path = locale === 'en' ? 'mac/README.md' : locale === 'zh-Hans' ? 'mac/README.zh-CN.md'
      : `docs/locales/${locale}/mac/README.md`;
    const markdown = readFileSync(new URL(`../../${path}`, import.meta.url), 'utf8');
    assert.ok(markdown.includes(authored), `${locale}: documents quit persistence`);
    assert.ok(renderHelpInMemory(locale).html.includes(escapedText(authored)), `${locale}: renders quit guidance`);
  }
});

test('background memory and cleanup permission guidance is authored and rendered in every language', () => {
  assert.match(english.help.preferences[9], /releases temporary memory.*failed passes/);
  assert.match(english.help.preferences[10], /confirmed missing items.*interrupted Trash move once.*Access failures/);
  assert.match(english.help.preferences[11], /deletion-protected items.*Full Disk Access.*not emptied recursively/);
  assert.match(english.help.preferences[12], /current Full Disk Access.*existing grant.*file errors/);
  assert.match(english.help.preferences[13], /saves typing statistics.*without waiting.*still restores playback/);
  for (const locale of siteLocales) {
    for (const index of [9, 10, 11, 12, 13]) {
      const authored = authoredCatalogs.get(locale)?.help?.preferences?.[index];
      assert.equal(typeof authored, 'string', `${locale}: authors preference ${index}`);
      assert.ok(authored.trim(), `${locale}: nonempty preference ${index}`);
      assert.equal(authored, site.getSiteContent(locale).help.preferences[index], `${locale}: no preference fallback`);
      if (locale !== 'en') assert.notEqual(authored, english.help.preferences[index], `${locale}: translated preference`);
      assert.ok(renderHelpInMemory(locale).html.includes(escapedText(authored)), `${locale}: renders preference`);
      if (index === 11 || index === 13) {
        const architecture = locale === 'en' ? 'mac/Docs/architecture.md'
          : locale === 'zh-Hans' ? 'mac/Docs/architecture.zh-CN.md' : `docs/locales/${locale}/mac/Docs/architecture.md`;
        assert.ok(readFileSync(new URL(`../../${architecture}`, import.meta.url), 'utf8').includes(authored),
          `${locale}: documents quit hardware handling`);
      }
    }
  }
});

test('command palette help and documentation are authored in all 17 languages', () => {
  const id = 'command-palette';
  const anchor = '#guide-' + id;
  const englishGuide = english.help.guides[id];
  const pinyinQueries = ['baochiliangping', 'bao chi liang ping', 'bclp'];
  for (const locale of siteLocales) {
    const guide = authoredCatalogs.get(locale)?.help?.guides?.[id];
    assert.ok(guide, `${locale} authors the command palette guide`);
    for (const [field, value] of strings(guide, id)) {
      assert.equal(typeof value, 'string', `${locale} ${field}`);
      assert.ok(value.trim().length, `${locale} ${field} is nonempty`);
    }
    assert.deepEqual(JSON.parse(JSON.stringify(guide)), site.getSiteContent(locale).help.guides[id],
      `${locale} avoids a catalog fallback`);
    assert.match(guide.shortcuts, /⇧⌘S.*⌘K.*Esc/u);
    assert.equal(guide.steps.length, 4);
    assert.ok(guide.steps[0].includes('×'), `${locale} documents clearing search`);
    assert.ok(guide.steps[1].includes('Liquid Glass'), `${locale} documents palette appearance`);
    assert.ok(guide.steps[1].includes('Zisla'), `${locale} documents capturing the palette`);
    for (const query of pinyinQueries) assert.ok(guide.steps[0].includes(query), locale);
    if (locale !== 'en') {
      const englishText = new Map(strings(englishGuide, id));
      for (const [field, value] of strings(guide, id)) {
        assert.notEqual(value, englishText.get(field), `${locale} translates ${field}`);
      }
    }
    const { html } = renderHelpInMemory(locale);
    assert.ok(html.includes(`id="guide-${id}"`));
    for (const [, value] of strings(guide, id)) assert.ok(html.includes(escapedText(value)));

    const root = locale === 'en' || locale === 'zh-Hans' ? '' : `docs/locales/${locale}/`;
    const suffix = locale === 'zh-Hans' ? '.zh-CN.md' : '.md';
    for (const path of [`${root}README${suffix}`, `${root}mac/README${suffix}`]) {
      const markdown = readFileSync(new URL(`../../${path}`, import.meta.url), 'utf8');
      assert.ok(markdown.includes(`?lang=${locale}${anchor}`), `${path} links to the localized help`);
      if (path.includes('mac/')) {
        for (const query of pinyinQueries) assert.ok(markdown.includes(query), path);
        assert.ok(markdown.includes('×'), path);
        assert.ok(markdown.includes(guide.entry), `${path} documents defaults and settings placement`);
        assert.ok(markdown.includes(guide.steps[2]), `${path} documents the Apple Shortcuts route`);
        assert.ok(markdown.includes(guide.steps[1]), path);
        assert.ok(markdown.includes(guide.shortcuts), path);
      } else {
        assert.ok(markdown.includes('Liquid Glass'), path);
      }
    }
    const architecture = readFileSync(new URL(`../../${root}mac/Docs/architecture${suffix}`, import.meta.url), 'utf8');
    assert.match(architecture, /\/usr\/bin\/shortcuts/);
  }
});

test('command palette homepage feature is authored and rendered in all 17 languages', () => {
  assert.equal(site.launchFilmFeatureIds.length, 19);
  assert.deepEqual([...site.crossModuleFeatureIds], [...site.launchFilmFeatureIds, 'agentChat', 'orbit', 'localPlugins', 'commandPalette']);
  assert.equal(site.crossModuleFeatureIcons.commandPalette, 'command');
  const registeredIcons = new Set(iconNames);
  for (const [featureId, iconName] of Object.entries(site.crossModuleFeatureIcons)) {
    const pascalName = iconName.replace(/(^|-)([a-z0-9])/g, (_, __, ch) => ch.toUpperCase());
    assert.ok(registeredIcons.has(pascalName), `${featureId} icon "${iconName}" (${pascalName}) must be registered in siteIcons`);
  }
  const englishFeature = english.extensions.features.commandPalette;
  for (const locale of siteLocales) {
    const authored = authoredCatalogs.get(locale)?.extensions?.features?.commandPalette;
    assert.ok(authored, `${locale} must author extensions.features.commandPalette`);
    for (const field of ['title', 'description', 'detail']) {
      assert.equal(typeof authored[field], 'string', `${locale} commandPalette.${field}`);
      assert.ok(authored[field].trim().length > 0, `${locale} commandPalette.${field} is non-empty`);
    }
    const content = site.getSiteContent(locale).extensions.features.commandPalette;
    assert.deepEqual(JSON.parse(JSON.stringify(authored)), content, `${locale} avoids English fallback for commandPalette`);
    assert.ok(authored.description.includes('⇧⌘S'), `${locale} commandPalette.description mentions default shortcut`);
    assert.ok(authored.detail.includes('⇧⌘S'), `${locale} commandPalette.detail mentions default shortcut`);
    assert.ok(authored.description.includes('Liquid Glass'), `${locale} commandPalette.description mentions palette appearance`);
    if (locale !== 'en') {
      for (const field of ['title', 'description', 'detail']) {
        assert.notEqual(authored[field], englishFeature[field], `${locale} translates commandPalette.${field}`);
      }
    }
    const { html } = renderInMemory(locale);
    const title = escapedText(authored.title);
    const card = html.split('<article class="extension-item reveal-step"').find((part) =>
      part.slice(0, part.indexOf('</article>')).includes(`<h3>${title}</h3>`));
    assert.ok(card, `${locale} renders commandPalette card on homepage`);
    const cardBody = card.slice(0, card.indexOf('</article>'));
    assert.ok(cardBody.includes('data-lucide="command"'), `${locale} commandPalette card uses command icon`);
    assert.ok(cardBody.includes(escapedText(authored.description)), `${locale} renders commandPalette description`);
    assert.ok(cardBody.includes(escapedText(authored.detail)), `${locale} renders commandPalette detail`);
  }
});

test('editable screenshot stashing is documented and rendered in all 17 languages', () => {
  assert.equal(siteLocales.length, 17);
  for (const locale of siteLocales) {
    const step = authoredCatalogs.get(locale)?.help?.guides?.capture?.steps?.[1];
    assert.equal(typeof step, 'string', `${locale} must author its editable stash guidance`);
    assert.equal(step, site.getSiteContent(locale).help.guides.capture.steps[1], `${locale} avoids fallback`);
    assert.ok(renderHelpInMemory(locale).html.includes(escapedText(step)), `${locale} renders the editable stash step`);
    assert.match(step, /PNG/, `${locale} describes the export format`);
    assert.match(step, /HEX/, `${locale} describes the sampled color format`);
    if (locale !== 'en') assert.notEqual(step, english.help.guides.capture.steps[1], `${locale} translates the guidance`);
    const captureDescription = authoredCatalogs.get(locale)?.extensions?.features?.capture?.description;
    assert.equal(typeof captureDescription, 'string', `${locale} must author its homepage capture description`);
    assert.equal(captureDescription, site.getSiteContent(locale).extensions.features.capture.description,
      `${locale} homepage capture avoids fallback`);
    const shelfCaption = authoredCatalogs.get(locale)?.showcase?.modules?.shelf?.caption;
    assert.equal(typeof shelfCaption, 'string', `${locale} must author its homepage shelf caption`);
    assert.equal(shelfCaption, site.getSiteContent(locale).showcase.modules.shelf.caption,
      `${locale} homepage shelf avoids fallback`);
    const homeHtml = renderInMemory(locale).html;
    assert.ok(homeHtml.includes(escapedText(captureDescription)), `${locale} renders the homepage capture intro`);
    assert.ok(homeHtml.includes(escapedText(shelfCaption)), `${locale} renders the homepage shelf intro`);
    if (locale !== 'en') {
      assert.notEqual(captureDescription, english.extensions.features.capture.description,
        `${locale} translates the homepage capture intro`);
      assert.notEqual(shelfCaption, english.showcase.modules.shelf.caption,
        `${locale} translates the homepage shelf intro`);
    }
    const strings = readFileSync(new URL(`../../mac/Resources/Localization/${locale}.lproj/Localizable.strings`, import.meta.url), 'utf8');
    const labels = new Map(Array.from(strings.matchAll(/^"([^"\n]+)"\s*=\s*"([^"\n]+)";/gm), ([, key, value]) => [key, value]));
    for (const key of ['允许继续编辑暂存截图', '继续编辑', '应用编辑', '取色', '灵动岛', '已复制到剪贴板',
      '开启后，原图和标注保存在本机。删除暂存截图会一并删除。']) {
      const label = labels.get(key);
      assert.ok(label && step.includes(label), `${locale} uses the same wording as macOS for ${key}`);
    }
    for (const key of ['允许继续编辑暂存截图', '继续编辑', '应用编辑']) {
      const label = labels.get(key);
      assert.ok(label && captureDescription.includes(label),
        `${locale} homepage capture intro uses the same wording as macOS for ${key}`);
    }
    assert.ok(shelfCaption.includes(labels.get('允许继续编辑暂存截图')),
      `${locale} homepage shelf intro uses the same wording as macOS for the setting`);
    const readme = locale === 'en' ? '../../mac/README.md' : locale === 'zh-Hans' ? '../../mac/README.zh-CN.md'
      : `../../docs/locales/${locale}/mac/README.md`;
    const overview = locale === 'en' ? '../../README.md' : locale === 'zh-Hans' ? '../../README.zh-CN.md'
      : `../../docs/locales/${locale}/README.md`;
    assert.ok(readFileSync(new URL(readme, import.meta.url), 'utf8').includes(step), `${locale} macOS README documents the workflow`);
    assert.ok(readFileSync(new URL(overview, import.meta.url), 'utf8').includes(labels.get('允许继续编辑暂存截图')),
      `${locale} root README documents the setting`);
  }
});

test('shelf actions and their settings paths are documented and rendered in all 17 languages', () => {
  assert.equal(siteLocales.length, 17);
  const baseline = english.help.guides.shelf.steps.at(-1);
  const baselineCaption = english.showcase.modules.shelf.caption;
  const baselinePoint = english.showcase.modules.shelf.points[0];
  for (const locale of siteLocales) {
    const authored = authoredCatalogs.get(locale);
    const content = site.getSiteContent(locale);
    const step = authored?.help?.guides?.shelf?.steps?.at(-1);
    const clearStep = authored?.help?.guides?.shelf?.steps?.at(-2);
    const caption = authored?.showcase?.modules?.shelf?.caption;
    const point = authored?.showcase?.modules?.shelf?.points?.[0];
    const strings = readFileSync(new URL(`../../mac/Resources/Localization/${locale}.lproj/Localizable.strings`, import.meta.url), 'utf8');
    const title = strings.match(/^"投放预设"\s*=\s*"([^"]+)";/m)?.[1];
    const settingsTitle = strings.match(/^"其他"\s*=\s*"([^"]+)";/m)?.[1];
    const clearTitle = strings.match(/^"清空中转站"\s*=\s*"([^"]+)";/m)?.[1];
    assert.ok(settingsTitle && step?.includes(settingsTitle), `${locale} names the new settings page`);
    assert.ok(clearTitle && clearStep?.includes(clearTitle) && clearStep.includes('Finder'), `${locale} explains the clear action`);
    assert.ok(title && step?.includes(title), `${locale} uses the visible setting name`);
    assert.ok(title && caption?.includes(title), `${locale} homepage shelf caption names the visible feature`);
    assert.ok(title && point?.includes(title), `${locale} homepage shelf highlights name the visible feature`);
    assert.match(step, /ZIP.*libvips/, `${locale} explains available operations and the image dependency`);
    assert.equal(step, content.help.guides.shelf.steps.at(-1));
    assert.equal(caption, content.showcase.modules.shelf.caption);
    assert.equal(point, content.showcase.modules.shelf.points[0]);
    if (locale !== 'en') {
      assert.notEqual(step, baseline, `${locale} avoids fallback`);
      assert.notEqual(caption, baselineCaption, `${locale} homepage caption avoids fallback`);
      assert.notEqual(point, baselinePoint, `${locale} homepage highlight avoids fallback`);
    }
    const homepageHtml = renderInMemory(locale).html;
    assert.ok(homepageHtml.includes(escapedText(caption)), `${locale} renders shelf drop presets on the homepage`);
    assert.ok(homepageHtml.includes(escapedText(point)), `${locale} renders shelf drop presets highlight on the homepage`);
    const helpHtml = renderHelpInMemory(locale).html;
    assert.ok(helpHtml.includes(escapedText(step)), `${locale} renders the guide`);
    assert.ok(helpHtml.includes(escapedText(clearStep)), `${locale} renders the clear action in the guide`);
    const prefix = locale === 'en' || locale === 'zh-Hans' ? '' : `docs/locales/${locale}/`;
    const suffix = locale === 'zh-Hans' ? '.zh-CN.md' : '.md';
    for (const directory of ['', 'mac/']) {
      const readme = readFileSync(new URL(`../../${prefix}${directory}README${suffix}`, import.meta.url), 'utf8');
      assert.ok(readme.includes(`**${title}**`) && readme.includes(step), `${locale} documents the feature in ${directory}README`);
      assert.ok(readme.includes(clearStep), `${locale} documents the clear action in ${directory}README`);
    }
  }
});

test('yt-dlp impersonation guidance is authored and rendered in all 17 languages', () => {
  assert.equal(siteLocales.length, 17);
  for (const locale of siteLocales) {
    const caption = authoredCatalogs.get(locale)?.showcase?.modules?.download?.caption;
    assert.equal(typeof caption, 'string', `${locale} downloader guidance is authored`);
    assert.match(caption, /yt-dlp/, `${locale} names the official component`);
    assert.match(caption, /curl-impersonate/, `${locale} explains the bundled dependency`);
    assert.equal(caption, site.getSiteContent(locale).showcase.modules.download.caption, `${locale} avoids fallback`);
    assert.ok(renderInMemory(locale).html.includes(escapedText(caption)), `${locale} renders downloader guidance`);
    if (locale !== 'en') {
      assert.notEqual(caption, english.showcase.modules.download.caption, `${locale} is translated`);
    }
    const path = locale === 'en' ? 'mac/README.md' : locale === 'zh-Hans' ? 'mac/README.zh-CN.md'
      : `docs/locales/${locale}/mac/README.md`;
    const markdown = readFileSync(new URL(`../../${path}`, import.meta.url), 'utf8');
    assert.match(markdown, /`yt-dlp_macos`.*`SHA2-256SUMS`|`SHA2-256SUMS`.*`yt-dlp_macos`/s,
      `${locale} documents the verified standalone asset`);
    assert.match(markdown, /curl_cffi/, `${locale} documents the Python binding`);
    assert.match(markdown, /curl-impersonate/, `${locale} documents dependency management`);
  }
});

test('system audio and video guide and mixer overview are translated and rendered', () => {
  assert.equal(siteLocales.length, 17);
  assert.match(english.help.guides['system-av'].output, /meter fills the available row width.*microphone icon/);
  assert.match(english.help.guides['system-av'].steps[2], /Temporary tip.*lower-priority.*target display.*restores/s);
  const microphoneUseWhileMuted = new Map([
    ['zh-Hans', '默认输入已静音时，如果其他应用开始使用麦克风，浮岛会短暂显示「麦克风已静音」。'],
    ['zh-Hant', '預設輸入靜音時，若其他 App 開始使用麥克風，動態島會短暫顯示「麥克風已靜音」。'],
    ['en', 'When another app uses the microphone while it is muted, the island briefly shows the muted microphone status.'],
    ['ja', 'マイクがミュート中に別のアプリが使用すると、アイランドにミュート状態が一時的に表示されます。'],
    ['ko', '마이크가 음소거된 상태에서 다른 앱이 사용하면 아일랜드에 음소거 상태가 잠시 표시됩니다.'],
    ['fr', 'Lorsqu’une autre app utilise le micro alors qu’il est coupé, l’îlot affiche brièvement son état de sourdine.'],
    ['de', 'Wenn eine andere App das Mikrofon verwendet, während es stummgeschaltet ist, zeigt die Insel kurz den Stummschaltungsstatus an.'],
    ['es', 'Cuando otra app usa el micrófono mientras está silenciado, la isla muestra brevemente su estado de silencio.'],
    ['pt-BR', 'Quando outro app usa o microfone enquanto ele está silenciado, a ilha mostra brevemente esse estado.'],
    ['it', 'Quando un’altra app usa il microfono mentre è disattivato, l’isola mostra brevemente lo stato di microfono disattivato.'],
    ['nl', 'Wanneer een andere app de microfoon gebruikt terwijl deze is gedempt, toont het eiland kort de gedempte status.'],
    ['ru', 'Если другое приложение использует микрофон, когда он отключён, остров ненадолго показывает состояние отключения.'],
    ['ar', 'عند استخدام تطبيق آخر للميكروفون أثناء كتمه، تعرض الجزيرة لفترة وجيزة حالة الميكروفون المكتوم.'],
    ['th', 'เมื่อแอปอื่นใช้ไมโครโฟนขณะที่ปิดเสียงอยู่ เกาะจะแสดงสถานะปิดเสียงชั่วครู่'],
    ['id', 'Saat aplikasi lain menggunakan mikrofon yang dibisukan, pulau menampilkan status bisu mikrofon sesaat.'],
    ['vi', 'Khi ứng dụng khác dùng micrô lúc micrô đang tắt tiếng, đảo sẽ hiển thị trạng thái tắt tiếng trong chốc lát.'],
    ['tr', 'Mikrofon susturulmuşken başka bir uygulama onu kullanırsa ada, susturulmuş durumunu kısa süre gösterir.'],
  ]);
  const englishGuide = new Map(strings(english.help.guides['system-av'], 'system-av'));
  for (const locale of siteLocales) {
    const authored = authoredCatalogs.get(locale)?.help?.guides?.['system-av'];
    const rendered = site.getSiteContent(locale).help.guides['system-av'];
    const mutedMicrophoneNotice = microphoneUseWhileMuted.get(locale);
    assert.equal(authored?.steps?.length, 3, `${locale} documents controls, DDC/CI and the HUD`);
    const nativeStrings = readFileSync(new URL(`../../mac/Resources/Localization/${locale}.lproj/Localizable.strings`, import.meta.url), 'utf8');
    const titles = ['设置', '功能', '系统音视频设置', '应用音量混音器', '显示样式'].map(key =>
      new RegExp(`^"${key}" = "([^"]+)";$`, 'm').exec(nativeStrings)?.[1]);
    assert.ok(titles.every(Boolean), `${locale} translates every settings entry`);
    const [settings, features, preferences, mixer, style] = titles;
    assert.equal(authored.entry, [settings, preferences].join(' → '));
    assert.ok(authored.steps[0].includes([settings, features, mixer].join(' → ')),
      `${locale} documents the master switch separately`);
    assert.ok(authored.steps[2].includes(style), `${locale} documents the indicator style label`);
    const macReadme = locale === 'en' ? 'mac/README.md'
      : locale === 'zh-Hans' ? 'mac/README.zh-CN.md' : `docs/locales/${locale}/mac/README.md`;
    const markdown = readFileSync(new URL(`../../${macReadme}`, import.meta.url), 'utf8');
    assert.ok(markdown.includes(authored.entry));
    assert.ok(markdown.includes(authored.steps[0]));
    assert.ok(markdown.includes(authored.output), `${locale} documents the microphone meter and mute action`);
    assert.ok(markdown.includes(mutedMicrophoneNotice), `${locale} documents use alerts while muted`);
    const architecture = locale === 'en' ? 'mac/Docs/architecture.md'
      : locale === 'zh-Hans' ? 'mac/Docs/architecture.zh-CN.md' : `docs/locales/${locale}/mac/Docs/architecture.md`;
    const architectureText = readFileSync(new URL(`../../${architecture}`, import.meta.url), 'utf8');
    assert.ok(architectureText.includes(authored.output),
      `${locale} keeps the architecture guide in sync`);
    assert.ok(architectureText.includes(mutedMicrophoneNotice), `${locale} documents use alerts while muted`);
    assert.match(authored.steps[1], /DDC\/CI/);
    assert.match(authored.shortcuts, /Control–Option–Command–X/);
    assert.ok(!authored.shortcuts.includes('Control–Option–Command–M'));
    for (const key of [
      '调节键盘背光时，在灵动岛显示亮度。仅支持可读取背光的键盘。',
      '切换 Caps Lock 时，在灵动岛显示开启或关闭状态。',
    ]) {
      const translated = new RegExp(`^"${key}" = "([^"]+)";$`, 'm').exec(nativeStrings)?.[1];
      assert.ok(translated && authored.steps[2].includes(translated), `${locale} documents feedback triggers`);
      assert.ok(markdown.includes(translated), `${locale} keeps the native guide current`);
    }
    for (const key of ['临时提示', '刘海模式', '灵动岛模式']) {
      const translated = new RegExp(`^"${key}" = "([^"]+)";$`, 'm').exec(nativeStrings)?.[1];
      assert.ok(translated && authored.steps[2].includes(translated), `${locale} documents feedback priority and modes`);
      assert.ok(markdown.includes(translated), `${locale} keeps feedback guidance in the native guide`);
    }
    const help = renderHelpInMemory(locale).html;
    assert.ok(help.includes('id="guide-system-av"'));
    assert.deepEqual(strings(authored, 'system-av'), strings(rendered, 'system-av'));
    for (const [path, value] of strings(authored, 'system-av')) {
      assert.ok(value.trim() && help.includes(escapedText(value)), `${locale}: ${path} is rendered`);
      if (locale !== 'en') assert.notEqual(value, englishGuide.get(path), `${locale}: ${path} is translated`);
    }
    const caption = authoredCatalogs.get(locale)?.showcase?.modules?.volumeMixer?.caption;
    assert.ok(caption?.includes(authored.summary), `${locale} introduces the system controls on the homepage`);
    assert.ok(authored.summary.includes(microphoneUseWhileMuted.get(locale)), `${locale} documents microphone use while muted`);
    assert.ok(caption.includes(microphoneUseWhileMuted.get(locale)), `${locale} localizes the microphone notice on the homepage`);
    assert.ok(renderInMemory(locale).html.includes(escapedText(caption)));
  }
});

test('per-display modes are authored and rendered in every locale', () => {
  for (const locale of siteLocales) {
    const content = site.getSiteContent(locale);
    const description = authoredCatalogs.get(locale)?.extensions?.features?.floatingIsland?.description;
    const answer = authoredCatalogs.get(locale)?.faq?.items?.multiDisplay?.answer;
    assert.equal(description, content.extensions.features.floatingIsland.description, `${locale} feature fallback`);
    assert.equal(answer, content.faq.items.multiDisplay.answer, `${locale} FAQ fallback`);
    const faqHTML = renderInMemory(locale).html;
    assert.ok(faqHTML.includes(escapedText(answer)), `${locale} FAQ is rendered`);
    if (locale !== 'en') {
      assert.notEqual(description, english.extensions.features.floatingIsland.description, `${locale} copied English feature`);
      assert.notEqual(answer, english.faq.items.multiDisplay.answer, `${locale} copied English FAQ`);
    }
  }
  assert.match(english.faq.items.multiDisplay.answer, /Settings → General → Display Modes/);
  assert.match(english.faq.items.multiDisplay.answer, /Hide on This Display/);
  assert.match(english.faq.items.multiDisplay.answer, /With one screen.*hidden.*reconnecting restores/);
});

test('a new headphone connection replaces the pending alert in every locale', () => {
  const featureCopy = new Map([
    ['en', 'New headphone connections replace old alerts'],
    ['zh-Hans', '耳机重连替换旧提醒'],
    ['zh-Hant', '耳機重新連線時取代舊提醒'],
    ['ja', '再接続時は古い通知を置き換え'],
    ['ko', '새 연결 알림이 이전 알림을 대체'],
    ['fr', 'Une nouvelle connexion remplace l’ancien avis'],
    ['de', 'Neue Verbindung ersetzt den alten Hinweis'],
    ['es', 'La nueva conexión sustituye el aviso anterior'],
    ['pt-BR', 'Nova conexão substitui o aviso anterior'],
    ['it', 'La nuova connessione sostituisce il vecchio avviso'],
    ['nl', 'Nieuwe verbinding vervangt de vorige melding'],
    ['ru', 'Новое подключение заменяет старое уведомление'],
    ['ar', 'يستبدل الاتصال الجديد الإشعار السابق'],
    ['th', 'การเชื่อมต่อใหม่แทนที่การแจ้งเตือนก่อนหน้า'],
    ['id', 'Koneksi baru menggantikan pemberitahuan lama'],
    ['vi', 'Kết nối mới thay thế thông báo cũ'],
    ['tr', 'Yeni bağlantı önceki bildirimi değiştirir'],
  ]);
  const architectureCopy = new Map([
    ['en', 'A new headphone connection replaces any pending connection notice'],
    ['zh-Hans', '新耳机连接会替换尚未收回的耳机提醒'],
    ['zh-Hant', '新的耳機連線會取代尚未收回的耳機提醒'],
    ['ja', '新しいヘッドホン接続は、表示中の接続通知を置き換えます'],
    ['ko', '새 헤드폰 연결 알림은 대기 중인 이전 알림을 대체합니다'],
    ['fr', 'Une nouvelle connexion de casque remplace toute notification de connexion en attente'],
    ['de', 'Eine neue Kopfhörerverbindung ersetzt eine noch angezeigte Verbindungsmeldung'],
    ['es', 'Una nueva conexión de auriculares sustituye cualquier aviso de conexión pendiente'],
    ['pt-BR', 'Uma nova conexão de fones substitui qualquer aviso de conexão ainda visível'],
    ['it', 'Una nuova connessione delle cuffie sostituisce ogni avviso di connessione ancora in attesa'],
    ['nl', 'Een nieuwe koptelefoonverbinding vervangt een nog zichtbare verbindingsmelding'],
    ['ru', 'Новое подключение наушников заменяет ожидающее уведомление о подключении'],
    ['ar', 'يستبدل إشعار اتصال سماعة الرأس الجديد أي إشعار اتصال معلّق'],
    ['th', 'การเชื่อมต่อหูฟังครั้งใหม่จะแทนที่ข้อความแจ้งการเชื่อมต่อที่ยังแสดงอยู่'],
    ['id', 'Koneksi headphone baru menggantikan pemberitahuan koneksi yang masih menunggu'],
    ['vi', 'Kết nối tai nghe mới thay thế thông báo kết nối đang chờ'],
    ['tr', 'Yeni bir kulaklık bağlantısı bekleyen önceki bağlantı bildirimini değiştirir'],
  ]);

  assert.equal(siteLocales.length, 17);
  for (const locale of siteLocales) {
    const content = site.getSiteContent(locale);
    const detail = authoredCatalogs.get(locale)?.extensions?.features?.floatingIsland?.detail;
    assert.equal(typeof detail, 'string', `${locale}: authors the headphone notice behavior`);
    assert.ok(detail.includes(featureCopy.get(locale)), `${locale}: translates the replacement behavior`);
    assert.equal(detail, content.extensions.features.floatingIsland.detail, `${locale}: has no English fallback`);
    assert.ok(renderInMemory(locale).html.includes(escapedText(detail)), `${locale}: renders the feature detail`);

    const architecturePath = locale === 'en' ? '../../mac/Docs/architecture.md'
      : locale === 'zh-Hans' ? '../../mac/Docs/architecture.zh-CN.md'
        : `../../docs/locales/${locale}/mac/Docs/architecture.md`;
    const architecture = readFileSync(new URL(architecturePath, import.meta.url), 'utf8');
    assert.ok(architecture.includes(architectureCopy.get(locale)), `${locale}: documents the replacement behavior`);
  }
});

test('island feedback guidance is translated and matches the native guides', () => {
  for (const locale of siteLocales) {
    const note = authoredCatalogs.get(locale).help.preferences.find((text) => text.includes('Force Touch'));
    assert.ok(note, `${locale}: missing trackpad feedback guidance`);
    assert.ok(note.includes('Liquid Glass'), `${locale}: missing clipboard glass guidance`);
    if (locale === 'en') assert.match(note, /checkmark.*Reduce Motion.*power flow/i);
    else assert.ok(!english.help.preferences.includes(note), `${locale}: untranslated feedback guidance`);
    assert.ok(renderHelpInMemory(locale).html.includes(escapedText(note)), `${locale}: missing help text`);
    for (const file of ['README.md', 'mac/README.md', 'mac/Docs/architecture.md']) {
      const path = locale === 'en' ? file : locale === 'zh-Hans' ? file.replace(/\.md$/, '.zh-CN.md') : `docs/locales/${locale}/${file}`;
      assert.ok(readFileSync(new URL(`../../${path}`, import.meta.url), 'utf8').includes(note), `${locale}: ${path}`);
    }
  }
});

test('clipboard copying has an authored double-click instruction in every locale', () => {
  const doubleClick = new Map([
    ['en', /double-click/i], ['zh-Hans', /双击/], ['zh-Hant', /按兩下/],
    ['ar', /انقر مرتين/], ['de', /doppelklicke/i], ['es', /doble clic/i],
    ['fr', /double-cliquez/i], ['id', /klik dua kali/i], ['it', /doppio clic/i],
    ['ja', /ダブルクリック/], ['ko', /두 번 클릭/], ['nl', /dubbelklik/i],
    ['pt-BR', /clique duas vezes/i], ['ru', /дважды щёлкните/i], ['th', /ดับเบิลคลิก/],
    ['tr', /çift tıklayın/i], ['vi', /nhấp đúp/i],
  ]);
  assert.equal(doubleClick.size, siteLocales.length);
  for (const locale of siteLocales) {
    const step = authoredCatalogs.get(locale)?.help?.guides?.clipboard?.steps?.[1];
    assert.equal(step, site.getSiteContent(locale).help.guides.clipboard.steps[1], `${locale}: copy guidance fallback`);
    assert.match(step, doubleClick.get(locale), `${locale}: missing double-click instruction`);
    const feedback = authoredCatalogs.get(locale)?.help?.preferences?.find((text) => text.includes('Force Touch'));
    assert.match(feedback, doubleClick.get(locale), `${locale}: feedback must retain double-click copying`);
    assert.ok(renderHelpInMemory(locale).html.includes(escapedText(step)), `${locale}: copy guidance is rendered`);
    if (locale !== 'en') assert.notEqual(step, english.help.guides.clipboard.steps[1], locale);
  }
});

test('idle island preference is authored and rendered in every locale', () => {
  const englishPreference = english.help.preferences[0];
  assert.match(englishPreference, /Notifications and Wellbeing.*Show Island When Idle/);
  assert.match(englishPreference, /Custom-position islands stay visible/);
  for (const locale of siteLocales) {
    const preference = authoredCatalogs.get(locale)?.help?.preferences?.[0];
    assert.ok(preference, `${locale} must author the idle island instructions`);
    assert.equal(site.getSiteContent(locale).help.preferences[0], preference);
    if (locale !== 'en') assert.notEqual(preference, englishPreference, `${locale} copied English instructions`);
    assert.ok(renderHelpInMemory(locale).html.includes(escapedText(preference)));
  }
});

test('clipboard image text search is authored and rendered in every locale', () => {
  for (const locale of siteLocales) {
    const authored = authoredCatalogs.get(locale)?.showcase?.modules?.clipboard?.caption;
    assert.equal(typeof authored, 'string', `${locale} must author its clipboard caption`);
    const content = site.getSiteContent(locale);
    assert.equal(content.showcase.modules.clipboard.caption, authored);
    if (locale !== 'en') assert.notEqual(authored, english.showcase.modules.clipboard.caption);
    assert.ok(renderInMemory(locale).html.includes(escapedText(authored)), `${locale} must render its clipboard overview`);
    const authoredGuide = authoredCatalogs.get(locale)?.help?.guides?.clipboard;
    assert.ok(authoredGuide?.steps.length > 0, `${locale} must author its clipboard instructions`);
    const { html } = renderHelpInMemory(locale);
    for (const step of authoredGuide.steps) {
      assert.ok(html.includes(escapedText(step)), `${locale} must render its clipboard instructions`);
    }
  }
  assert.match(english.showcase.modules.clipboard.caption, /search local clipboard history, including text in images/);
  const instructions = english.help.guides.clipboard.steps.join(' ');
  assert.match(instructions, /on-device recognition.*search.*original image/);
  assert.match(instructions, /Right-click.*recognize or copy its text/);
});

test('clipboard search engine instructions are authored and rendered in every locale', () => {
  const englishStep = english.help.guides.clipboard.steps.find((step) => step.includes('Google'));
  assert.match(englishStep ?? '', /Search Engine.*Yuanbao Search.*mainland China.*Google/);
  for (const locale of siteLocales) {
    const step = authoredCatalogs.get(locale)?.help?.guides?.clipboard?.steps.find((step) => step.includes('Google'));
    assert.ok(step, locale + ' must author its clipboard search instructions');
    if (locale !== 'en') assert.notEqual(step, englishStep);
    assert.ok(renderHelpInMemory(locale).html.includes(escapedText(step)));
  }
});

test('keep-awake recovery instructions are authored and rendered in every locale', () => {
  for (const locale of siteLocales) {
    const caption = authoredCatalogs.get(locale)?.showcase?.modules?.toolbox?.caption;
    const closeButton = authoredCatalogs.get(locale)?.showcase?.modules?.toolbox?.points?.[2];
    assert.equal(typeof caption, 'string', `${locale} must author its keep-awake instructions`);
    assert.equal(typeof closeButton, 'string', `${locale} must author the teleprompter close-button location`);
    assert.ok(closeButton.includes('×'), `${locale} must describe the close button`);
    assert.equal(site.getSiteContent(locale).showcase.modules.toolbox.caption, caption);
    assert.equal(site.getSiteContent(locale).showcase.modules.toolbox.points[2], closeButton);
    if (locale !== 'en') {
      assert.notEqual(caption, english.showcase.modules.toolbox.caption);
      assert.notEqual(closeButton, english.showcase.modules.toolbox.points[2]);
    }
    assert.ok(renderInMemory(locale).html.includes(escapedText(caption)), `${locale} must render its keep-awake instructions`);
    assert.ok(renderInMemory(locale).html.includes(escapedText(closeButton)), `${locale} must render the teleprompter close-button location`);
  }
  assert.match(english.showcase.modules.toolbox.caption, /disables the system sleep setting when turned on and re-enables it when turned off and no Timed Keep Awake session is active/);
  assert.match(english.showcase.modules.toolbox.caption, /When you quit zisla with this feature on, system sleep remains disabled/);
  assert.match(english.showcase.modules.toolbox.caption, /after reopening zisla, turn the feature off directly/);
});

test('skeuomorphic toolbox icons stay pure white at rest in every locale', () => {
  const localizedBehavior = {
    'zh-Hans': ['小工具页面的', '空闲时保持纯白色', '内部区域在悬停'],
    'zh-Hant': ['工具箱頁面的', '閒置時保持純白色', '內部區域在懸停'],
    en: ['In the Skeuomorphic Toolbox', 'pure white at rest', 'interiors remain transparent until hover'],
    ja: ['ツールボックスでは', '通常時に純白', '内側は、ホバー'],
    ko: ['도구 상자에서는', '대기 중에 순백색', '내부는 호버'],
    fr: ['Dans la boîte à outils en style skeuomorphique', 'blanc pur au repos', 'reste transparent jusqu’au survol'],
    de: ['Im skeuomorphen Toolbox-Modul', 'im Ruhezustand reinweiß', 'bleiben bis zum Darüberfahren'],
    es: ['En la caja de herramientas con estilo esqueumórfico', 'blanco puro en reposo', 'permanece transparente hasta pasar'],
    'pt-BR': ['Na caixa de ferramentas no estilo skeuomórfico', 'brancos puros em repouso', 'permanece transparente até o cursor passar'],
    it: ['Nello stile scheumorfico del Toolbox', 'bianche pure a riposo', 'resta trasparente fino al passaggio'],
    nl: ['In de skeuomorfe Toolbox', 'in rust zuiver wit', 'blijft transparant tot aanwijzen'],
    ru: ['скевоморфном модуле инструментов', 'чисто-белыми', 'остаётся прозрачной до наведения'],
    ar: ['في صندوق الأدوات بالنمط المجسم', 'باللون الأبيض الناصع أثناء السكون', 'شفافة حتى التحويم'],
    th: ['ในกล่องเครื่องมือสไตล์สคิวมอร์ฟิก', 'เป็นสีขาวล้วนขณะพัก', 'จะโปร่งใสจนกว่าจะชี้เมาส์'],
    id: ['Dalam Kotak Alat bergaya skeuomorfik', 'berwarna putih murni saat diam', 'tetap transparan sampai diarahkan'],
    vi: ['Trong Hộp công cụ kiểu skeuomorphic', 'có màu trắng tinh khi nghỉ', 'vẫn trong suốt cho đến khi rê chuột'],
    tr: ['Skeuomorfik Araç Kutusu’nda', 'boşta saf beyaz görünür', 'saydam kalır'],
  };
  assert.equal(siteLocales.length, 17);
  for (const locale of siteLocales) {
    const caption = authoredCatalogs.get(locale)?.showcase?.modules?.toolbox?.caption;
    const behavior = localizedBehavior[locale];
    assert.equal(typeof caption, 'string', `${locale} must author the toolbox icon behavior`);
    for (const phrase of behavior) {
      assert.ok(caption.includes(phrase), `${locale} must describe pure white resting icons and transparent interiors`);
    }
    assert.equal(site.getSiteContent(locale).showcase.modules.toolbox.caption, caption);
    for (const phrase of behavior) {
      assert.ok(renderInMemory(locale).html.includes(escapedText(phrase)), `${locale} must render its translated behavior`);
    }
  }
});

test('every shelf overview and guide renders its own LAN transfer details', () => {
  const englishSteps = english.help.guides.shelf.steps.slice(-5, -2);
  assert.match(englishSteps[0], /on by default.*enter.*1 to 60 minutes.*10 by default.*Start Sharing/);
  assert.match(englishSteps[0], /centered on the display under the pointer.*stays centered as its content resizes/);
  assert.match(englishSteps[1], /Copy Link.*iPhone.*Android.*Windows.*same trusted local network.*ZIP/);
  assert.match(englishSteps[2], /reuse the link until it expires.*Disconnecting either device.*unreachable.*same address.*revoke.*unencrypted HTTP/);
  assert.match(englishSteps[2], /title-bar close button.*Esc/);
  assert.match(english.showcase.modules.shelf.caption, /QR code.*reusable link.*1–60 minute expiry.*same local network to download/);
  for (const locale of siteLocales) {
    const catalog = authoredCatalogs.get(locale);
    const caption = catalog.showcase.modules.shelf.caption;
    assert.match(caption, /(?:QR|二维码).*60/, `${locale}: overview covers QR sharing and expiry`);
    assert.equal(site.getSiteContent(locale).showcase.modules.shelf.caption, caption);
    if (locale !== 'en') assert.notEqual(caption, english.showcase.modules.shelf.caption);
    assert.ok(renderInMemory(locale).html.includes(escapedText(caption)), `${locale}: overview is rendered`);
    const authored = catalog.help.guides.shelf.steps.slice(-5, -2);
    assert.equal(authored.length, 3);
    assert.match(authored[2], /Esc/, `${locale}: closing the transfer window keeps the keyboard cancellation path`);
    const resolved = site.getSiteContent(locale).help.guides.shelf.steps.slice(-5, -2);
    const { html } = renderHelpInMemory(locale);
    const path = locale === 'en' ? 'mac/README.md' : locale === 'zh-Hans' ? 'mac/README.zh-CN.md'
      : `docs/locales/${locale}/mac/README.md`;
    const readme = readFileSync(new URL(`../../${path}`, import.meta.url), 'utf8');
    for (const [index, step] of authored.entries()) {
      assert.equal(resolved[index], step);
      assert.ok(step.trim());
      if (locale !== 'en') assert.notEqual(step, englishSteps[index]);
      assert.ok(html.includes(escapedText(step)), `${locale}: LAN transfer step ${index + 1} is rendered`);
      assert.ok(readme.includes(step), `${locale}: LAN transfer step ${index + 1} is in the macOS README`);
    }
  }
});

test('weather fusion is authored and reachable in every locale', () => {
  for (const locale of siteLocales) {
    const authored = authoredCatalogs.get(locale)?.showcase?.modules?.agenda?.caption;
    assert.equal(typeof authored, 'string', `${locale} must author its weather overview`);
    assert.ok(renderInMemory(locale).html.includes(escapedText(authored)), `${locale} must render its weather overview`);
    const guide = authoredCatalogs.get(locale)?.help?.guides?.weather;
    assert.ok(guide?.steps.length >= 3, `${locale} must author its weather instructions`);
    const { html } = renderHelpInMemory(locale);
    assert.ok(html.includes('href="#guide-weather"') && html.includes('id="guide-weather"'),
      `${locale} must link to its weather instructions`);
    for (const step of guide.steps) {
      assert.ok(html.includes(escapedText(step)), `${locale} must render its authored weather instructions`);
    }
    if (locale !== 'en') {
      assert.notEqual(guide.output, english.help.guides.weather.output, `${locale} must translate the fallback behavior`);
    }
  }
  assert.match(english.help.guides.weather.steps.join(' '), /most complete result/);
  assert.match(english.help.guides.weather.output, /partial data/);
});

test('launch film sits after the changelog and before the footer with explicit playback', () => {
  const content = site.getSiteContent('zh-Hans');
  const { html } = renderInMemory('zh-Hans');
  const film = html.match(/<section[^>]+id="film"[\s\S]*?<\/section>/)?.[0];
  assert.ok(film, 'inline film section is rendered');
  assert.ok(html.indexOf('id="changelog"') < html.indexOf('id="film"'));
  assert.ok(html.indexOf('id="film"') < html.indexOf('<footer'));
  const nav = html.match(/<nav class="nav"[^>]*>([\s\S]*?)<\/nav>/)?.[1];
  assert.ok(nav.indexOf('href="#film"') < nav.indexOf('href="#showcase"'));
  assert.ok(nav.includes(`<a class="nav-link" href="#film">${escapedText(content.film.title)}</a>`));
  assert.doesNotMatch(html.match(/<nav class="section-progress-nav"[\s\S]*?<\/nav>/)[0], /href="#film"/);
  const video = film.match(/<video\b[^>]*>/)?.[0];
  assert.ok(video, 'native video player is rendered');
  assert.match(video, /\scontrols(?:\s|>)/);
  assert.match(video, /\splaysinline(?:\s|>)/);
  assert.match(video, /preload="none"/);
  assert.match(video, /src="\.\/media\/zisla-launch-1080p60\.mp4"/);
  assert.match(video, /poster="\.\/media\/zisla-launch-poster\.webp"/);
  assert.match(video, /width="1920" height="1080"/);
  assert.ok(video.includes(`aria-label="${escapedText(content.film.videoAriaLabel)}"`));
  assert.doesNotMatch(video, /\s(?:autoplay|loop)(?:\s|=|>)/);
  assert.doesNotMatch(film, /<dialog\b|role="dialog"/);
  assert.ok(film.includes(`<a href="./media/zisla-launch-1080p60.mp4">${escapedText(content.film.openVideoLabel)}</a>`));
  assert.match(film, /id="filmError" hidden role="status"/);
  const links = [...film.matchAll(/\bhref="([^"]+)"/g)].map((match) => match[1]);
  assert.ok(links.some((href) => href === 'https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100474'));
  assert.ok(links.some((href) => href === 'https://creativecommons.org/licenses/by/4.0/'));
  assert.ok(film.includes('Funkorama — Kevin MacLeod'));
});

test('a media error exposes the localized original-video link', () => {
  const handlers = new Map();
  const errorMessage = { hidden: true };
  renderInMemory('ar', site.changelogEntries, {
    '#launchFilm': { pause() {}, addEventListener: (event, listener) => handlers.set(event, listener) },
    '#filmError': errorMessage,
  });
  assert.equal(errorMessage.hidden, true, 'no error is shown before playback fails');
  assert.equal(typeof handlers.get('error'), 'function');
  handlers.get('error')();
  assert.equal(errorMessage.hidden, false, 'playback failure exposes the recovery link');
});

test('rendering another locale pauses the outgoing player', () => {
  const outgoing = { paused: false, pause() { this.paused = true; }, addEventListener() {} };
  renderInMemory('en', site.changelogEntries, { '#launchFilm': outgoing });
  assert.equal(outgoing.paused, true, 'language changes must not leave detached media playing');
});

test('a detached player error cannot affect the new locale', () => {
  const handlers = new Map();
  const outgoingError = { hidden: true };
  const currentError = { hidden: true };
  const runtimeNodes = {
    '#launchFilm': { pause() {}, addEventListener: (event, listener) => handlers.set(event, listener) },
    '#filmError': outgoingError,
  };
  renderInMemory('en', site.changelogEntries, runtimeNodes);
  runtimeNodes['#filmError'] = currentError;
  handlers.get('error')();
  assert.equal(outgoingError.hidden, false, 'the failure belongs to its original player');
  assert.equal(currentError.hidden, true, 'a fresh locale retains its own playback state');
});

test('every supported locale has its own name, Open Graph tag, and direction', () => {
  assert.equal(siteLocales.length, 17);
  assert.equal(new Set(siteLocales).size, siteLocales.length);
  assert.deepEqual(Object.keys(localeNativeNames).sort(), [...siteLocales].sort());
  assert.deepEqual(Object.keys(openGraphLocales).sort(), [...siteLocales].sort());
  for (const locale of siteLocales) {
    assert.ok(localeNativeNames[locale].length > 0, locale);
    assert.match(openGraphLocales[locale], /^[a-z]{2}_[A-Z]{2}$/, locale);
    assert.equal(localeDirection(locale), locale === 'ar' ? 'rtl' : 'ltr', locale);
    assert.equal(matchLocale(locale), locale);
  }
});

test('browser language tags normalize case, whitespace, and underscores', () => {
  for (const [tag, locale] of [[' EN_us ', 'en'], ['pt_PT', 'pt-BR'], ['in-ID', 'id'], ['fr-CA', 'fr']]) {
    assert.equal(matchLocale(tag), locale, tag);
  }
});

test('Chinese scripts take precedence over regional aliases', () => {
  for (const [tag, locale] of [
    ['zh-CN', 'zh-Hans'], ['zh-SG', 'zh-Hans'], ['zh-HK', 'zh-Hant'],
    ['zh-MO', 'zh-Hant'], ['zh-Hant-CN', 'zh-Hant'], ['zh-Hans-HK', 'zh-Hans'],
  ]) {
    assert.equal(matchLocale(tag), locale, tag);
  }
});

test('empty and unsupported browser tags have no match', () => {
  for (const tag of ['', ' ', 'xx-YY', 'not-a-language']) {
    assert.equal(matchLocale(tag), undefined, tag);
  }
});

test('browser preference order selects the first supported locale and preserves the input', () => {
  const preferred = Object.freeze(['xx-YY', 'fr-CA', 'en-US']);
  assert.equal(resolvePreferredLocale(preferred), 'fr');
  assert.deepEqual(preferred, ['xx-YY', 'fr-CA', 'en-US']);
  assert.equal(resolvePreferredLocale(), defaultLocale);
  assert.equal(resolvePreferredLocale(['xx-YY', '']), defaultLocale);
});

test('persisted locale values accept canonical supported identifiers only', () => {
  for (const locale of siteLocales) assert.equal(isSiteLocale(locale), true, locale);
  for (const value of [undefined, null, 17, {}, '', 'en-US', 'zh-CN', 'EN']) {
    assert.equal(isSiteLocale(value), false);
  }
});

test('website modules match macOS and standalone media tools live outside the carousel', () => {
  const settingsSource = readFileSync(new URL('../../mac/Sources/ZislaCore/FeatureSettings.swift', import.meta.url), 'utf8');
  const moduleOrder = settingsSource.slice(settingsSource.indexOf('public enum IslandModuleOrder'))
    .match(/public static let defaultOrder: \[Self\] = \[([\s\S]*?)\]/)?.[1];
  assert.ok(moduleOrder, 'macOS module order exists');
  const macModuleIds = [...moduleOrder.matchAll(/\.(\w+)/g)].map((match) => match[1]);
  assert.deepEqual([...site.showcaseModuleIds].sort(), macModuleIds.sort());
  assert.equal(site.showcaseModuleIds.length, 12);
  assert.deepEqual(site.showcaseModuleGroups.map(({ id }) => id).sort(), [...site.showcaseModuleIds].sort());
  assert.equal(new Set(site.crossModuleFeatureIds).size, site.crossModuleFeatureIds.length);
  for (const id of ['pdf', 'imageTools', 'audioTools', 'localPlugins']) {
    assert.ok(site.crossModuleFeatureIds.includes(id), `${id} has a standalone capability card`);
    assert.ok(!site.showcaseModuleIds.includes(id), `${id} is not an island module`);
  }
  assert.deepEqual(Object.keys(site.crossModuleFeatureIcons).sort(), [...site.crossModuleFeatureIds].sort());
});

test('image and audio capabilities describe the native operation counts and export requirements in every language', () => {
  const imageSource = readFileSync(new URL('../../mac/Sources/ZislaKit/ImageProcessingOptions.swift', import.meta.url), 'utf8');
  const audioSource = readFileSync(new URL('../../mac/Sources/ZislaKit/AudioProcessingModels.swift', import.meta.url), 'utf8');
  const imageEnum = imageSource.match(/public enum ImageToolOperation[^\{]*\{([\s\S]*?)public var id/)[1];
  const audioEnum = audioSource.match(/public enum AudioToolOperation[^\{]*\{([\s\S]*?)public var id/)[1];
  const imageCount = [...imageEnum.matchAll(/^\s*case (\w+)/gm)].length;
  const audioCount = [...audioEnum.matchAll(/^\s*case ([\w, ]+)/gm)].flatMap((match) => match[1].split(',')).length;
  assert.equal(imageCount, 9);
  assert.equal(audioCount, 27);
  assert.match(imageSource, /conversionFormats: \[Self\] = \[\.png, \.jpeg, \.webp, \.avif, \.jpegXL\]/);
  for (const locale of siteLocales) {
    const features = site.getSiteContent(locale).extensions.features;
    assert.ok(features.imageTools.detail.includes(String(imageCount)), `${locale}: native image tool count`);
    assert.ok(features.audioTools.detail.includes(String(audioCount)), `${locale}: native audio tool count`);
    for (const format of ['PNG', 'JPEG', 'WebP', 'AVIF', 'JPEG XL', 'ZIP']) {
      assert.ok(features.imageTools.description.includes(format), `${locale}: image export ${format}`);
    }
    for (const requirement of ['FFmpeg', 'ffprobe', 'LUFS']) {
      assert.ok(features.audioTools.description.includes(requirement), `${locale}: audio ${requirement}`);
    }
    assert.ok(features.capture.description.includes('HDR'), `${locale}: conditional HDR capture`);
    const ai = site.getSiteContent(locale).showcase.modules.aiMonitor.caption;
    for (const term of ['5h/7d', 'Grok Build', '.xlsx']) assert.ok(ai.includes(term), `${locale}: AI ${term}`);
  }
});

test('media processing animation guidance is authored in every language', () => {
  const animationTerms = {
    en: 'Operation-specific animations', 'zh-Hans': '按操作显示独立动画', 'zh-Hant': '依操作顯示獨立動畫',
    ja: '操作に応じたアニメーション', ko: '작업별 애니메이션', fr: 'Animations propres à chaque opération',
    de: 'Animationen passend zum Vorgang', es: 'Animaciones por operación', 'pt-BR': 'Animações por operação',
    it: 'Animazioni specifiche per operazione', nl: 'Animaties per bewerking', ru: 'Анимации по типу операции',
    ar: 'رسوم متحركة بحسب العملية', th: 'ภาพเคลื่อนไหวตามการทำงาน', id: 'Animasi sesuai operasi',
    vi: 'Hoạt ảnh theo thao tác', tr: 'İşleme özgü animasyonlar',
  };
  for (const locale of siteLocales) {
    for (const id of ['imageTools', 'audioTools', 'pdf']) {
      const authored = authoredCatalogs.get(locale)?.extensions?.features?.[id]?.detail;
      assert.ok(authored?.includes(animationTerms[locale]), `${locale}: authored ${id} animation guidance`);
      assert.equal(authored, site.getSiteContent(locale).extensions.features[id].detail, `${locale}: no fallback for ${id}`);
    }
    const guide = locale === 'en' ? '../../mac/README.md'
      : locale === 'zh-Hans' ? '../../mac/README.zh-CN.md' : `../../docs/locales/${locale}/mac/README.md`;
    const instructions = readFileSync(new URL(guide, import.meta.url), 'utf8');
    assert.ok(instructions.includes('ZISLA_DEBUG_MOTION=processing make update'), `${locale}: documented preview command`);
    assert.ok(instructions.includes('49'), `${locale}: all operations previewed`);
    if (locale === 'en') {
      assert.ok(instructions.includes('open Settings with Image Tools selected'));
      assert.ok(!instructions.includes('standalone debug preview'));
    }
    if (locale === 'zh-Hans') {
      assert.ok(instructions.includes('会打开已选中「图片工具」的设置页'));
      assert.ok(!instructions.includes('单独预览全部 49 个操作'));
    }
  }
});

test('every authored catalog documents unified PDF watermarks, full-page tiling and preserved internal links', () => {
  const source = readFileSync(new URL('../../mac/Sources/Zisla/PDFToolsModuleView.swift', import.meta.url), 'utf8');
  const operations = source.match(/enum PDFToolOperation[^\{]*\{([\s\S]*?)var id/)[1];
  const count = [...operations.matchAll(/^\s*case (\w+)/gm)].length;
  const tilingTerms = {
    'zh-Hans': '全页平铺', 'zh-Hant': '全頁平鋪', en: 'full-page tiling',
    ja: 'ページ全体への繰り返し配置', ko: '전체 페이지에 반복 배치',
    fr: 'sur toute la page', de: 'auf der ganzen Seite', es: 'en toda la página',
    'pt-BR': 'em toda a página', it: 'su tutta la pagina', nl: 'over de hele pagina',
    ru: 'по всей странице', ar: 'على كامل الصفحة', th: 'ซ้ำเต็มหน้า',
    id: 'di seluruh halaman', vi: 'lặp trên toàn trang', tr: 'tüm sayfaya tekrarlı',
  };
  const internalLinkTerms = {
    'zh-Hans': 'PDF 内部链接的目标页、位置和缩放比例',
    'zh-Hant': 'PDF 內部連結的目標頁、位置與縮放比例',
    en: 'links within the PDF, including their target page, position and zoom',
    ja: 'PDF 内部リンクの移動先ページ、位置、ズーム倍率',
    ko: 'PDF 내부 링크의 대상 페이지, 위치와 확대 비율',
    fr: 'la page cible, la position et le zoom des liens internes du PDF',
    de: 'Zielseite, Position und Zoom interner PDF-Links',
    es: 'la página de destino, la posición y el zoom de los enlaces internos del PDF',
    'pt-BR': 'a página de destino, a posição e o zoom dos links internos do PDF',
    it: 'pagina di destinazione, posizione e zoom dei collegamenti interni del PDF',
    nl: 'de doelpagina, positie en zoom van interne PDF-links',
    ru: 'целевую страницу, позицию и масштаб внутренних ссылок PDF',
    ar: 'صفحة الوجهة وموضعها ومستوى التكبير للروابط الداخلية في PDF',
    th: 'หน้าปลายทาง ตำแหน่ง และระดับการซูมของลิงก์ภายใน PDF',
    id: 'halaman tujuan, posisi, dan tingkat zoom tautan internal PDF',
    vi: 'trang đích, vị trí và mức thu phóng của liên kết nội bộ PDF',
    tr: 'PDF iç bağlantılarının hedef sayfasını, konumunu ve yakınlaştırma düzeyini',
  };
  for (const locale of siteLocales) {
    const features = authoredCatalogs.get(locale)?.extensions?.features;
    for (const id of ['imageTools', 'pdf']) {
      assert.equal(typeof features?.[id]?.description, 'string', `${locale}: author ${id} watermark instructions`);
      assert.ok(features[id].description.includes(tilingTerms[locale]), `${locale}: ${id} full-page tiling`);
      if (locale !== 'en') assert.notEqual(features[id].description, english.extensions.features[id].description);
    }
    for (const field of ['description', 'detail']) {
      assert.match(features.pdf[field], new RegExp(`\\b${count}\\b`), `${locale}: native PDF operation count in ${field}`);
    }
    assert.ok(features.pdf.description.includes(internalLinkTerms[locale]), `${locale}: preserve PDF link destinations`);
    const readme = locale === 'en' ? '../../mac/README.md'
      : locale === 'zh-Hans' ? '../../mac/README.zh-CN.md' : `../../docs/locales/${locale}/mac/README.md`;
    assert.ok(readFileSync(new URL(readme, import.meta.url), 'utf8').includes(internalLinkTerms[locale]),
      `${locale}: document preserved PDF link destinations`);
  }
});

test('Rakazo activity and token imports are documented in every locale', () => {
  assert.match(english.help.guides.ai.steps[3], /running Rakazo Desktop bots/);
  assert.match(english.help.guides.ai.steps[3], /saved token usage under Pi even when the desktop app is closed/);
  for (const locale of siteLocales) {
    const authored = authoredCatalogs.get(locale)?.help?.guides?.ai?.steps?.[3];
    assert.equal(typeof authored, 'string', `${locale} must author its usage import instructions`);
    for (const term of ['Rakazo', 'Pi', 'Grok Build', '~/.grok/sessions']) {
      assert.ok(authored.includes(term), `${locale}: usage instructions ${term}`);
    }
    assert.equal(site.getSiteContent(locale).help.guides.ai.steps[3], authored);
    if (locale !== 'en') assert.notEqual(authored, english.help.guides.ai.steps[3]);
    assert.ok(renderHelpInMemory(locale).html.includes(escapedText(authored)), `${locale} must render its usage instructions`);
    const readme = locale === 'en' ? '../../mac/README.md'
      : locale === 'zh-Hans' ? '../../mac/README.zh-CN.md' : `../../docs/locales/${locale}/mac/README.md`;
    const reference = locale === 'en' ? '../../mac/Docs/cli-reference.md'
      : locale === 'zh-Hans' ? '../../mac/Docs/cli-reference.zh-CN.md' : `../../docs/locales/${locale}/mac/Docs/cli-reference.md`;
    assert.ok(readFileSync(new URL(readme, import.meta.url), 'utf8').includes(authored), `${locale} README usage instructions`);
    const overview = locale === 'en' ? '../../README.md'
      : locale === 'zh-Hans' ? '../../README.zh-CN.md' : `../../docs/locales/${locale}/README.md`;
    assert.ok(readFileSync(new URL(overview, import.meta.url), 'utf8').includes(authored), `${locale} root README usage instructions`);
    const documentation = readFileSync(new URL(reference, import.meta.url), 'utf8');
    for (const term of ['Rakazo', 'Grok Build', '`pi`', '`turn_completed`', '~/.grok/sessions/**/updates.jsonl']) {
      assert.ok(documentation.includes(term), `${locale}: CLI reference ${term}`);
    }
  }
});

test('pushed status cards are documented and rendered on Home and Help in every locale', () => {
  const commands = ['card-update', 'card-list', 'card-remove'];
  const forbidden = ['Script Status Cards', 'Settings → Features', '脚本状态卡片', '设置 → 功能'];
  for (const locale of siteLocales) {
    const caption = authoredCatalogs.get(locale)?.showcase?.modules?.dashboard?.caption;
    assert.equal(typeof caption, 'string', `${locale} must author the Home status card caption`);
    assert.ok(caption.includes('zislactl card-update'), `${locale} Home caption must mention zislactl card-update`);
    if (locale !== 'en') assert.notEqual(caption, english.showcase.modules.dashboard.caption, `${locale} Home caption must be translated`);
    assert.equal(site.getSiteContent(locale).showcase.modules.dashboard.caption, caption);
    assert.ok(renderInMemory(locale).html.includes(escapedText(caption)), `${locale} must render the Home status card intro`);

    const step = authoredCatalogs.get(locale)?.help?.guides?.ai?.steps?.[4];
    assert.equal(typeof step, 'string', `${locale} must author the status card guide`);
    for (const command of commands) assert.ok(step.includes(command), `${locale}: ${command}`);
    for (const term of forbidden) assert.ok(!step.includes(term) && !caption.includes(term), `${locale} must not mention removed ${term}`);
    if (locale !== 'en') assert.notEqual(step, english.help.guides.ai.steps[4]);
    assert.equal(site.getSiteContent(locale).help.guides.ai.steps[4], step);
    assert.ok(renderHelpInMemory(locale).html.includes(escapedText(step)), `${locale} must render the status card guide`);

    const base = locale === 'en' || locale === 'zh-Hans' ? '../../' : `../../docs/locales/${locale}/`;
    const suffix = locale === 'zh-Hans' ? '.zh-CN.md' : '.md';
    const reference = readFileSync(new URL(base + 'mac/Docs/cli-reference' + suffix, import.meta.url), 'utf8');
    const summary = reference.split('## `card-update` / `card-list` / `card-remove`\n\n')[1]?.split('\n\n')[0];
    assert.ok(summary && step.startsWith(summary), `${locale}: CLI reference introduction`);
    for (const term of forbidden) assert.ok(!summary.includes(term), `${locale}: CLI summary must not mention removed ${term}`);
    for (const file of ['README', 'mac/README']) {
      const text = readFileSync(new URL(base + file + suffix, import.meta.url), 'utf8');
      assert.ok(text.includes(summary), `${locale}: ${file} must document status cards on Home`);
    }
    for (const term of [...commands, '--ttl', '--open-https', '--copy-ssh-target', '--copy-ssh-command',
      '--stop-tcp-port', 'expiresAt', 'SIGTERM', 'https://github.com/OWNER/REPO/pull/53/checks']) {
      assert.ok(reference.includes(term), `${locale}: CLI reference ${term}`);
    }
  }
});

test('inline AI approval and quick reply hooks are documented across all 17 locales', () => {
  const commands = ['response-poll', 'response-wait', 'response-clear'];
  for (const locale of siteLocales) {
    const step = authoredCatalogs.get(locale)?.help?.guides?.ai?.steps?.[8];
    assert.equal(typeof step, 'string', `${locale} must author the inline approval guide`);
    for (const command of commands) assert.ok(step.includes(command), `${locale}: ${command}`);
    if (locale !== 'en') assert.notEqual(step, english.help.guides.ai.steps[8]);
    assert.equal(site.getSiteContent(locale).help.guides.ai.steps[8], step);
    assert.ok(renderHelpInMemory(locale).html.includes(escapedText(step)), `${locale} must render the inline approval guide`);

    const base = locale === 'en' || locale === 'zh-Hans' ? '../../' : `../../docs/locales/${locale}/`;
    const suffix = locale === 'zh-Hans' ? '.zh-CN.md' : '.md';
    const reference = readFileSync(new URL(base + 'mac/Docs/cli-reference' + suffix, import.meta.url), 'utf8');
    const summary = reference.split('## `response-poll` / `response-wait` / `response-clear`\n\n')[1]?.split('\n\n')[0];
    assert.ok(summary && step.startsWith(summary), `${locale}: CLI reference inline approval introduction`);
    for (const file of ['README', 'mac/README']) {
      const text = readFileSync(new URL(base + file + suffix, import.meta.url), 'utf8');
      assert.ok(text.includes(summary), `${locale}: ${file} must document inline AI approval`);
    }
    for (const term of [...commands, '--consume', '--timeout', '--since', '75']) {
      assert.ok(reference.includes(term), `${locale}: CLI reference ${term}`);
    }
  }
});

test('AI quota sources and shared Zed and Delta billing are documented in every locale', () => {
  for (const locale of siteLocales) {
    const authored = authoredCatalogs.get(locale);
    const content = site.getSiteContent(locale);
    const caption = authored.showcase.modules.aiMonitor.caption;
    const step = authored.help.guides.ai.steps[1];
    for (const term of ['Antigravity', 'Gemini', 'Claude/GPT', 'Gemini App', 'Gemini CLI', 'Cookie']) {
      assert.ok(caption.includes(term), `${locale}: AI quota description ${term}`);
    }
    for (const term of ['Antigravity', 'Claude/GPT', 'Gemini App', 'Gemini CLI', 'gemini.google.com/usage', 'Cookie', 'Zed / Delta', 'dashboard.zed.dev', 'GPT', 'Codex', 'Grok Build', 'Antigravity CLI', 'agy', 'Copilot CLI', 'Qoder']) {
      assert.ok(step.includes(term), `${locale}: AI credential guide ${term}`);
    }
    const sharedAccount = step.slice(step.indexOf('dashboard.zed.dev') + 'dashboard.zed.dev'.length);
    assert.ok(sharedAccount.includes('Zed') && sharedAccount.includes('Delta'), locale + ': the saved account applies to both providers');
    const root = ['en', 'zh-Hans'].includes(locale) ? '' : 'docs/locales/' + locale + '/';
    const suffix = locale === 'zh-Hans' ? '.zh-CN.md' : '.md';
    for (const path of ['README', 'mac/README', 'mac/Docs/architecture']) {
      const doc = readFileSync(new URL('../../' + root + path + suffix, import.meta.url), 'utf8');
      assert.ok(doc.includes(step), locale + ': ' + path + ' matches the AI credential guide');
    }
    assert.equal(content.showcase.modules.aiMonitor.caption, caption);
    assert.equal(content.help.guides.ai.steps[1], step);
    if (locale !== 'en') {
      assert.notEqual(caption, english.showcase.modules.aiMonitor.caption);
      assert.notEqual(step, english.help.guides.ai.steps[1]);
    }
    assert.ok(renderInMemory(locale, site.changelogEntries, {}, { page: 'help' }).html.includes(escapedText(step)));
  }
});

test('per-agent Google AI Ultra quotas and Antigravity priority are authored in every locale', () => {
  for (const locale of siteLocales) {
    const authored = authoredCatalogs.get(locale);
    const content = site.getSiteContent(locale);
    const caption = authored.showcase.modules.aiMonitor.caption;
    const step = authored.help.guides.ai.steps[1];
    for (const term of ['OpenCode · Gemini', 'Pi · Gemini', 'Hermes Agent · Gemini', 'omp · Gemini', 'OpenClaw · Gemini', 'fx · Gemini', 'Amp · Gemini']) {
      assert.ok(caption.includes(term), `${locale}: AI caption includes ${term}`);
      assert.ok(step.includes(term), `${locale}: AI help step includes ${term}`);
    }
    for (const term of ['Antigravity.app', 'Gemini.app', 'conversation_summaries.db', 'session_v2']) {
      assert.ok(step.includes(term), `${locale}: AI help step documents priority ${term}`);
    }
    assert.equal(content.showcase.modules.aiMonitor.caption, caption);
    assert.equal(content.help.guides.ai.steps[1], step);
    if (locale !== 'en') {
      assert.notEqual(caption, english.showcase.modules.aiMonitor.caption);
      assert.notEqual(step, english.help.guides.ai.steps[1]);
    }
    assert.ok(renderInMemory(locale, site.changelogEntries, {}, { page: 'help' }).html.includes(escapedText(step)));
  }
});

test('Qoder regions, single-line credentials and scroll effects are documented in every locale', () => {
  const baseline = english.help.guides.ai.steps[2];
  assert.match(baseline, /title, input and actions on one line/);
  assert.match(baseline, /Global and China independently on the same Qoder row/);
  assert.match(baseline, /shrink slightly at the top and grow at the bottom.*Reduce Motion/);
  for (const locale of siteLocales) {
    const step = authoredCatalogs.get(locale).help.guides.ai.steps[2];
    const directory = ['en', 'zh-Hans'].includes(locale) ? '' : `docs/locales/${locale}/`;
    const readme = locale === 'zh-Hans' ? 'README.zh-CN.md' : 'README.md';
    const architecture = locale === 'zh-Hans' ? 'architecture.zh-CN.md' : 'architecture.md';
    const description = readFileSync(new URL(`../../${directory}${readme}`, import.meta.url), 'utf8')
      .split('\n\n').find(paragraph => paragraph.length > 50 && step.endsWith(paragraph));
    assert.ok(description?.includes('Qoder'), `${locale}: explain Qoder selection, credential layout and scroll motion`);
    if (locale !== 'en') assert.notEqual(step, baseline, `${locale}: authored translation`);
    assert.equal(site.getSiteContent(locale).help.guides.ai.steps[2], step);
    assert.ok(renderHelpInMemory(locale).html.includes(escapedText(description)), `${locale}: help rendering`);
    for (const path of [directory + readme, directory + 'mac/' + readme, directory + 'mac/Docs/' + architecture]) {
      assert.ok(readFileSync(new URL(`../../${path}`, import.meta.url), 'utf8').includes(description), `${path}: layout guidance`);
    }
  }
});

test('current feature descriptions keep meeting, power and application-repair conditions explicit', () => {
  const content = site.getSiteContent('en');
  assert.match(content.showcase.modules.dashboard.caption, /AI work is grouped by application on Home/);
  assert.match(content.showcase.modules.agenda.caption, /Events with a meeting link.*10 minutes before the start.*one-click join/);
  assert.match(content.showcase.modules.agenda.caption, /Create a meeting note.*link and unlink existing context notes/);
  assert.match(content.showcase.modules.shelf.caption, /Search, select and share.*ZIP or PDF.*resize or convert images/);
  assert.match(content.showcase.modules.shelf.caption, /Quick Notes or the recording studio/);
  assert.match(content.showcase.modules.mail.caption, /one message or all messages shown in the list as read/);
  assert.match(content.showcase.modules.mail.caption, /in the background every 5 minutes/);
  assert.match(content.showcase.modules.toolbox.caption, /Pause, resume or reset.*compact horizontal and vertical/);
  assert.match(content.showcase.modules.system.caption, /automatic power modes for plugged-in and battery use.*20% or below/);
  assert.match(content.showcase.modules.system.caption, /100% immediately when macOS offers it/);
  assert.match(content.extensions.features.copyAssistant.description, /integrity, signature and macOS security policy.*after the checks pass/);
  assert.match(content.extensions.features.copyAssistant.description, /Notify When macOS Cannot Open an App.*on by default.*requires Accessibility permission/);
  assert.match(content.extensions.features.capture.description, /slow automatic scrolling.*HDR screenshots on supported devices/);
  assert.match(content.extensions.features.floatingIsland.description, /Reorder.*Settings → Dynamic Island Layout/);
  assert.match(content.extensions.features.dailyBriefing.description, /real account allowances and their sampling times/);
  assert.match(content.ai.lede, /tasks by application.*model usage by date.*remaining account allowances/);
  assert.match(content.ai.privacyPoints[0], /Task status and usage stay on your Mac/);
  assert.match(content.ai.privacyPoints[1], /Prompts and replies are not read/);
  assert.match(content.ai.privacyPoints[2], /Conversations are not uploaded/);
  assert.match(content.help.guides.ai.permissions, /Allowance checks contact the provider/);
  assert.match(content.help.guides.ai.output, /provider samples, not token estimates.*unavailable data stays unavailable/);
  assert.doesNotMatch(content.showcase.modules.aiMonitor.caption, /remaining allowances hidden/);
  assert.match(content.showcase.modules.aiMonitor.caption, /Remaining-quota rings.*compact island layouts/);
  assert.match(content.showcase.modules.download.caption, /Settings → Dependency Components.*daily updates for installed components/);
  assert.match(content.extensions.features.floatingIsland.description, /priority of compact status information/);
  assert.match(content.extensions.features.voice.description, /System Monitor and Cleanup.*7, 15 or 30 days.*preserving transcripts.*off by default/);
  assert.match(content.extensions.features.browserDownloads.description, /actual target filename.*browser makes it available/);
  assert.match(content.extensions.features.copyAssistant.description, /Reorder actions for each recognised type.*Settings → Quick Actions/);
  assert.match(content.extensions.features.copyAssistant.description, /regional symbols and prefixed currency codes/);
  assert.match(content.faq.items.storage.answer, /independent folders for downloads, PDF tools, image tools, screenshots, recordings, Quick Actions and daily briefings/);
  assert.match(content.faq.items.network.answer, /AI account quota checks.*selected providers’ services/);
});

test('current release describes source grouping, cleanup, HDR and saved preferences', () => {
  assert.match(english.showcase.modules.clipboard.caption, /search local clipboard history.*text in images.*type or source app/);
  assert.match(english.showcase.modules.system.caption, /background.*island progress and results/);
  assert.match(english.showcase.modules.system.caption, /duplicate application installations.*leftovers/);
  assert.match(english.showcase.modules.quickNotes.caption, /Command-arrow.*native body typography/);
  assert.match(english.showcase.modules.volumeMixer.caption, /remembered per application.*stale audio sources/);
  assert.match(english.showcase.modules.aiMonitor.caption, /account regions independently.*daily usage records/i);
  assert.match(english.extensions.features.recording.description, /HDR on compatible devices.*media imports from the shelf/);
  assert.match(english.extensions.features.permissions.description, /status refreshes after access is granted/);
  assert.match(english.extensions.features.capture.description, /Window snapping includes the settings window/);
  assert.match(english.extensions.features.windowPreviews.description, /oldest on the left to newest on the right.*peeks that window on screen.*duplicate windows.*context menus/);
  for (const locale of siteLocales) {
    const description = authoredCatalogs.get(locale)?.extensions?.features?.windowPreviews?.description;
    assert.ok(description, `missing windowPreviews.description override for ${locale}`);
    if (locale !== 'en') {
      assert.notEqual(description, english.extensions.features.windowPreviews.description, `untranslated windowPreviews.description for ${locale}`);
    }
    assert.ok(description.length > 80, `windowPreviews.description looks incomplete for ${locale}`);
  }
  assert.match(english.extensions.features.copyAssistant.description, /here-documents/);
  assert.match(english.extensions.features.copyAssistant.description, /Quick Notes and clipboard history.*Match Priority.*Quick Notes First or Clipboard First/);
  assert.match(english.extensions.features.copyAssistant.detail, /Quick Notes & clipboard match/);
  assert.match(english.faq.items.storage.answer, /Restore all save folders to their defaults/);
});

test('feedback, update history and completion guidance match current behavior in all 17 languages', () => {
  assert.match(english.download.copy, /Settings → Feedback & Updates.*GitHub.*Gitee.*update policy.*version.*actions/);
  assert.match(english.download.copy, /timeline.*3 versions per page.*17 languages/);
  assert.match(english.download.copy, /brief notification.*no release-notes window opens automatically at startup/);
  assert.match(english.download.copy, /compact control.*checking, download progress and restart.*without separate update windows/);
  assert.doesNotMatch(english.download.copy, /skip it and zisla will not bring it up again/);
  assert.doesNotMatch(english.download.copy, /Read release notes before installing an update and after restarting/);
  assert.match(english.showcase.modules.download.caption, /percentage.*water-ripple/);
  assert.match(english.extensions.features.pet.description, /first-frame preview before importing/);
  assert.match(english.help.preferences[1], /first-frame preview before importing/);
  assert.match(english.extensions.features.permissions.description, /ring.*granted permissions.*total/);

  for (const locale of siteLocales) {
    const authored = authoredCatalogs.get(locale);
    const content = site.getSiteContent(locale);
    const homeHtml = renderInMemory(locale).html;
    const helpHtml = renderHelpInMemory(locale).html;
    const entries = [
      ['update guidance', authored.download.copy, content.download.copy, english.download.copy, homeHtml],
      ['download progress', authored.showcase.modules.download.caption, content.showcase.modules.download.caption, english.showcase.modules.download.caption, homeHtml],
      ['pet import', authored.extensions.features.pet.description, content.extensions.features.pet.description, english.extensions.features.pet.description, homeHtml],
      ['permission summary', authored.extensions.features.permissions.description, content.extensions.features.permissions.description, english.extensions.features.permissions.description, homeHtml],
      ['pet import help', authored.help.preferences[1], content.help.preferences[1], english.help.preferences[1], helpHtml],
    ];
    for (const [name, value, resolved, baseline, html] of entries) {
      assert.equal(typeof value, 'string', `${locale}: authors ${name}`);
      assert.ok(value.trim(), `${locale}: nonempty ${name}`);
      assert.equal(resolved, value, `${locale}: no English fallback for ${name}`);
      if (locale !== 'en') assert.notEqual(value, baseline, `${locale}: translates ${name}`);
      assert.ok(html.includes(escapedText(value)), `${locale}: renders ${name}`);
    }
    for (const term of ['GitHub', 'Gitee', '3', '17']) {
      assert.ok(authored.download.copy.includes(term), `${locale}: update guidance includes ${term}`);
    }
    const localization = readFileSync(new URL(
      `../../mac/Resources/Localization/${locale}.lproj/Localizable.strings`, import.meta.url
    ), 'utf8');
    const label = localization.match(/^"反馈与更新" = "([^"]+)";/m)?.[1];
    assert.ok(label && authored.download.copy.includes(label), `${locale}: uses the app's feedback and updates label`);
    const restartLabel = localization.match(/^"重启以完成升级" = "([^"]+)";/m)?.[1];
    assert.ok(restartLabel && authored.download.copy.includes(restartLabel), `${locale}: uses the app's restart action`);
    const downloadLabel = localization.match(/^"下载更新" = "([^"]+)";/m)?.[1];
    assert.ok(downloadLabel && authored.download.copy.includes(downloadLabel), `${locale}: uses the app's inline download action`);
    const checkLabel = localization.match(/^"检查更新" = "([^"]+)";/m)?.[1];
    assert.ok(checkLabel && authored.download.copy.includes(checkLabel), `${locale}: documents the initial manual check`);
    assert.ok(authored.download.copy.indexOf(checkLabel) < authored.download.copy.indexOf(downloadLabel),
      `${locale}: checks before offering a download`);
    const guidance = authored.download.copy.slice(authored.download.copy.indexOf(label));
    const root = ['en', 'zh-Hans'].includes(locale) ? '' : `docs/locales/${locale}/`;
    const readme = locale === 'zh-Hans' ? 'README.zh-CN.md' : 'README.md';
    for (const path of [root + readme, root + 'mac/' + readme]) {
      const markdown = readFileSync(new URL('../../' + path, import.meta.url), 'utf8');
      assert.ok(markdown.includes(guidance), `${locale}: ${path} matches current update guidance`);
    }
  }
});

test('the inline pet catalog and its management controls are documented in all 17 languages', () => {
  assert.equal(siteLocales.length, 17);
  for (const locale of siteLocales) {
    const authored = authoredCatalogs.get(locale);
    const content = site.getSiteContent(locale);
    const localization = readFileSync(new URL(
      `../../mac/Resources/Localization/${locale}.lproj/Localizable.strings`, import.meta.url
    ), 'utf8');
    const deselectLabel = localization.match(/^"全不选" = "([^"]+)";/m)?.[1];
    assert.ok(deselectLabel, `${locale}: has a Deselect All label`);
    const intervalLabel = localization.match(/^"切换间隔" = "([^"]+)";/m)?.[1];
    assert.ok(intervalLabel, `${locale}: has a Rotation Interval label`);
    for (const [name, value, resolved, baseline, html] of [
      ['pet catalog', authored.extensions.features.pet.description, content.extensions.features.pet.description,
        english.extensions.features.pet.description, renderInMemory(locale).html],
      ['pet catalog help', authored.help.preferences[1], content.help.preferences[1],
        english.help.preferences[1], renderHelpInMemory(locale).html],
    ]) {
      assert.match(value, /6/, `${locale}: ${name} documents six columns`);
      assert.match(value, /300/, `${locale}: ${name} documents the bounded scrolling area`);
      assert.ok(value.includes(deselectLabel), `${locale}: ${name} documents the Deselect All action`);
      assert.ok(value.includes(intervalLabel), `${locale}: ${name} documents the Rotation Interval setting`);
      assert.equal(resolved, value, `${locale}: ${name} has no fallback`);
      if (locale !== 'en') assert.notEqual(value, baseline, `${locale}: ${name} is translated`);
      assert.ok(html.includes(escapedText(value)), `${locale}: renders ${name}`);
    }
    const root = ['en', 'zh-Hans'].includes(locale) ? '' : `docs/locales/${locale}/`;
    const readme = locale === 'zh-Hans' ? 'README.zh-CN.md' : 'README.md';
    for (const path of [root + readme, root + 'mac/' + readme]) {
      const markdown = readFileSync(new URL('../../' + path, import.meta.url), 'utf8');
      assert.ok(markdown.split('\n').some((line) => line.includes('300') && line.includes('6')),
        `${locale}: ${path} documents the inline pet grid`);
      assert.ok(markdown.includes(deselectLabel), `${locale}: ${path} documents the Deselect All action`);
      assert.ok(markdown.includes(intervalLabel), `${locale}: ${path} documents the Rotation Interval setting`);
    }
  }
});

test('system app-open alerts are documented in all 17 languages', () => {
  assert.equal(siteLocales.length, 17);
  for (const locale of siteLocales) {
    const table = readFileSync(new URL(`../../mac/Resources/Localization/${locale}.lproj/Localizable.strings`, import.meta.url), 'utf8');
    const switchTitle = table.match(/^"系统打不开应用时提醒" = "([^"]+)";$/m)?.[1];
    const description = authoredCatalogs.get(locale)?.extensions?.features?.copyAssistant?.description;
    assert.ok(switchTitle && description?.includes(switchTitle), `${locale} names the alert switch`);
    assert.equal(description, site.getSiteContent(locale).extensions.features.copyAssistant.description, `${locale} avoids fallback`);
    const base = locale === 'en' || locale === 'zh-Hans' ? '../../' : `../../docs/locales/${locale}/`;
    const readme = locale === 'zh-Hans' ? 'README.zh-CN.md' : 'README.md';
    for (const relative of [readme, `mac/${readme}`]) {
      const markdown = readFileSync(new URL(base + relative, import.meta.url), 'utf8');
      assert.ok(markdown.includes(switchTitle), `${locale} ${relative} documents the alert switch`);
    }
  }
});

test('Quick Actions saved-content matching is authored, rendered, and documented across all 17 locales', () => {
  assert.ok(!site.guideIds.includes('text-snippets'), 'removed standalone text-snippets guide must stay absent');
  assert.match(
    english.help.guides.clipboard.steps[6],
    /Quick Notes and Clipboard Match.*Match Priority.*Quick Notes First or Clipboard First/
  );
  for (const locale of siteLocales) {
    const authored = authoredCatalogs.get(locale);
    const content = site.getSiteContent(locale);
    const description = authored.extensions?.features?.copyAssistant?.description;
    const detail = authored.extensions?.features?.copyAssistant?.detail;
    const helpStep = authored.help?.guides?.clipboard?.steps?.[6];

    assert.equal(typeof description, 'string', `${locale} must author copyAssistant description`);
    assert.equal(typeof detail, 'string', `${locale} must author copyAssistant detail`);
    assert.equal(typeof helpStep, 'string', `${locale} must author clipboard help step for saved-content match`);
    assert.equal(content.extensions.features.copyAssistant.description, description);
    assert.equal(content.extensions.features.copyAssistant.detail, detail);
    assert.equal(content.help.guides.clipboard.steps[6], helpStep);

    if (locale !== 'en') {
      assert.notEqual(description, english.extensions.features.copyAssistant.description, locale);
      assert.notEqual(detail, english.extensions.features.copyAssistant.detail, locale);
      assert.notEqual(helpStep, english.help.guides.clipboard.steps[6], locale);
    }

    const homeHtml = renderInMemory(locale).html;
    assert.ok(homeHtml.includes(escapedText(description)), `${locale} homepage must render updated copyAssistant description`);
    assert.ok(homeHtml.includes(escapedText(detail)), `${locale} homepage must render updated copyAssistant detail`);
    assert.ok(renderHelpInMemory(locale).html.includes(escapedText(helpStep)), `${locale} help page must render saved-content match step`);

    const arch = locale === 'en' ? '../../mac/Docs/architecture.md'
      : locale === 'zh-Hans' ? '../../mac/Docs/architecture.zh-CN.md' : `../../docs/locales/${locale}/mac/Docs/architecture.md`;
    assert.ok(
      readFileSync(new URL(arch, import.meta.url), 'utf8').includes('ClipboardAssistantSavedContentMatcher'),
      `${locale} architecture doc must describe saved-content matching`
    );
  }
});

test('supported AI tools render Rakazo, Grok Build and Muse Code as distinct entries', () => {
  const tools = site.supportedAITools();
  assert.ok(!tools.includes('Cursor'));
  assert.ok(tools.includes('Muse Code'));
  assert.ok(tools.includes('Antigravity CLI (agy)'));
  assert.equal(new Set(tools).size, tools.length);
  const toolList = renderInMemory(defaultLocale).html.match(/<ul class="tool-list"[^>]*>(.*?)<\/ul>/)?.[1];
  assert.ok(toolList?.includes('>Rakazo</li>'), 'Rakazo appears in the homepage AI tool list');
  assert.ok(toolList?.includes('>Grok Build</li>'), 'Grok Build appears in the homepage AI tool list');
});

test('network proxy guidance includes GPT and Codex account quotas in every language', () => {
  for (const locale of siteLocales) {
    const proxy = authoredCatalogs.get(locale)?.help?.preferences?.[7];
    assert.equal(typeof proxy, 'string', `${locale}: authors network proxy scope`);
    assert.equal(proxy, site.getSiteContent(locale).help.preferences[7], `${locale}: no proxy guidance fallback`);
    assert.ok(renderHelpInMemory(locale).html.includes(escapedText(proxy)), `${locale}: renders its proxy guidance`);
    const root = ['en', 'zh-Hans'].includes(locale) ? '' : 'docs/locales/' + locale + '/';
    const suffix = locale === 'zh-Hans' ? '.zh-CN.md' : '.md';
    const doc = readFileSync(new URL('../../' + root + 'README' + suffix, import.meta.url), 'utf8');
    assert.ok(doc.includes(proxy), `${locale}: README matches its network proxy guidance`);
    assert.ok(proxy.includes('GPT') && proxy.includes('Codex'), `${locale}: names the affected OpenAI quota providers`);
  }
});

for (const locale of siteLocales) {
  test(`${locale} loads and renders complete current features without English fallback`, () => {
    const content = site.getSiteContent(locale);
    assert.deepEqual(Object.keys(content.showcase.modules).sort(), [...site.showcaseModuleIds].sort());
    assert.deepEqual(Object.keys(content.extensions.features).sort(), [...site.crossModuleFeatureIds].sort());
    assert.match(content.extensions.features.recommendedTools.description, /Zshell/);
    assert.doesNotMatch(content.extensions.features.recommendedTools.description, /Quiet\.md/);
    assert.match(content.extensions.features.localPlugins.description, /ZIP/);
    assert.match(content.extensions.features.localPlugins.description, /Glider/);
    const authored = new Map(strings(authoredCatalogs.get(locale), '').map(([path, value]) => [path.slice(1), value]));
    const baseline = new Map(updatedStrings(english));
    for (const [path, value] of updatedStrings(content)) {
      assert.equal(authored.get(path), value, `${locale}: ${path} must be authored without fallback`);
      assert.equal(typeof value, 'string', path);
      assert.ok(value.trim().length > 0, path);
      assert.doesNotMatch(value, /\bTODO\b|\bTBD\b/, path);
      assert.deepEqual(value.match(/\{\w+\}/g) ?? [], baseline.get(path).match(/\{\w+\}/g) ?? [], path);
      // "Privacy" is also the native heading in Italian and Dutch; authored-source checks still reject fallback.
      const sharedPrivacyHeading = path === 'ai.boundariesHeading' && ['it', 'nl'].includes(locale);
      if (locale !== 'en' && path !== 'showcase.modules.volumeMixer.points.2' && !sharedPrivacyHeading) {
        assert.notEqual(value, baseline.get(path), `${locale}: ${path} must have its own translation`);
      }
    }
    assert.equal(content.changelog.releaseNotes['v0.1.20'].length, 8);
    assert.equal(content.changelog.releaseNotes['v0.1.21'].length, 4);
    assert.equal(content.changelog.releaseNotes['v0.1.22'].length, 9);
    assert.equal(content.changelog.releaseNotes['v0.1.23'].length, 13);
    assert.equal(content.changelog.releaseNotes['v0.1.24'].length, 9);
    assert.equal(content.changelog.releaseNotes['v0.1.26'].length, 10);
    assert.equal(content.changelog.releaseNotes['v0.1.27'].length, 11);
    assert.equal(content.changelog.releaseNotes[site.latestRelease.version].length, 10);
    const rendered = renderInMemory(locale);
    const help = renderHelpInMemory(locale);
    for (const [path, value] of updatedStrings(content)) {
      if (path.startsWith('meta.')) continue;
      const expected = path.startsWith('faq.') || path === 'ai.title' ? value : escapedText(value);
      assert.ok((path.startsWith('help.') ? help.html : rendered.html).includes(expected), `${locale}: ${path} is rendered on its page`);
    }
    assert.equal((rendered.html.match(/class="workflow-module reveal-step"/g) ?? []).length, 12);
    assert.equal((rendered.html.match(/class="extension-item reveal-step"/g) ?? []).length, site.crossModuleFeatureIds.length);
    for (const id of changedFeatureIds) {
      const title = escapedText(content.extensions.features[id].title);
      assert.ok(rendered.html.includes(`<h3>${title}</h3>`), `${locale}: rendered ${id}`);
    }
    for (const id of ['imageTools', 'audioTools']) {
      const title = escapedText(content.extensions.features[id].title);
      const card = rendered.html.split('<article class="extension-item reveal-step"').find((part) =>
        part.slice(0, part.indexOf('</article>')).includes(`<h3>${title}</h3>`));
      assert.ok(card, `${locale}: standalone ${id} card`);
      assert.ok(card.slice(0, card.indexOf('</article>')).includes(`data-lucide="${id === 'imageTools' ? 'image' : 'waves'}"`),
        `${locale}: ${id} has its matching icon`);
    }
    assert.equal(rendered.document.documentElement.lang, locale);
    assert.equal(rendered.document.documentElement.dir, localeDirection(locale));
    assert.equal(rendered.document.title, content.meta.documentTitle);
    assert.ok(rendered.metadata.some(({ content: value }) => value === openGraphLocales[locale]));
    assert.ok(rendered.metadata.some(({ content: value }) => value === content.meta.description));
  });
}

test('release notes render by version while historical wording remains available', () => {
  const prepared = { version: 'v0.1.24', date: '2026-11-22', notes: ['ENGLISH FALLBACK SENTINEL'] };
  const historical = { version: 'v0.1.19', date: '2026-10-15', notes: ['HISTORICAL NOTE SENTINEL'] };
  const rendered = renderInMemory('zh-Hans', [prepared, historical]);
  for (const note of site.getSiteContent('zh-Hans').changelog.releaseNotes['v0.1.24']) {
    assert.ok(rendered.html.includes(note), 'prepared Chinese release note is rendered');
  }
  assert.ok(!rendered.html.includes('ENGLISH FALLBACK SENTINEL'));
  assert.ok(rendered.html.includes('HISTORICAL NOTE SENTINEL'), 'historical notes retain their original wording');
  const current = renderInMemory('zh-Hans', [historical]);
  assert.ok(!current.html.includes(site.getSiteContent('zh-Hans').changelog.releaseNotes['v0.1.24'][0]),
    'prepared notes do not replace the currently published release');
  const metadataOnly = renderInMemory('zh-Hans', [{ ...prepared, notes: [] }]);
  assert.ok(metadataOnly.html.includes(site.getSiteContent('zh-Hans').changelog.releaseNotes['v0.1.24'][0]),
    'a release entry can use its catalog notes without duplicating English source notes');
});


test('latest release downloads and README match the newest changelog entry', () => {
  const latest = site.changelogEntries[0];
  assert.equal(site.latestRelease.version, latest.version);
  assert.equal(site.latestRelease.date, latest.date);
  const releasePage = `https://github.com/wzz6423/zisla/releases/tag/${latest.version}`;
  const downloadRoot = `https://github.com/wzz6423/zisla/releases/download/${latest.version}/`;
  assert.equal(site.latestRelease.releasePage, releasePage);
  for (const key of ['dmg', 'zip', 'checksum', 'universalDmg', 'universalZip', 'intelDmg', 'intelZip']) {
    const url = site.latestRelease[key];
    assert.ok(url.startsWith(downloadRoot), key);
    const architecture = key.startsWith('universal') ? 'universal' : key.startsWith('intel') ? 'x86_64' : 'arm64';
    const extension = key === 'checksum' ? 'zip.sha256' : key.toLowerCase().endsWith('zip') ? 'zip' : 'dmg';
    assert.equal(url, `${downloadRoot}zisla-${latest.version}-macOS-${architecture}.${extension}`, key);
  }
  for (const filename of ['README.md', 'README.zh-CN.md']) {
    const readme = readFileSync(new URL(`../${filename}`, import.meta.url), 'utf8');
    assert.ok(readme.includes(releasePage), `${filename} includes the release page`);
    for (const key of ['dmg', 'zip', 'universalDmg', 'universalZip', 'intelDmg', 'intelZip']) {
      assert.ok(readme.includes(site.latestRelease[key]), `${filename} includes ${key}`);
    }
    for (const url of readme.match(/https:\/\/github\.com\/wzz6423\/zisla\/releases\/(?:tag|download)\/v[^\s]+/g)) {
      assert.ok(url.startsWith(releasePage) || url.startsWith(downloadRoot), `${filename}: ${url}`);
    }
  }
});

test('help languages mirror the native AppLanguage values', () => {
  const source = readFileSync(new URL('../../mac/Sources/ZislaCore/AppLocalization.swift', import.meta.url), 'utf8');
  const declaration = source.slice(source.indexOf('public enum AppLanguage'), source.indexOf('public var', source.indexOf('public enum AppLanguage')));
  const values = [...declaration.matchAll(/case \w+ = "([^"]+)"/g)].map((match) => match[1]);
  assert.deepEqual(values.sort(), [...siteLocales].sort());
});

test('desktop pin instructions are authored and rendered in all languages', () => {
  const englishGuide = english.help.guides['desktop-pins'];
  for (const locale of siteLocales) {
    const guide = authoredCatalogs.get(locale)?.help?.guides?.['desktop-pins'];
    assert.ok(guide, locale);
    assert.equal(guide.steps.length, 3, locale);
    const html = renderHelpInMemory(locale).html;
    for (const field of Object.keys(englishGuide)) {
      const values = [guide[field]].flat();
      assert.ok(values.every((value) => typeof value === 'string' && value.trim().length > 0), `${locale}: ${field}`);
      if (locale !== 'en') assert.notDeepEqual(guide[field], englishGuide[field], `${locale}: ${field}`);
      assert.ok(values.every((value) => html.includes(escapedText(value))), `${locale}: rendered ${field}`);
    }
  }
});

const timedAwakeTerms = {
  ar: [/الغطاء/, /إذن المسؤول/],
  de: [/Deckel/, /Administratoranfrage/],
  en: [/lid (?:is )?closed/, /administrator approval/],
  es: [/tapa/, /autorización de administrador/],
  fr: [/capot/, /autorisation d’administrateur/],
  id: [/penutup/, /izin administrator/],
  it: [/coperchio/, /autorizzazione di amministratore/],
  ja: [/蓋/, /管理者/],
  ko: [/덮개/, /관리자 권한/],
  nl: [/deksel/, /beheerdersrechten/],
  'pt-BR': [/tampa/, /autorização de administrador/],
  ru: [/крышк/, /права администратора/],
  th: [/ปิดฝา/, /สิทธิ์ผู้ดูแลระบบ/],
  tr: [/kapa[kğ]/i, /yönetici izni/],
  vi: [/đóng nắp/, /quyền quản trị viên/],
  'zh-Hans': [/合盖/, /管理员权限/],
  'zh-Hant': [/上蓋/, /管理員權限/],
};

test('timed keep awake instructions are authored, rendered and documented in all languages', () => {
  const baseline = english.help.guides['timed-idle-sleep'];
  assert.match(baseline.summary, /Keep the display on and prevent sleep while idle or with the lid closed/);
  assert.match(baseline.steps[0], /“Toolbox”.*“Timed Keep Awake”.*no separate switch/);
  for (const locale of siteLocales) {
    const guide = authoredCatalogs.get(locale)?.help?.guides?.['timed-idle-sleep'];
    assert.ok(guide, locale);
    assert.equal(guide.steps.length, 3, locale);
    const strings = readFileSync(new URL(
      `../../mac/Resources/Localization/${locale}.lproj/Localizable.strings`, import.meta.url
    ), 'utf8');
    const toolbox = strings.match(/^"小工具" = "([^"]+)";$/m)?.[1] ?? '小工具';
    const keepDisplayAwake = strings.match(/^"保持亮屏" = "([^"]+)";$/m)?.[1] ?? '保持亮屏';
    const timedKeepAwake = strings.match(/^"限时亮屏防休眠" = "([^"]+)";$/m)?.[1];
    const [enable, start, cancel] = guide.steps;
    const [lid, authorization] = timedAwakeTerms[locale];
    assert.equal(guide.title, timedKeepAwake, `${locale}: guide uses the app's timed keep-awake name`);
    assert.ok(enable.includes(toolbox) && enable.includes(guide.title),
      `${locale}: explain the Toolbox prerequisite without a separate timed switch`);
    assert.ok(start.includes(guide.title), `${locale}: the Toolbox button uses the same name`);
    assert.ok(cancel.includes(keepDisplayAwake) && cancel.includes('×'),
      `${locale}: explain how to end a timer that outlives Keep Display Awake`);
    assert.match(guide.summary, lid, `${locale}: explain that the timer keeps the Mac awake with the lid closed`);
    assert.match(cancel, lid, `${locale}: keep lid protection when the manual toggle is switched off`);
    assert.match(guide.permissions, authorization, `${locale}: explain administrator approval`);
    const html = renderHelpInMemory(locale).html;
    for (const field of Object.keys(baseline)) {
      const values = [guide[field]].flat();
      assert.ok(values.every((value) => typeof value === 'string' && value.trim().length > 0), `${locale}: ${field}`);
      if (locale !== 'en') assert.notDeepEqual(guide[field], baseline[field], `${locale}: ${field}`);
      assert.ok(values.every((value) => html.includes(escapedText(value))), `${locale}: rendered ${field}`);
    }
    const directory = locale === 'en' || locale === 'zh-Hans' ? '' : `docs/locales/${locale}/`;
    const readme = locale === 'zh-Hans' ? 'README.zh-CN.md' : 'README.md';
    for (const path of [directory + readme, directory + 'mac/' + readme]) {
      const contents = readFileSync(new URL('../../' + path, import.meta.url), 'utf8');
      assert.ok(contents.includes(enable), `${locale}: ${path} documents the Toolbox prerequisite`);
      assert.ok(contents.includes(start), `${locale}: ${path} documents starting the timer`);
      assert.ok(contents.includes(cancel), `${locale}: ${path} documents the running timer and cancellation`);
      assert.ok(contents.includes(guide.permissions), `${locale}: ${path} documents permission and hardware limits`);
      const restore = contents.split(guide.permissions, 2)[1]?.split('|', 1)[0].trim();
      assert.ok(restore && guide.output.startsWith(restore), `${locale}: ${path} documents restoring timed changes`);
    }
  }
});

test('timed idle sleep guidance distinguishes expiry from app exit', () => {
  const output = english.help.guides['timed-idle-sleep'].output;
  assert.match(output, /restores any sleep setting it changed when it expires, is canceled, is switched off, or when you quit zisla if Keep Display Awake is off\./);
  assert.match(output, /Other power requests stay active while the app is running\./);
  assert.match(output, /Keep Display Awake can leave the system sleep setting disabled after exit\./);
  const arabicOutput = authoredCatalogs.get('ar').help.guides['timed-idle-sleep'].output;
  assert.match(arabicOutput, /^يتراجع zisla عن تغييرات المؤقت في إعداد السكون عند انتهاء المدة أو إلغاء المؤقت أو إيقاف الميزة أو الخروج من التطبيق، بشرط أن تكون ميزة «إبقاء الشاشة نشطة» متوقفة\./);
  assert.match(arabicOutput, /تبقى طلبات الطاقة الأخرى سارية أثناء عمل التطبيق\./);
  assert.match(arabicOutput, /قد يظل إعداد سكون النظام معطّلًا بسبب «إبقاء الشاشة نشطة» بعد الخروج\./);
});

test('timed keep awake homepage intro is authored and rendered in all languages', () => {
  const englishCaption = english.showcase.modules.toolbox.caption;
  assert.match(englishCaption, /Timed Keep Awake is included in Toolbox without a separate switch/);
  assert.match(englishCaption, /keep the display on and prevent sleep while idle or with the lid closed/);
  assert.match(englishCaption, /The default is 30 minutes/);
  assert.match(englishCaption, /time left or cancel early/);
  for (const locale of siteLocales) {
    const caption = authoredCatalogs.get(locale)?.showcase?.modules?.toolbox?.caption;
    assert.equal(typeof caption, 'string', `${locale} must author its toolbox caption`);
    assert.equal(site.getSiteContent(locale).showcase.modules.toolbox.caption, caption, `${locale} avoids fallback`);
    const strings = readFileSync(new URL(
      `../../mac/Resources/Localization/${locale}.lproj/Localizable.strings`, import.meta.url
    ), 'utf8');
    const timedKeepAwake = strings.match(/^"限时亮屏防休眠" = "([^"]+)";$/m)?.[1];
    assert.ok(timedKeepAwake && caption.includes(timedKeepAwake),
      `${locale} homepage toolbox intro names Timed Keep Awake in its native wording`);
    const timedCaption = caption.slice(caption.indexOf(timedKeepAwake));
    const [lid, authorization] = timedAwakeTerms[locale];
    assert.match(timedCaption, lid, `${locale} homepage explains lid-close sleep prevention`);
    assert.match(timedCaption, authorization, `${locale} homepage explains administrator approval`);
    assert.match(caption, /(?<!\d)30(?!\d)/,
      `${locale} homepage toolbox intro states the 30-minute default duration`);
    if (locale !== 'en') {
      assert.notEqual(caption, englishCaption, `${locale} translates its toolbox caption`);
      assert.ok(!caption.includes('Timed Keep Awake'),
        `${locale} does not fall back to English for Timed Keep Awake`);
    }
    assert.ok(renderInMemory(locale).html.includes(escapedText(caption)),
      `${locale} renders the Timed Keep Awake intro on the homepage`);
  }
});

test('sequential paste uses authored homepage copy, guides, and matching READMEs in every locale', () => {
  const id = 'clipboard-paste-queue';
  const englishGuide = english.help.guides[id];
  const englishClipboard = english.showcase.modules.clipboard;
  assert.match(englishClipboard.caption, /Sequential Paste.*copy order.*shortcuts.*menu bar/);
  assert.match(englishClipboard.points[2], /Sequential Paste/);
  assert.match(englishGuide.shortcuts, /Start or Stop Collecting.*⌃⇧⌘D.*Paste Next.*⌃⇧⌘P.*Clear Queue.*⌃⇧⌘R.*cleared automatically.*Dynamic Island/);
  assert.match(englishGuide.steps[1], /Dynamic Island.*starts.*item joins.*stops/);
  assert.match(englishGuide.summary, /Dynamic Island previews the next item.*remaining/);
  assert.match(englishGuide.output, /Quick Actions.*pause during collection.*resume with the next copy/);
  assert.match(englishGuide.permissions, /Command\+V.*current input.*password fields.*custom editors/);

  for (const locale of siteLocales) {
    const clipboard = authoredCatalogs.get(locale)?.showcase?.modules?.clipboard;
    assert.ok(clipboard?.points?.[2], `${locale}: homepage sequential paste point`);
    if (locale !== 'en') {
      assert.notEqual(clipboard.points[2], englishClipboard.points[2], `${locale}: translated homepage point`);
    }
    const homeHtml = renderInMemory(locale).html;
    assert.ok(homeHtml.includes(escapedText(clipboard.caption)), `${locale}: rendered homepage caption`);
    assert.ok(homeHtml.includes(escapedText(clipboard.points[2])), `${locale}: rendered homepage point`);

    const guide = authoredCatalogs.get(locale)?.help?.guides?.[id];
    assert.ok(guide, locale);
    assert.equal(guide.steps.length, 3, locale);
    for (const key of ['⌃⇧⌘D', '⌃⇧⌘P', '⌃⇧⌘R']) {
      assert.ok(guide.shortcuts.includes(key), locale + ': default ' + key);
    }
    const localization = readFileSync(new URL(
      '../../mac/Resources/Localization/' + locale + '.lproj/Localizable.strings', import.meta.url
    ), 'utf8');
    const appLabel = (key) => {
      const match = localization.match(new RegExp('^"' + key + '" = "([^"]+)";$', 'm'));
      assert.ok(match, locale + ': missing app label for ' + key);
      return match[1];
    };
    const shortcutPath = [appLabel('信息'), appLabel('其他')].join(locale === 'ar' ? ' ← ' : ' → ');
    assert.ok(guide.entry.includes(shortcutPath), locale + ': app shortcut settings path');
    assert.ok(guide.steps[0].includes(appLabel('开始或停止收集')), locale + ': shared shortcut label');
    assert.ok(guide.steps[1].includes(appLabel('灵动岛')), locale + ': collection feedback');
    assert.ok(guide.summary.includes(appLabel('灵动岛')), locale + ': next paste preview');
    assert.ok(guide.output.includes(appLabel('快捷操作')), locale + ': copied content routing');
    const html = renderHelpInMemory(locale).html;
    assert.ok(html.includes(`id="guide-${id}"`), locale);
    for (const field of Object.keys(englishGuide)) {
      const values = [guide[field]].flat();
      assert.ok(values.every((value) => typeof value === 'string' && value.trim().length > 0), `${locale}: ${field}`);
      if (locale !== 'en') {
        assert.ok(values.every((value, index) => value !== [englishGuide[field]].flat()[index]), `${locale}: ${field}`);
      }
      assert.ok(values.every((value) => html.includes(escapedText(value))), `${locale}: rendered ${field}`);
    }
    const root = locale === 'en' || locale === 'zh-Hans' ? '' : `docs/locales/${locale}/`;
    const readme = locale === 'zh-Hans' ? 'README.zh-CN.md' : 'README.md';
    const doc = (path) => readFileSync(new URL('../../' + root + path, import.meta.url), 'utf8');
    const macDoc = doc('mac/' + readme);
    assert.ok(doc(readme).includes(guide.summary), locale);
    assert.ok(macDoc.includes(guide.summary), `${locale}: mac README preview`);
    assert.ok(macDoc.includes(guide.entry), `${locale}: mac README entry`);
    for (const step of guide.steps) {
      assert.ok(macDoc.includes(step), `${locale}: mac README step`);
    }
    assert.ok(macDoc.includes(guide.shortcuts), `${locale}: mac README shortcuts`);
    assert.ok(guide.permissions.includes('Command+V'), `${locale}: direct paste behavior`);
    assert.ok(macDoc.includes(guide.permissions), `${locale}: mac README paste behavior`);
  }
});

test('the homepage stays concise while linked help retains translated guides and demonstrations', () => {
  for (const locale of siteLocales) {
    const content = site.getSiteContent(locale);
    const homepage = renderInMemory(locale);
    assert.ok(homepage.html.includes(`href="./help.html?lang=${locale}">${escapedText(content.header.navItems.help)}</a>`), locale);
    assert.doesNotMatch(homepage.html, /class="user-guide|class="workflow-video|id="help"/);
    const { html, document, metadata } = renderHelpInMemory(locale);
    assert.doesNotMatch(html, /class="hero"|id="showcase"|id="changelog"/);
    assert.ok(html.includes(`href="./?lang=${locale}"`), `${locale}: help returns home`);
    for (const markup of [homepage.html, html]) {
      const footer = markup.match(/<footer\b[\s\S]*?<\/footer>/)?.[0];
      assert.ok(footer?.includes(`<a href="./help.html?lang=${locale}">${escapedText(content.header.navItems.help)}</a>`),
        `${locale}: both footers link to localized user help`);
    }
    for (const id of site.guideIds) {
      const guide = content.help.guides[id];
      assert.ok(guide.steps.length > 0, `${locale}: ${id} has actionable steps`);
      assert.ok(html.includes(`id="guide-${id}"`), `${locale}: ${id} has a stable destination`);
      const title = escapedText(guide.title);
      assert.ok(html.includes(`class="section-progress-link" href="#guide-${id}" aria-label="${title}"`),
        `${locale}: ${id} has a localized directory link`);
    }
    for (const id of site.workflowIds) {
      const { start, end, guide } = site.workflowExcerpts[id];
      assert.ok(start >= 0 && end > start && end <= 120, id);
      assert.ok(html.includes(`id="workflow-${id}"`), `${locale}: workflow destination`);
      assert.ok(html.includes(`src="${site.launchFilmMedia.video}#t=${start},${end}" poster="${site.launchFilmMedia.poster}"`),
        `${locale}: inline excerpt ${id} has a poster`);
      assert.ok(html.includes(`href="#guide-${guide}"`), `${locale}: workflow has instructions`);
    }
    assert.equal((html.match(/class="workflow-video" controls playsinline preload="none"/g) ?? []).length, site.workflowIds.length);
    assert.equal(document.documentElement.lang, locale);
    assert.equal(document.documentElement.dir, locale === 'ar' ? 'rtl' : 'ltr');
    assert.ok(metadata.some((entry) => entry.content === openGraphLocales[locale]));
  }
});

test('developer resources select complete documents in the chosen locale', () => {
  for (const locale of siteLocales) {
    const { html } = renderInMemory(locale);
    for (const id of site.documentationIds) {
      const link = site.documentationLink(id, locale);
      assert.equal(link.language, locale, `${locale}: document language`);
      const sourcePath = link.url.split('/blob/main/')[1];
      const original = site.documentationUrls[id].split('/blob/main/')[1];
      const expected = locale === 'en' ? original : locale === 'zh-Hans' ? original.replace(/\.md$/, '.zh-CN.md') :
        `docs/locales/${locale}/${original}`;
      assert.equal(sourcePath, expected, `${locale}: localized resource path`);
      assert.ok(existsSync(new URL(`../../${sourcePath}`, import.meta.url)), `${locale}: ${sourcePath} exists`);
      assert.ok(html.includes(`href="${link.url}"`), `${locale}: resource links to ${sourcePath}`);
    }
  }
});

const localizedDocuments = [
  'README.md', 'mac/README.md', 'mac/Docs/architecture.md',
  'mac/Docs/cli-reference.md', 'mac/Docs/releasing.md', 'CONTRIBUTING.md',
];
const fencedExamples = (markdown) => [...markdown.matchAll(/^[ \t]*```[^\n]*\n[\s\S]*?^[ \t]*```[ \t]*$/gm)].map((match) => match[0]);
const proseOnly = (markdown) => markdown.replace(/^[ \t]*```[^\n]*\n[\s\S]*?^[ \t]*```[ \t]*$/gm, '');
const markdownAnchors = (markdown) => {
  const anchors = new Set();
  const repeats = new Map();
  for (const match of proseOnly(markdown).matchAll(/^#{1,6} (.+)$/gm)) {
    const slug = match[1].replace(/[^\p{L}\p{N}\p{M}_\-\s]/gu, '')
      .trim().toLowerCase().replace(/\s/g, '-');
    const count = repeats.get(slug) ?? 0;
    repeats.set(slug, count + 1);
    anchors.add(count ? `${slug}-${count}` : slug);
  }
  return anchors;
};

test('documentation anchors retain literal code parameters in headings', () => {
  assert.deepEqual([...markdownAnchors('## `zislactl <command>`')], ['zislactl-command']);
});

test('all 17 documentation sets retain executable examples and local navigation', () => {
  const index = new URL('../../docs/locales/README.md', import.meta.url);
  const indexText = readFileSync(index, 'utf8');
  const documents = [index];
  for (const locale of siteLocales) {
    for (const path of localizedDocuments) {
      const source = new URL(`../../${path}`, import.meta.url);
      const localized = new URL(`../../${locale === 'en' ? path : locale === 'zh-Hans' ? path.replace(/\.md$/, '.zh-CN.md') :
        `docs/locales/${locale}/${path}`}`, import.meta.url);
      assert.ok(existsSync(localized), `${locale}: ${path} exists`);
      const markdown = readFileSync(localized, 'utf8');
      assert.ok(/^# .+/m.test(markdown) && /^## .+/m.test(markdown), `${locale}: ${path} has full document sections`);
      assert.equal((markdown.match(/^[ \t]*```/gm) ?? []).length, fencedExamples(markdown).length * 2,
        `${locale}: ${path} has closed code fences`);
      const indexedPath = locale === 'en' ? `../../${path}` : locale === 'zh-Hans' ?
        `../../${path.replace(/\.md$/, '.zh-CN.md')}` : `${locale}/${path}`;
      assert.ok(indexText.includes(indexedPath), `${locale}: ${path} is indexed`);
      if (locale !== 'en' && locale !== 'zh-Hans') {
        const englishMarkdown = readFileSync(source, 'utf8');
        assert.notEqual(proseOnly(markdown), proseOnly(englishMarkdown), `${locale}: ${path} contains authored translated prose`);
        assert.deepEqual(fencedExamples(markdown), fencedExamples(englishMarkdown), `${locale}: ${path} preserves executable examples`);
      }
      documents.push(localized);
    }
  }
  for (const document of documents) {
    for (const match of proseOnly(readFileSync(document, 'utf8')).matchAll(/!?\[[^\]]*\]\(([^\s)]+)(?:\s+[^)]*)?\)/g)) {
      if (/^[a-z][a-z0-9+.-]*:/i.test(match[1])) continue;
      const target = new URL(match[1], document);
      const hash = decodeURIComponent(target.hash.slice(1));
      target.hash = '';
      assert.ok(existsSync(target), `${document.pathname}: ${match[1]} exists`);
      if (hash && target.pathname.endsWith('.md')) {
        assert.ok(markdownAnchors(readFileSync(target, 'utf8')).has(hash), `${document.pathname}: ${match[1]} anchor exists`);
      }
    }
  }
});

test('explicit language links override saved preferences while invalid values leave preferences intact', () => {
  for (const locale of siteLocales) {
    const page = renderInMemory(locale, site.changelogEntries, {}, {
      url: `https://example.test/zisla/?lang=${locale}#guide-clipboard`, storedLocale: 'en',
    });
    assert.equal(vm.runInContext('readInitialLocale()', page.context), locale);
  }
  for (const value of ['xx', 'en-US', '<script>', 'javascript:alert(1)', '']) {
    const page = renderInMemory('fr', site.changelogEntries, {}, {
      url: `https://example.test/zisla/?lang=${encodeURIComponent(value)}#help`, storedLocale: 'fr',
    });
    assert.equal(vm.runInContext('readInitialLocale()', page.context), 'fr', value);
  }
  const page = renderInMemory('zh-Hans', site.changelogEntries, {}, { storedLocale: 'invalid' });
  assert.equal(vm.runInContext('readInitialLocale()', page.context), defaultLocale);
});

test('legacy homepage help links forward with language, query and destination intact', () => {
  for (const locale of siteLocales) {
    for (const destination of ['help', ...site.guideIds.map((id) => 'guide-' + id), ...site.workflowIds.map((id) => 'workflow-' + id)]) {
      const page = renderInMemory('en', site.changelogEntries, {}, {
        url: `https://example.test/zisla/?campaign=help&lang=${locale}#${destination}`, storedLocale: 'en',
      });
      assert.equal(page.navigations.length, 1);
      const url = page.navigations[0];
      assert.equal(url.pathname, '/zisla/help.html');
      assert.equal(url.searchParams.get('lang'), locale);
      assert.equal(url.searchParams.get('campaign'), 'help');
      assert.equal(url.hash, '#' + destination);
    }
  }
  for (const destination of ['showcase', 'film', 'guide-unknown', '%3Cimg%20onerror=alert(1)%3E']) {
    const page = renderInMemory('en', site.changelogEntries, {}, { url: `https://example.test/zisla/#${destination}` });
    assert.equal(page.navigations.length, 0, destination);
  }
  for (const search of ['', '?lang=xx&campaign=help']) {
    const page = renderInMemory('en', site.changelogEntries, {}, {
      url: `https://example.test/zisla/${search}#guide-shelf`, storedLocale: 'fr',
    });
    assert.equal(page.navigations[0].searchParams.get('lang'), 'fr', 'saved language applies to old links without a supported language');
    assert.equal(page.navigations[0].searchParams.get('campaign'), search ? 'help' : null);
  }
  const handlers = new Map();
  const page = renderInMemory('en', site.changelogEntries, {}, { windowHandlers: handlers });
  page.window.location.hash = '#guide-shelf';
  handlers.get('hashchange')();
  assert.equal(page.navigations[0].hash, '#guide-shelf');
});

test('help metadata and cross-page links retain locale and safely encode the query', () => {
  for (const locale of siteLocales) {
    const page = renderHelpInMemory(locale);
    const content = site.getSiteContent(locale);
    assert.equal(page.document.title, content.help.title + ' · zisla');
    assert.ok(page.metadata.some((entry) => entry.name === 'description' && entry.content === content.help.lede));
    assert.ok(page.metadata.some((entry) => entry.property === 'og:title' && entry.content === page.document.title));
    assert.ok(page.metadata.some((entry) => entry.property === 'og:description' && entry.content === content.help.lede));
    assert.equal(page.document.documentElement.dir, localeDirection(locale));
  }
  const page = renderInMemory('ar', site.changelogEntries, {}, {
    url: 'https://example.test/zisla/?campaign=sample&lang=ar&source=docs',
  });
  assert.ok(page.html.includes('href="./help.html?campaign=sample&amp;lang=ar&amp;source=docs"'));
  const help = renderHelpInMemory('ar', site.changelogEntries, {}, {
    url: 'https://example.test/zisla/help.html?campaign=sample&lang=ar&source=docs#guide-ai',
  });
  assert.ok(help.html.includes('href="./?campaign=sample&amp;lang=ar&amp;source=docs#showcase"'));
  assert.ok(help.html.includes('class="header-cta" href="./?campaign=sample&amp;lang=ar&amp;source=docs#download"'));
  for (const markup of [page.html, help.html]) {
    const footer = markup.match(/<footer\b[\s\S]*?<\/footer>/)?.[0];
    assert.ok(footer?.includes(`<a href="./help.html?campaign=sample&amp;lang=ar&amp;source=docs">${escapedText(site.getSiteContent('ar').header.navItems.help)}</a>`),
      'footer help keeps the selected language and query on both pages');
  }
  assert.equal(help.navigations.length, 0, 'the help page must not redirect itself');
});

test('guide links follow the inline start edge on desktop and remain readable in a scrollable mobile row', () => {
  assert.match(stylesSource, /\.section-progress-nav\s*\{[^}]*inset-inline-start:/);
  assert.match(stylesSource, /\.section-progress-label\s*\{[^}]*position: absolute;[^}]*inset-inline-start:/);
  assert.match(stylesSource, /\.guide-nav\s*\{[^}]*flex-direction: row;[^}]*overflow-x: auto;/);
  assert.match(stylesSource, /\.guide-nav \.section-progress-link\s*\{[^}]*border-radius: var\(--radius\);/);
  assert.match(stylesSource, /\.guide-nav \.section-progress-label\s*\{[^}]*position: static;[^}]*visibility: visible;/);
  assert.match(stylesSource, /\.guide-nav \.section-progress-link\[aria-current="location"\]\s*\{[^}]*color: var\(--accent/);
  assert.doesNotMatch(stylesSource, /\.user-guide,\s*\.workflow-example\s*\{[^}]*scroll-margin-top:/,
    'guide targets must not double the document scroll padding');
});

test('help guide directory follows deep links and changes its active item while scrolling', () => {
  for (const [locale, columns] of [['en', 1], ['ar', 3]]) {
    const handlers = new Map();
    let scroll = 0;
    const row = (index) => Math.floor(index / columns) * 900 + 300.25;
    const sections = Object.fromEntries(site.guideIds.map((id, index) => ['guide-' + id, {
      getBoundingClientRect: () => ({ top: row(index) - scroll }),
      scrollIntoView(options) {
        assert.equal(options?.behavior, 'instant', 'the initial jump must not wait for smooth scroll');
        scroll = Math.round(row(index) - 104);
      },
    }]));
    const links = site.guideIds.map((id) => ({
      hash: '#guide-' + id,
      classList: { toggle() {} },
      getBoundingClientRect: () => ({ top: 0, height: 24 }),
      setAttribute(name, value) { this[name] = value; },
      removeAttribute(name) { delete this[name]; },
      getAttribute() { return this.hash; },
      addEventListener(event, listener) { this[event] = listener; },
    }));
    const page = renderHelpInMemory(locale, site.changelogEntries, {}, {
      url: `https://example.test/zisla/help.html?lang=${locale}#guide-playback`,
      selectors: { '.section-progress-link': links, 'a[href^="#"]': links },
      targets: sections, scrollHeight: 20000, windowHandlers: handlers,
    });
    const current = () => links.filter((link) => link['aria-current'] === 'location').map((link) => link.hash);
    assert.deepEqual(current(), ['#guide-playback'], `${locale}: honor a deep link even when other guides share its row`);
    if (columns > 1) {
      links.find((link) => link.hash === '#guide-system-av').click({ preventDefault() {} });
      assert.deepEqual(current(), ['#guide-system-av'], 'same-row clicks may not fire a scroll event');
    }
    scroll = page.window.scrollY = row(site.guideIds.indexOf('capture')) - 80;
    handlers.get('scroll')();
    assert.deepEqual(current(), ['#guide-capture'], `${locale}: scrolling activates the first guide of the new row`);
    assert.match(page.html, /class="guide-nav section-progress-nav"/);
  }
});

test('FAQ keeps native keyboard and repeated toggles, enhancing both directions only when supported', () => {
  const list = { addEventListener(type) { assert.notEqual(type, 'click', 'do not intercept native summary activation'); } };
  for (const reducedMotion of [true, false]) {
    const page = renderInMemory('en', site.changelogEntries, { '.faq-list': list }, { reducedMotion });
    const items = page.html.match(/<details class="faq-item reveal"><summary>[\s\S]*?<\/summary><div class="faq-answer">/g);
    assert.equal(items.length, site.faqIds.length);
  }
  assert.match(motionStyles, /@supports [^{]*\(interpolate-size: allow-keywords\)[^{]*selector\(details::details-content\)/);
  assert.match(motionStyles, /\.faq-item::details-content\s*\{[^}]*block-size: 0;[^}]*transition: block-size [^;]*content-visibility [^;]*allow-discrete/);
  assert.match(motionStyles, /\.faq-item\[open\]::details-content\s*\{[^}]*block-size: auto;/);
  assert.doesNotMatch(stylesSource, /\.faq-item\[open\] \.faq-answer\s*\{\s*animation:/);
});

test('initial guide deep links reach the selected section without interpreting arbitrary hash markup', () => {
  let visits = 0;
  const target = { scrollIntoView() { visits++; } };
  const page = renderHelpInMemory('ar', site.changelogEntries, {}, {
    url: 'https://example.test/zisla/help.html?lang=ar#guide-meeting', targets: { 'guide-meeting': target },
  });
  assert.equal(visits, 1);
  assert.equal(page.document.documentElement.dir, 'rtl');
  assert.doesNotThrow(() => renderInMemory('en', site.changelogEntries, {}, {
    url: 'https://example.test/zisla/#%3Cimg%20onerror=alert(1)%3E',
  }));
});

test('language changes keep the visible guide across translations with different heights', async () => {
  const handlers = new Map();
  const control = { addEventListener(event, handler) { handlers.set(event, handler); } };
  const positions = { en: [300, 2100], 'zh-Hans': [300, 950], ar: [300, 1680] };
  let language = 'en';
  let y = 0;
  const ids = ['guide-clipboard', 'guide-playback'];
  const links = ids.map((id) => ({
    hash: '#' + id, classList: { toggle() {} },
    getBoundingClientRect: () => ({ top: 30, height: 24 }),
    setAttribute(key, value) { this[key] = value; },
    getAttribute(key) { return this[key]; },
    removeAttribute(key) { delete this[key]; },
  }));
  const targets = Object.fromEntries(ids.map((id, index) => [id, {
    id,
    getBoundingClientRect() {
      return { top: positions[language][index] - y, bottom: (positions[language][index + 1] ?? 3400) - y };
    },
    scrollIntoView() { y = positions[language][index] - 104; },
  }]));
  const page = renderHelpInMemory('en', site.changelogEntries, { '#languageSelect': control }, {
    url: 'https://example.test/zisla/help.html?lang=en#guide-playback',
    targets, selectors: { '.section-progress-link': links }, scrollHeight: 5000, windowHandlers: handlers,
    getSiteContent(locale) { language = locale; return site.getSiteContent(locale); },
  });
  page.window.scrollTo = ({ top }) => { y = top; };
  const changeLanguage = async (value) => {
    page.window.scrollY = y;
    handlers.get('change')({ currentTarget: { value } });
    await new Promise((resolve) => setImmediate(resolve));
  };
  await changeLanguage('zh-Hans');
  assert.equal(targets['guide-playback'].getBoundingClientRect().top, 104);
  assert.equal(links[1]['aria-current'], 'location');
  y = page.window.scrollY = 220;
  handlers.get('scroll')();
  await changeLanguage('ar');
  assert.equal(links[0]['aria-current'], 'location', 'manual scrolling supersedes the old URL fragment');
  assert.equal(targets['guide-clipboard'].getBoundingClientRect().top, 104);
  y = page.window.scrollY = 3800;
  handlers.get('scroll')();
  await changeLanguage('en');
  assert.equal(y, 3800, 'reading below the guide list must not jump to the last guide');
});

test('language switching preserves the guide and query, and help navigation retains the locale', async () => {
  const handlers = new Map();
  const control = { addEventListener(event, handler) { handlers.set(event, handler); } };
  const anchor = { getAttribute: () => '#guide-ai', addEventListener(event, handler) { handlers.set('anchor-' + event, handler); } };
  const target = { getBoundingClientRect: () => ({ top: 400 }), scrollIntoView() {} };
  const page = renderHelpInMemory('en', site.changelogEntries, { '#languageSelect': control }, {
    url: 'https://example.test/zisla/help.html?campaign=guide&lang=en#guide-clipboard',
    selectors: { 'a[href^="#"]': [anchor] }, targets: { 'guide-ai': target },
  });
  handlers.get('change')({ currentTarget: { value: 'ar' } });
  await new Promise((resolve) => setImmediate(resolve));
  assert.equal(page.window.location.searchParams.get('lang'), 'ar');
  assert.equal(page.window.location.searchParams.get('campaign'), 'guide');
  assert.equal(page.window.location.hash, '#guide-clipboard');
  assert.equal(page.document.documentElement.lang, 'ar');
  const before = page.window.location.href;
  handlers.get('change')({ currentTarget: { value: 'javascript:alert(1)' } });
  assert.equal(page.window.location.href, before);
  let prevented = false;
  handlers.get('anchor-click')({ preventDefault() { prevented = true; } });
  assert.equal(prevented, true);
  assert.equal(page.window.location.hash, '#guide-ai');
  assert.equal(page.window.location.searchParams.get('lang'), 'ar');
  assert.equal(page.window.location.searchParams.get('campaign'), 'guide');
  assert.equal(page.window.scrollY, 302);
});

test('browser back restores the language and help destination from its URL', async () => {
  const handlers = new Map();
  const visits = [];
  const targets = Object.fromEntries(['guide-clipboard', 'guide-meeting'].map((id) => [id, {
    scrollIntoView() { visits.push(id); },
  }]));
  const page = renderHelpInMemory('en', site.changelogEntries, {}, {
    url: 'https://example.test/zisla/help.html?lang=en#guide-clipboard', targets, windowHandlers: handlers,
  });
  page.window.location = new URL('https://example.test/zisla/help.html?lang=ja#guide-meeting');
  await handlers.get('popstate')();
  assert.equal(page.document.documentElement.lang, 'ja');
  assert.equal(visits.at(-1), 'guide-meeting');
  page.window.location = new URL('https://example.test/zisla/help.html?lang=en#guide-clipboard');
  await handlers.get('popstate')();
  assert.equal(page.document.documentElement.lang, 'en');
  assert.equal(visits.at(-1), 'guide-clipboard');
});

test('guide content is escaped as text and cannot inject markup or URL attributes', () => {
  const content = site.getSiteContent('en');
  const original = content.help.guides.clipboard;
  const payload = '<img src=x onerror="alert(1)"><a href="javascript:alert(1)">unsafe</a>';
  try {
    content.help.guides.clipboard = {
      title: payload, summary: payload, entry: payload, steps: [payload], shortcuts: payload,
      permissions: payload, output: payload,
    };
    const { html: help } = renderHelpInMemory('en');
    assert.ok(help.includes(escapedText(payload)));
    assert.doesNotMatch(help, /<img src=x|href="javascript:/);
    assert.ok(help.includes('id="guide-clipboard"'), 'untrusted copy cannot replace the stable id');
  } finally {
    content.help.guides.clipboard = original;
  }
});

test('browser download .part handling is authored and rendered in every locale', () => {
  for (const locale of siteLocales) {
    const content = site.getSiteContent(locale);
    const authored = authoredCatalogs.get(locale)?.extensions?.features?.browserDownloads?.description;
    const recommended = authoredCatalogs.get(locale)?.extensions?.features?.recommendedTools?.description;
    assert.equal(typeof authored, 'string', `${locale} must author its browserDownloads description`);
    assert.equal(authored, content.extensions.features.browserDownloads.description, `${locale} browserDownloads fallback`);
    assert.ok(authored.includes('.part'), `${locale} browserDownloads must mention .part`);
    assert.match(authored, /0[.,]5/, `${locale} browserDownloads must mention the 0.5-second hold`);
    assert.equal(typeof recommended, 'string', `${locale} must author its recommendedTools description`);
    assert.ok(!recommended.includes('.part'), `${locale} recommendedTools must not carry browser download .part copy`);
    assert.ok(renderInMemory(locale).html.includes(escapedText(authored)), `${locale} must render browserDownloads description`);
    if (locale !== 'en') {
      assert.notEqual(authored, english.extensions.features.browserDownloads.description, `${locale} copied English browserDownloads`);
    }
  }
});

test('user care message variations are authored and rendered in every locale', () => {
  for (const locale of siteLocales) {
    const authored = authoredCatalogs.get(locale)?.extensions?.features?.userCare?.description;
    const detail = authoredCatalogs.get(locale)?.extensions?.features?.userCare?.detail;
    assert.equal(typeof authored, 'string', `${locale} must author its user care description`);
    assert.equal(typeof detail, 'string', `${locale} must author its user care decoration detail`);
    assert.ok(authored.length > 0, `${locale} user care description must not be empty`);
    assert.ok(renderInMemory(locale).html.includes(escapedText(authored)), `${locale} must render its user care description`);
    assert.ok(renderInMemory(locale).html.includes(escapedText(detail)), `${locale} must render its user care decoration detail`);
    if (locale !== 'en') {
      assert.notEqual(authored, english.extensions.features.userCare.description, `${locale} copied English user care description`);
      assert.notEqual(detail, english.extensions.features.userCare.detail, `${locale} copied English user care detail`);
    }
  }
});

test('expanded island day and night appearance guidance is authored across all 17 locales and docs', () => {
  const englishTokens = new Map([
    ['en', 'Settings → General → Appearance'],
    ['zh-Hans', '设置 → 通用 → 外观'],
    ['zh-Hant', '設定 → 一般 → 外觀'],
    ['ja', '設定 → 一般 → 外観'],
    ['ko', '설정 → 일반 → 외관'],
    ['de', 'Einstellungen → Allgemein → Erscheinungsbild'],
    ['fr', 'Réglages → Général → Apparence'],
    ['es', 'Ajustes → General → Apariencia'],
    ['it', 'Impostazioni → Generale → Aspetto'],
    ['nl', 'Instellingen → Algemeen → Uiterlijk'],
    ['pt-BR', 'Ajustes → Geral → Aparência'],
    ['ru', 'Настройки → Основные → Внешний вид'],
    ['ar', 'الإعدادات ← عام ← المظهر'],
    ['tr', 'Ayarlar → Genel → Görünüm'],
    ['vi', 'Cài đặt → Chung → Giao diện'],
    ['id', 'Pengaturan → Umum → Tampilan'],
    ['th', 'การตั้งค่า → ทั่วไป → ลักษณะ'],
  ]);
  const englishSentence = 'The expanded island and shared glass surfaces (such as Command Palette and Quick Actions) follow Settings → General → Appearance in both Liquid Glass and Frosted Glass modes: Light mode transitions to a lighter off-white translucent bottom, while Dark mode transitions to a smoked gray bottom (with matching opaque gradients when Reduce Transparency is enabled).';
  assert.equal(siteLocales.length, 17);
  for (const locale of siteLocales) {
    const token = englishTokens.get(locale);
    assert.ok(token, `${locale} has an expected localized appearance path`);
    const authored = authoredCatalogs.get(locale)?.extensions?.features?.floatingIsland?.description;
    assert.equal(typeof authored, 'string', `${locale} authors floatingIsland description`);
    assert.equal(authored, site.getSiteContent(locale).extensions.features.floatingIsland.description,
      `${locale} avoids English fallback for floatingIsland`);
    assert.ok(authored.includes(token), `${locale} web catalog documents ${token}`);
    assert.ok(authored.includes('Liquid Glass'), `${locale} web catalog names Liquid Glass`);
    if (locale !== 'en') {
      assert.ok(!authored.includes(englishSentence), `${locale} web catalog must not copy English sentence`);
    }
    const root = locale === 'en' || locale === 'zh-Hans' ? '' : `docs/locales/${locale}/`;
    const suffix = locale === 'zh-Hans' ? '.zh-CN.md' : '.md';
    for (const rel of [`${root}README${suffix}`, `${root}mac/README${suffix}`, `${root}mac/Docs/architecture${suffix}`]) {
      const markdown = readFileSync(new URL(`../../${rel}`, import.meta.url), 'utf8');
      assert.ok(markdown.includes(token), `${rel} documents ${token}`);
      if (locale !== 'en') {
        assert.ok(!markdown.includes(englishSentence), `${rel} must not copy English sentence`);
      }
    }
  }
});

test('synthetic mosaic redaction guidance is authored across all 17 locales and docs', () => {
  const localizedSentences = new Map([
    ['en', 'Mosaic replaces covered areas with opaque synthetic blocks instead of sampling original pixels.'],
    ['zh-Hans', '马赛克用不透明的合成色块替换覆盖区域，不采样原图像素。'],
    ['zh-Hant', '馬賽克以不透明的合成色塊取代覆蓋區域，不取樣原圖像素。'],
    ['ja', 'モザイクは元画像のピクセルを参照せず、不透明な合成ブロックで覆った領域を置き換えます。'],
    ['ko', '모자이크는 원본 픽셀을 참조하지 않고 불투명한 합성 블록으로 가린 영역을 대체합니다.'],
    ['fr', 'La mosaïque remplace la zone couverte par des blocs synthétiques opaques sans échantillonner les pixels d’origine.'],
    ['de', 'Mosaik ersetzt den abgedeckten Bereich durch deckende synthetische Blöcke, ohne Originalpixel abzutasten.'],
    ['es', 'El mosaico sustituye el área cubierta por bloques sintéticos opacos sin muestrear los píxeles originales.'],
    ['pt-BR', 'O mosaico substitui a área coberta por blocos sintéticos opacos, sem amostrar os pixels originais.'],
    ['it', 'Il mosaico sostituisce l’area coperta con blocchi sintetici opachi senza campionare i pixel originali.'],
    ['nl', 'Mozaïek vervangt het bedekte gebied door ondoorzichtige synthetische blokken zonder originele pixels te bemonsteren.'],
    ['ru', 'Мозаика заменяет закрытую область непрозрачными синтетическими блоками и не считывает исходные пиксели.'],
    ['ar', 'تستبدل الفسيفساء المنطقة المغطاة بكتل اصطناعية معتمة من دون أخذ عينات من وحدات البكسل الأصلية.'],
    ['th', 'โมเสกจะแทนที่พื้นที่ที่ปิดด้วยบล็อกสังเคราะห์แบบทึบโดยไม่ดึงค่าพิกเซลต้นฉบับ'],
    ['id', 'Mosaik mengganti area yang ditutup dengan blok sintetis buram tanpa mengambil sampel piksel asli.'],
    ['vi', 'Khảm thay vùng được che bằng các khối tổng hợp mờ đục thay vì lấy mẫu điểm ảnh gốc.'],
    ['tr', 'Mozaik, özgün pikselleri örneklemek yerine kapatılan alanı opak sentetik bloklarla değiştirir.'],
  ]);
  const englishSentence = localizedSentences.get('en');
  assert.equal(siteLocales.length, 17);
  for (const locale of siteLocales) {
    const expected = localizedSentences.get(locale);
    assert.ok(expected, `${locale} has localized synthetic mosaic guidance`);
    const authored = authoredCatalogs.get(locale);
    const feature = authored?.extensions?.features?.capture?.description;
    const guide = authored?.help?.guides?.capture?.steps?.at(-1);
    assert.equal(typeof feature, 'string', `${locale} authors capture feature description`);
    assert.equal(typeof guide, 'string', `${locale} authors capture smart redaction guide`);
    assert.ok(feature.includes(expected), `${locale} feature documents synthetic mosaic`);
    assert.ok(guide.includes(expected), `${locale} guide documents synthetic mosaic`);
    assert.ok(renderInMemory(locale).html.includes(escapedText(expected)), `${locale} home renders synthetic mosaic`);
    assert.ok(renderHelpInMemory(locale).html.includes(escapedText(expected)), `${locale} help renders synthetic mosaic`);
    if (locale !== 'en') {
      assert.ok(!feature.includes(englishSentence), `${locale} feature avoids English fallback`);
      assert.ok(!guide.includes(englishSentence), `${locale} guide avoids English fallback`);
    }
    const root = locale === 'en' || locale === 'zh-Hans' ? '' : `docs/locales/${locale}/`;
    const suffix = locale === 'zh-Hans' ? '.zh-CN.md' : '.md';
    for (const rel of [`${root}README${suffix}`, `${root}mac/README${suffix}`]) {
      const markdown = readFileSync(new URL(`../../${rel}`, import.meta.url), 'utf8');
      assert.ok(markdown.includes(expected), `${rel} documents synthetic mosaic`);
      if (locale !== 'en') {
        assert.ok(!markdown.includes(englishSentence), `${rel} avoids English fallback`);
      }
    }
  }
});

test('seasonal, festival, and city Dynamic Island scenery is documented across all 17 locales and docs', () => {
  const localizedTokens = new Map([
    ['en', 'Seasonal, Festival & City Scenery'],
    ['zh-Hans', '四季节日城市'],
    ['zh-Hant', '四季節日城市'],
    ['ja', '四季・祝日・都市の風景'],
    ['ko', '사계절·명절·도시 풍경'],
    ['fr', 'Décors de saisons, fêtes et villes'],
    ['de', 'Jahreszeiten-, Fest- & Stadtkulisse'],
    ['es', 'Paisajes de estaciones, fiestas y ciudades'],
    ['pt-BR', 'Cenários de estações, festas e cidades'],
    ['it', 'Scenari di stagioni, feste e città'],
    ['nl', 'Seizoens-, feest- en stadsscènes'],
    ['ru', 'Сезоны, праздники и города'],
    ['ar', 'مشاهد الفصول والأعياد والمدن'],
    ['th', 'ฉากฤดูกาล เทศกาล และเมือง'],
    ['id', 'Latar Musim, Festival & Kota'],
    ['vi', 'Cảnh sắc bốn mùa, lễ hội & thành phố'],
    ['tr', 'Mevsim, Bayram ve Şehir Manzaraları'],
  ]);
  const searchFieldTokens = new Map([
    ['en', 'Settings search field'],
    ['zh-Hans', '设置页搜索框'],
    ['zh-Hant', '設定頁搜尋框'],
    ['ja', '設定画面の検索欄'],
    ['ko', '설정 검색란'],
    ['fr', 'champ de recherche'],
    ['de', 'im Suchfeld'],
    ['es', 'campo de búsqueda'],
    ['pt-BR', 'campo de busca'],
    ['it', 'campo di ricerca'],
    ['nl', 'het zoekveld'],
    ['ru', 'в поле поиска'],
    ['ar', 'حقل البحث'],
    ['th', 'ในช่องค้นหา'],
    ['id', 'kolom pencarian'],
    ['vi', 'ô tìm kiếm'],
    ['tr', 'Ayarlar arama kutusu'],
  ]);
  const englishSentence = 'In Settings → General → Dynamic Island Style, “Seasonal, Festival & City Scenery” (off by default) decorates the expanded island with seasonal foliage and drifting particles on the left and the chosen region’s artwork on the right, automatically switching to global and regional festival scenes with top garlands and fireworks on holidays, gliding a regional transit vehicle across when switching language or region, and staying still with Reduce Motion.';
  assert.equal(siteLocales.length, 17);
  for (const locale of siteLocales) {
    const token = localizedTokens.get(locale);
    const searchFieldToken = searchFieldTokens.get(locale);
    assert.ok(token, `${locale} has expected scenery title token`);
    assert.ok(searchFieldToken, `${locale} has expected search-field token`);
    const authored = authoredCatalogs.get(locale)?.extensions?.features?.floatingIsland?.description;
    assert.equal(typeof authored, 'string', `${locale} authors floatingIsland description`);
    assert.ok(authored.includes(token), `${locale} web catalog documents ${token}`);
    assert.ok(authored.includes(searchFieldToken), `${locale} web catalog scopes weather accents to ${searchFieldToken}`);
    if (locale !== 'en') {
      assert.ok(!authored.includes(englishSentence), `${locale} web catalog must not copy English scenery sentence`);
    }
    const root = locale === 'en' || locale === 'zh-Hans' ? '' : `docs/locales/${locale}/`;
    const suffix = locale === 'zh-Hans' ? '.zh-CN.md' : '.md';
    for (const rel of [`${root}README${suffix}`, `${root}mac/README${suffix}`]) {
      const markdown = readFileSync(new URL(`../../${rel}`, import.meta.url), 'utf8');
      assert.ok(markdown.includes(token), `${rel} documents ${token}`);
      assert.ok(markdown.includes(searchFieldToken), `${rel} scopes weather accents to ${searchFieldToken}`);
      if (locale !== 'en') {
        assert.ok(!markdown.includes(englishSentence), `${rel} must not copy English scenery sentence`);
      }
    }
  }
});

test('configurable media skip interval is documented across all 17 locales and docs', () => {
  const englishStep = authoredCatalogs.get('en')?.help?.guides?.playback?.steps?.[1];
  assert.equal(typeof englishStep, 'string');
  assert.ok(englishStep.includes('15'), 'en playback guide step mentions default 15 s skip interval');

  assert.equal(siteLocales.length, 17);
  for (const locale of siteLocales) {
    const step = authoredCatalogs.get(locale)?.help?.guides?.playback?.steps?.[1];
    assert.equal(typeof step, 'string', `${locale} authors playback guide step[1]`);
    assert.ok(step.trim().length > 0, `${locale} playback guide step[1] is non-empty`);
    assert.ok(step.includes('15'), `${locale} playback guide step[1] mentions 15 s default`);
    if (locale !== 'en') {
      assert.notEqual(step, englishStep, `${locale} web catalog must not copy English playback guide step[1]`);
    }
  }
});
