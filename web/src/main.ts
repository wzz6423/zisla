import {
  AppWindow,
  ArrowDownToLine,
  ArrowUpRight,
  BatteryFull,
  Bot,
  Check,
  Code2,
  Command,
  Copy,
  Download,
  ExternalLink,
  Image,
  Lock,
  Menu,
  Mic,
  Monitor,
  Moon,
  Plus,
  Puzzle,
  Search,
  Shield,
  Sparkles,
  Sun,
  Waves,
  Wifi,
  X,
  createIcons,
} from 'lucide';
import { icon, escapeHtml } from './markup';
import {
  brewInstallCommand,
  changelogEntries,
  documentationLink,
  getSiteContent,
  guideIds,
  workflowIds,
  launchFilmMedia,
  latestRelease,
  license,
  loadSiteContent,
  navHrefs,
  navIds,
  repositoryLinks,
  runCommand,
  supportedAITools,
  themeModeIcons,
  themeModes,
  type ThemeMode,
} from './content';
import {
  defaultLocale,
  isSiteLocale,
  localeDirection,
  localeNativeNames,
  localeStorageKey,
  openGraphLocales,
  resolvePreferredLocale,
  siteLocales,
  type SiteLocale,
} from './locales';
import './styles.css';

const app = document.querySelector<HTMLDivElement>('#app');
const isHelpPage = () => document.documentElement.dataset.page === 'help';

type PageModules =
  | { kind: 'help'; renderHelp: typeof import('./helpPage').renderHelp }
  | {
      kind: 'home';
      renderHome: typeof import('./homePage').renderHome;
      getZislactlCommand: typeof import('./homePage').getZislactlCommand;
      setupChangelogPagination: typeof import('./changelog').setupChangelogPagination;
    };

const loadPageModules = async (): Promise<PageModules> => {
  if (isHelpPage()) {
    const { renderHelp } = await import('./helpPage');
    return { kind: 'help', renderHelp };
  }
  const [home, changelog] = await Promise.all([import('./homePage'), import('./changelog')]);
  return {
    kind: 'home',
    renderHome: home.renderHome,
    getZislactlCommand: home.getZislactlCommand,
    setupChangelogPagination: changelog.setupChangelogPagination,
  };
};

if (!app) {
  throw new Error('找不到官网挂载节点');
}

const siteIcons = {
  AppWindow,
  ArrowDownToLine,
  ArrowUpRight,
  BatteryFull,
  Bot,
  Check,
  Code2,
  Command,
  Copy,
  Download,
  ExternalLink,
  Image,
  Lock,
  Menu,
  Mic,
  Monitor,
  Moon,
  Plus,
  Puzzle,
  Search,
  Shield,
  Sparkles,
  Sun,
  Waves,
  Wifi,
  X,
};

const readInitialLocale = (): SiteLocale => {
  const requested = new URLSearchParams(window.location.search).get('lang');
  if (isSiteLocale(requested)) return requested;
  try {
    const stored = window.localStorage.getItem(localeStorageKey);
    if (isSiteLocale(stored)) return stored;
  } catch {
    // Storage can be unavailable in private or embedded browsing contexts.
  }

  const preferred =
    typeof navigator !== 'undefined' && navigator.languages?.length
      ? navigator.languages
      : typeof navigator !== 'undefined' && navigator.language
        ? [navigator.language]
        : [];
  return resolvePreferredLocale(preferred);
};

const desktopQuery = window.matchMedia('(min-width: 1200px)');
const reducedMotionQuery = window.matchMedia('(prefers-reduced-motion: reduce)');
const colorSchemeQuery = window.matchMedia('(prefers-color-scheme: dark)');
const themeStorageKey = 'zisla.theme-mode';
const readInitialThemeMode = (): ThemeMode => {
  try {
    const stored = window.localStorage.getItem(themeStorageKey);
    if (stored === 'light' || stored === 'dark') return stored;
  } catch {
    // Use the system preference when storage is unavailable.
  }
  return 'auto';
};

let currentThemeMode = readInitialThemeMode();
const applyTheme = () => {
  document.documentElement.dataset.theme =
    currentThemeMode === 'auto' ? (colorSchemeQuery.matches ? 'dark' : 'light') : currentThemeMode;
  document.querySelectorAll<HTMLButtonElement>('[data-theme-mode]').forEach((button) => {
    button.setAttribute('aria-pressed', String(button.dataset.themeMode === currentThemeMode));
  });
  window.dispatchEvent(new Event('site-theme-change'));
};
applyTheme();

let currentLocale = readInitialLocale();
let hasRenderedPage = false;
let revealObserver: IntersectionObserver | undefined;
let toastTimer: number | undefined;
let sectionProgressItems: { section: HTMLElement; link: HTMLAnchorElement }[] = [];
let sectionAccentRegions: HTMLElement[] = [];
const copyFeedbackTimers = new WeakMap<HTMLButtonElement, number>();
const progressBar = document.createElement('div');
progressBar.className = 'scroll-progress';
document.body.append(progressBar);

const setMetaContent = (
  selector: string,
  attributes: Readonly<Record<string, string>>,
  content: string,
) => {
  let element = document.head.querySelector<HTMLMetaElement>(selector);
  if (!element) {
    element = document.createElement('meta');
    Object.entries(attributes).forEach(([key, value]) => element?.setAttribute(key, value));
    document.head.append(element);
  }
  element.content = content;
};

const updateDocumentMetadata = (
  locale: SiteLocale,
  content: ReturnType<typeof getSiteContent>,
) => {
  const metadata = isHelpPage()
    ? {
        title: content.help.title + ' · zisla',
        description: content.help.lede,
        ogTitle: content.help.title + ' · zisla',
        ogDescription: content.help.lede,
      }
    : {
        title: content.meta.documentTitle,
        description: content.meta.description,
        ogTitle: content.meta.ogTitle,
        ogDescription: content.meta.ogDescription,
      };
  document.documentElement.lang = locale;
  document.documentElement.dir = localeDirection(locale);
  document.documentElement.dataset.locale = locale;
  document.title = metadata.title;
  setMetaContent('meta[name="description"]', { name: 'description' }, metadata.description);
  setMetaContent('meta[property="og:title"]', { property: 'og:title' }, metadata.ogTitle);
  setMetaContent(
    'meta[property="og:description"]',
    { property: 'og:description' },
    metadata.ogDescription,
  );
  setMetaContent('meta[property="og:locale"]', { property: 'og:locale' }, openGraphLocales[locale]);
};

const setMenuOpen = (isOpen: boolean) => {
  const nav = document.querySelector<HTMLElement>('.nav');
  const menuToggle = document.querySelector<HTMLButtonElement>('.menu-toggle');
  const content = getSiteContent(currentLocale);

  nav?.classList.toggle('is-open', isOpen);
  document.body.classList.toggle('is-locked', isOpen);
  menuToggle?.setAttribute('aria-expanded', String(isOpen));
  if (isOpen) syncAllPillGroups();
  if (!menuToggle) return;
  menuToggle.setAttribute(
    'aria-label',
    isOpen ? content.header.menuCloseLabel : content.header.menuOpenLabel,
  );
  menuToggle.title = isOpen ? content.header.menuCloseLabel : content.header.menuButtonTitle;
  menuToggle.innerHTML = icon(isOpen ? 'x' : 'menu', 18);
  createIcons({ icons: siteIcons });
};

const showToast = (message: string) => {
  const toast = document.querySelector<HTMLElement>('#toast');
  if (!toast) return;
  toast.textContent = message;
  toast.classList.add('is-visible');
  if (toastTimer) window.clearTimeout(toastTimer);
  toastTimer = window.setTimeout(
    () => document.querySelector<HTMLElement>('#toast')?.classList.remove('is-visible'),
    3600,
  );
};

const showCopyFeedback = (button: HTMLButtonElement | null) => {
  if (!button) return;
  const content = getSiteContent(currentLocale);
  const previousTimer = copyFeedbackTimers.get(button);
  if (previousTimer) window.clearTimeout(previousTimer);
  button.dataset.copyLabel ??= button.getAttribute('aria-label') ?? content.common.copyCommandTitle;
  button.classList.add('is-copied');
  button.setAttribute('aria-label', content.common.copiedAriaLabel);
  const timer = window.setTimeout(() => {
    button.classList.remove('is-copied');
    button.setAttribute('aria-label', button.dataset.copyLabel ?? content.common.copyCommandTitle);
    copyFeedbackTimers.delete(button);
  }, 1600);
  copyFeedbackTimers.set(button, timer);
};

const copyText = async (text: string, message: string, button: HTMLButtonElement | null) => {
  let copied = false;
  try {
    await navigator.clipboard.writeText(text);
    copied = true;
  } catch {
    const input = document.createElement('textarea');
    input.value = text;
    input.setAttribute('readonly', 'true');
    input.style.position = 'fixed';
    input.style.opacity = '0';
    document.body.append(input);
    try {
      input.select();
      copied = document.execCommand('copy');
    } catch {
      copied = false;
    } finally {
      input.remove();
    }
  }
  if (copied) {
    showToast(message);
    showCopyFeedback(button);
  }
};

const bindReveals = () => {
  revealObserver?.disconnect();
  revealObserver = undefined;
  const revealItems = document.querySelectorAll<HTMLElement>('.reveal, .reveal-sequence');
  const reducedMotion = reducedMotionQuery.matches;
  if (reducedMotion) {
    document.documentElement.classList.remove('reveal-ready');
    revealItems.forEach((element) => element.classList.add('visible'));
    return;
  }

  document.documentElement.classList.add('reveal-ready');
  revealObserver = new IntersectionObserver(
    (entries) => {
      entries.forEach((entry) => {
        if (entry.isIntersecting || entry.boundingClientRect.top < 0) {
          entry.target.classList.add('visible');
          revealObserver?.unobserve(entry.target);
        }
      });
    },
    { threshold: 0.08, rootMargin: '0px 0px -60px 0px' },
  );
  window.requestAnimationFrame(() => {
    revealItems.forEach((element) => {
      if (element.getBoundingClientRect().top < window.innerHeight) {
        element.classList.add('visible');
      } else {
        revealObserver?.observe(element);
      }
    });
  });
};

const updateScrollProgress = () => {
  const scrollableHeight = document.documentElement.scrollHeight - window.innerHeight;
  const progress = scrollableHeight > 0 ? window.scrollY / scrollableHeight : 0;
  const header = document.querySelector<HTMLElement>('.site-header');
  header?.classList?.toggle('is-scrolled', window.scrollY > 12);
  const sectionThreshold = (header?.getBoundingClientRect().height ?? 72) + 24;
  const accentBounds = sectionAccentRegions.map((region) => region.getBoundingClientRect());
  const itemStates = sectionProgressItems.map(({ section, link }) => {
    const bounds = link.getBoundingClientRect();
    const markerCenter = bounds.top + bounds.height / 2;
    return {
      link,
      sectionTop: section.getBoundingClientRect().top,
      overAccent: accentBounds.some(({ top, bottom }) => markerCenter >= top && markerCenter < bottom),
    };
  });
  let activeIndex = 0;
  itemStates.forEach(({ sectionTop }, index) => {
    if (sectionTop <= sectionThreshold) activeIndex = index;
  });
  if (scrollableHeight > 0 && window.scrollY >= scrollableHeight - 2) {
    activeIndex = sectionProgressItems.length - 1;
  }
  progressBar.style.transform = 'scaleX(' + Math.min(1, Math.max(0, progress)) + ')';
  itemStates.forEach(({ link, overAccent }, index) => {
    link.classList.toggle('is-over-accent', overAccent);
    if (index === activeIndex) link.setAttribute('aria-current', 'location');
    else link.removeAttribute('aria-current');
  });
};

const syncPillGroup = (group: HTMLElement) => {
  const active = group.querySelector<HTMLButtonElement>('[aria-pressed="true"]');
  if (!active?.offsetWidth) return;
  group.style.setProperty('--pill-x', active.offsetLeft + 'px');
  group.style.setProperty('--pill-y', active.offsetTop + 'px');
  group.style.setProperty('--pill-width', active.offsetWidth + 'px');
  group.style.setProperty('--pill-height', active.offsetHeight + 'px');
};

const syncAllPillGroups = () => {
  document.querySelectorAll<HTMLElement>('[data-pill-group]').forEach(syncPillGroup);
};

const bindChoices = (name: string, onChange: (value: string, button: HTMLButtonElement) => void) => {
  const group = document.querySelector<HTMLElement>('[data-pill-group="' + name + '"]');
  if (!group) return;
  const buttons = Array.from(group.querySelectorAll('button'));
  buttons.forEach((button) => {
    button.addEventListener('click', () => {
      if (button.getAttribute('aria-pressed') === 'true') return;
      buttons.forEach((option) => option.setAttribute('aria-pressed', String(option === button)));
      syncPillGroup(group);
      onChange(button.value, button);
    });
  });
};

const setupInteractiveStage = () => {
  const stage = document.querySelector<HTMLElement>('#islandStage');
  if (!stage) return;
  const viewport = stage.querySelector<HTMLElement>('.stage-viewport')!;
  const captions = stage.querySelectorAll<HTMLElement>('[data-stage-caption]');
  const modes = Array.from(stage.querySelectorAll<HTMLButtonElement>('[data-pill-group="island-mode"] button'));

  const pulse = (source: HTMLButtonElement) => {
    if (reducedMotionQuery.matches) return;
    const area = viewport.getBoundingClientRect();
    const button = source.getBoundingClientRect();
    const x = button.left + button.width / 2 - area.left;
    viewport.style.setProperty('--wave-x', x + 'px');
    viewport.classList.remove('is-waving');
    void viewport.offsetWidth;
    viewport.classList.add('is-waving');
  };

  bindChoices('island-mode', (mode, button) => {
    stage.dataset.mode = mode;
    captions.forEach((caption) => caption.setAttribute('aria-hidden', String(caption.dataset.stageCaption !== mode)));
    pulse(button);
  });
  bindChoices('island-style', (style, button) => {
    stage.dataset.style = style;
    pulse(button);
  });
  stage.querySelectorAll<HTMLButtonElement>('[data-next-mode]').forEach((trigger) => {
    trigger.addEventListener('click', () => {
      const current = modes.findIndex((button) => button.value === stage.dataset.mode);
      modes[(current + 1) % modes.length].click();
    });
  });
};

const setupSectionFilters = () => {
  const workflows = document.querySelectorAll<HTMLElement>('.workflow-group[data-group]');
  const features = document.querySelectorAll<HTMLElement>('.extension-item[data-category]');
  bindChoices('showcase-filter', (value) => {
    workflows.forEach((section) => {
      section.hidden = value !== 'all' && section.dataset.group !== value;
    });
    updateScrollProgress();
  });
  bindChoices('extension-filter', (value) => {
    features.forEach((item) => {
      item.hidden = value !== 'all' && item.dataset.category !== value;
    });
    updateScrollProgress();
  });
};

const setupHelpSearch = () => {
  const input = document.querySelector<HTMLInputElement>('#helpSearch');
  if (!input) return;
  const clear = document.querySelector<HTMLButtonElement>('#helpSearchClear')!;
  const empty = document.querySelector<HTMLElement>('#helpSearchEmpty')!;
  const guides = Array.from(document.querySelectorAll<HTMLElement>('.user-guide'), (guide) => ({
    guide, text: guide.textContent.toLocaleLowerCase(currentLocale),
  }));
  const links = document.querySelectorAll<HTMLAnchorElement>('.guide-nav a');
  const applyFilter = () => {
    const query = input.value.trim().toLocaleLowerCase(currentLocale);
    clear.hidden = !query;
    const matches = new Set<string>();
    guides.forEach(({ guide, text }) => {
      guide.hidden = !text.includes(query);
      if (!guide.hidden) matches.add('#' + guide.id);
    });
    links.forEach((link) => { link.hidden = !matches.has(link.hash); });
    empty.hidden = matches.size > 0;
    updateScrollProgress();
  };

  input.addEventListener('input', applyFilter);
  clear.addEventListener('click', () => {
    input.value = '';
    applyFilter();
    input.focus();
  });
  document.querySelectorAll<HTMLAnchorElement>('.workflow-example a[href^="#guide-"]').forEach((link) => {
    link.addEventListener('click', () => {
      if (document.getElementById(link.hash.slice(1))?.hidden) {
        input.value = '';
        applyFilter();
      }
    });
  });
};

const setupCardSpotlight = () => {
  const cards = document.querySelectorAll<HTMLElement>('.workflow-module, .extension-item, .ai-detail, .flow-step, .doc-link');
  cards.forEach((card) => {
    card.addEventListener('pointermove', (event) => {
      if (reducedMotionQuery.matches || event.pointerType !== 'mouse') return;
      const rect = card.getBoundingClientRect();
      card.style.setProperty('--pointer-x', (event.clientX - rect.left) + 'px');
      card.style.setProperty('--pointer-y', (event.clientY - rect.top) + 'px');
    });
  });
};

let introScene: ReturnType<typeof import('./heroScene').createHeroScene>;
let renderGeneration = 0;

const initIntroScene = async (generation: number) => {
  introScene?.dispose();
  introScene = undefined;
  const container = document.querySelector<HTMLElement>('.hero');
  if (!container) return;
  let module: typeof import('./heroScene');
  try {
    module = await import('./heroScene');
  } catch {
    return;
  }
  if (generation === renderGeneration && !isHelpPage() && container.isConnected) {
    try {
      introScene = module.createHeroScene(reducedMotionQuery);
    } catch {
      // The decorative scene must not reject page rendering when initialization fails.
    }
  }
};

const persistLocale = (locale: SiteLocale) => {
  try {
    window.localStorage.setItem(localeStorageKey, locale);
  } catch {
    // Keep the in-memory selection when persistence is unavailable.
  }
  const address = new URL(window.location.href);
  address.searchParams.set('lang', locale);
  window.history.replaceState(null, '', address);
};

const renderSite = (locale: SiteLocale, pageModules: PageModules, preserveScroll = false) => {
  const content = getSiteContent(locale);
  const previousScroll = preserveScroll ? window.scrollY : 0;
  currentLocale = locale;
  updateDocumentMetadata(locale, content);

  const query = new URLSearchParams(window.location.search);
  query.set('lang', locale);
  const homeHref = './?' + query;
  const helpHref = navHrefs.help + '?' + query;
  const routeLinks = isHelpPage()
    ? {
        brand: homeHref,
        download: homeHref + '#download',
        navigation: (id: (typeof navIds)[number]) => id === 'help' ? '#help' : homeHref + navHrefs[id],
      }
    : {
        brand: '#top',
        download: '#download',
        navigation: (id: (typeof navIds)[number]) => id === 'help' ? helpHref : navHrefs[id],
      };
  const filmSectionMarkup =
    '<section class="section film-section" id="film" aria-labelledby="filmTitle"><div class="section-wrap"><div class="section-heading reveal"><div><h2 class="section-title" id="filmTitle">' +
    escapeHtml(content.film.title) +
    '</h2></div></div><figure class="film-player reveal"><video id="launchFilm" controls playsinline preload="none" width="1920" height="1080" src="' +
    launchFilmMedia.video +
    '" poster="' +
    launchFilmMedia.poster +
    '" aria-label="' +
    escapeHtml(content.film.videoAriaLabel) +
    '"><a href="' +
    launchFilmMedia.video +
    '">' +
    escapeHtml(content.film.openVideoLabel) +
    '</a></video><p class="film-error" id="filmError" hidden role="status">' +
    escapeHtml(content.film.playbackError) +
    ' <a href="' +
    launchFilmMedia.video +
    '">' +
    escapeHtml(content.film.openVideoLabel) +
    '</a></p><figcaption class="film-credit">' +
    escapeHtml(content.film.musicLabel) +
    ': <a href="' +
    launchFilmMedia.music.source +
    '" target="_blank" rel="noreferrer"><bdi>' +
    escapeHtml(launchFilmMedia.music.title + ' — ' + launchFilmMedia.music.artist) +
    '</bdi></a> · <a href="' +
    launchFilmMedia.music.licenseUrl +
    '" target="_blank" rel="noreferrer"><bdi>' +
    launchFilmMedia.music.license +
    '</bdi></a> · ' +
    escapeHtml(content.film.excerptLabel) +
    '</figcaption></figure></div></section>';

  const languageOptions = siteLocales
    .map(
      (value) =>
        '<option value="' +
        escapeHtml(value) +
        '"' +
        (value === locale ? ' selected' : '') +
        '>' +
        escapeHtml(localeNativeNames[value]) +
        '</option>',
    )
    .join('');

  const headerMarkup = '<header class="site-header">' +
    '<a class="brand" href="' + escapeHtml(routeLinks.brand) + '" aria-label="' +
    escapeHtml(content.header.brandHomeAriaLabel) +
    '"><img class="brand-mark" src="./assets/zisla-icon.png" alt="" /><span>zisla <span class="brand-subtitle">/ ' +
    escapeHtml(content.tagline) +
    '</span></span></a><button class="menu-toggle" type="button" aria-controls="siteNavigation" aria-label="' +
    escapeHtml(content.header.menuOpenLabel) +
    '" aria-expanded="false" title="' +
    escapeHtml(content.header.menuButtonTitle) +
    '">' +
    icon('menu', 18) +
    '</button><nav class="nav" id="siteNavigation" aria-label="' +
    escapeHtml(content.header.navAriaLabel) +
    '"><a class="nav-link" href="#film">' +
    escapeHtml(content.film.title) +
    '</a>' +
    navIds
      .map((id) => '<a class="nav-link" href="' + escapeHtml(routeLinks.navigation(id)) + '">' + escapeHtml(content.header.navItems[id]) + '</a>')
      .join('') +
    '<label class="language-picker"><span class="sr-only">' +
    escapeHtml(content.header.languageLabel) +
    '</span><select id="languageSelect" aria-label="' +
    escapeHtml(content.header.languageLabel) +
    '" dir="auto">' +
    languageOptions +
    '</select></label><div class="theme-picker pill-tabs" role="group" data-pill-group="theme-picker" aria-label="' +
    escapeHtml(content.header.themeLabel) +
    '">' +
    themeModes.map((mode) => {
      const label = escapeHtml(content.header.themeModes[mode]);
      return '<button class="theme-option" type="button" data-theme-mode="' + mode +
        '" aria-pressed="' + String(mode === currentThemeMode) + '" aria-label="' + label +
        '" title="' + label + '">' + icon(themeModeIcons[mode], 16) + '</button>';
    }).join('') +
    '</div><a class="header-cta" href="' + escapeHtml(routeLinks.download) + '" aria-label="' +
    escapeHtml(content.header.downloadCtaAriaLabel) +
    '">' +
    escapeHtml(content.header.downloadCta) +
    icon('arrow-down-to-line', 14) +
    '</a></nav></header>';

  const footerMarkup = '<footer class="site-footer"><div class="section-wrap reveal-sequence"><div class="footer-word" aria-hidden="true">zisla</div><div class="footer-top reveal-step" style="--reveal-index: 0"><a class="brand" href="' + escapeHtml(routeLinks.brand) + '" aria-label="' +
    escapeHtml(content.footer.brandHomeAriaLabel) +
    '"><img class="brand-mark" src="./assets/zisla-icon.png" alt="" /><span>zisla</span></a><div class="footer-links"><a href="' +
    repositoryLinks.github +
    '" target="_blank" rel="noreferrer">GitHub</a><a href="' +
    repositoryLinks.gitee +
    '" target="_blank" rel="noreferrer">Gitee</a><a href="' +
    latestRelease.previewPage +
    '" target="_blank" rel="noreferrer">' +
    escapeHtml(content.footer.previewChannelLabel) +
    '</a><a href="' +
    escapeHtml(documentationLink('contributing', locale).url) +
    '" target="_blank" rel="noreferrer">' +
    escapeHtml(content.developers.docs.contributing.title) +
    '</a><a href="' +
    escapeHtml(helpHref) +
    '">' +
    escapeHtml(content.header.navItems.help) +
    '</a></div></div><div class="footer-bottom reveal-step" style="--reveal-index: 1"><span>' +
    escapeHtml(content.footer.tagline) +
    '</span><span class="footer-meta">' +
    license +
    ' · ' +
    latestRelease.version +
    ' · macOS</span></div></div></footer><div class="toast" id="toast" role="status" aria-live="polite"></div>';

  document.querySelector<HTMLVideoElement>('#launchFilm')?.pause();
  document.querySelectorAll<HTMLVideoElement>('.workflow-video').forEach((video) => video.pause());
  const page = pageModules.kind === 'help'
    ? headerMarkup + '<main class="help-page" id="top">' + pageModules.renderHelp(content) + filmSectionMarkup + '</main>'
    : pageModules.renderHome(content, locale, headerMarkup, filmSectionMarkup, changelogEntries, supportedAITools);
  app.innerHTML = page + footerMarkup;

  createIcons({ icons: siteIcons });
  setMenuOpen(false);
  applyTheme();
  bindReveals();
  sectionProgressItems = Array.from(
    document.querySelectorAll<HTMLAnchorElement>('.section-progress-link'),
  ).flatMap((link) => {
    const section = document.getElementById(link.hash.substring(1));
    return section ? [{ section, link }] : [];
  });
  sectionAccentRegions = Array.from(
    document.querySelectorAll<HTMLElement>('.marquee-features, .download-section, .site-footer'),
  );

  if (pageModules.kind === 'home') {
    pageModules.setupChangelogPagination(document);
    setupInteractiveStage();
    setupSectionFilters();
    setupCardSpotlight();
  } else {
    setupHelpSearch();
  }
  syncAllPillGroups();

  const filmError = document.querySelector<HTMLElement>('#filmError');
  document.querySelector<HTMLVideoElement>('#launchFilm')?.addEventListener('error', () => {
    filmError!.hidden = false;
  });

  document.querySelector<HTMLButtonElement>('.menu-toggle')?.addEventListener('click', () => {
    const nav = document.querySelector<HTMLElement>('.nav');
    setMenuOpen(!(nav?.classList.contains('is-open') ?? false));
  });

  document.querySelector<HTMLSelectElement>('#languageSelect')?.addEventListener('change', (event) => {
    const value = (event.currentTarget as HTMLSelectElement).value;
    if (!isSiteLocale(value)) return;
    const languageSelect = event.currentTarget as HTMLSelectElement;
    void showLocale(value, true, true).then(() => {
      if (currentLocale !== value) languageSelect.value = currentLocale;
    });
  });

  themeModes.forEach((mode) => {
    document.querySelector<HTMLButtonElement>('[data-theme-mode="' + mode + '"]')?.addEventListener('click', () => {
      currentThemeMode = mode;
      applyTheme();
      syncAllPillGroups();
      try {
        window.localStorage.setItem(themeStorageKey, mode);
      } catch {
        // Keep the active mode when persistence is unavailable.
      }
    });
  });

  document.querySelectorAll<HTMLAnchorElement>('.nav a, .header-cta').forEach((link) => {
    link.addEventListener('click', () => setMenuOpen(false));
  });
  document.querySelector<HTMLButtonElement>('#copyCommand')?.addEventListener('click', (event) => {
    copyText(runCommand, content.toast.runCommandCopied, event.currentTarget as HTMLButtonElement);
  });
  if (pageModules.kind === 'home') {
    document.querySelector<HTMLButtonElement>('#copyZislactl')?.addEventListener('click', (event) => {
      copyText(pageModules.getZislactlCommand(content), content.toast.zislactlCopied, event.currentTarget as HTMLButtonElement);
    });
  }
  document.querySelector<HTMLButtonElement>('#copyBrewCommand')?.addEventListener('click', (event) => {
    copyText(
      brewInstallCommand,
      content.toast.brewCommandCopied,
      event.currentTarget as HTMLButtonElement,
    );
  });

  document.querySelectorAll<HTMLAnchorElement>('a[href^="#"]').forEach((anchor) => {
    anchor.addEventListener('click', (event) => {
      const href = anchor.getAttribute('href');
      if (!href || href === '#') return;
      const target = document.getElementById(href.substring(1));
      if (!target) return;
      event.preventDefault();
      const headerOffset =
        document.querySelector<HTMLElement>('.site-header')?.getBoundingClientRect().height ?? 82;
      const y = target.getBoundingClientRect().top + window.pageYOffset - headerOffset - 16;
      window.history.pushState(null, '', href);
      window.scrollTo({
        top: y,
        behavior: window.matchMedia('(prefers-reduced-motion: reduce)').matches ? 'auto' : 'smooth',
      });
      setMenuOpen(false);
    });
  });

  updateScrollProgress();
  if (preserveScroll) {
    window.requestAnimationFrame(() => window.scrollTo({ top: previousScroll, behavior: 'auto' }));
  } else if (window.location.hash) {
    const target = document.getElementById(window.location.hash.substring(1));
    target?.scrollIntoView();
  }
};

const renderPageLoadError = (locale: SiteLocale, content?: ReturnType<typeof getSiteContent>) => {
  if (content) {
    updateDocumentMetadata(locale, content);
  } else {
    document.documentElement.lang = locale;
    document.documentElement.dir = localeDirection(locale);
    document.documentElement.dataset.locale = locale;
  }

  const errorPage = document.createElement('main');
  errorPage.className = 'page-load-error';

  const message = document.createElement('p');
  message.setAttribute('role', 'alert');
  message.textContent = content?.pageLoadError.message ?? '页面无法加载。请重新加载。';

  const reloadButton = document.createElement('button');
  reloadButton.className = 'button button-primary';
  reloadButton.type = 'button';
  reloadButton.textContent = content?.pageLoadError.reloadLabel ?? '重新加载';
  reloadButton.addEventListener('click', () => window.location.reload());

  errorPage.append(message, reloadButton);
  app.replaceChildren(errorPage);
};

/** Renders `locale` once its catalog chunk resolved; on rapid switching the last request wins. */
const showLocale = async (locale: SiteLocale, preserveScroll = false, persistSelection = false) => {
  const generation = ++renderGeneration;
  try {
    await loadSiteContent(locale);
  } catch {
    if (generation !== renderGeneration) return;
    if (locale === defaultLocale) {
      if (!hasRenderedPage) renderPageLoadError(locale);
      return;
    }
    // A chunk that never arrives would leave the page blank, so fall back to the default catalog.
    await showLocale(defaultLocale, preserveScroll, persistSelection);
    return;
  }
  if (generation !== renderGeneration) return;
  let pageModules: PageModules;
  try {
    pageModules = await loadPageModules();
  } catch {
    if (generation !== renderGeneration) return;
    if (!hasRenderedPage) renderPageLoadError(locale, getSiteContent(locale));
    return;
  }
  if (generation !== renderGeneration) return;
  renderSite(locale, pageModules, preserveScroll);
  hasRenderedPage = true;
  if (persistSelection) persistLocale(locale);
  if (isHelpPage()) {
    introScene?.dispose();
    introScene = undefined;
    return;
  }
  await initIntroScene(generation);
};

const redirectLegacyHelp = () => {
  if (isHelpPage()) return false;
  const destination = window.location.hash;
  if (destination !== '#help' && !guideIds.some((id) => destination === '#guide-' + id) &&
    !workflowIds.some((id) => destination === '#workflow-' + id)) return false;
  const address = new URL(navHrefs.help, window.location.href);
  address.search = window.location.search;
  address.searchParams.set('lang', readInitialLocale());
  address.hash = destination;
  window.location.replace(address.href);
  return true;
};

const updateScrollWithIntro = () => {
  updateScrollProgress();
  if (introScene) {
    introScene.updateScroll(window.scrollY, window.innerHeight);
  }
};

window.addEventListener('scroll', updateScrollWithIntro, { passive: true });
window.addEventListener('resize', () => {
  updateScrollProgress();
  syncAllPillGroups();
});
window.addEventListener('popstate', () => redirectLegacyHelp() ? undefined : showLocale(readInitialLocale()));
window.addEventListener('hashchange', redirectLegacyHelp);
desktopQuery.addEventListener?.('change', () => setMenuOpen(false));
reducedMotionQuery.addEventListener?.('change', bindReveals);
colorSchemeQuery.addEventListener('change', () => {
  if (currentThemeMode === 'auto') applyTheme();
});
window.addEventListener('keydown', (event) => {
  if (event.key !== 'Escape' || !document.querySelector('.nav.is-open')) return;
  setMenuOpen(false);
  document.querySelector<HTMLButtonElement>('.menu-toggle')?.focus();
});

if (!redirectLegacyHelp()) {
  void showLocale(currentLocale);
}
