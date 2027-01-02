import type { SiteContent } from '../content';

export const en: SiteContent = {
  meta: {
    documentTitle: 'zisla · Dynamic workspace',
    description:
      'zisla is a native macOS workspace for AI tasks, daily briefings and recording, with custom pets, screenshots and permissions in one place.',
    ogTitle: 'zisla · Put what is happening where you can see it',
    ogDescription:
      'Keep AI tasks and daily activity in view, record and edit on your Mac, import your own pet and manage permissions from one place.',
  },
  tagline: 'Native macOS dynamic workspace',
  header: {
    navAriaLabel: 'Main navigation',
    brandHomeAriaLabel: 'zisla home',
    menuOpenLabel: 'Open navigation menu',
    menuCloseLabel: 'Close navigation',
    menuButtonTitle: 'Open navigation',
    navItems: {
      help: "Help",
      showcase: 'Features',
      ai: 'AI workflow',
      download: 'Download',
      changelog: 'Changelog',
      faq: 'FAQ',
      developers: 'Developers',
    },
    downloadCta: 'Download',
    downloadCtaAriaLabel: 'Jump to the download section',
    languageLabel: 'Interface language',
    themeLabel: 'Appearance',
    themeModes: { auto: 'Automatic (system)', light: 'Light mode', dark: 'Dark mode' },
  },
  hero: {
    eyebrow: 'NATIVE MACOS WORKSPACE',
    title:
      'zisla<br><em>What is happening,<br>right where you can see it.</em>',
    lede: 'Collect AI tasks, media, files and your agenda at the top of the screen. After you copy something, a separate Quick Actions bar previews it up there and suggests the next step. It appears when needed and steps aside when you are done.',
    downloadCta: 'Download',
    downloadCtaAriaLabel: 'Download',
    sourceCta: 'View source',
    sourceCtaAriaLabel: 'View the zisla source code on GitHub',
    hints: [
      'Move to the top of the screen to expand — no click needed',
      'After copying, press Command+N for the smart next step',
      'Collapses on its own, without interrupting your work',
    ],
  },
  proof: {
    ariaLabel: 'Product overview',
    items: {
      modules: { title: '{count} top-of-screen modules', desc: 'Enable the workflows you need' },
      os: { title: 'macOS 14+', desc: 'A native desktop experience' },
      displays: { title: 'Multi-display', desc: 'Works on notched and external screens' },
      local: { title: 'Local first', desc: 'AI status never reads your conversations' },
    },
  },
  showcase: {
    eyebrow: 'ONE ENTRY POINT / EVERYDAY WORKFLOWS',
    title: 'Everyday workflows, <span>parked at the top of the screen.</span>',
    lede: 'From AI tasks to the clipboard, your agenda and system status, zisla gathers scattered desktop workflows behind a single entry point.',
    ariaLabel: 'zisla feature catalogue',
    summaryMono: '{modules} MODULES / {groups} WORKFLOWS',
    summaryLede:
      "These features reflect the current source, including work not yet released. Check your installed version’s release notes for availability.",
    summaryNote:
      '{modules} top-of-screen modules and {features} standalone capabilities, from window previews and capture to AI management and recommended apps.',
    groupNames: {
      island: 'Top-of-screen workflows',
      ai: 'AI workflow',
      daily: 'Everyday information',
      tools: 'Utilities',
    },
    groupCount: '{count} modules',
    pointsAriaLabel: 'Highlights of {name}',
    modules: {
      dashboard: {
        name: 'Home',
        caption:
          'Live cards appear only while a focus session, AI task, download or pushed status card is active, so nothing takes up space when nothing is happening. Running AI work is grouped by application on Home, and custom status cards pushed with zislactl card-update appear directly alongside optional quick actions.',
        points: ['Appears on demand', 'Live progress', 'Layout adapts automatically'],
      },
      shelf: {
        name: 'Shelf',
        caption: "Keep files and media on the shelf. Search, select and share items, create ZIP or PDF, resize or convert images, and send media to Quick Notes or the recording studio. Right-click a shelf item to pin it to the desktop. “Keep stashed screenshots editable” is on by default. Choose “Continue editing” on the screenshot’s shelf card. Drop Presets copy, move, ZIP or trash files, resize or convert images, convert audio, and open LAN Transfer. Use LAN Transfer to share selected files via a QR code or a reusable link with a 1–60 minute expiry. Both devices must remain on the same local network to download.",
        points: ['Search, batch actions and Drop Presets', 'Images to PDF and Quick Notes', 'Edit videos in the studio'],
      },
      clipboard: {
        name: 'Clipboard',
        caption:
          "Browse and search local clipboard history, including text in images. Filter by type or source app, keep favourites, and send entries to Quick Notes. Enable Sequential Paste to collect text, images, and files in copy order and paste them one at a time via customizable shortcuts or the menu bar.",
        points: ["History inside the island", "Filter by type", "Sequential Paste queue"],
      },
      aiMonitor: {
        name: 'AI monitor',
        caption:
          'Aggregates AI tasks and status from CLIs, desktop apps and IDEs. Numeric usage powers token trends and a contribution heatmap; select a date for input, output and total tokens by provider and model. View, export all history as .xlsx or clear it in Settings. Check real account allowances, reset times and low-quota notices, including 5h/7d windows and Grok Build USD budgets when available. Prompt and reply text is not read. Remaining-quota rings also appear across compact island layouts. Choose account regions independently; daily usage records and remaining-quota colours stay consistent across layouts. Antigravity’s Gemini and Claude/GPT pools have independent monitoring, display and alerts. Gemini App chat allowances use a web Cookie for a selected Google account; Gemini CLI remains separate. Token history includes usage saved in Antigravity’s local conversation databases. Grok Build initially imports up to 168 days of usage, then reads incrementally with a 24-hour overlap. Google AI Ultra third-party monthly allowances are tracked independently per agent as OpenCode · Gemini, Pi · Gemini, Hermes Agent · Gemini, omp · Gemini, OpenClaw · Gemini, and fx · Gemini; Amp · Gemini is listed as unsupported locally.',
        points: ['Tasks across AI tools', 'Model history and .xlsx export', 'Account allowances and reset times'],
      },
      keyboardSound: {
        name: 'Keyboard sounds',
        caption:
          'Plays 20 built-in mechanical keyboard voices for global key presses, with adjustable volume and natural pitch variation, plus release sounds where the voice supports them. Turn on local typing stats to see today at a glance, typing trends, history, an app timeline and a per-key heatmap that includes F1-F12. Voice totals, dictation duration, speed and saved time share the keyboard dashboard. New configurations enable sounds and typing stats; each can be disabled separately.',
        points: ['20 built-in voices', 'Release sounds and pitch variation', 'Typing stats can be switched separately'],
      },
      download: {
        name: 'Downloader',
        caption:
          "Paste a link, or let zisla pick links up from the clipboard once enabled. Choose an available video or audio format, and use Cookies from an installed browser when a Douyin download needs them. Download to the default or a folder of your choice, with a source icon, percentage progress and a water-ripple animation on completion. Set the download folder in Settings → Save Location independently of screenshots and recordings. Bilibili links download the selected part. Manage required components in Settings → Dependency Components, with optional daily updates for installed components. The official yt-dlp component includes browser impersonation. Zisla checks it offline before installation or replacement; curl-impersonate needs no separate installation. An optional proxy supports media downloads, AI CLI requests and managed tools.",
        points: ['Choose video or audio formats', 'Douyin browser Cookies', 'Source icon and live progress'],
      },
      agenda: {
        name: 'Agenda and weather',
        caption:
          'Shows weather for your current location and up to six chosen places. View, add and delete calendar events and reminders, and complete reminders. Events with a meeting link show a countdown from 10 minutes before the start and a one-click join action. Create a meeting note or link and unlink existing context notes. The weather list shows its update time to the left of the refresh button in the header. Incomplete weather is supplemented from other sources using the most complete result; available partial data is retained when the rest cannot be fetched.',
        points: ['Weather and calendar', '10-minute meeting countdown', 'Join meetings and link notes'],
      },
      mail: {
        name: 'Mail',
        caption:
          'Reads the accounts enabled in Mail. Check the inbox, mark one message or all messages shown in the list as read, reply, compose and move messages to Trash inside the island. Choose attachments while composing, with clear guidance when a permission is missing. The inbox refreshes in the background every 5 minutes. The mail list scrolls vertically only; long senders, subjects, and previews are truncated at the end. The scrollbar stays visible when the list can scroll, without changing row widths. If the selected message is still in the list, reopening the island returns to it.',
        points: ['Mail accounts', 'Reply and compose in the island', 'Transparent permission guidance'],
      },
      quickNotes: {
        name: 'Quick Notes',
        caption:
          'Backed by the system Notes app: view, edit, create and delete notes with live Markdown preview, and jump straight to the first nine notes with Command+1 through 9. Drafts are written back to Notes automatically. Preview handwritten attachments and edit the text before or after them while preserving the originals. Use Command-arrow keys to navigate notes. Pasted text follows the native body typography.',
        points: ['Data lives in Notes', 'Markdown editor', 'Drafts saved back automatically'],
      },
      volumeMixer: {
        name: 'Application volume mixer',
        caption: 'Adjust volume and mute separately for apps that are playing audio. Available on macOS 14.4 or later, with System Audio Recording permission. Volume settings are remembered per application, and stale audio sources disappear when playback stops. Adjust system output volume and screen brightness side by side in the island mixer, or mute the default microphone. Camera and microphone use alerts appear in the collapsed island. When another app uses the microphone while it is muted, the island briefly shows the muted microphone status. Each app uses one row for its icon, name, volume slider and mute button. External displays put volume on the left and brightness on the right.',
        points: ['Volume per app', 'Mute separately', 'macOS 14.4+'],
      },
      toolbox: {
        name: 'Utilities',
        caption:
          'Focus countdown, keep the display awake, screen cleaning, keyboard cleaning that blocks keys including F1-F12, a teleprompter, a mirror and the Trash, all on one page. Pause, resume or reset the Pomodoro timer and follow its progress in compact horizontal and vertical layouts. Start junk cleanup from Utilities using your system cleanup settings, and follow progress and results in the island. Timer names apply only to the current session and return to the default when it ends or is canceled. In the collapsed island, a sun means the display stays on and a laptop means idle sleep is blocked. Run several named countdowns alongside Pomodoro. Pause, resume or cancel each one, and see the countdown due soonest in the notch or up to two rows in a floating layout. Keep Display Awake disables the system sleep setting when turned on and re-enables it when turned off and no Timed Keep Awake session is active. When you quit zisla with this feature on, system sleep remains disabled. To restore normal sleep after reopening zisla, turn the feature off directly. Timed Keep Awake is included in Toolbox without a separate switch. Set a duration to keep the display on and prevent sleep while idle or with the lid closed. The default is 30 minutes. Grant administrator approval if asked. Check the time left or cancel early. In the Skeuomorphic Toolbox, screen-cleaning, keyboard-cleaning, junk-cleanup and Trash icons stay pure white at rest. Screen, keyboard and Trash icon interiors remain transparent until hover, activation or animation.',
        points: ['Focus countdown', 'Blocks F1-F12 while cleaning', 'Teleprompter and mirror · close with × at top right; centered resize and fade into island content'],
      },
      system: {
        name: 'System status',
        caption:
          "Monitor CPU, GPU, memory, disk, network, fans and available NVMe SMART temperature. View minute-level history for any date range, export .xlsx or clear it in Settings. Check battery health, cycle count, temperature, capacity and nearby device levels, plus public IPv4 and IPv6. Choose automatic power modes for plugged-in and battery use, with optional Low Power Mode at 20% or below. Charge to 100% immediately when macOS offers it. Review caches, logs, preference leftovers and orphaned AI workspaces before moving them to Trash; optional cleanup runs every 7, 15 or 30 days. Scheduled cleanup is off by default; choose trusted items only or all actionable items, including those needing review. Run cleanup in the background with island progress and results. Find duplicate application installations and leftovers from application updates. Monitor icons support Separate, Merged and Combined Status Icon layouts. History charts load the selected date range; exports retain the complete archive. Configure automatic power switching in Settings → System Status and Cleanup → Power Mode.",
        points: ['Chip-level monitoring', 'History charts and .xlsx export', 'Review before moving to Trash'],
      },
    },
  },
  extensions: {
    eyebrow: 'INSIDE AND OUTSIDE THE ISLAND',
    title: 'Away from the island, <span>still a desktop tool.</span>',
    lede: 'Screenshots, image and audio tools, voice, media, browser downloads and AI management each appear where they are easiest to reach.',
    ariaLabel: 'Standalone desktop capabilities',
    summaryMono: 'BEYOND THE ISLAND',
    summaryLede: 'Frequently used capabilities, each where it feels natural.',
    summaryNote:
      'Window previews, capture and Quick Actions each stay within reach; recommended apps help you discover more desktop tools.',
    features: {
      floatingIsland: {
        title: 'A floating island that follows your layout',
        description: 'Use the camera position or choose a custom position along a screen edge. Your custom placement is remembered when switching modes. Compact horizontal and vertical layouts adapt their length to status icons, AI tasks, downloads and media, with an option to show more information. Reorder island modules or restore the default order in Settings → Dynamic Island Layout. Set the priority of compact status information on the same page. When multiple displays are connected, Settings → General → Display Modes lets you choose Dynamic Island Mode (camera or custom position), Notch Mode, or Hide on This Display for each screen. With one screen, this setting is hidden and the global appearance applies; reconnecting restores each display’s saved configuration. Expanding the island, opening Quick Actions, recording, or showing a temporary message affects only that display. Choose where activity notifications appear independently of the island layout. Choose Black, Frosted Glass or Liquid Glass independently for each visible display’s collapsed island. Displays without a material selection use the global material. With the island expanded, press Command+Left or Command+Right to cycle through visible modules. “Collapsed Floating Islands” is off by default. At the notch or camera position, temporary tips, quotas and download progress appear in side capsules. Each side holds at most one capsule; microphone mute is a temporary tip that follows transient-reminder priority and automatically withdraws after the existing feedback duration. A muted device has no permanent icon. All capsules match the height of the mute capsule. Long-running AI tasks and media stay in the main island. Both quota styles center the provider’s own icon inside the ring. Compact shows the ring and icon; Detailed adds values. The detailed capsule adjusts its width to fit its contents. The pet moves outward on its occupied side. In the iPhone-style animation, a capsule pulls away from the main island, stretching a bridge that is thicker at the main island and tapers toward the capsule, mirrored on the left and right, before pinching off. It rests fully detached and reverses the motion to rejoin the main island when it disappears. Capsules remain visible in screenshots. All floating islands and temporary bridges inherit the selected collapsed material—Black, Frosted Glass or Liquid Glass—including each display’s material choice. In Settings → General → Dynamic Island Style, zisla Style offers Skeuomorphic or Flat (default); Skeuomorphic provides a mechanical timer with a graduated metal drum and fixed pointer, set by dragging or scrolling, while keeping clean island button shapes with subtle glass shading, hover and active luminous accents, and a recessed pressed state; highlights remain subdued. The drum cannot change the duration while the timer is running or paused. Clean Screen spreads black from the click to full screen (instant with Reduce Motion); Skeuomorphic Keep Display Awake keeps the sun icon and label on the left and a diffused golden light flow on the right, flowing gently only while enabled and staying still with Reduce Motion. The expanded island and shared glass surfaces (such as Command Palette and Quick Actions) follow Settings → General → Appearance in both Liquid Glass and Frosted Glass modes: Light mode transitions to a lighter off-white translucent bottom, while Dark mode transitions to a smoked gray bottom (with matching opaque gradients when Reduce Transparency is enabled). The expanded island and shared glass surfaces (such as Command Palette and Quick Actions) follow Settings → General → Appearance in both Liquid Glass and Frosted Glass modes: Light mode transitions to a lighter off-white translucent bottom, while Dark mode transitions to a smoked gray bottom (with matching opaque gradients when Reduce Transparency is enabled). In Settings → General → Dynamic Island Style, “Seasonal, Festival & City Scenery” (off by default) adds compact, subtle corner accents on the expanded island that automatically follow the current season, global and local festivals, and app language (with live weather accents on the Settings search field and header when weather is enabled), staying still with Reduce Motion. “Mirror System Notifications” (off by default, under Settings → Features → Info and Notifications) mirrors macOS notification banners from other apps into the Dynamic Island using event-driven Accessibility access without polling. Click the notice to open its source app, or press × to dismiss it; Zisla’s own alerts are excluded.',
        detail: 'Custom placement · Persistent status icons · Adaptive information · New headphone connections replace old alerts',
      },
      dailyBriefing: {
        title: 'Your day, in a daily briefing',
        description: "Choose from eight templates, select usage, typing, system and zisla activity metrics, and preview the layout. Export a PNG manually or at a chosen daily time. System Screen Time history is used when enabled and available. Choose a separate export folder in Settings → Save Location. Optionally include real account allowances and their sampling times. Automatic export is scheduled for the chosen time and reuses existing system samples.",
        detail: '8 templates · Select content · Preview and scheduled PNG export',
      },
      userCare: {
        title: 'Care reminders while you work',
        description: 'Set a reminder interval for breaks, water, movement and eye rest. Messages vary by topic and time of day. Timing resets after natural breaks, locking or sleep. Focus completion and note actions can also show brief feedback in the island. Turn care reminders on or off in Settings.',
        detail: 'Adjustable interval · Time-aware messages · Random emoji and kaomoji',
      },
      contextNotes: {
        title: 'Notes tied to where you are',
        description: 'Save an editable note for a webpage, app window or desktop, and see it when you return. Attach an app-window screenshot, manage notes on the shelf and set recurring reminders from one hour to three days, or turn reminders off.',
        detail: 'Location notes · Window screenshots · Recurring reminders',
      },
      recording: {
        title: 'Record and edit in the recording studio',
        description: "Record a display, window or region, edit tracks, captions and portrait/voice effects, then preview and export. Supports HDR on compatible devices and media imports from the shelf. You can include the Dynamic Island when recording a display or a region. This option is off by default and does not affect single-window recordings. Open an always-on-top teleprompter from the capture bar. It stays out of recordings by default.",
        detail: 'Portrait and voice effects · Coloured cursor trails · Multitrack playback and export',
      },
      permissions: {
        title: 'System permissions in one place',
        description: "Review permission status in Settings → Permissions, start supported requests or open the relevant System Settings page. Permission status refreshes after access is granted. An application drag helper assists permissions that require adding the app. The ring in Settings → Permissions shows granted permissions out of the total.",
        detail: "Permission status · Requests and settings links",
      },
      imageTools: {
        title: 'Image tools',
        description: 'Nine local tools in Settings: compress; convert PNG, JPEG, WebP, AVIF and JPEG XL; resize and crop; compare the smallest format; rotate and mirror; add watermarks; mosaic and blur; recognise text and tables; and remove backgrounds. Export batches or ZIP files, with a separate image-tools folder in Settings → Save Location. Text and image watermarks support single placement or full-page tiling, with colour (text only), position (single placement), size, opacity, rotation and spacing (tiling) controls.',
        detail: '9 local tools · Five formats · Batch and ZIP export · Operation-specific animations',
      },
      audioTools: {
        title: 'Audio tools',
        description: 'Twenty-seven local operations in Settings, including conversion, compression, trimming, splitting, joining and mixing, extracting audio from video, LUFS normalisation, fades, speed and pitch, noise and silence removal, EQ, dynamics, channels and tags. Requires FFmpeg and ffprobe; choose a file or folder for export.',
        detail: '27 local operations · Editing and mixing · FFmpeg and ffprobe · Operation-specific animations',
      },
      pdf: {
        title: 'PDF tools',
        description: "Available in Settings. 13 operations that all run on your Mac: merge, split, rotate, crop, convert images and Office files, render to images, extract text, add text or image watermarks, add page numbers, encrypt, remove a password and edit metadata. Use one Add watermark page for text or images, with single placement or full-page tiling and colour (text only), position (single placement), size, opacity, rotation and spacing (tiling) controls. The document text remains selectable. Watermark export preserves links within the PDF, including their target page, position and zoom.",
        detail: '13 on-device tools · Merge in your own order · Nothing leaves your Mac · Operation-specific animations',
      },

      windowPreviews: {
        title: 'Preview a window. Click to switch.',
        description:
          'Preview windows from the Dock or while switching with Command-Tab, then click a card to activate its window. Windows stay ordered from oldest on the left to newest on the right, and hovering a Dock preview card temporarily peeks that window on screen before you click. New configurations enable this feature; manage it and its permissions in Settings. Closed and duplicate windows are filtered out, and Dock previews stay hidden while context menus are open.',
        detail: 'Dock and Command-Tab · Click to switch windows · Configurable in Settings',
      },
      capture: {
        title: 'Screenshots, scrolling captures and pinning',
        description: 'Smart region selection lets Rectangle and Highlighter follow text and links across line breaks. Adjust the corner radius in Rectangle. ' +
          'Capture, pin or stitch scrolling screenshots with configurable shortcuts. Highlight areas, extract image regions, round corners and preserve annotations on export. Recognise text and copy it, translate recognised text and copy the result, or export recognised tables as .xlsx. Stash screenshots on the shelf. Shortcut settings check conflicts with voice input and Quick Actions. The save dialog opens in the screenshot folder set in Settings → Save Location. Pinned screenshots stay in place when capturing again. Use slow automatic scrolling for long captures, and capture HDR screenshots on supported devices. Window snapping includes the settings window. Pinned images scale with their frame when zooming with the toolbar or trackpad, or dragging a corner. “Keep stashed screenshots editable” is on by default. Choose “Continue editing” on the screenshot’s shelf card. “Apply edits” updates the same item and keeps the editor open. After pinning an image, start another screenshot and hover over the pin to snap the selection to its window. Smart Redaction finds selected sensitive text on this Mac and covers it with blur or mosaic. Adjust the strength; blur starts at medium. Review marks before sharing. Mosaic replaces covered areas with opaque synthetic blocks instead of sampling original pixels.',
        detail: 'Highlight and extract · OCR, translation and copy · Rounded corners and .xlsx',
      },
      voice: {
        title: 'Voice input and cleanup',
        description:
'Toggle with a key or hold to talk using system speech recognition, with domain vocabularies and custom hot words. Optionally use Ollama, LM Studio or a remote model to correct the transcript while preserving your meaning, and format explicitly listed items. Settings → System Monitor and Cleanup can delete saved audio older than 7, 15 or 30 days while preserving transcripts; automatic cleanup is off by default. Optional official LipSense plugin (dev.zisla.lip-reading, off by default) supports separate local downloads for English and Mandarin lip reading and unloads the active model when idle. Configure the shortcut and recording mode in Settings → Voice Input. Enable LipSense once in Settings → Plugins. The Voice Input page shows combination status and model controls. System speech recognition supports Chinese and English. LipSense offers lip-reading models for both English and Mandarin. The Mandarin model is about 1.1 GB and is licensed for non-commercial research only. For the lip-reading model and vocabulary, zisla tries ModelScope first if the Mac region is set to mainland China and Hugging Face elsewhere. If the first source fails, zisla tries the other. Download the model in Settings → Voice Input. The download continues when you close Settings. Follow its progress on a separate card on the Dynamic Island Home page. In Settings → Voice Input, choose a recognition language or follow the system. Download each lip-reading model separately. When the matching model is installed and camera access is granted, LipSense combines audio and lip reading in global voice input, Glider, and Luma / Orbit. When LipSense is enabled, Settings → Voice Input also adds a default recognition mode plus optional shortcuts for combined, voice-only, and lip-reading-only input. The Mandarin weights are for non-commercial research only.',
        detail: 'Two recording modes · Vocabularies and hot words · Optional model cleanup',
      },
      media: {
        title: 'Media and system ambient sounds',
        description:
          'Control what is playing from the top of the island, or pick a macOS system ambient sound. It can stop by itself when the screen locks, the screen saver starts or the display sleeps. Choose a waveform or artwork glow; playback progress also appears in compact and floating layouts. When a track has several artists, you can see the full credits and follow the lyrics in time with the music. Collapsed detailed mode falls back to compact mode when synced lyrics are unavailable (including video). When global MediaRemote metadata is unavailable or points to another app, zisla queries the active audio app by bundle identifier to show its playing content title before falling back to the app name.',
        detail: 'Playback control · Synced lyrics · Ambient sound stops automatically',
      },
      browserDownloads: {
        title: 'Browser download progress',
        description:
          'Detects downloads in Safari, Chrome, Edge, Firefox, Brave, Vivaldi, Opera and Arc, and shows their source and live progress at the top of the screen. Progress shows the actual target filename when the browser makes it available. A .crdownload file in the system temporary folder alone does not trigger a download card. Command-line .part files do not create browser download cards. Missing temporary files dismiss their cards after about 0.5 seconds, and a later confirmed successful transfer still offers Open Folder.',
        detail: '8 browsers · Source detection · Completion notice',
      },
      copyAssistant: {
        title: 'Quick Actions and smart next steps',
        description:
          "Once enabled, copied text, links, files or images are previewed in a separate bar at the top of the screen. It recognises links, locally installed app names and emoji names, and can convert copied currency amounts at current exchange rates; every next step is carried out only after you confirm. Open the containing folder through Quick Actions after a browser download or AirDrop transfer. Supports default and chosen Chrome download folders, with a separate switch from download progress. IP addresses have separate lookup and open-link actions. Currency conversion recognises local minor units, and the emoji catalogue includes Emoji 18.0. Saved text and images use the separate Quick Actions folder in Settings → Save Location. When an app will not open, Quick Actions can check its integrity, signature and macOS security policy, then remove quarantine flags and open it after the checks pass. Reorder actions for each recognised type in Settings → Quick Actions. Currency amounts support regional symbols and prefixed currency codes. Command detection supports here-documents. Choose Yuanbao Search or another search engine in Settings → Quick Actions → Search Engine. It can also match copied keywords against Quick Notes and clipboard history (excluding exact self-matches) using your Match Priority (Quick Notes First or Clipboard First) in Settings → Quick Actions, and copy the matched entry to the clipboard for you to paste. “Notify When macOS Cannot Open an App” is on by default and requires Accessibility permission. Explicit actions run copied shell commands in Terminal or iTerm, or silently in the background.",
        detail: 'On-device recognition · Quick Notes & clipboard match · Command+N by default',
      },
      aiManagement: {
        title: 'AI CLI and Skills management',
        description:
          "Detect, install, update and remove popular AI CLIs from Settings, and review and manage local Skills, so you switch between terminals and tools less often. Choose auto-updates for installed CLIs with supported version checks and sync Skills by symlink or file copy.",
        detail: 'Detect and install · Update and remove · Local Skills',
      },
      pet: {
        title: 'Island pet',
        description:
          'Pets stay visible in a 6-column grid, with imported pets first and vertical scrolling inside a 300-point-high area. Import pets from the top of this area and remove imported pets from their cards. Selected cards use the same neutral Liquid Glass surface as Appearance settings. The internal scrollbar stays visible, and the top and bottom edges use the settings page fade and scale effects. In Random Rotation, Rotation Interval sits directly below Pet Mode, followed by the side selector. In Random Rotation, Select All becomes Deselect All once every pet is selected. Clearing the pool hides the pet until you select one again. ' +
          'Choose from the expanded built-in animal and character catalogue, or import a supported image, animated image or video as a named pet. Preview pets and keep one, or let zisla draw from your selection at local midnight or at a custom interval. Place it on either side of the island and remove imported pets in Settings. Imports support animations up to 30 seconds and files up to 100 MB. When you expand the island on one display, pets on the other displays stay in place. Review a first-frame preview before importing a pet.',
        detail: 'Pet previews and random rotation · Image and video import · Remove custom pets',
      },
      lockScreen: {
        title: 'Lock screen information',
        description:
          "Optionally show the date, status and now playing on the macOS lock screen.",
        detail: "Opt in · Never takes focus",
      },
      agentChat: {
        title: "Luma · Agent Chat",
        description: "Official plugin, off by default. Enable it in Settings → Plugins, then open it from the Luma page on the Dynamic Island or Command Palette. Tools run automatically with an expandable timeline showing inputs and results; when a task needs desktop control, `operate_mac` automatically calls Glider if enabled and configured, following the chat’s permission mode, and tune thinking effort (or off), context window size and 3-tier permission modes (Ask Every Time / Auto-Approve / Full Access) per chat. Right-click a chat to rename it, group it by Finder folder path or archive it, and restore or delete it under “Archived chats”. Powered 100% by self-implemented Swift HTTP, supporting local models, 4 remote protocols (OpenAI compatible, OpenAI Responses, Anthropic-Compatible, Gemini-Compatible) with a Magpie-style provider editor (protocol detection, probe model, per-model testing, multi-model list, custom/fetched icon, show/hide API key, discovered context windows), and CC Switch (port 15721) or magpie (port 3425) local gateways (refresh or enter a model manually; Zisla does not copy gateway credentials). Automations (scheduled tasks) are accessible from the Luma sidebar, supporting one-time, interval (every N minutes), daily, and weekly schedules with per-task model, permission mode, enable/disable toggle, Run Now, and dedicated chat thread history (saved in `Luma/sessions.sqlite`). Select message text to comment or reply, fork from a turn, and paste or attach images and files. The new chat shortcut (default: ⌃⇧N) expands the Dynamic Island and opens the new chat in Luma. Choose the model below the input field. Use + on the left for attachments, App Snapshot, and Pick Snapshot (Glider-style snapping picker), and the microphone next to Send for dictation (⌘D). Default App Snapshot shortcuts: triple-press U for Luma and triple-press R for Orbit. Re-record them in Luma or Orbit settings (a single plain key triple-taps, a single modifier key double-taps, and a key combination fires on press; single-key shortcuts need Input Monitoring access, and pressed keys are still typed into the front app). Captures need Screen Recording access, and Accessibility text requires Accessibility access. The field grows from 1 to 5 lines, then scrolls internally. Features a nanobot-inspired live thinking and execution trajectory (streaming reasoning, vertical timeline rail, per-step durations, and expandable Markdown thought and formatted tool input/output cards persisted in SQLite).",
        detail: "Chats and archives are saved on this Mac.",
      },
      orbit: {
        title: "Orbit · Desktop assistants (temporary name)",
        description: "Official plugin, off by default. Enable it in Settings → Plugins, then open Orbit on the Dynamic Island to create Bots using official (offline official.json) or third-party (third-party.json) presets. Each Bot keeps one long-term conversation, editable persistent Long-term memory (also updatable via `update_memory`), and a built-in or custom image/GIF avatar (animates while working, with collapsible sidebar groups (no archive; includes a dedicated Orbit Settings page for the App Snapshot shortcut, plus Bot creation/management/delegation, shared skills, duplicate/hide, inline @ mentions, and ⌘K quick jump), respects Reduce Motion), plus voice chat, meeting note drafts, attachments, App Snapshot / Pick Snapshot (Glider-style snapping picker; default: triple-press U for Luma and R for Orbit; configurable in Luma or Orbit settings where a single plain key triple-taps and a single modifier key double-taps with Input Monitoring access while keys are still typed into the front app, and a combo fires on press; Screen Recording and Accessibility permissions apply), and scheduled tasks (once, interval, daily, or weekly) in the Bot editor's Schedule tab. Saved locally in SQLite at Orbit/bots.sqlite, separately from Luma. Each Bot supports thinking effort (or off), context window size, and 3-tier permission modes (Ask Every Time / Auto-Approve / Full Access), automatically invoking `operate_mac` via Glider when enabled and configured or built-in Computer Use when Glider is off. Memory now uses a 3-layer system (Bot Memory, Shared Memory, and Daily Log) with `manage_memory`, auto-memory, deduplication, 30-day log retention, recalled-memory citations with one-click Forget, and Private Mode.",
        detail: "Manage Bots, long-term memory, custom GIF avatars, voice and scheduled tasks in the Dynamic Island.",
      },
      localPlugins: {
        title: "Plugin directory",
        description: "In Settings → Plugins, filter by official or third-party plugins and search by name, ID, or URL. Import a folder or ZIP to preview the message in its manifest. Enable the official Glider plugin (temporary name, off by default) to guide or control your Mac with voice or text using a vision-capable model. The model receives images of the target window only. Sensitive actions pause for confirmation. The default shortcuts are ⌃⇧A for voice, ⌃⇧B for text, and ⌃⇧C to select a target. The input field appears centered below the Dynamic Island. The input field predicts your next action from local context and history; press Tab to fill it in. On a Mac with Apple silicon running macOS 27 or later, download Qwen3-VL 2B in Settings → Glider. Each download has its own progress card on the Dynamic Island Home page. Glider opens the app you name and checks the target window’s image and accessible controls before each step. Check Glider’s status in AI Info → Run task. Esc closes Glider and stops the task only while the Glider panel has keyboard focus. Enabled plugins with settings appear under a Plugins group below Others. Under “Action approval”, choose “Smart approval” (the default) or “Act directly”. “Show Action Cursor” (`showCursor`) is on by default. It marks the target. The overlay stays out of screenshots and disappears on stop, Esc, or Secure Input. Esc stops the task only while the Glider panel has keyboard focus. In apps that support background actions, Glider sends input only to the verified target without moving your mouse pointer. It stops if it cannot verify the target. In Glider settings, click “Import Skill” and choose a file (`.md`/`.markdown`/`.txt`) or folder. Enable, disable, or delete each skill separately. To limit a skill to specific apps, list app names or bundle IDs under `apps` in the optional YAML header. A blank list applies to all apps. Skills provide tips only. Safety, privacy, and review rules still apply. Voice turns wait for a brief pause to finish transcription before sending, and keep listening for the next voice command after a turn finishes until you stop or close Glider. Select a target and enter “click here 10 times” or “keep clicking here”. While Glider clicks, enter a new instruction or use “pause”, “resume” or “stop”. If you start by voice, Glider keeps listening during clicks. Click the microphone to stop listening. Third-party plugins linking to GitHub, Gitee, GitLab, Codeberg, Bitbucket, or GitCode repositories show a Star guide button next to their actions that opens the plugin's repository link. In Glider settings, add .app bundles under “Blocked apps” to prevent Glider from capturing, launching, or controlling them (matched case-insensitively by bundle ID).",
        detail: "Source code · Licenses · Local import",
      },
      recommendedTools: {
        title: 'Recommended apps',
        description:
          'Discover OpenScreen for screen recording and video editing, DockDoor for window previews and app switching, Zshell for a native macOS terminal workspace, CC Switch for AI coding-tool configuration and proxy switching, and Magpie for AI account aggregation and local routing. These third-party apps are installed separately.',
        detail: 'Discover desktop tools · Third-party apps · Separate installation',
      },
      commandPalette: {
        title: 'Command Palette',
        description:
          "Search island modules, feature switches, settings and tools from the keyboard, then jump straight to a destination or toggle a switch. Supports searching in any supported language or Chinese pinyin and initials. Optionally list and run Apple Shortcuts on your Mac, or send a prompt to an imported AI CLI login profile and read the reply in place. Command Palette is on by default. Manage its switch in Settings → Features → Window. Configure its shortcut and Apple Shortcuts on the last page in Settings → Info → Other. Saved choices and shortcuts are kept. Open it with ⇧⌘S or your own global shortcut. The palette follows the island’s frosted or Liquid Glass setting, with a black top and a translucent bottom.",
        detail: 'Multilingual and pinyin search · Apple Shortcuts and AI CLI · ⇧⌘S by default',
      },
    },
  },
  ai: {
    eyebrow: "AI WORKFLOW",
    title: "Follow AI tasks, <span>usage and allowances.</span>",
    lede: "Follow tasks by application, view model usage by date and check remaining account allowances.",
    summaryMono: "TASKS / USAGE / ALLOWANCES",
    summaryLede: "AI tasks, usage and allowances in one place.",
    toolsHeading: '{tools} AI tools and harnesses',
    toolsLede:
      "Detects tasks from supported CLIs, desktop apps and IDEs.",
    toolsAriaLabel: 'Supported AI tools and harnesses',
    boundariesHeading: "Privacy",
    privacyPoints: [
      "Task status and usage stay on your Mac",
      "Prompts and replies are not read",
      "Conversations are not uploaded",
    ],
    bridgeHeading: 'Bring in your own tasks',
    bridgeLede: "Use zislactl to show your scripts and build tasks in the status bar.",
    zislactlTaskTitle: 'Build and release',
    copyZislactlAriaLabel: 'Copy the zislactl command',
  },
  flow: {
    eyebrow: 'INTERACTION RHYTHM',
    title: 'Move up, <span>take a look, then let it go.</span>',
    lede: 'It never takes focus, and it collapses once you have looked.',
    ariaLabel: 'Top-of-screen interaction rhythm',
    summaryMono: 'STATUS BAR / 3 STEPS',
    summaryLede: 'Expands when you need it, retracts when you are done reading.',
    summaryNote:
      'Triggered by pointer position. With nothing to show it takes up no visual space, and it never steals focus from the app you are using.',
    steps: {
      trigger: {
        phase: 'Trigger',
        title: 'Move to the top centre of the screen',
        desc: "Works on notched and external displays.",
      },
      review: {
        phase: 'Review',
        title: 'Glance at the current status',
        desc: 'Media, files, AI, agenda and system tools all live in the same place.',
      },
      dismiss: {
        phase: 'Dismiss',
        title: 'Get back to what you were doing',
        desc: 'Move the pointer away and it collapses; expanding never activates the app or takes focus.',
      },
    },
  },
  help: {
    "title": "Start using zisla",
    "lede": "Choose a task. Follow its entry point, steps, permissions and save location. These features reflect the current source, including work not yet released. Check your installed version’s release notes for availability.",
    "labels": {
      "entry": "Entry point",
      "shortcuts": "Shortcuts",
      "permissions": "Permissions",
      "output": "Result and storage"
    },
    "guides": {
      "command-palette": {
        "title": "Command Palette",
        "summary": "Search island modules, feature switches, settings and tools from the keyboard.",
        "entry": "Command Palette is on by default. Manage its switch in Settings → Features → Window. Configure its shortcut and Apple Shortcuts on the last page in Settings → Info → Other. Saved choices and shortcuts are kept.",
        "steps": [
          "Open the palette and type a name or part of a name. Choose the result to open its destination or toggle the switch. Search in any supported language or use Chinese pinyin, such as baochiliangping, bao chi liang ping, or the initials bclp. Click × to clear the search and show the full list. The × button stays visible when search is empty. Clearing keeps focus in the search field.",
          "The palette follows the island’s frosted or Liquid Glass setting, with a black top and a translucent bottom. To include the open palette in a screenshot, press the Zisla screenshot shortcut and drag around the palette.",
          "In Settings → Info → Other, turn on Apple Shortcuts to list the shortcuts already on this Mac. Select a shortcut to run it.",
          "Choose an imported AI CLI login profile, enter a prompt, and select Run. The selected CLI must be installed and AI Progress and Usage must be on."
        ],
        "shortcuts": "Use ⇧⌘S by default, or record a different global shortcut such as ⌘K. Press this shortcut again or press Esc to close the command palette. Use ↑ and ↓ to move and Return to select.",
        "permissions": "Apple Shortcuts and the configured AI CLI apply their own permissions and sign-in requirements.",
        "output": "The selected shortcut runs in macOS. CLI replies appear in the palette."
      },
      "clipboard": {
        "title": "Reuse something you copied",
        "summary": "Find a saved item or choose the next action after copying.",
        "entry": "Island → Clipboard; Settings → Quick Actions.",
        "steps": [
          "Enable clipboard history or Quick Actions in Settings, then copy a sample link or text.",
          "Open Clipboard, filter or search, then double-click the content of an item to copy it. The scrollbar overlays the history without reserving a blank column when more items load. Changing pages returns the list to the top. Deleting one entry fades it out; Reduce Motion removes it immediately.",
          "Copy a sample image with visible text, wait for background on-device recognition, then search a word from it to find the original image.",
          "Right-click the image to recognize or copy its text; cancel while recognition is running if needed. Background recognition does not copy text automatically.",
          "Paste into the destination app; for a new copy, choose an action in the Quick Actions popup.",
          "Choose a search engine in Settings → Quick Actions → Search Engine. The default search engine is Yuanbao Search when the macOS region is mainland China and Google elsewhere. Upgrades keep the saved search engine.",
          "In Settings → Quick Actions, enable Quick Notes and Clipboard Match and set Match Priority (Quick Notes First or Clipboard First). Copying a keyword surfaces the first matching entry (excluding exact self-matches); confirming copies the matched content to the clipboard so you can paste it manually.",
          "After copying a shell command, choose “Run in Foreground” for Terminal or iTerm, or “Run in Background” for silent execution. Copying alone does not execute it. Foreground execution may request Automation access."
        ],
        "shortcuts": "Command+1…9, then Command+0 follow popup action order. New configurations also use Command+N for the first action; Command+Delete closes it. Saved custom or cleared triggers are retained.",
        "permissions": "History and recognition run locally. Modifier-only/mouse triggers need Input Monitoring; the optional copy gesture needs Accessibility. Translation uses the selected service.",
        "output": "History stays in local application data. Save Text/Image uses Settings → Save Location → Quick Actions; new defaults use ~/Downloads/quick."
      },
      "clipboard-paste-queue": {
        "title": "Sequential Paste",
        "summary": "Collect text, images, and files with duplicates, then paste them one at a time in copy order. Sequential Paste is off by default. When collection stops and after each paste, the Dynamic Island previews the next item and shows the remaining count.",
        "entry": "Enable Sequential Paste in Settings → Features → Media and files. Customize its shortcuts in Settings → Info → Other.",
        "steps": [
          "Press the Start or Stop Collecting shortcut once, or choose Start Collecting from the zisla menu bar icon.",
          "Copy the items in order, then press the same shortcut again or finish collecting from the menu bar. The Dynamic Island confirms when collection starts, when each item joins the queue, and when collection stops.",
          "Focus a destination that supports Paste and choose Paste Next from the menu bar or press its shortcut once per item. Use the menu bar or your Clear Queue shortcut to clear remaining items."
        ],
        "shortcuts": "Start or Stop Collecting defaults to ⌃⇧⌘D, Paste Next to ⌃⇧⌘P, and Clear Queue to ⌃⇧⌘R. Each shortcut requires Control, Shift, Command, and an available letter key, and can be cleared anytime. Invalid, conflicting, or unavailable shortcuts are cleared automatically and reported in the Dynamic Island. Command+V remains the system paste shortcut.",
        "permissions": "Pasting requires macOS Accessibility access. Command+V pastes into the current input, including password fields and custom editors. Collection skips source apps excluded in Quick Actions and copies marked private or transient.",
        "output": "Quick Actions for copied content pause during collection and resume with the next copy after collection ends. The queue lives in memory. Turning off the feature clears it. If the target or clipboard changes before submission, or submission fails, the item stays queued for retry. A new copy takes precedence over restoring the clipboard. Copies overwritten between clipboard checks cannot be recovered."
      },
      "capture": {
        "title": "Capture and edit your screen",
        "summary": "Make a screenshot or a recording, then export the result.",
        "entry": "Menu bar → Screenshot/Recording; Settings → Screenshot/Recording → Recording studio.",
        "steps": [
          "Take a screenshot and select a region or window; edit, copy, save or stash it. Arrows default to Tapered. The style picker shows Tapered on the left and Line on the right. Text recognition results leave space below the icon and on both sides, and wrap long lines. The dialog has a maximum height; longer results scroll vertically inside it. Copy preserves the complete text. The result icon has rounded corners. Scroll edges in OCR results and settings blur progressively; scroll to either end to read the first or last line clearly. Dynamic Island mail lists, note lists and note editors use the same soft scroll edges. Blurred text also fades smoothly into the background, without a visible divider or hard clipping. The transition is wider in note editors and also covers the top of every Dynamic Island page and both settings panes. OCR result windows open in the center of the current screen’s usable area. Screenshot window snapping also includes the zisla Settings window.",
          "“Keep stashed screenshots editable” is on by default. Choose “Continue editing” on the screenshot’s shelf card. “Apply edits” updates the same item and keeps the editor open. When enabled, the original image and annotations stay on this Mac. Deleting the stashed screenshot also deletes them. Copy and export use the rendered PNG. Turning the setting off limits new stashes to PNG and keeps existing originals. Use “Eyedropper” to sample a color and copy its HEX code. The Dynamic Island shows “Copied to the clipboard” after copying an image or color.",
          "For recording, select display, window or region and enable only the audio/camera sources you need. Turn on “Record Zisla Dynamic Island” in Recording settings or the capture bar to include the island in display and region recordings.",
          "Open the teleprompter on the capture bar and type or paste your script. Drag the top handle to move it or the edges to resize it. Hover to adjust speed, font size, line spacing and text or background opacity, center the text or mirror it horizontally. To include the panel in this display or region recording, select “Record Teleprompter” before you start. It is off by default.",
          "Stop recording, edit and preview in the studio, then export the chosen format.",
          "After pinning an image, start another screenshot and hover over the pin to snap the selection to its window.",
          "In the screenshot or image editor, select Rectangle or Highlighter. Press Control+C to toggle Smart region selection. Hover to preview text, links or rectangular areas detected on this Mac. Click a candidate. Drag from one line of text to another to follow the line breaks. Drag on the image to draw a simple rectangle when no text range is selected. The Corner radius control sits in the same row as color and line width in the Rectangle options. The default is square corners. The shape stays intact in PNG exports and editable stashes. After smart-selecting text, drag the two endpoint handles to adjust the range; they snap to text boundaries. Rectangles and ellipses start with a red border and transparent fill. Select the border or fill, then use a preset, the palette or the eyedropper. You can also drag the radius handle directly on a selected rectangle. Ellipses can be rotated with the rotation handle. Selecting an arrow loads its current line width; changing the slider updates the arrow immediately.",
          "Open Blur in the screenshot editor toolbar, then choose Smart Redaction. The scan starts immediately. If the scan finds no matches, Smart Redaction stays selected and the screenshot stays unchanged. Filter matches under Categories on the right. Move or delete each mark separately. Select email, phone number, IP address, web address, payment card or access key. Choose Blur or Mosaic and adjust the strength. The fast text scan runs on this Mac and only when you start it. Text recognition can miss content, so review every mark before sharing. Copy and export use the rendered image. When editable stashing is enabled, the original image and annotations stay on this Mac. Mosaic replaces covered areas with opaque synthetic blocks instead of sampling original pixels."
        ],
        "shortcuts": "Control+1 screenshot; Control+2 scrolling screenshot. Control+Shift+1/2/3 record display/window/region; Control+Shift+6 opens the studio. Settings can change them. When selecting a screenshot, point to a color and press C to copy its HEX value; the color badge shows the shortcut. After copying, “Copied” temporarily replaces the hint, which then returns. In the studio timeline, Delete/Forward Delete/Command+Delete removes selected clips; Command+A selects all, Command+C copies, Command+X cuts, Command+V pastes, Command+Z undoes, and Command+Shift+Z redoes. Command+S saves the project. Editing shortcuts act on text while a text field has focus. Command-click toggles a clip’s selection.",
        "permissions": "Screen Recording is needed. Enable microphone/camera access for those sources; the studio camera preview also uses camera access.",
        "output": "New defaults: screenshots ~/Downloads/picture, recordings/projects ~/Downloads/video. Change each in Save Location. Stashed screenshots stay on the shelf; some exports need FFmpeg. MP4 export completes when audio ends before the video, preserving the full edited duration and silent gaps."
      },
      "shelf": {
        "title": "Carry files through the shelf",
        "summary": "Keep files ready for another app without copying the originals.",
        "entry": "Island → Handoff; drag to the top trigger area.",
        "steps": [
          "Drag a sample file into the top target, or shake while dragging if the gesture is enabled.",
          "Open Handoff and choose a category or select the required items.",
          "Drag to the destination, reveal in Finder or choose Share; for stashed screenshots, copy or save the PNG.",
          "Select files or folders and choose Compress to ZIP in the context menu; the archive returns to the shelf.",
          "Select shelf images and choose Resize Images or Convert Image Format; run Image Tools and successful outputs return to the shelf.",
          "Select images, video or audio and choose Import into Recording Media Library; the current project and timeline stay in place.",
          "LAN Transfer is on by default. You can turn it off in Settings → Info → Other → Shelf. On the Shelf, right-click a file, folder, or stashed screenshot, or use Actions after selecting several. Choose LAN Transfer, enter how long the link should last, from 1 to 60 minutes (10 by default), and click Start Sharing. The sharing window opens centered on the display under the pointer and stays centered as its content resizes.",
          "Click Copy Link to share the URL. On an iPhone, Android device, or Windows PC on the same trusted local network, scan the QR code or open the copied link in a browser, then click Download. A folder or multiple items download as a ZIP.",
          "You can reuse the link until it expires. Disconnecting either device from the local network makes the link unreachable. If both devices reconnect before expiry and the Mac keeps the same address, the link can work again. Use the title-bar close button, press Esc, or turn off LAN Transfer to revoke the link. Files travel over unencrypted HTTP.",
          "Click “Clear Shelf” on the shelf toolbar and confirm to remove all entries. Your original files stay in Finder.",
          "Drop Presets are on by default. Configure them in Settings → Info → Other → Shelf. Name a preset and choose Copy to Folder, Move to Folder, Move to Trash, ZIP, image conversion, image resizing, audio conversion, or LAN Transfer. Choose a destination folder for file output. Drop files onto the preset in the shelf or shake window, or select shelf files and click the preset. Move and Trash accept original files only. Trash asks for confirmation, and successful moves or trash operations remove the shelf references. Resizing reduces images proportionally to the chosen longest edge, keeps smaller images at their original size, and saves PNG. Audio conversion uses the selected format, with M4A as the default. LAN Transfer opens its sharing window. Click Start Sharing there to create the link. Existing destination files are preserved by numbering new filenames. Image conversion and resizing require libvips from Dependency Components. Audio conversion requires FFmpeg and ffprobe."
        ],
        "shortcuts": "Drag with the pointer. Configure Shake to Drop in Settings; no fixed keyboard shortcut is required.",
        "permissions": "The file picker and security-scoped bookmarks grant access to selected files. Screen capture needs Screen Recording permission.",
        "output": "Shelf references and stashed screenshots persist locally. Preset outputs use the chosen destination. Move changes the original file location, and Trash moves originals to Trash. Context-menu ZIP archives and successful Image Tools outputs return to the shelf. Imported media is added to the recording project library."
      },
      "weather": {
        "title": "View the most complete available weather",
        "summary": "Check your current or saved locations and fill gaps from additional weather sources.",
        "entry": "Island → Agenda; Settings → Weather.",
        "steps": [
          "Enable Weather in Settings → Features; search for and save additional places in weather settings.",
          "Open Agenda or refresh weather. If information is missing, additional sources fill gaps using the most complete result.",
          "If supplementary sources are unavailable, keep the available information and omit missing metrics.",
          "Use the links below the weather list to check contributing sources; official alerts are fetched independently."
        ],
        "shortcuts": "Use the refresh button in Agenda; there is no fixed global shortcut.",
        "permissions": "The current location needs Location access; manually added places do not. Weather and official alerts use the network.",
        "output": "Weather is held in memory and saved places stay locally. Available partial data is shown when gaps cannot be filled; forecasts older than one hour are hidden."
      },
      "meeting": {
        "title": "Join a meeting and keep its notes",
        "summary": "Connect a calendar meeting to a note you can find again.",
        "entry": "Island → Agenda; enable calendar and context notes in Settings.",
        "steps": [
          "Add or open a calendar event with a supported meeting link and a valid start/end time.",
          "Use its Join action; the countdown appears from 10 minutes before the start.",
          "Open its note action to create, save or link a context note. Reopen the note from the event or shelf."
        ],
        "shortcuts": "Join and note actions are buttons. For notes at other locations, hold the configured note key and shake; the default hold key is Command.",
        "permissions": "Calendar access is required. Location-bound window notes may need Accessibility; attached screenshots need Screen Recording.",
        "output": "Meeting context notes stay in local shelf data. Quick Notes is a separate entry backed by Apple Notes."
      },
      "ai": {
        "title": "Connect AI tools and check allowances",
        "summary": "Monitor tasks, recorded usage and available account quotas.",
        "entry": "Settings → AI; island → AI monitor.",
        "steps": [
          "Settings → AI → Activity and Usage Monitoring lists detected agents only and reads their existing local paths. Each provider switch stops or starts its activity and token-usage collection; account-allowance monitoring has separate controls. Turning off AI monitoring stops its background work.",
          "Quota switches stay selectable without credentials; the provider status explains whether login or billing is required. Install the app or CLI before enabling monitoring. Save website Cookies before enabling the corresponding quota switch. Antigravity Gemini and Claude/GPT monitoring and display remain separate. For Gemini App, save a Cookie from gemini.google.com/usage for any Google account you want to monitor; Gemini CLI is independent. Delta and Zed share a budget for hosted models. Under “Zed / Delta”, save the Cookie from dashboard.zed.dev for the account you use in Delta. Saving a new Cookie replaces the previous one and sets the monitored account for both Zed and Delta. With quota monitoring off, Settings shows the detected sign-in status. GPT and Codex use the proxy in Settings → Network when enabled. Cursor appears as Grok Build and keeps its existing settings. Install or update Antigravity CLI (agy) separately from Gemini CLI. Check agy quotas under Antigravity. Copilot CLI and Qoder can use local sign-ins. Click the key icon to grant access for the selected account or region. Antigravity.app takes priority over Gemini.app when both are running, falling back to Gemini.app or agy CLI only when Antigravity.app is unavailable. Signed-in Google AI Ultra third-party monthly allowances appear separately as OpenCode · Gemini, Pi · Gemini, Hermes Agent · Gemini, omp · Gemini, OpenClaw · Gemini, and fx · Gemini (key authorization is supported when fx uses Keychain); Amp · Gemini has no verified local quota endpoint. Live Antigravity conversations (conversation_summaries.db, bubbling active subagents to their root chat) and OpenCode v2 sessions (session_v2) are monitored directly from local read-only SQLite databases.",
          "Read the sampling/reset time and low-quota notice; view usage history or export it as .xlsx. Select Global and China independently on the same Qoder row. Each website credential keeps its title, input and actions on one line. As you scroll, expanded rows shrink slightly at the top and grow at the bottom. Reduce Motion turns off these scroll effects.",
          "AI monitoring shows running Rakazo Desktop bots. Zisla imports the native installation’s saved token usage under Pi even when the desktop app is closed. Grok Build imports completed turns from ~/.grok/sessions. Both retain original dates and models without counting repeated scans again.",
          "Status cards pushed via zislactl appear directly on the island’s Home tab, with an optional quick action. Use card-update to replace the card with the same ID, card-list to list active cards, and card-remove to remove a card. Each card stays visible until its optional expiry or removal.",
          "In Settings → AI → CLI and Skills, enable auto-updates for installed CLIs with supported version checks as needed. In Skills, select sync destinations and choose “Symlink” or “File copy”; use “Sync Skills Now” to refresh copies. CLI auto-updates and sync destinations are off in new configurations. The switches for sync destinations and discovered Skills are at the right edge of each row.",
          "Skills sync targets cover every managed Agent’s default user directory and remain off by default. GLM Coding shares Claude Code (~/.claude/skills). Grok uses ~/.grok/skills; OpenCode uses ~/.config/opencode/skills; Pi uses ~/.pi/agent/skills.",
          "“Low quota alerts” are temporary and close automatically. To keep quota visible, enable “Persistent quota information” in Settings → AI. This option is available for custom-position islands, and for Notch Mode or Camera Position with “Collapsed Floating Islands” enabled. Persistent quota remains enabled when AI tasks finish.",
          "Optional “Inline AI Approval and Quick Reply” (Settings → AI) is off by default. When enabled, waiting (`blocked`) AI task rows show Allow, Deny, and quick-reply controls that queue structured responses locally for `zislactl` hooks without reading prompts or answer bodies. Use response-poll with --consume to read queued decisions, response-wait --id <id> --timeout <1-3600> to block in a hook, and response-clear to discard old entries."
        ],
        "shortcuts": "Use the AI monitor or Settings; no fixed global shortcut is required. zislactl accepts the documented command-line options.",
        "permissions": "Local activity detection reads structured state. Allowance checks contact the provider; optional AI text/recording edits use the model or CLI you select.",
        "output": "Task/usage state uses ~/Library/Application Support/zisla/ai-state.sqlite. Quotas are provider samples, not token estimates; unavailable data stays unavailable."
      },
      "orbit": {
        "title": "Orbit · Desktop assistants (temporary name)",
        "summary": "Create Bots with long-term conversations, persistent memory, custom image/GIF avatars, voice, attachments, scheduled tasks and automatic desktop control.",
        "entry": "Enable Orbit in Settings → Plugins (off by default), then open the Orbit page in the Dynamic Island or switch via Command Palette.",
        "steps": [
          "Open the Bot editor. Bundled official.json supplies offline official presets; selecting a preset previews its source, avatar and instructions before you click Save.",
          "Add relative paths or direct HTTPS .md links in ~/Library/Application Support/zisla/Orbit/bots/third-party.json, then click Refresh in the editor to reload custom presets. Remote .md files load only on selection without following redirects.",
          "Customize the name, instructions, Long-term memory, and a built-in or custom image/GIF avatar. Avatars animate while working and respect Reduce Motion; Long-term memory is sent with every message and can be updated by the Bot via `update_memory`.",
          "Enter a “Scheduled task” prompt and time, and turn on “Every day” to repeat daily. Leave Zisla running after saving; archiving a chat pauses its schedule.",
          "Use + in the input bar to “Add attachment” (images, PDF or UTF-8 text), “App Snapshot” (front window image and Accessibility text), “Pick Snapshot” (Glider-style snapping picker), start “Voice chat” (sends after a pause) or draft “Meeting Notes” (transcript stays in the draft for review).",
          "Choose the model below the input field. Use + on the left for attachments, App Snapshot, and Pick Snapshot (Glider-style snapping picker), and the microphone next to Send for dictation (⌘D). Default App Snapshot shortcuts: triple-press U for Luma and triple-press R for Orbit. Re-record them in Luma or Orbit settings (a single plain key triple-taps, a single modifier key double-taps, and a key combination fires on press; single-key shortcuts need Input Monitoring access, and pressed keys are still typed into the front app). Captures need Screen Recording access, and Accessibility text requires Accessibility access. The field grows from 1 to 5 lines, then scrolls internally.",
          "When a task requires desktop control, the Bot automatically invokes `operate_mac` under its permission mode (Ask Every Time / Auto-Approve / Full Access): using Glider when Glider is enabled and configured, or built-in Computer Use with the Bot’s selected model when Glider is off.",
          "Models and chat controls: Luma and Orbit run entirely on self-implemented Swift HTTP, supporting local models and 4 remote protocols (OpenAI compatible, OpenAI Responses, Anthropic-Compatible, Gemini-Compatible). The Magpie-style provider editor offers protocol detection, probe model, per-model testing, multi-model list, custom/fetched icon, show/hide API key, and discovered context windows; each chat offers thinking effort (or off), context window size, and 3-tier permission modes. Under “Local gateway”, connect CC Switch (default port 15721) or magpie (default port 3425), then refresh the model list or enter a model name manually; Zisla does not copy gateway credentials."
        ],
        "shortcuts": "⌘D toggles Voice Input; ⌘N New bot; ⌘Return sends; Esc stops generation.",
        "permissions": "Voice requires microphone and speech recognition access. App Snapshot, Pick Snapshot, Glider, and built-in Computer Use (`operate_mac`) require Screen Recording and Accessibility; single-key App Snapshot shortcuts also require Input Monitoring. Messages, memory and attachments are sent to the selected model.",
        "output": "Bots, long-term conversations, avatars and memory are saved locally in SQLite at ~/Library/Application Support/zisla/Orbit/bots.sqlite, separately from Luma/sessions.sqlite (legacy Orbit/sessions.json migrates once and stays as a backup). Custom presets live in ~/Library/Application Support/zisla/Orbit/bots/third-party.json. Orbit has no archive; Settings → Orbit configures the App Snapshot shortcut, and deleting a group moves its Bots back to Ungrouped."
      },
      "media-tools": {
        "title": "Process images, audio and PDF",
        "summary": "Use the independent local tools for a sample file.",
        "entry": "Settings → Image Tools / Audio Tools / PDF Tools.",
        "steps": [
          "Images: add a sample, choose an operation and options, run it, then export the result or ZIP.",
          "Select shelf images and choose Resize Images or Convert Image Format; run Image Tools and successful outputs return to the shelf.",
          "Audio: install FFmpeg and ffprobe in Dependency Components, add sample audio, choose trimming or mixing, adjust options, and select an export file or folder. Scroll the operation list to see its labels and icons shrink near the top and grow near the bottom.",
          "PDF: add sample files in the required order, choose an operation, run it and save the result. Office conversion needs local LibreOffice or OpenOffice."
        ],
        "shortcuts": "Use the tool controls; no fixed global shortcut.",
        "permissions": "The file picker grants access to selected inputs and output folders. Processing is local; installing dependency components downloads them.",
        "output": "New defaults: images ~/Downloads/picture, PDF ~/Downloads/pdf; each is configurable in Save Location. Audio uses the export dialog."
      },
      "daily-briefing": {
        "title": "Create a daily briefing",
        "summary": "Preview selected metrics before exporting a PNG.",
        "entry": "Settings → Daily Briefing.",
        "steps": [
          "Choose a template and the metrics to include.",
          "Open the preview and inspect available data; choose the export folder in Save Location.",
          "Export today manually or enable daily export and set the time."
        ],
        "shortcuts": "Use Preview and Export buttons; no fixed global shortcut.",
        "permissions": "Local metrics need their related features enabled. Optional Screen Time history may need Full Disk Access; account quotas contact the provider when monitoring is enabled.",
        "output": "PNG uses the Daily Briefing folder; the new default is ~/Downloads/daily. Missing data is not measured zero."
      },
      "desktop": {
        "title": "Preview windows and record a location note",
        "summary": "Switch to a window, then leave a reminder for its context.",
        "entry": "Settings → Window Previews / Context Notes; Dock, Command+Tab and shelf.",
        "steps": [
          "Enable Window Previews, grant its permissions, then hover a Dock app or use Command+Tab and click a preview.",
          "At a sample webpage, window or desktop, hold the configured note key and shake the pointer; enter a note and save it.",
          "Revisit the location to see the note, or open it from the shelf; optionally set a recurring reminder or attach a window screenshot."
        ],
        "shortcuts": "Command+Tab switches apps; context notes default to holding Command while shaking. Configure the hold key in Settings.",
        "permissions": "Window previews need Accessibility and Screen Recording. Window context detection may need Accessibility; attached screenshots need Screen Recording.",
        "output": "Notes and attached screenshots stay in local shelf data under ~/Library/Application Support/zisla."
      },
      "timed-idle-sleep": {
        "title": "Timed Keep Awake",
        "summary": "Keep the display on and prevent sleep while idle or with the lid closed for a set time.",
        "entry": "Settings → Features → Tools and monitoring",
        "steps": [
          "Enable “Toolbox” to use “Timed Keep Awake”; it has no separate switch.",
          "Open Toolbox and click “Timed Keep Awake”. Set the duration and click “Start”. The default is 30 minutes.",
          "Check the time left in Toolbox. When you turn off “Keep Display Awake”, the timer still keeps the display on and prevents sleep while idle or with the lid closed. Click × to end it early, or wait for it to expire."
        ],
        "shortcuts": "Press Return in a duration field to start.",
        "permissions": "Grant administrator approval if asked. The built-in display may turn off when the lid is closed.",
        "output": "The timer restores any sleep setting it changed when it expires, is canceled, is switched off, or when you quit zisla if Keep Display Awake is off. Other power requests stay active while the app is running. Keep Display Awake can leave the system sleep setting disabled after exit."
      },
      "desktop-pins": {
        "title": "Desktop Pins",
        "summary": "Keep items from Shelf, Clipboard history, Quick Notes, and Calendar Events on the desktop.",
        "entry": "Settings → Features → Window → Desktop Pins",
        "steps": [
          "Right-click an item in Shelf, Clipboard history, Quick Notes, or Calendar Events and choose Pin to Desktop.",
          "Drag the card by its header. Drag the bottom-right handle or a card edge to resize the card. Images keep their original proportions. Drag a pinned file from its preview to Finder or another app. Select text in the card and press Command+C to copy it. Click a card to highlight it. Click an empty area of the desktop to highlight all cards. With transparency enabled, cards use Liquid Glass on macOS 26 or later and frosted glass on earlier versions when you return to an app window. Compact previews show the beginning and end of long text. Click the card and scroll inside it to read the full text. Choose Edit to edit the full content.",
          "Choose Always on top to keep a card in front of app windows. Choose Unpin from top to return it to the desktop. Choose Close to remove a card. Turn off Desktop Pins to hide all cards. Turning it on again restores them."
        ],
        "shortcuts": "When editing text on a card, press Command+S or Command+Return to save or Esc to cancel. Copy with Command+C and paste with Command+V. Undo with Command+Z and redo with Command+Shift+Z. Press Command+W to close the card.",
        "permissions": "Uses the existing Notes, Calendar, and Reminders permissions.",
        "output": "Saving changes to a clipboard card updates the card and adds a new history entry. Shelf text, Quick Notes, and calendar edits save to the original item. Images, videos, and other files are read-only."
      },
      "playback": {
        "title": "Choose playback and mix application volume",
        "summary": "Select audio output and adjust currently playing apps.",
        "entry": "Island media area → Output Device; Settings → Media source; island → Application Volume Mixer.",
        "steps": [
          "Play sample audio and choose the available output device in the media area.",
          "Choose automatic media source or a preferred player in Settings, set Skip Interval (5, 10, 15, 30, 60 s, or Off; defaults to 15 s), and test the playback and skip buttons.",
          "On macOS 14.4+, open the application mixer, grant System Audio Recording, then adjust or mute one playing app."
        ],
        "shortcuts": "Use playback controls and sliders; no fixed global shortcut.",
        "permissions": "The mixer needs macOS 14.4+ and System Audio Recording. Device choices depend on connected hardware; Bluetooth connections may need Bluetooth permission.",
        "output": "Output device is the system choice. Per-app volume is remembered locally. This workflow does not export files."
      },
      "system-av": {
        "title": "System audio and video controls",
        "summary": "Adjust system output volume and screen brightness side by side in the island mixer, or mute the default microphone. Camera and microphone use alerts appear in the collapsed island. When another app uses the microphone while it is muted, the island briefly shows the muted microphone status. Each app uses one row for its icon, name, volume slider and mute button. External displays put volume on the left and brightness on the right.",
        "entry": "Settings → System Audio and Video Settings",
        "steps": [
          "The switches default to on. Use Settings → Features → App Volume Mixer to turn the whole feature on or off. Use this page to manage each control, including App Volume.",
          "Enable DDC/CI in the external display’s menu. The mixer shows only the brightness and speaker volume controls that the display and its connection report.",
          "Under Display Style, choose Collapsed or Compact Expanded for the volume and brightness indicator. Keyboard backlight and Caps Lock feedback have separate switches. macOS handles keys when the island indicator is unavailable. Keyboard backlight changes show its brightness in the island. Requires a keyboard with a readable backlight level. Toggling Caps Lock shows its on or off state in the island. Volume and brightness feedback follows the “Temporary tip” priority. It temporarily replaces lower-priority collapsed content on the target display and restores it when the feedback ends. Both Notch Mode and Dynamic Island Mode are supported."
        ],
        "shortcuts": "Press Control–Option–Command–X to toggle microphone mute. Record a new shortcut in the same settings section. Saved shortcuts are preserved.",
        "permissions": "Replacing the system volume and brightness HUD requires Input Monitoring and Accessibility. Keyboard feedback requires Input Monitoring. App volume mixing uses System Audio Recording. View permission status and open System Settings from Settings → Permissions.",
        "output": "Device-use alerts read only activity state. A red slashed microphone shows confirmed mute on the default input. With the mixer open and microphone mute control enabled, existing microphone permission enables a horizontal volume meter that fills with speech loudness and keeps unreached ticks gray. Capture stops when the page closes, the control is disabled, the microphone is muted, the screen locks, or permission is revoked. No audio is saved. The meter fills the available row width with narrow ticks. Use the microphone icon to mute or unmute. The microphone-use alert shows a white icon on the left and only “In Use” on the right, without a close button. Brief activity-state interruptions do not repeat the alert. When the island is expanded, mute and unmute feedback appears inside it. The microphone indicator shows input status: off when muted and on when unmuted."
      }
    },
    "workflowsTitle": "Short workflow demonstrations",
    "workflows": {
      "copy-next": {
        "title": "Find, copy and use it again",
        "steps": [
          "Search clipboard history for the sample word “brew”.",
          "Copy the matched item.",
          "Paste into your destination app. The excerpt demonstrates finding and copying; Quick Actions offers a separate next step for new copies."
        ]
      },
      "drop-output": {
        "title": "Drop a file and prepare its output",
        "steps": [
          "Drag a sample image from Finder to the top shelf target.",
          "Open the shelf and select the image.",
          "Drag it to your destination or save a stashed screenshot as PNG. The excerpt demonstrates the drag and shelf entry."
        ]
      },
      "meeting-note": {
        "title": "Turn a meeting into a note",
        "steps": [
          "Open the meeting with its join link.",
          "Choose New Meeting Note or Link Existing Note.",
          "Save and reopen from the event or shelf. The excerpt shows creation and linking."
        ]
      }
    },
    "excerptLabel": "Play the excerpt",
    "guideLinkLabel": "Read the guide",
    "videoNotice": "These are excerpts from the existing feature tour, built with demonstration data. Its embedded captions are English; the steps here follow your language. The complete 2:40 tour and music credits remain below.",
    "preferencesTitle": "Useful preferences",
    "preferences": [
      "In Settings → Notifications and Wellbeing, turn on “Show Island When Idle” for an island using the selected collapsed material between activities in Notch Mode or at Camera Position. Turn it off to hide the idle island. Custom-position islands stay visible. In a mixed setup, the switch names the displays it affects.",
      "In Settings → Pet, preview built-in or imported pets. Fixed Pet keeps one pet. Random Rotation draws from all pets unless you narrow the Random Pool. By default it picks at local midnight. Set Rotation Interval to Custom for a timer from 1 second to 99:59:59, initially set to 1 hour. Review a first-frame preview before importing a pet. Pets stay visible in a 6-column grid, with imported pets first and vertical scrolling inside a 300-point-high area. Import pets from the top of this area and remove imported pets from their cards. Selected cards use the same neutral Liquid Glass surface as Appearance settings. The internal scrollbar stays visible, and the top and bottom edges use the settings page fade and scale effects. In Random Rotation, Rotation Interval sits directly below Pet Mode, followed by the side selector. In Random Rotation, Select All becomes Deselect All once every pet is selected. Clearing the pool hides the pet until you select one again.",
      "Enable Shake to Drop in Settings to reveal a shelf target while dragging files. Context-note shaking uses its own configured hold key.",
      "Choose an audio output device from the media area. In Settings, choose automatic media source or a preferred player; this does not route each app to a different device.",
      "Keyboard sounds and typing statistics have independent switches and use Input Monitoring. The application volume mixer needs macOS 14.4+ and System Audio Recording permission.",
      "Use Daily Briefing in Settings to preview one of 8 templates and export PNG manually or daily; its folder is independent in Save Location.",
      "In Settings → System Information, enable “Separate”, “Merged” (two rows), or both. “Combined Status Icon” groups battery, Wi-Fi and a live metric; click it to open system monitoring. Custom-position islands can show these icons instead of the menu bar.",
      "In Settings → Network, enable an http, https, socks5 or socks5h proxy for AI CLI commands and update checks, dependency components and recommended-tool management, and media downloads. Connection status tests the proxy host and port. GPT and Codex quota requests use this proxy when enabled.",
      "When Settings opens, a thin scrollbar appears if the sidebar content exceeds the visible area. It stays hidden when all sidebar content fits. Choose Quit at the bottom of the Settings sidebar. Pending typing statistics and Daily Briefing activity are saved before closing. If saving fails, the app stays open so you can retry.",
      "AI activity monitoring releases temporary memory after each detector pass, including failed passes. Disabled lid animations stop sensor polling; media detection and the application mixer share playback monitoring. Accessory batteries, the application catalog and calendars refresh every 180 seconds at staggered times. Care reminders follow your interval, 45 minutes by default, and respond to wake and lock events.",
      "Cleanup skips confirmed missing items and retries an interrupted Trash move once after safety checks. Access failures remain visible.",
      "Cleanup excludes deletion-protected items, communication files such as sockets, and inaccessible directories owned by another account. Full Disk Access does not remove these restrictions. Protected directories are not emptied recursively; actual access failures remain visible.",
      "If cleanup encounters an access error, it checks the current Full Disk Access status before showing the authorization helper. An existing grant does not trigger another request; file errors remain visible in cleanup results.",
      "Quit saves typing statistics and Daily Briefing activity before closing, without waiting for a blocked application-mixer hardware stop. Turning off mixing while zisla stays open still restores playback before returning.",
      "Double-click the content of a clipboard-history item to copy it; a checkmark briefly appears on that row. A Force Touch trackpad may also provide haptic feedback. Adding or removing a favourite shows a brief confirmation at the top, even when the last favourite disappears. Quick Notes uses the Settings sidebar’s moving glass selection. Flat action buttons show a pressed background and shrink; unmuted mixer percentages use higher-contrast text. Clipboard filters sit in its title bar. In Liquid Glass mode, dragging uses the same chromatic refraction as Settings. Pages appear as the island expands, while module changes keep their slide and fade. A soft wave of color shows the direction of power flow. With Reduce Motion on, the battery power flow stays still while readings update, and flat buttons retain their pressed background without scaling. If a place-name lookup fails after positioning, weather keeps the coordinates; cancelling still stops the request."
    ]
  },
  download: {
    eyebrow: 'READY WHEN YOU ARE',
    title: 'Download zisla',
    copy: 'For Apple silicon Macs. Versions, other architectures and checksums are on the release page. After installing, zisla can check for new versions on your chosen update channel: Sparkle verifies the signature first, then downloads, installs and restarts manually or automatically according to your settings, and updates keep the permissions you have already granted. Settings → Feedback & Updates brings feedback, GitHub and Gitee links, update policy, version information and update actions together. Read the release-notes timeline on this page, with 3 versions per page and text in the selected language from all 17 languages. A completed update gives a brief notification; open this page to read the notes, and no release-notes window opens automatically at startup. Cancel the download with ×. When the update is ready, choose “Restart to finish updating”. Choose “Check for Updates” in the compact control on this page, then “Download update” if a new version is found; checking, download progress and restart stay on this page without separate update windows.',
    primaryCta: 'Download',
    primaryCtaAriaLabel: 'Download',
    releaseCta: 'View release',
    releaseCtaAriaLabel: 'View the release details on GitHub',
    brewMono: 'HOMEBREW / ONE COMMAND',
    brewNote: 'Sparkle keeps zisla up to date, so brew upgrade replaces the app only when the installed copy really is older than the one in the tap — Homebrew 5.1.6 and later read the version inside the app itself. Naming the cask, as in brew upgrade --cask zisla, goes by the Homebrew install records instead, which can move you back to the tap version after a Sparkle update. The tap serves stable releases only. It is a third-party tap and the app is not notarized, so the first launch needs Open Anyway in System Settings → Privacy & Security.',
    copyBrewCommandAriaLabel: 'Copy the Homebrew install command',
    notes: {
      system: {
        term: 'System',
        value: 'macOS 14 or later · Apple silicon Macs are the supported configuration today',
      },
      install: { term: 'Install', value: 'Mount the DMG and drag it into Applications' },
      package: { term: 'Package', value: 'Apple Silicon (arm64) · DMG' },
      architectures: { term: 'Other architectures', value: 'Release page' },
      mirror: { term: 'Mirror', value: 'Gitee Releases' },
    },
  },
  changelog: {
    releaseNotes: {
      'v0.1.28': [
        "Open an always-on-top teleprompter from the capture bar. Move or resize it, adjust scrolling speed, text size, line spacing and opacity, or mirror the text. Record Teleprompter is off by default.",
        "Smart Redaction finds selected sensitive text on this Mac and covers it with adjustable blur or mosaic. Review the marks before sharing a screenshot.",
        "The Dynamic Island previews the next item in the paste queue and shows how many items remain. Clipboard history uses overlay scrollbars, returns to the top after page changes and animates single-entry deletion.",
        "Monitor Delta allowances through the shared Zed budget. Save the account Cookie from dashboard.zed.dev under Zed / Delta; replacing it selects the account monitored for both apps.",
        "Selectors use compact, draggable Liquid Glass controls. Clipboard copying adds a checkmark and supported trackpad haptics; favourites show confirmation. Notes use a moving glass selection, and buttons and power-flow indicators respect Reduce Motion.",
        "Image and audio tools show animations for the selected operation. Zoom image comparisons to inspect details, and scroll through audio operations without clipping the last item.",
        "Clipboard temporary items have a clearer name and preserve distinct Unicode copies. Selected Quick Notes titles stay white. Shelf fixes prevent crashes and duplicate folders after bookmark reloads.",
        "Recording exports stop at the media end and honour cancellation. Downloads preserve outputs during muxing. Media times, weather location fallback and localised diagnostics have more reliable handling.",
        "Idle monitoring, icon caching and countdown updates do less background work. Daily briefings retain nested screen time, and typing statistics and partial AI session files retain their retry behaviour.",
        "The website pauses offscreen particles and honours Reduce Motion. Help navigation follows the visible guide, and a paused introduction redraws after resizing.",
      ],
      'v0.1.27': [
        'Press ⇧⌘S to find modules, settings and tools. The Command Palette can also run Apple Shortcuts and send a question to a configured AI CLI.',
        'Share files from the Shelf on the same network with a QR code or a link that expires in 1–60 minutes. Drop presets can move, compress or convert files.',
        'Paste text, images and files in copy order, including duplicates. Quick Actions can find copied keywords in Quick Notes and clipboard history.',
        'Choose a collapsed material per display, hide the idle island at the notch or camera, or show side capsules for downloads and quotas. The new skeuomorphic style includes a mechanical timer.',
        'Resume editing a stashed screenshot or snap a new capture to a pinned image. Use tapered arrows or press Control+C with Rectangle or Highlighter to follow text across lines. The colour picker shows the copy shortcut.',
        'Tile text or image watermarks across images and PDFs. PDF links keep their destinations. Display and region recordings can include the island.',
        'Adjust system volume and brightness or mute the default microphone in the mixer. Keep the Mac awake for a set time. Now Playing shows full artist credits and synced lyrics when available.',
        'Install local plugins from folders or ZIPs. Use zislactl to publish status cards with actions on Home. Sync Skills to any managed agent.',
        'Choose whether quotas stay visible. AI Monitor restores Rakazo and Grok Build usage and gives task lists more space.',
        'Explore features against a changing sky on first launch. Care reminders vary by time of day. Feedback & Updates adds a multilingual release timeline and a brief notice after installation.',
        'The island opens and closes more smoothly. Background checks use less memory and run less often. Developers can record CPU, memory, disk, network and thread metrics to JSONL.',
      ],
      'v0.1.26': [
        'Pin Shelf items, Clipboard history, Quick Notes, and Calendar Events to the desktop. Move and resize cards, edit supported text, or keep a card above app windows.',
        'Search clipboard images by text recognised on-device. Create a ZIP from selected Shelf items, resize or convert images, or send media to Recording Studio.',
        'Choose an island mode and position for each display, or hide it on a display. Use Command+Left or Command+Right to cycle through visible modules, with a crossfade when Reduce Motion is off. In Quick Notes, Command+Up from the first note jumps to the last, and Command+Down from the last jumps to the first.',
        'Run multiple named countdowns alongside Pomodoro. Pause, resume or cancel each timer. The collapsed island uses a sun for Keep Display Awake and a laptop for Prevent Idle Sleep.',
        'Preview pets, then keep one or choose a pool for random rotation at local midnight or at a custom interval.',
        'Track separate Gemini and Claude/GPT allowances for Antigravity, and Gemini App chat allowances separately from Gemini CLI. Token history recovers usage from Antigravity, native Gemini CLI logs, and archived Codex sessions.',
        'Quick Actions adds Yuanbao Search. New setups default to Yuanbao Search when the macOS region is mainland China and Google elsewhere. Upgrades keep your saved search engine.',
        'Weather fills gaps using other sources and shows the update time beside Refresh. Mail stays interactive during background refresh, and the island stays responsive while pausing QQ Music.',
        'Browser download cards ignore stale events and temporary system files. The island expands in the active full-screen Space. Disk cleanup finds additional agent task backups and hidden duplicates. Typing statistics do less work per keystroke.',
        'The website adds step-by-step Help in all 17 languages and an updated two-minute launch film.',
      ],
      'v0.1.25': [
        'Start junk cleanup from Utilities using your existing cleanup settings. Progress and results appear in the island; AI result messages remain readable before cleanup feedback returns.',
        'Pinned screenshot content scales with its frame when using toolbar zoom, trackpad magnification or corner resizing, including HDR images.',
        'Weather shows one update timestamp for the list and groups source attribution without repeated entries.',
        'Typing statistics restores the vertical scrollbar and keeps the dashboard within its viewport.',
        'Audio tools fit the settings viewport, with separate scrolling for the operation list and editing panel.',
        'The application volume mixer hides idle audio sources, preserves saved volume and mute controls, and lets you retry failed audio detection.',
      ],
      'v0.1.24': [
        'Clipboard History can search and group entries by source application. Quick Actions recognizes commands containing here-documents.',
        'System cleanup can run in the background with island progress and results. Disk Cleanup finds duplicate application installations and leftovers from application updates.',
        'Save Locations can restore all output folders to their defaults. Settings groups and page order are reorganized.',
        'Record HDR on supported devices. Screenshot text recognition, translation and HDR previews are restored; window snapping includes the settings window.',
        'Quick Notes supports Command-arrow navigation. Pasted text keeps the native body typography.',
        'AI quota settings support independent regions. Daily usage history and remaining-quota colours stay consistent across expanded cards and compact notices. Cancelled Kimi turns clear errors, and subscription refresh cancels before reading credentials.',
        'Window previews filter closed and duplicate windows, honor window identity during fallback, and stay hidden while Dock context menus are open.',
        'Media monitoring refreshes stale sources and expires audio activity after samples stop. Application volume settings persist; audio fades follow decoded sample time. Keyboard audio and statistics handle missing playback and empty data.',
        'Permission changes refresh after access is granted, with an application drag helper for setup. Recommended-tool failures remain readable.',
      ],
      'v0.1.23': [
        'Image tools add nine local operations: compression, five-format conversion, resize and crop, smallest-format comparison, rotation and mirroring, watermarks, mosaic and blur, text and table recognition, and background removal. Batch and ZIP export plus separate PDF and image-tool save folders are available.',
        'Audio tools add 27 local operations for conversion, editing, splitting, joining, mixing, audio extraction, LUFS normalisation, effects, channels and tags. Processing requires FFmpeg and ffprobe; choose an export file or folder.',
        'AI account monitoring adds remaining-quota rings, reset times and low-quota notices across island layouts, including 5h/7d windows and Cursor USD budgets when available. Daily briefings can include real allowances and their sampling times.',
        'Select a date in AI usage trends or the heatmap to inspect input, output and total tokens by provider and model. View, export all history as .xlsx or clear it in Settings. Home groups running AI work by application, and briefing export results appear in the island.',
        'Calendar events with meeting links show a countdown from 10 minutes before the start and a one-click join action. Create meeting notes or link and unlink context notes. Mail adds marking all inbox messages as read.',
        'The shelf adds search, filters and multiple selection for copying, sharing and sending items to Quick Notes. Convert images to PDF, recognise image text into Quick Notes, and open selected videos in the recording studio.',
        'Choose automatic power modes for plugged-in and battery use, optionally keeping Low Power Mode at 20% or below. Charge to 100% immediately when macOS offers it. System-history viewing, .xlsx export and clearing are accessible in Settings.',
        'Compact horizontal and vertical Pomodoro layouts add progress and pause, resume and reset controls. Hovering over their controls keeps the island collapsed, including vertical layouts with more information.',
        'Long screenshots add slow automatic scrolling for the selected window. HDR capture is available on supported devices, and screenshot edits retain their image-rendering and export settings.',
        'Quick Actions can repair an application that will not open after checking its integrity, signature and macOS security policy. Reorder actions for each recognised type, use expanded examples and regional currency symbols or prefixed codes, with flight, train and package lookups prioritised.',
        'Settings split Dynamic Island Layout, Daily Briefing, Notifications and Care, and Workflow into separate pages. Reorder compact status priorities, optionally update installed dependency components daily, and manage voice-recording cleanup under System Monitor and Cleanup while retaining transcripts.',
        'Browser download progress uses real target filenames when available. Idle rendering, AI scans, system-history loading and studio playback use fewer resources. Compact AI branding, quota cards and result animations are refined, with fixes for weather scrolling, shelf drops, mail writes and clipboard-history preservation.',
        'The homepage adds a 160-second feature tour with explicit playback and an original-video fallback. The site remains usable when WebGL is unavailable, and recommended apps now include the Zshell terminal workspace.',
      ],
      'v0.1.22': [
        'Recording Studio adds portrait smoothing, brightening, face and body slimming, adjustable voice presets and optional microphone monitoring. Effects can be adjusted during setup and editing.',
        'Smooth cursor trails have a selectable colour. Studio playback shows the edited result, including its tracks, effects and audio.',
        'Settings → Save Location separates downloads, screenshots, recordings, Quick Actions and daily briefings. Existing locations are preserved on upgrade, then each folder can be changed independently.',
        'Optional system junk cleanup runs every 7, 15 or 30 days and moves items to Trash. Choose trusted items or all actionable items, including those requiring review; it is off by default. Disk cleanup also adds orphaned AI session workspace review, protecting retained sessions and newly created workspaces.',
        'Clipboard history can automatically delete entries older than 7, 15 or 30 days while preserving favourites. Automatic deletion is off by default.',
        'Quick Notes previews handwritten attachments and supports editing the text before or after them through Notes while preserving the original attachments.',
        'AI monitoring hides remaining subscription allowances while keeping daily usage and improves chart scrolling and month labels. Battery monitoring settings are grouped under System Status.',
        'Quiet.md joins recommended desktop apps for local notes, with installation and management in Settings.',
        'Bilibili downloads honour the selected video part and handle more link formats. Calendar deletion targets the selected recurring occurrence. Pinned screenshots stay visible across repeated captures, with clearer tool labels and more reliable size badges.',
      ],
      'v0.1.21': [
        'System monitoring keeps all existing and new minute-level history by default until you clear it. Charts for any time range and .xlsx export remain available.',
        'Downloads, recordings and screenshots share one save location. Screenshot save dialogs open in the current download folder; the duplicate recording save-location setting is removed.',
        'Status Display Location and its search entry appear only for custom-positioned pill layouts. The row is hidden when notch or camera-positioned pill layouts can only use the menu bar.',
        'Quick Actions countdowns use a bottom progress track in notch layouts. Pill layouts retain progress around the full perimeter.',
      ],
      'v0.1.20': [
        'Daily briefings offer eight templates, selectable usage, typing, system and zisla activity content, previews, and manual or scheduled local PNG export. Optional system Screen Time history is included only when available.',
        'Contextual care reminders have an adjustable interval, time-of-day messages and feedback for focus and note actions. Idle, lock and sleep reset timing. Location notes can attach app-window screenshots and repeat reminders from one hour to three days.',
        'Floating islands support remembered custom placement, adaptive horizontal and vertical compact layouts, persistent status icons and more-information mode. Media gains waveform or artwork-glow styles with playback progress across layouts.',
        'The expanded pet catalogue includes more animals and characters. Import images, animations or videos as pets, name them and remove custom entries; animations are limited to 30 seconds and source files to 100 MB.',
        'Recording Studio captures displays, windows or regions with optional system audio, microphone and camera. Multitrack video, audio, image and text editing adds animations, captions, zooms, sharper previews and five canvas ratios, with video, GIF, Live Photo and audio export. Optional AI proposals require applying the previewed plan.',
        'Screenshots add highlighting, region extraction and rounded corners. Text recognition can copy text or translate and copy it; table recognition exports .xlsx. Capture and recording reliability, including recording audio, is improved.',
        'AI monitoring adds Cursor task detection and numeric usage plus available subscription quotas for Cursor and Muse Code. Long Cursor tool runs remain visible. Clipboard actions separate IP lookup from opening links, recognise currency minor units and use Emoji 18.0 names.',
        'Application volume and mute controls replace PDF tools in the island; PDF tools move to Settings and battery information joins system status. Permissions are centralised in Settings. New configurations enable keyboard sounds, typing stats, window previews and care reminders; voice totals appear on the keyboard dashboard. Mail can attach selected files, and updates show release notes before installation and after restart.',
      ],
    },
    eyebrow: 'Changelog',
    title: 'What changed in each zisla release: new features, improvements, and fixes.',
    lede: 'What changed in each zisla release: new features, improvements, and fixes.',
    ariaLabel: 'zisla release history',
    releaseCountLabel: 'releases',
    latestLabel: 'latest',
    shippedLabel: 'shipped',
    latestBadge: 'Latest',
    noteLabel: 'release',
    pagerAriaLabel: 'Changelog pages',
    pageLabel: 'Page {page}',
    prevPageLabel: 'Previous',
    nextPageLabel: 'Next',
  },
  faq: {
    eyebrow: 'A FEW STRAIGHT ANSWERS',
    title: 'Frequently asked questions.',
    lede: 'Permissions, privacy and compatibility.',
    items: {
      audience: {
        question: 'Who is zisla for?',
        answer:
          'Mac users who want AI, media, files and their agenda in one place. Displays without a notch are supported too.',
      },
      aiPrivacy: {
        question: 'Does zisla read my AI conversations?',
        answer:
          'No. AI status monitoring reads task status only, never prompt or reply text.',
      },
      copyAssistant: {
        question: 'Do Quick Actions open or upload what I copy?',
        answer:
          'No. Once enabled, recognition and preview happen entirely on your Mac, and zisla only carries out a next step after you click it or press the quick trigger.',
      },
      permissions: {
        question: 'Which system permissions does zisla need?',
        answer: '<p>Settings → Permissions brings system permission status, requests and links to System Settings together. Some permissions require manual setup. You choose which requests to start; the welcome screen also offers permission controls.</p><p>Screen Recording, System Audio Recording, microphone and camera access support capture, recording, the volume mixer and the mirror as applicable. Voice input additionally uses Speech Recognition. Calendars, Reminders, Location, Bluetooth and Automation support their related features. Adding a weather city manually needs no location permission.</p><p>New configurations enable keyboard sounds and typing stats, with separate switches. Input Monitoring is required for global key events; stats store counts, key codes, timestamps and app names, never the text you type. Accessibility supports insertion, gestures, cleaning and window controls.</p><p>Full Disk Access may be needed for the local mail index and system Screen Time history used by daily briefings. A folder chosen in the system file picker grants access to that folder. You can disable features in zisla or revoke permissions in System Settings → Privacy &amp; Security.</p>',
      },
      localVoice: {
        question: 'How do I use a local model for voice cleanup?',
        answer: `
      <p>Ollama, LM Studio and other OpenAI-compatible local services are supported.</p>
      <ol>
        <li>Download or load the model you want in your local model app, then start its service.</li>
        <li>Open Settings → Voice → Local Models, add and enable a configuration, choose Ollama or LM Studio, and enter the service URL. For another OpenAI-compatible service, also choose LM Studio. Leave API Key empty unless the service requires authentication.</li>
        <li>Select an automatically discovered model, then choose that configuration under Voice Organization Model → Use Model.</li>
      </ol>
      <p>zisla suggests a Gemma 4 QAT model based on your chip and total RAM. It does not automatically download or load the recommended model.</p>
    `.trim(),
      },
      network: {
        question: 'Does zisla go online?',
        answer:
          'Weather, signed update checks, downloads you start and the optional remote voice cleanup use the network on demand. When synced lyrics are missing, the current track title and artist are sent to LRCLIB; if no match is found, NetEase Cloud Music, Kuwo Music, Kugou Music, and QQ Music are also queried for lyrics and full artist credits. Clipboard link detection runs entirely on your Mac and never starts a download on its own. A local model handles the text cleanup after transcription; Apple speech recognition may still use the network, depending on the language and system support. Enabled AI account quota checks also contact the selected providers’ services.',
      },
      multiDisplay: {
        question: 'Does zisla support multiple displays?',
        answer:
          'Yes — multiple displays, Spaces and ordinary full-screen apps, and expanding never takes focus. With a browser in full screen, hover over the island to expand it in the same Space. When multiple displays are connected, Settings → General → Display Modes lets you choose Dynamic Island Mode (camera or custom position), Notch Mode, or Hide on This Display for each screen. With one screen, this setting is hidden and the global appearance applies; reconnecting restores each display’s saved configuration. Expanding the island, opening Quick Actions, recording, or showing a temporary message affects only that display. Choose where activity notifications appear independently of the island layout. Choose Black, Frosted Glass or Liquid Glass independently for each visible display’s collapsed island. Displays without a material selection use the global material.',
      },
      intel: {
        question: 'Can I use it on an Intel Mac?',
        answer:
          'A build may be available for Intel machines, but compatibility is not guaranteed. Apple silicon Macs are the supported configuration today.',
      },
      storage: {
        question: 'Where does zisla store its data?',
        answer:
          'Local data lives in ~/Library/Application Support/zisla/. Typing stats are kept separately in ~/Library/Application Support/zisla/typing-stats.sqlite3. Quick Notes uses the system Notes app. Settings → Save Location provides independent folders for downloads, PDF tools, image tools, screenshots, recordings, Quick Actions and daily briefings. Existing chosen locations are preserved on upgrade; each folder can then be changed independently. Restore all save folders to their defaults in one action.',
      },
    },
  },
  developers: {
    eyebrow: 'OPEN SOURCE BY DEFAULT',
    title: 'Developer resources.',
    lede: 'PolyForm Noncommercial 1.0.0 — noncommercial use only; take it as is, or build it from source.',
    docs: {
      macos: {
        title: 'macOS development guide',
        description: 'Features, builds, tests and debug/release CPU/CPI, memory, network, disk and thread recording to JSONL',
      },
      architecture: {
        title: 'Architecture and performance',
        description: 'Top-of-screen triggering, windows and performance design',
      },
      cli: { title: 'CLI integration', description: 'zislactl commands and fields' },
      releasing: {
        title: 'Signing and releasing',
        description: 'Signing, notarisation and the release process',
      },
      contributing: {
        title: 'Contributing guide',
        description: 'Environment, branches, commits and pull request expectations',
      },
    },
    quickStartMono: 'QUICK START / SOURCE',
    quickStartHeading: 'Run it from source, or connect your own tasks.',
    copyRunCommandAriaLabel: 'Copy the command to run from source',
    githubRepoLabel: 'GitHub repository',
    giteeRepoLabel: 'Gitee repository',
    checksumLabel: 'SHA-256',
    performancePoints: [
      'Supports multiple displays, Spaces and ordinary full-screen apps; expanding never activates the app or takes focus',
      "Uses an opaque background when Reduce Transparency is enabled",
      'Liquid Glass on macOS 26+, with an automatic fallback to native system materials on macOS 14 and 15',
    ],
  },
  film: {
    title: "Launch film",
    videoAriaLabel: "zisla launch film",
    openVideoLabel: "Open video",
    playbackError: "Unable to play the video.",
    musicLabel: "Music",
    excerptLabel: "Excerpt",
  },
  footer: {
    brandHomeAriaLabel: 'Back to the zisla home page',
    previewChannelLabel: 'Preview channel',
    tagline: 'Open source, native, and under your control.',
  },
  pageLoadError: { message: "This page could not be loaded. Reload to try again.", reloadLabel: "Reload" },
  common: {
    copyCommandTitle: 'Copy command',
    copiedAriaLabel: 'Copied',
  },
  toast: {
    runCommandCopied: 'Source run command copied',
    zislactlCopied: 'zislactl command copied',
    brewCommandCopied: 'Homebrew install command copied',
  },
};
