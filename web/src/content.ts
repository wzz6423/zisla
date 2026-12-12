import { loadCatalog, loadedCatalog } from './i18n';
import type { SiteLocale } from './locales';

/* ===== Locale-independent structure =====
 * Ids and ordering live here so translations never have to repeat layout data,
 * and so grouping never depends on matching a translated string.
 */

export const navIds = ['showcase', 'ai', 'download', 'help', 'faq', 'developers', 'changelog'] as const;
export type NavId = (typeof navIds)[number];

export const themeModes = ['auto', 'light', 'dark'] as const;
export type ThemeMode = (typeof themeModes)[number];

export const themeModeIcons: Record<ThemeMode, string> = {
  auto: 'monitor',
  light: 'sun',
  dark: 'moon',
};

export const navHrefs: Record<NavId, string> = {
  showcase: '#showcase',
  ai: '#ai',
  download: '#download',
  changelog: '#changelog',
  help: './help.html',
  faq: '#faq',
  developers: '#developers',
};

export const launchFilmMedia = {
  video: './media/zisla-launch-1080p60.mp4',
  poster: './media/zisla-launch-poster.webp',
  music: {
    title: 'Funkorama',
    artist: 'Kevin MacLeod',
    source: 'https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100474',
    license: 'CC BY 4.0',
    licenseUrl: 'https://creativecommons.org/licenses/by/4.0/',
  },
} as const;

export const proofIds = ['modules', 'os', 'displays', 'local'] as const;
export type ProofId = (typeof proofIds)[number];

export const islandStageModeIds = ['capsules', 'ai', 'media', 'focus', 'quickActions'] as const;
export type IslandStageModeId = (typeof islandStageModeIds)[number];

export const extensionCategoryKeys = ['all', 'desktop', 'ai', 'media', 'system'] as const;
export type ExtensionCategoryKey = (typeof extensionCategoryKeys)[number];
export type ExtensionFeatureCategory = Exclude<ExtensionCategoryKey, 'all'>;

export const crossModuleFeatureCategory: Record<CrossModuleFeatureId, ExtensionFeatureCategory> = {
  floatingIsland: 'desktop',
  dailyBriefing: 'system',
  userCare: 'desktop',
  contextNotes: 'desktop',
  windowPreviews: 'desktop',
  capture: 'media',
  recording: 'media',
  voice: 'ai',
  media: 'media',
  browserDownloads: 'desktop',
  copyAssistant: 'desktop',
  aiManagement: 'ai',
  pet: 'desktop',
  imageTools: 'media',
  audioTools: 'media',
  pdf: 'media',
  permissions: 'system',
  lockScreen: 'system',
  recommendedTools: 'system',
  localPlugins: 'system',
  commandPalette: 'desktop',
};

export const showcaseGroupKeys = ['island', 'ai', 'daily', 'tools'] as const;
export type ShowcaseGroupKey = (typeof showcaseGroupKeys)[number];

export const showcaseModuleIds = [
  'dashboard',
  'shelf',
  'clipboard',
  'aiMonitor',
  'keyboardSound',
  'download',
  'agenda',
  'mail',
  'quickNotes',
  'volumeMixer',
  'toolbox',
  'system',
] as const;
export type ShowcaseModuleId = (typeof showcaseModuleIds)[number];

/** Rendering order inside each group follows this array, as it did before. */
export const showcaseModuleGroups: readonly {
  id: ShowcaseModuleId;
  group: ShowcaseGroupKey;
}[] = [
  { id: 'dashboard', group: 'island' },
  { id: 'shelf', group: 'island' },
  { id: 'clipboard', group: 'island' },
  { id: 'aiMonitor', group: 'ai' },
  { id: 'keyboardSound', group: 'tools' },
  { id: 'download', group: 'tools' },
  { id: 'agenda', group: 'daily' },
  { id: 'mail', group: 'daily' },
  { id: 'quickNotes', group: 'daily' },
  { id: 'system', group: 'daily' },
  { id: 'volumeMixer', group: 'tools' },
  { id: 'toolbox', group: 'tools' },
];

// Feature IDs demonstrated in the published launch film.
export const launchFilmFeatureIds = [
  'floatingIsland',
  'dailyBriefing',
  'userCare',
  'contextNotes',
  'windowPreviews',
  'capture',
  'recording',
  'voice',
  'media',
  'browserDownloads',
  'copyAssistant',
  'aiManagement',
  'pet',
  'imageTools',
  'audioTools',
  'pdf',
  'permissions',
  'lockScreen',
  'recommendedTools',
] as const;

export const crossModuleFeatureIds = [...launchFilmFeatureIds, 'localPlugins', 'commandPalette'] as const;
export type CrossModuleFeatureId = (typeof crossModuleFeatureIds)[number];

export const crossModuleFeatureIcons: Record<CrossModuleFeatureId, string> = {
  floatingIsland: 'monitor',
  dailyBriefing: 'image',
  userCare: 'sun',
  contextNotes: 'app-window',
  windowPreviews: 'app-window',
  capture: 'image',
  recording: 'monitor',
  voice: 'mic',
  media: 'waves',
  browserDownloads: 'download',
  copyAssistant: 'copy',
  aiManagement: 'bot',
  pet: 'sparkles',
  imageTools: 'image',
  audioTools: 'waves',
  pdf: 'image',
  permissions: 'shield',
  lockScreen: 'lock',
  localPlugins: 'puzzle',
  recommendedTools: 'external-link',
  commandPalette: 'command',
};

export const flowStepIds = ['trigger', 'review', 'dismiss'] as const;
export type FlowStepId = (typeof flowStepIds)[number];

export const downloadNoteIds = [
  'system',
  'install',
  'package',
  'architectures',
  'mirror',
] as const;
export type DownloadNoteId = (typeof downloadNoteIds)[number];

export const faqIds = [
  'audience',
  'aiPrivacy',
  'copyAssistant',
  'permissions',
  'localVoice',
  'network',
  'multiDisplay',
  'intel',
  'storage',
] as const;
export type FaqId = (typeof faqIds)[number];

export const documentationIds = [
  'macos',
  'architecture',
  'cli',
  'releasing',
  'contributing',
] as const;
export type DocumentationId = (typeof documentationIds)[number];

export const documentationUrls: Record<DocumentationId, string> = {
  macos: 'https://github.com/wzz6423/zisla/blob/main/mac/README.md',
  architecture: 'https://github.com/wzz6423/zisla/blob/main/mac/Docs/architecture.md',
  cli: 'https://github.com/wzz6423/zisla/blob/main/mac/Docs/cli-reference.md',
  releasing: 'https://github.com/wzz6423/zisla/blob/main/mac/Docs/releasing.md',
  contributing: 'https://github.com/wzz6423/zisla/blob/main/CONTRIBUTING.md',
};

export const documentationLink = (id: DocumentationId, locale: SiteLocale): { url: string; language: SiteLocale } => {
  const url = documentationUrls[id];
  return {
    url: locale === 'en' ? url : locale === 'zh-Hans' ? url.replace(/\.md$/, '.zh-CN.md') :
      url.replace('/blob/main/', '/blob/main/docs/locales/' + locale + '/'),
    language: locale,
  };
};

export const guideIds = ['command-palette', 'clipboard', 'clipboard-paste-queue', 'capture', 'shelf', 'weather', 'meeting', 'ai', 'media-tools', 'daily-briefing', 'desktop', 'desktop-pins', 'playback', 'system-av', 'timed-idle-sleep'] as const;
export type GuideId = (typeof guideIds)[number];
export const workflowIds = ['copy-next', 'drop-output', 'meeting-note'] as const;
export type WorkflowId = (typeof workflowIds)[number];

/** Existing feature-tour excerpts use its authored timeline, with synthetic demonstration content. */
export const workflowExcerpts: Record<WorkflowId, { guide: GuideId; start: number; end: number }> = {
  'copy-next': { guide: 'clipboard', start: 48.0, end: 50.4 },
  'drop-output': { guide: 'shelf', start: 28.0, end: 29.7 },
  'meeting-note': { guide: 'meeting', start: 52.5, end: 56.9 },
};

export interface UserGuideCopy {
  title: string;
  summary: string;
  entry: string;
  steps: readonly string[];
  shortcuts: string;
  permissions: string;
  output: string;
}

/** The four docs cards rendered in the developers grid, in order. */
export const documentationCardIds = documentationIds.slice(0, 4) as readonly DocumentationId[];

/** Brand names stay in their original script in every locale. */
export const supportedAITools = (): readonly string[] => [
  'Claude Code',
  'Codex',
  'ChatGPT',
  'Gemini',
  'Grok',
  'GitHub Copilot',
  'Kimi Code',
  'Qwen Code',
  'Qoder',
  'ZCode',
  'TRAE',
  'OpenCode',
  'Harnext',
  'WorkBuddy',
  'WorkBuddy AI',
  'Delta',
  'Orca',
  'Pi',
  'Rakazo',
  'Zed Agent',
  'Cursor',
  'Muse Code',
];

export const repositoryLinks = {
  github: 'https://github.com/wzz6423/zisla',
  gitee: 'https://gitee.com/wzz6423/zisla',
};

export interface DownloadLink {
  platform: string;
  url: string;
}

export const downloadLinks: readonly DownloadLink[] = [
  { platform: 'GitHub', url: 'https://github.com/wzz6423/zisla/releases' },
  { platform: 'Gitee', url: 'https://gitee.com/wzz6423/zisla/releases' },
];

export const latestRelease = {
  version: 'v0.1.26',
  date: '2026-11-29',
  channel: 'Release',
  releasePage: 'https://github.com/wzz6423/zisla/releases/tag/v0.1.26',
  dmg: 'https://github.com/wzz6423/zisla/releases/download/v0.1.26/zisla-v0.1.26-macOS-arm64.dmg',
  zip: 'https://github.com/wzz6423/zisla/releases/download/v0.1.26/zisla-v0.1.26-macOS-arm64.zip',
  checksum: 'https://github.com/wzz6423/zisla/releases/download/v0.1.26/zisla-v0.1.26-macOS-arm64.zip.sha256',
  universalDmg: 'https://github.com/wzz6423/zisla/releases/download/v0.1.26/zisla-v0.1.26-macOS-universal.dmg',
  universalZip: 'https://github.com/wzz6423/zisla/releases/download/v0.1.26/zisla-v0.1.26-macOS-universal.zip',
  intelDmg: 'https://github.com/wzz6423/zisla/releases/download/v0.1.26/zisla-v0.1.26-macOS-x86_64.dmg',
  intelZip: 'https://github.com/wzz6423/zisla/releases/download/v0.1.26/zisla-v0.1.26-macOS-x86_64.zip',
  previewPage: 'https://github.com/wzz6423/zisla/releases/tag/v0.1.3-preview.1',
};

export interface ChangelogEntry {
  version: string;
  date: string;
  /** Historical notes keep the original GitHub wording; catalogs can supply translations. */
  notes: readonly string[];
}

/**
 * Release history, newest first. Historical notes keep the original GitHub wording;
 * locale catalogs can supply translated release notes.
 * v0.1.8/v0.1.0 have no Highlights section, so their body summaries are used instead.
 */
export const changelogEntries: readonly ChangelogEntry[] = [
  {
    version: 'v0.1.26',
    date: '2026-11-29',
    notes: [],
  },
  {
    version: 'v0.1.25',
    date: '2026-11-24',
    notes: [],
  },
  {
    version: 'v0.1.24',
    date: '2026-11-22',
    notes: [],
  },
  {
    version: 'v0.1.23',
    date: '2026-11-14',
    notes: [],
  },
  {
    version: 'v0.1.22',
    date: '2026-11-07',
    notes: [],
  },
  {
    version: 'v0.1.21',
    date: '2026-11-06',
    notes: [],
  },
  {
    version: 'v0.1.20',
    date: '2026-11-06',
    notes: [],
  },
  {
    version: 'v0.1.19',
    date: '2026-10-15',
    notes: [
      'Fresh installations open a fullscreen welcome with original handwritten greetings in all 17 supported languages, desktop blur and optional music. The introduction keeps the Dynamic Island interactive and offers permission requests initiated by the user. Existing installations skip onboarding.',
      'Quick Actions recognize common expressions in all 17 supported languages, including date addition and subtraction, date intervals, time zones, units, currencies and meeting details. Date and time actions have their own setting and localized examples, with support for compact forms such as 2026.10.28 sub15d.',
      'Voice-input totals, dictation duration, speed and saved time now appear together on the keyboard dashboard when voice input is enabled. Voice History retains the recording list and its controls.',
      'Screenshot dialogs retain their intended window level and restore focus. OCR keeps the main queue responsive while recognizing text and presenting progress.',
      'Keep Screen On reuses a single administrator authorization for its lid-close session and presents consistent, localized error notices.',
    ],
  },
  {
    version: 'v0.1.18',
    date: '2026-10-11',
    notes: [
      'Voice cleanup supports Ollama and LM Studio with model discovery, optional API keys and a per-configuration Thinking setting. Both text passes honor the selected formatting preference.',
      'Dictation reuses a bounded lexicon matcher cache, offers conservative Git spelling candidates and checks their source words before accepting substitutions. Final system-dictation results are delivered before the session finishes.',
      'Annotated screenshots can be stashed on the shelf with source information, then viewed, copied, saved, dragged out or deleted. Screenshot and long-screenshot defaults use Control+1 and Control+2, while existing custom shortcuts are preserved.',
      'Long screenshots avoid duplicate rows caused by small movements near the page bottom. Removing shelf items also releases their ordering records after a successful storage commit.',
      'Skill synchronization starts disabled for new configurations. When enabled, it snapshots skill trees and preserves original directories and links for recovery on failure.',
      'AI session detection adds Delta, Orca and WorkBuddy AI. Automatic updates can be configured separately for each managed AI CLI.',
      'Bluetooth accessories with readable battery levels show low-battery alerts at 20% or below. Battery power-mode controls, GPU graph lines and collapsed-island AI result animations are refined.',
    ],
  },
  {
    version: 'v0.1.17',
    date: '2026-10-08',
    notes: [
      'File dragging and shaking now opens a dedicated Share target beside the file shelf, reusing the native macOS sharing picker.',
      'Refreshing the inbox requests new mail, and the message list supports pull-to-refresh while preserving loaded messages and pagination.',
      'Inactive media metadata is cleared more reliably, and application icons recover when a previously missing icon becomes available.',
      "Copying an annotated screenshot after changing a selected shape's color no longer leaves an opaque black editor surface during teardown.",
      'Dock and full-screen window previews have more reliable window discovery and preview lifecycle handling.',
      'Keep Screen On now manages an administrator-authorized lid-close sleep-prevention session and restores the original power setting when it ends, with authorization and restoration errors shown in all 17 languages.',
    ],
  },
  {
    version: 'v0.1.16',
    date: '2026-10-05',
    notes: [
      'Search settings by name and keywords in all 17 supported languages, then jump directly to a matching control. Search results follow enabled features and the controls currently available.',
      'Keyboard sound selection now reflects the installed sound-pack catalog and refreshes when that catalog changes.',
      'A more compact Wi-Fi popover reduces the panel width, network-list height, spacing, and toggle size.',
      'Contributor guidance and pull-request validation now cover complete validation records and project schedule dates.',
    ],
  },
  {
    version: 'v0.1.15',
    date: '2026-10-04',
    notes: [
      'Location notes now attach editable text to web pages, application windows, and desktops. Optional Command-and-shake capture opens a quick editor, returning to a location shows its saved note, and the shelf groups notes by application with View, Copy, and Delete actions.',
      'Shaking an active file drag opens a drop target beside the pointer and adds dropped files to the shelf without moving the originals. Shelf thumbnails, removal targets, and double-click handling are refined.',
      'Menu bar monitoring adds configurable separate, merged, and combined layouts, with expanded battery, energy, Wi-Fi, and power-mode controls.',
      'Quick Note copy and paste stays responsive during clipboard classification, and unencoded email bodies now respect their declared character set.',
      'AI session icons keep client branding through detection, restarts, and playback. This release also updates the emoji catalog to Emoji 17.0 and refines note popups, Quick Actions, settings navigation, and lyrics on displays without a notch.',
    ],
  },
  {
    version: 'v0.1.14',
    date: '2026-09-30',
    notes: [
      "Copied shell commands gain dedicated Quick Actions for foreground execution in Terminal or iTerm, silent background execution, search, and save. Recognition follows your shell's executables, builtins, aliases, and functions; execution requires an explicit action.",
      'AI task results now play a configurable four-second light sweep across the island: emerald for completion and red for failures or tool errors. The effect supports collapsed and expanded views, all 17 languages, and Reduce Motion.',
      'Browser downloads no longer produce duplicate progress indicators, and closing a Quick Action no longer lets the click pass through to the window underneath.',
      'Refined website AI monitor captions and updated web and GitHub Actions dependencies.',
    ],
  },
  {
    version: 'v0.1.13',
    date: '2026-09-27',
    notes: [
      'Copied text can now auto-translate directly in the island using your global translation settings, reusing the voice island window for a compact, in-place result.',
      'Clipboard actions gain configurable keyboard shortcuts, and Quick Actions add download-folder shortcuts for faster access.',
      'Optional Dock and Command-Tab window previews, customizable screenshot capture and tool shortcuts, and OpenScreen joining the recommended tools.',
      'Expanded disk cleanup caches with residual review, plus reliability fixes for AirDrop and download progress callbacks, Quick Notes candidate placement, and token trend dates.',
    ],
  },
  {
    version: 'v0.1.12',
    date: '2026-09-23',
    notes: [
      'The island shows a compact low-battery notice and expands the shelf to accept browser file promises, local files, links, selected text, and dragged images with pixel-based previews.',
      'Clipboard actions now recognize addresses, flights, trains, parcels, phone numbers, meeting invitations, date ranges, timestamps, and conversions, with labels across all 17 supported languages.',
      'AirDrop transfers are grouped by batch while browser downloads keep separate progress cards, using a read-only private Sharing stream where available.',
      'Update checks choose the first mirror by public egress country and retry the other mirror once on failure.',
    ],
  },
  {
    version: 'v0.1.11',
    date: '2026-09-21',
    notes: [
      'Mail renders HTML content in the themed glass view, reads complete messages, and preserves inbox pagination.',
      'Mail links that open external destinations or new windows now follow the application external-link policy.',
      'Now Playing clears stale lyrics when switching to generic audio sources.',
      'Refined lock-screen, clipboard, and release metadata behavior.',
    ],
  },
  {
    version: 'v0.1.10',
    date: '2026-09-19',
    notes: [
      'Choose source formats before a video or audio download, with Douyin support and browser-cookie discovery across the available browsers.',
      'The copy assistant now recognizes live currency conversions, emoji names, locally installed app names, and more copied link types.',
      'Screenshot exports preserve window framing and keep in-progress text annotations.',
      'Update settings now include a direct GitHub feedback entry.',
    ],
  },
  {
    version: 'v0.1.9',
    date: '2026-09-12',
    notes: [
      'Added system metrics history with range-aware charts and export support.',
      'Added the lid-close animation and depth-based island transitions.',
      'Improved AI session and usage detection, including zcode turn progress and WorkBuddy sessions.',
      'Improved screenshot capture and editing, Quick Notes, Mail, media controls, and clipboard workflows.',
      'Vendored the zstd dependency and tightened release and update validation.',
    ],
  },
  {
    version: 'v0.1.8',
    date: '2026-09-06',
    notes: [
      'First release an installed copy can update to on its own: 0.1.7 introduced Sparkle, and 0.1.8 is the update it finds, verifies, and installs.',
      'Fixed Mail change detection by matching the lowercase com.apple.mail bundle id, and stopped the AI monitor trend chart from overlapping its title.',
    ],
  },
  {
    version: 'v0.1.7',
    date: '2026-09-05',
    notes: [
      'Automatic updates via Sparkle: each install follows the appcast for the architecture it was installed as, with the feed on Gitee plus a GitHub fallback, and both feed and update ZIP must pass EdDSA verification.',
      'Homebrew install --cask resolves the download per architecture, so Apple Silicon and Intel each get their own package instead of the universal build.',
      'Full interface localization across 19 language catalogs, with layouts refitted to the longer translations.',
      'The website is multilingual, redesigned, and published to GitHub Pages.',
      'The project is now licensed under PolyForm Noncommercial 1.0.0.',
    ],
  },
  {
    version: 'v0.1.6',
    date: '2026-08-26',
    notes: [
      'Adds the smart clipboard assistant and expands clipboard history workflows.',
      'Refines screenshot editing, AI-agent activity, voice processing, and system-status interactions.',
      'Strengthens release integrity, debug-build isolation, localization coverage, and regression tests.',
    ],
  },
  {
    version: 'v0.1.5',
    date: '2026-08-22',
    notes: [
      'Expanded AI monitoring and system tooling, including richer AI-agent and system-status surfaces.',
      'Refined system monitoring, cleanup presentation, window behavior, shortcuts, screenshot editing, and rich-note workflows.',
      'Added compatibility and regression coverage across the macOS application.',
    ],
  },
  {
    version: 'v0.1.4',
    date: '2026-08-20',
    notes: [
      'Adds a configurable screenshot workspace with region, window, and full-screen capture, plus annotation, pinning, scrolling capture, and image/table export.',
      'Adds the macOS Background Sounds catalog with asset download, playback lifecycle, and Settings integration.',
      'Extends the AI workspace with ZCode activity detection, DeepSeek and ZCode identities, and CLI management improvements.',
      'Improves voice input with system-dictation handling, configurable lexicons, and optional structured transcript formatting.',
      'Makes development, ad-hoc, and release signing modes explicit and adds targeted regression coverage.',
    ],
  },
  {
    version: 'v0.1.3',
    date: '2026-08-17',
    notes: [
      'Brings 13 configurable top-island modules together for media, files, clipboard, AI activity, downloads, agenda, mail, notes, PDF tools, system controls, battery details, and lock-screen workflows.',
      'Improves battery and system monitoring with health, power, Bluetooth, trusted Apple-device, memory, CPU, and per-fan metrics.',
      'Strengthens voice input with reliable transcript delivery, recording playback and history, optional retention, cleanup, and usage statistics.',
      'Streamlines AI workflows around privacy-conscious activity monitoring, zislactl, and CLI and Skills management.',
      'Refines shelf and clipboard interactions, browser download progress, focus notices, settings navigation, and multi-display behavior.',
    ],
  },
  {
    version: 'v0.1.0',
    date: '2026-07-25',
    notes: [
      'First public preview: a native, notch-aware macOS workspace built with SwiftUI and AppKit that expands only when it has something useful to show.',
      'Bundles Now Playing controls, file relay and sharing, secure video and audio downloads, weather, calendar, reminders, and Notes integration.',
      'Includes a privacy-conscious AI activity monitor that shows task progress and usage trends without reading prompt or response content, plus the zislactl hook.',
    ],
  },
] as const;

export const license = 'PolyForm Noncommercial 1.0.0';

export const runCommand = 'cd mac && swift run zisla';

/** Third-party tap: `wzz6423/homebrew-tap` is addressed as `wzz6423/tap`. */
export const brewInstallCommand = 'brew install --cask wzz6423/tap/zisla';

/** `{title}` is filled from the catalog so the sample task reads naturally. */
export const zislactlCommandTemplate =
  'zislactl update --id build --provider coder --title "{title}" --progress 62';

/* ===== Translated content contract ===== */

export interface ProofItem {
  title: string;
  desc: string;
}

export interface IslandStageModeCopy {
  label: string;
  title: string;
  summary: string;
}

export interface ShowcaseModuleCopy {
  name: string;
  caption: string;
  points: readonly [string, string, string];
}

export interface CrossModuleFeatureCopy {
  title: string;
  description: string;
  detail: string;
}

export interface FlowStepCopy {
  phase: string;
  title: string;
  desc: string;
}

export interface DownloadNoteCopy {
  term: string;
  value: string;
}

export interface FAQItemCopy {
  question: string;
  /** Authored markup; the permissions entry uses paragraphs and a list. */
  answer: string;
}

export interface DocumentationCopy {
  title: string;
  description: string;
}

export interface SiteContent {
  meta: {
    documentTitle: string;
    description: string;
    ogTitle: string;
    ogDescription: string;
  };
  tagline: string;
  header: {
    navAriaLabel: string;
    brandHomeAriaLabel: string;
    menuOpenLabel: string;
    menuCloseLabel: string;
    menuButtonTitle: string;
    navItems: Record<NavId, string>;
    downloadCta: string;
    downloadCtaAriaLabel: string;
    languageLabel: string;
    themeLabel: string;
    themeModes: Record<ThemeMode, string>;
  };
  hero: {
    eyebrow: string;
    /** Authored markup: `<br>` sets the line rhythm, `<em>` carries the payoff. */
    title: string;
    lede: string;
    downloadCta: string;
    downloadCtaAriaLabel: string;
    sourceCta: string;
    sourceCtaAriaLabel: string;
    hints: readonly [string, string, string];
    stage: {
      ariaLabel: string;
      statusLabel: string;
      waveButton: string;
      styleLabel: string;
      styleFlat: string;
      styleSkeuomorphic: string;
      modes: Record<IslandStageModeId, IslandStageModeCopy>;
    };
  };
  proof: {
    ariaLabel: string;
    items: Record<ProofId, ProofItem>;
  };
  showcase: {
    eyebrow: string;
    /** Authored markup: the `<span>` half is tinted with the accent colour. */
    title: string;
    lede: string;
    ariaLabel: string;
    summaryMono: string;
    summaryLede: string;
    summaryNote: string;
    filterAllLabel: string;
    groupNames: Record<ShowcaseGroupKey, string>;
    groupCount: string;
    pointsAriaLabel: string;
    modules: Record<ShowcaseModuleId, ShowcaseModuleCopy>;
  };
  extensions: {
    eyebrow: string;
    title: string;
    lede: string;
    ariaLabel: string;
    summaryMono: string;
    summaryLede: string;
    summaryNote: string;
    filterAriaLabel: string;
    categories: Record<ExtensionCategoryKey, string>;
    features: Record<CrossModuleFeatureId, CrossModuleFeatureCopy>;
  };
  ai: {
    eyebrow: string;
    title: string;
    lede: string;
    summaryMono: string;
    summaryLede: string;
    toolsHeading: string;
    toolsLede: string;
    toolsAriaLabel: string;
    boundariesHeading: string;
    privacyPoints: readonly [string, string, string];
    bridgeHeading: string;
    bridgeLede: string;
    zislactlTaskTitle: string;
    copyZislactlAriaLabel: string;
  };
  flow: {
    eyebrow: string;
    title: string;
    lede: string;
    ariaLabel: string;
    summaryMono: string;
    summaryLede: string;
    summaryNote: string;
    steps: Record<FlowStepId, FlowStepCopy>;
  };
  help: {
    title: string;
    lede: string;
    labels: { entry: string; shortcuts: string; permissions: string; output: string };
    guides: Record<GuideId, UserGuideCopy>;
    workflowsTitle: string;
    workflows: Record<WorkflowId, { title: string; steps: readonly string[] }>;
    excerptLabel: string;
    guideLinkLabel: string;
    videoNotice: string;
    preferencesTitle: string;
    preferences: readonly string[];
    searchPlaceholder: string;
    searchClearLabel: string;
    searchEmpty: string;
  };
  download: {
    eyebrow: string;
    title: string;
    copy: string;
    primaryCta: string;
    primaryCtaAriaLabel: string;
    releaseCta: string;
    releaseCtaAriaLabel: string;
    brewMono: string;
    brewNote: string;
    copyBrewCommandAriaLabel: string;
    notes: Record<DownloadNoteId, DownloadNoteCopy>;
  };
  changelog: {
    releaseNotes: Record<string, readonly string[]>;
    eyebrow: string;
    title: string;
    lede: string;
    ariaLabel: string;
    releaseCountLabel: string;
    latestLabel: string;
    shippedLabel: string;
    latestBadge: string;
    noteLabel: string;
    pagerAriaLabel: string;
    pageLabel: string;
    prevPageLabel: string;
    nextPageLabel: string;
  };
  faq: {
    eyebrow: string;
    title: string;
    lede: string;
    items: Record<FaqId, FAQItemCopy>;
  };
  developers: {
    eyebrow: string;
    title: string;
    lede: string;
    docs: Record<DocumentationId, DocumentationCopy>;
    quickStartMono: string;
    quickStartHeading: string;
    copyRunCommandAriaLabel: string;
    githubRepoLabel: string;
    giteeRepoLabel: string;
    checksumLabel: string;
    performancePoints: readonly [string, string, string];
  };
  film: {
    title: string;
    videoAriaLabel: string;
    openVideoLabel: string;
    playbackError: string;
    musicLabel: string;
    excerptLabel: string;
  };
  footer: {
    brandHomeAriaLabel: string;
    previewChannelLabel: string;
    tagline: string;
  };
  common: {
    copyCommandTitle: string;
    copiedAriaLabel: string;
  };
  pageLoadError: {
    message: string;
    reloadLabel: string;
  };
  toast: {
    runCommandCopied: string;
    zislactlCopied: string;
    brewCommandCopied: string;
  };
}

/** Replace `{token}` placeholders; used for the few count-dependent strings. */
export const format = (
  template: string,
  values: Readonly<Record<string, string | number>>,
): string =>
  template.replace(/\{(\w+)\}/g, (match, key: string) =>
    key in values ? String(values[key]) : match,
  );

/** Fetches the locale's catalog chunk; already resolved catalogs return instantly. */
export const loadSiteContent = loadCatalog;

/** Sync accessor for the locale already rendered; every render awaits its load first. */
export const getSiteContent = (locale: SiteLocale): SiteContent => {
  const catalog = loadedCatalog(locale);
  if (!catalog) throw new Error('语言包尚未加载：' + locale);
  return catalog;
};
