# zisla

**English** | [简体中文](README.zh-CN.md) | [Other languages](docs/locales/README.md)

**zisla is a native macOS workspace that appears when you need it, then gets out of the way.** Move the pointer to the top center of the screen to open one lightweight place for active AI work, media, handoff, downloads, and desktop utilities. Displays without a notch use the same simulated status area.

These features reflect the current source, including work not yet released. Check your installed version’s release notes for availability.

Current implementation: **macOS 14+**. Apple Silicon is the supported configuration; Intel release packages may work, but compatibility is not guaranteed.

[Watch the full feature tour — 2:40 · 1080p / 60 fps](https://wzz6423.github.io/zisla/media/zisla-launch-1080p60.mp4)

[![Watch the zisla launch film](web/public/media/zisla-launch-poster.webp)](https://wzz6423.github.io/zisla/media/zisla-launch-1080p60.mp4)

Music: “Funkorama” by Kevin MacLeod · [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) · [Source](https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100474).

## Why it belongs at the top of your screen

- **On demand, without stealing focus.** Expand it from the top edge, pin it when needed, and keep working in the current app. Optional “Collapsed Floating Islands” is off by default and shows temporary tips, quotas and download progress beside the notch or camera.
- **One place for active work.** See now playing, AI tasks, downloads, timers, mail, system status, and battery details without opening a full dashboard.
- **AI activity without conversation access.** zisla reads only structured events and local activity metadata needed to determine task state. It never reads prompts or answer bodies.
- **Controls remain local.** Modules, clipboard history, and Quick Actions are independent switches; permissions are requested only when a feature is first used.

## What it can do

The teleprompter closes with the × button in the top-right corner, like the mirror. Closing either tool fades its content out and the island content in while the surface stays horizontally centered as its width and height change. With Reduce Motion enabled, the content switches immediately.

### Keep desktop work moving

| Capability | What it does |
| --- | --- |
| Now Playing | Shows artwork, title, progress, lyrics, playback controls, and configurable skip backward/forward buttons (15 s by default; customizable or turned off in Settings → System Information); Core Audio can identify the app actually outputting audio when metadata is unavailable. |
| Handoff and sharing | Drop files, media, or links on the top trigger area to keep them in a handoff tray, reveal them in Finder, or open the macOS share menu. Compress selected files and folders to ZIP, resize or convert selected images in Image Tools and return successful outputs to the tray, or import selected images, video and audio into the recording media library while keeping its current project and timeline. “Keep stashed screenshots editable” is on by default. Choose “Continue editing” on the screenshot’s shelf card. LAN Transfer shares selected files on the same local network through a browser link that recipients can reuse until it expires. After pinning an image, start another screenshot and hover over the pin to snap the selection to its window. Smart Redaction finds selected sensitive text on this Mac and covers it with blur or mosaic. Adjust the strength; blur starts at medium. Review marks before sharing. Mosaic replaces covered areas with opaque synthetic blocks instead of sampling original pixels. Rectangles and ellipses start with a red border and transparent fill. Select the border or fill, then use a preset, the palette or the eyedropper. |
| Clipboard and notifications | Optionally records local clipboard history, recognizes new links locally, and surfaces media, AI activity, browser downloads, timers, mail, and updates in the collapsed state. Optional Quick Actions show a small island toast after every copy with a rich preview and smart next actions (open, reveal in Finder, search, translate, calculate, save). After a browser download completes or an AirDrop file arrives, the same shortcut can open its folder. New history images are queued for on-device text recognition; search their text to find the original image, or right-click an image to recognize or copy its text. Quick Actions can also match copied keywords against Quick Notes and clipboard history in your chosen priority order and copy the matched entry for you to paste. |
| Sequential Paste | Collect text, images, and files with duplicates, then paste them one at a time in copy order. Sequential Paste is off by default. When collection stops and after each paste, the Dynamic Island previews the next item and shows the remaining count. |
| Everyday workspace | Includes weather, calendar, reminders, Mail.app, Markdown notes backed by Apple Notes, lock-screen information, and optional desktop pets. Review a first-frame preview before importing a pet. Preview pets and keep one, or let zisla draw from your selection at local midnight or at a custom interval. Pets stay visible in a 6-column grid, with imported pets first and vertical scrolling inside a 300-point-high area. Import pets from the top of this area and remove imported pets from their cards. Incomplete weather is supplemented from other sources using the most complete result; available partial data is retained when the rest cannot be fetched. Selected cards use the same neutral Liquid Glass surface as Appearance settings. The internal scrollbar stays visible, and the top and bottom edges use the settings page fade and scale effects. In Random Rotation, Rotation Interval sits directly below Pet Mode, followed by the side selector. In Random Rotation, Select All becomes Deselect All once every pet is selected. Clearing the pool hides the pet until you select one again. |
| Desktop Pins | Keep items from Shelf, Clipboard history, Quick Notes, and Calendar Events on the desktop. |

### Make AI work visible

Select Global and China independently on the same Qoder row. Each website credential keeps its title, input and actions on one line. As you scroll, expanded rows shrink slightly at the top and grow at the bottom. Reduce Motion turns off these scroll effects.

zisla monitors local activity from Codex, Claude Code, Pi, Rakazo, GitHub Copilot, Gemini, Grok, Kimi Code, Qwen Code, Qoder, ZCode, Zed Agent, Delta, Orca, TRAE, OpenCode, Harnext, WorkBuddy, WorkBuddy AI, and other supported sources. It shows tasks, status, token trends, contribution heatmaps, and side notices. Provider activity and usage switches apply only to detected local agents. Turning off a provider stops its activity and usage collection; turning off AI monitoring stops its background work. Grok Build usage uses an incremental 24-hour overlap, and bounded caches release temporary data. Quota switches stay selectable without credentials; the provider status explains whether login or billing is required. Install the app or CLI before enabling monitoring. Save website Cookies before enabling the corresponding quota switch. Antigravity Gemini and Claude/GPT monitoring and display remain separate. For Gemini App, save a Cookie from gemini.google.com/usage for any Google account you want to monitor; Gemini CLI is independent. Delta and Zed share a budget for hosted models. Under “Zed / Delta”, save the Cookie from dashboard.zed.dev for the account you use in Delta. Saving a new Cookie replaces the previous one and sets the monitored account for both Zed and Delta. With quota monitoring off, Settings shows the detected sign-in status. GPT and Codex use the proxy in Settings → Network when enabled. Cursor appears as Grok Build and keeps its existing settings. Install or update Antigravity CLI (agy) separately from Gemini CLI. Check agy quotas under Antigravity. Copilot CLI and Qoder can use local sign-ins. Click the key icon to grant access for the selected account or region. Antigravity.app takes priority over Gemini.app when both are running, falling back to Gemini.app or agy CLI only when Antigravity.app is unavailable. Signed-in Google AI Ultra third-party monthly allowances appear separately as OpenCode · Gemini, Pi · Gemini, Hermes Agent · Gemini, omp · Gemini, OpenClaw · Gemini, and fx · Gemini (key authorization is supported when fx uses Keychain); Amp · Gemini has no verified local quota endpoint. Live Antigravity conversations (conversation_summaries.db, bubbling active subagents to their root chat) and OpenCode v2 sessions (session_v2) are monitored directly from local read-only SQLite databases.

For tools without a stable local activity source, `zislactl` lets scripts, CI, and tool hooks report progress, usage, and notifications while keeping protocol state on this Mac. Settings can also detect, install, update, and remove common AI CLIs and manage local Skills. See the [CLI integration reference](mac/Docs/cli-reference.md) for providers and commands.

Status cards pushed via zislactl appear directly on the island’s Home tab, with an optional quick action.

Optional “Inline AI Approval and Quick Reply” (Settings → AI) is off by default. When enabled, waiting (`blocked`) AI task rows show Allow, Deny, and quick-reply controls that queue structured responses locally for `zislactl` hooks without reading prompts or answer bodies.

### Handle the useful small things

| Area | Included tools |
| --- | --- |
| Downloads and documents | Video and audio downloads through `yt-dlp`; local PDF merge, split, rotate, crop, conversion, rendering, text export, watermarks, page numbers, encryption, unlock, and metadata editing. Image and PDF watermarks support text or images, single placement or full-page tiling, with colour (text only), position (single placement), size, opacity, rotation and spacing (tiling) controls. Downloads show percentage progress and a water-ripple animation on completion. |
| Focus and presentation | Pomodoro timer with one audible alert and a local notification when a session ends, keep-awake mode, idle-sleep prevention, screen and keyboard cleaning, teleprompter, and camera mirror. Timer names apply only to the current session and return to the default when it ends or is canceled. In the collapsed island, a sun means the display stays on and a laptop means idle sleep is blocked. Keep Display Awake disables the system sleep setting when turned on and re-enables it when turned off and no Timed Keep Awake session is active. When you quit zisla with this feature on, system sleep remains disabled. To restore normal sleep after reopening zisla, turn the feature off directly. Settings → Features → Tools and monitoring. Enable “Toolbox” to use “Timed Keep Awake”; it has no separate switch. Open Toolbox and click “Timed Keep Awake”. Set the duration and click “Start”. The default is 30 minutes. Check the time left in Toolbox. When you turn off “Keep Display Awake”, the timer still keeps the display on and prevents sleep while idle or with the lid closed. Click × to end it early, or wait for it to expire. Grant administrator approval if asked. The built-in display may turn off when the lid is closed. The timer restores any sleep setting it changed when it expires, is canceled, is switched off, or when you quit zisla if Keep Display Awake is off. |
| System and battery | CPU, GPU, memory, disk, network, fan, and battery information, plus cleanup of caches and logs that are safe to remove. History charts load the selected date range; exports retain the complete archive.  Configure automatic power switching in Settings → System Status and Cleanup → Power Mode. |
| Voice input | Global voice input includes optional transcript cleanup and local voice history. LipSense supports separately downloaded English and Mandarin lip-reading models. Configure the shortcut and recording mode in Settings → Voice Input. Enable LipSense once in Settings → Plugins. The Voice Input page shows combination status and model controls. System speech recognition supports Chinese and English. LipSense offers lip-reading models for both English and Mandarin. The Mandarin model is about 1.1 GB and is licensed for non-commercial research only. For the lip-reading model and vocabulary, zisla tries ModelScope first if the Mac region is set to mainland China and Hugging Face elsewhere. If the first source fails, zisla tries the other. Download the model in Settings → Voice Input. The download continues when you close Settings. Follow its progress on a separate card on the Dynamic Island Home page. In Settings → Voice Input, choose a recognition language or follow the system. Download each lip-reading model separately. When the matching model is installed and camera access is granted, LipSense combines audio and lip reading in global voice input, Glider, and Luma / Orbit. When LipSense is enabled, Settings → Voice Input also offers the default recognition mode (Audio + Lip reading / Voice only / Lip reading only) and optional dedicated shortcuts for combined, voice-only, and lip-reading-only input. The Mandarin weights are for non-commercial research only. |

### Current entry points and workflows

When another app uses the microphone while it is muted, the island briefly shows the muted microphone status. Requires macOS 14.4+.

The island has 12 modules: Home, Handoff, Clipboard, AI monitoring, Keyboard sounds, Downloads, Schedule, Mail, Notes, Application volume mixer, Utilities, and System. Battery details live under System; lock-screen presentation is separate. Open PDF, image and audio tools from Settings; open the recording studio from Settings or the menu bar. Adjust system output volume and screen brightness side by side in the island mixer, or mute the default microphone. Camera and microphone use alerts appear in the collapsed island. Each app uses one row for its icon, name, volume slider and mute button. External displays put volume on the left and brightness on the right.

- **Recording and creation:** Record a display, window, or region with optional system audio, microphone, and camera. Edit captions, zooms, portrait and voice effects across tracks, preview, then export video, GIF, Live Photo, or audio. Image tools offer 9 local operations; audio tools offer 27.
  Open an always-on-top teleprompter from the capture bar. It stays out of recordings by default.
- **Mixing and playback:** macOS 14.4+ supports per-app volume and mute. Choose audio output in the media area and player preferences in Settings.
- **Desktop and meetings:** Dock and Command+Tab window previews, webpage/window/desktop context notes, a 10-minute meeting countdown, joining and linked notes. Shake while dragging files to reveal the shelf drop target.
- **Daily briefing:** 8 templates, preview, manual or scheduled PNG export, selected metrics, and an independent save folder. Automatic export runs at the configured time and reuses existing system sampling events.
- **AI accounts:** View supported account allowances, reset times, low-quota notices, and sampling times; export local token history as `.xlsx`. Antigravity’s Gemini and Claude/GPT pools have independent monitoring, display and alerts. Gemini App chat allowances use a web Cookie for a selected Google account; Gemini CLI remains separate. AI monitoring shows running Rakazo Desktop bots. Zisla imports the native installation’s saved token usage under Pi even when the desktop app is closed. Grok Build imports completed turns from ~/.grok/sessions. Both retain original dates and models without counting repeated scans again. “Low quota alerts” are temporary and close automatically. To keep quota visible, enable “Persistent quota information” in Settings → AI. This option is available for custom-position islands, and for Notch Mode or Camera Position with “Collapsed Floating Islands” enabled. Persistent quota remains enabled when AI tasks finish.
- **Quick Actions:** Popup actions use `Command+1` through `Command+0` in order. The additional default trigger for new configurations is `Command+N` for the first action. Upgrades retain saved shortcuts and cleared triggers. The default search engine is Yuanbao Search when the macOS region is mainland China and Google elsewhere. “Notify When macOS Cannot Open an App” is on by default and requires Accessibility permission.
- **Drop Presets** — Drop Presets are on by default. Configure them in Settings → Info → Other → Shelf. Name a preset and choose Copy to Folder, Move to Folder, Move to Trash, ZIP, image conversion, image resizing, audio conversion, or LAN Transfer. Choose a destination folder for file output. Drop files onto the preset in the shelf or shake window, or select shelf files and click the preset. Move and Trash accept original files only. Trash asks for confirmation, and successful moves or trash operations remove the shelf references. Resizing reduces images proportionally to the chosen longest edge, keeps smaller images at their original size, and saves PNG. Audio conversion uses the selected format, with M4A as the default. LAN Transfer opens its sharing window. Click Start Sharing there to create the link. Existing destination files are preserved by numbering new filenames. Image conversion and resizing require libvips from Dependency Components. Audio conversion requires FFmpeg and ffprobe.
- Click “Clear Shelf” on the shelf toolbar and confirm to remove all entries. Your original files stay in Finder.

- **Plugins:** Open Settings → Plugins to search official and third-party links by name, ID, or URL. Each entry links to its source and license. Maintain the catalog in `mac/Resources/PluginDirectory.json`. Local third-party test packages can be imported from a folder or ZIP. Use Try to display the manifest message or Delete to remove the local registration. Third-party plugins linking to GitHub, Gitee, GitLab, Codeberg, Bitbucket, or GitCode repositories show a Star guide button next to their actions that opens the plugin's repository link.
- **Glider (official plugin, off by default):** Open Settings → Plugins to enable Glider (temporary name). The default shortcuts are ⌃⇧A for voice, ⌃⇧B for text, and ⌃⇧C to select a target. The input field appears centered below the Dynamic Island. The input field predicts your next action from local context and history; press Tab to fill it in. On a Mac with Apple silicon running macOS 27 or later, download Qwen3-VL 2B in Settings → Glider. Each download has its own progress card on the Dynamic Island Home page. Glider opens the app you name and checks the target window’s image and accessible controls before each step. Check Glider’s status in AI Info → Run task. Use voice (`⌘D` while the panel is focused) or text with a vision-capable local model or API-key channel to guide or operate your Mac. Requires Screen Recording and Accessibility permissions. The model receives images of the target window only. Image requests block HTTP redirects, sensitive actions pause for confirmation by default, and pressing Esc once closes Glider and stops the task only while the Glider panel has keyboard focus. Enabled plugins with settings appear under a Plugins group below Others. Under “Action approval”, choose “Smart approval” (the default) or “Act directly”. Voice turns wait for a brief pause to finish transcription before sending, and keep listening for the next voice command after a turn finishes until you stop or close Glider.
  - “Show Action Cursor” (`showCursor`) is on by default. It marks the target and current step. The overlay stays out of screenshots and disappears on stop, Esc, or Secure Input.
  - In apps that support background actions, Glider sends input only to the verified target without moving your mouse pointer. It stops if it cannot verify the target.
  - Select a target and enter “click here 10 times” or “keep clicking here”. While Glider clicks, enter a new instruction or use “pause”, “resume” or “stop”. If you start by voice, Glider keeps listening during clicks. Collapse the panel to mute it.
  - In Glider settings, click “Import Skill” and choose a file (`.md`/`.markdown`/`.txt`) or folder. Enable, disable, or delete each skill separately. To limit a skill to specific apps, list app names or bundle IDs under `apps` in the optional YAML header. A blank list applies to all apps. Skills provide tips only. Safety, privacy, and review rules still apply.
  - In Glider settings, add `.app` bundles under “Blocked apps” to prevent Glider from capturing, launching, or controlling them (matched case-insensitively by bundle ID).
- **Luma · Agent Chat** (`dev.zisla.agent-chat`) Official plugin, off by default. Enable it in Settings → Plugins, then open it from the Luma page on the Dynamic Island or Command Palette. Tools run automatically with an expandable timeline showing inputs and results; when a task needs desktop control, `operate_mac` automatically calls Glider if enabled and configured, following the chat’s permission mode, and tune thinking effort (or off), context window size and 3-tier permission modes (Ask Every Time / Auto-Approve / Full Access) per chat. Right-click a chat to rename it, group it by Finder folder path or archive it, and restore or delete it under “Archived chats”. Powered 100% by self-implemented Swift HTTP, supporting local models, 4 remote protocols (OpenAI compatible, OpenAI Responses, Anthropic-Compatible, Gemini-Compatible) with a Magpie-style provider editor (protocol detection, probe model, per-model testing, multi-model list, custom/fetched icon, show/hide API key, discovered context windows), and CC Switch (port 15721) or magpie (port 3425) local gateways (refresh or enter a model manually; Zisla does not copy gateway credentials). Automations (scheduled tasks) are accessible from the Luma sidebar, supporting one-time, interval (every N minutes), daily, and weekly schedules with per-task model, permission mode, enable/disable toggle, Run Now, and dedicated chat thread history (saved in `Luma/sessions.json`). Chats and archives are saved on this Mac. Select message text to comment or reply, fork from a turn, and paste or attach images and files. The new chat shortcut (default: ⌃⇧N) expands the Dynamic Island and opens the new chat in Luma. Choose the model below the input field. Use + on the left for attachments, App Snapshot, and Pick Snapshot (Glider-style snapping picker), and the microphone next to Send for dictation (⌘D). Default App Snapshot shortcuts: triple-press U for Luma and triple-press R for Orbit. Re-record them in Luma or Orbit settings (a single plain key triple-taps, a single modifier key double-taps, and a key combination fires on press; single-key shortcuts need Input Monitoring access, and pressed keys are still typed into the front app). Captures need Screen Recording access, and Accessibility text requires Accessibility access. The field grows from 1 to 5 lines, then scrolls internally.
- **Orbit · Desktop assistants (temporary name)** (`dev.zisla.orbit`) Official plugin, off by default. Enable it in Settings → Plugins (Orbit has no separate Settings page or archive action), then open Orbit on the Dynamic Island to create Bots using official (offline official.json) or third-party (third-party.json) presets. Each Bot keeps one long-term conversation, editable persistent Long-term memory (also updatable via `update_memory`), and a built-in or custom image/GIF avatar (animates while working, respects Reduce Motion), plus collapsible sidebar groups (create, rename, delete, move to group; deleting a group ungroups its Bots without deleting them), voice chat, meeting note drafts, attachments, App Snapshot / Pick Snapshot (Glider-style snapping picker; default: triple-press U for Luma and R for Orbit; configurable in Luma or Orbit settings where a single plain key triple-taps and a single modifier key double-taps with Input Monitoring access while keys are still typed into the front app, and a combo fires on press; Screen Recording and Accessibility permissions apply), and one-time or daily scheduled tasks. Delete confirmation uses a modal alert. Saved locally in SQLite at Orbit/bots.sqlite, separately from Luma. Each Bot supports thinking effort (or off), context window size, and 3-tier permission modes (Ask Every Time / Auto-Approve / Full Access), automatically invoking `operate_mac` via Glider when enabled and configured or built-in Computer Use when Glider is off. [Guide](https://wzz6423.github.io/zisla/help.html?lang=en#guide-orbit)

- Search island modules, feature switches, settings and tools from the keyboard. Command Palette is on by default. Manage its switch in Settings → Features → Window. Configure its shortcut and Apple Shortcuts on the last page in Settings → Info → Other. Saved choices and shortcuts are kept. The palette follows the island’s frosted or Liquid Glass setting, with a black top and a translucent bottom. [Command Palette](https://wzz6423.github.io/zisla/help.html?lang=en#guide-command-palette)

- In Settings → AI → CLI and Skills, enable auto-updates for installed CLIs with supported version checks as needed. In Skills, select sync destinations and choose “Symlink” or “File copy”; use “Sync Skills Now” to refresh copies. CLI auto-updates and sync destinations are off in new configurations. The switches for sync destinations and discovered Skills are at the right edge of each row.
- Skills sync targets cover every managed Agent’s default user directory and remain off by default. GLM Coding shares Claude Code (~/.claude/skills). Grok uses ~/.grok/skills; OpenCode uses ~/.config/opencode/skills; Pi uses ~/.pi/agent/skills.
- In Settings → System Information, enable “Separate”, “Merged” (two rows), or both. “Combined Status Icon” groups battery, Wi-Fi and a live metric; click it to open system monitoring. Custom-position islands can show these icons instead of the menu bar.
- In Settings → Network, enable an http, https, socks5 or socks5h proxy for AI CLI commands and update checks, dependency components and recommended-tool management, and media downloads. Connection status tests the proxy host and port. GPT and Codex quota requests use this proxy when enabled.
- After copying a shell command, choose “Run in Foreground” for Terminal or iTerm, or “Run in Background” for silent execution. Copying alone does not execute it. Foreground execution may request Automation access.

[User help](https://wzz6423.github.io/zisla/help.html?lang=en#help) — Entry points, steps, permissions and save locations are documented in the user help. The [macOS guide](mac/README.md#save-locations) lists tool save folders and dependencies.

## Get started

### Install the app

Download the latest DMG from [GitHub Releases](https://github.com/wzz6423/zisla/releases) or [Gitee Releases](https://gitee.com/wzz6423/zisla/releases), mount it, and drag `zisla.app` to `Applications`.

Homebrew is another way in:

```bash
brew install --cask wzz6423/tap/zisla
```

Homebrew fetches the build that matches your chip, so an Apple Silicon or Intel Mac downloads only its own slice. The cask comes from the third-party tap `wzz6423/tap` rather than Homebrew's own cask repository, so installing it means trusting this tap.

After launching, move the pointer to the top center of the current screen, or choose **Show Island** from the menu bar icon. Packages are not notarized, so however you installed zisla, the first launch needs **Open Anyway** in **System Settings > Privacy & Security**, or clear the quarantine attribute yourself:

```bash
xattr -d com.apple.quarantine /Applications/zisla.app
```

### Update the app

Settings → Feedback & Updates brings feedback, GitHub and Gitee links, update policy, version information and update actions together. Read the release-notes timeline on this page, with 3 versions per page and text in the selected language from all 17 languages. A completed update gives a brief notification; open this page to read the notes, and no release-notes window opens automatically at startup. Cancel the download with ×. When the update is ready, choose “Restart to finish updating”. Choose “Check for Updates” in the compact control on this page, then “Download update” if a new version is found; checking, download progress and restart stay on this page without separate update windows. zisla updates itself through Sparkle however you installed it. Automatic app and CLI version checks run daily through one shared CLI schedule. A Homebrew install is the one case worth a note: `brew upgrade` replaces the app only when the installed copy really is older than the version in the tap, because Homebrew 5.1.6 and later read the version inside the app bundle — so Homebrew stays out of Sparkle's way without leaving a stale install behind. Naming the cask goes by the Homebrew install records instead, so it can put a Sparkle-updated app back on the tap version:

```bash
brew upgrade --cask zisla
```

The tap serves stable releases only; preview builds stay on Releases so `brew upgrade` never moves you onto a prerelease — and naming the cask while you are on a preview replaces it with the current stable build. Sparkle itself never downgrades, so switching back to Release leaves you on the preview build until a stable release passes it. `brew uninstall --cask zisla` removes the app, and `brew uninstall --zap --cask zisla` also trashes its local data.

### Run from source

Use Xcode 27.2 (Swift 6.4.2 and the macOS 27.2 SDK) and the Metal Toolchain on an Apple silicon Mac to match CI builds and tests.

```bash
cd mac
swift run zisla
```

The downloader requires `yt-dlp`; `ffmpeg` is optional. Office-to-PDF conversion requires LibreOffice or OpenOffice. Build, test, and packaging instructions are in the [macOS development guide](mac/README.md).


Accessory batteries, the application catalog and calendars refresh every 180 seconds on staggered schedules. Care reminders use your chosen interval, 45 minutes by default, with wake and lock events instead of 30-second polling.

## Designed to stay out of the way

- In Settings → General → Dynamic Island Style, zisla Style offers Skeuomorphic or Flat (default); Skeuomorphic provides a mechanical timer with a graduated metal drum and fixed pointer, set by dragging or scrolling, while keeping clean island button shapes with subtle glass shading, hover and active luminous accents, and a recessed pressed state; highlights remain subdued. The drum cannot change the duration while the timer is running or paused. Clean Screen spreads black from the click to full screen (instant with Reduce Motion); Skeuomorphic Keep Display Awake keeps the sun icon and label on the left and a diffused golden light flow on the right, flowing gently only while enabled and staying still with Reduce Motion. In the Skeuomorphic Toolbox, screen-cleaning, keyboard-cleaning, junk-cleanup and Trash icons stay pure white at rest. Screen, keyboard and Trash icon interiors remain transparent until hover, activation or animation.
- Double-click the content of a clipboard-history item to copy it; a checkmark briefly appears on that row. A Force Touch trackpad may also provide haptic feedback. Adding or removing a favourite shows a brief confirmation at the top, even when the last favourite disappears. Quick Notes uses the Settings sidebar’s moving glass selection. Flat action buttons show a pressed background and shrink; unmuted mixer percentages use higher-contrast text. Clipboard filters sit in its title bar. In Liquid Glass mode, dragging uses the same chromatic refraction as Settings. Pages appear as the island expands, while module changes keep their slide and fade. A soft wave of color shows the direction of power flow. With Reduce Motion on, the battery power flow stays still while readings update, and flat buttons retain their pressed background without scaling. If a place-name lookup fails after positioning, weather keeps the coordinates; cancelling still stops the request. The scrollbar overlays the history without reserving a blank column when more items load. Changing pages returns the list to the top. Deleting one entry fades it out; Reduce Motion removes it immediately.
- Supports multiple displays, Spaces, and ordinary full-screen apps without activating or taking focus from the current app.
- When multiple displays are connected, Settings → General → Display Modes lets you choose Dynamic Island Mode (camera or custom position), Notch Mode, or Hide on This Display for each screen. With one screen, this setting is hidden and the global appearance applies; reconnecting restores each display’s saved configuration. Expanding the island, opening Quick Actions, recording, or showing a temporary message affects only that display. Choose where activity notifications appear independently of the island layout. Choose Black, Frosted Glass or Liquid Glass independently for each visible display’s collapsed island. Displays without a material selection use the global material.
- In Settings → Notifications and Wellbeing, turn on “Show Island When Idle” for an island using the selected collapsed material between activities in Notch Mode or at Camera Position. Turn it off to hide the idle island. Custom-position islands stay visible. In a mixed setup, the switch names the displays it affects.
- The hidden state has no permanent transparent hit-area window and runs no frame loop; global event monitoring and geometry checks trigger expansion.
- Uses one system material and switches to an opaque background when Reduce Transparency is enabled.
- The expanded island and shared glass surfaces (such as Command Palette and Quick Actions) follow Settings → General → Appearance in both Liquid Glass and Frosted Glass modes: Light mode transitions to a lighter off-white translucent bottom, while Dark mode transitions to a smoked gray bottom (with matching opaque gradients when Reduce Transparency is enabled).
- In Settings → General → Dynamic Island Style, “Seasonal, Festival & City Scenery” (off by default) adds compact, subtle corner accents on the expanded island that automatically follow the current season, global and local festivals, and app language (with live weather accents on the Settings search field and header when weather is enabled), staying still with Reduce Motion.
- The expanded island and shared glass surfaces (such as Command Palette and Quick Actions) follow Settings → General → Appearance in both Liquid Glass and Frosted Glass modes: Light mode transitions to a lighter off-white translucent bottom, while Dark mode transitions to a smoked gray bottom (with matching opaque gradients when Reduce Transparency is enabled).
- Detects a physical notch from the system safe area; external displays without one use an overlay with the same outline.

See the [architecture and performance design](mac/Docs/architecture.md) for the implementation trade-offs.

## Privacy and permissions

zisla requests a permission only when an enabled feature first needs it. You can disable modules in Settings and revoke authorization in macOS System Settings at any time. The ring in Settings → Permissions shows granted permissions out of the total.

| Scope | Boundary |
| --- | --- |
| AI activity | Reads only structured events and local activity metadata. Prompts and answer bodies are never read. |
| Clipboard and files | Clipboard history and Quick Actions are separate local switches; Quick Actions handles local clipboard link detection as well as completed browser downloads and received AirDrop files independently of the browser download progress switch. Recognition runs entirely on-device, and opening links or running actions happens only after an explicit click or trigger press. Handoff uses security-scoped bookmarks and does not copy the original file. |
| Notes, Mail, and voice | Notes and Mail use AppleScript/JXA with automation authorization. Voice records only while active; transcript organization sends text only to the selected local model, remote provider, or CLI profile. |
| Browser downloads and media | Uses macOS public file-progress information, MediaRemote metadata, and Core Audio output state. It does not read browser history databases. When synced lyrics are missing, it sends the current track title and artist to LRCLIB; if no matching track is found, it also queries NetEase Cloud Music, Kuwo Music, Kugou Music, and QQ Music for lyrics and full artist credits. System waveforms and application mixing process audio locally; recording saves audio only when the corresponding source is enabled. |
| Network | Weather, public-IP lookup, update mirror selection, downloads, enabled AI account-allowance checks, and dependency/CLI installation contact their services. Optional translation, voice cleanup, and recording AI edits use the selected provider or CLI. Apple speech recognition may use the network according to system and language support. |

### Permissions by feature

zisla requests the required authorization when a feature is first used. If you previously denied access, open the corresponding item in **System Settings > Privacy & Security** and allow `zisla`; item names may differ between macOS versions.

| Permission or system setting | When it is needed | Authorized scope |
| --- | --- | --- |
| Device Control and Data Access (shown as Accessibility on some versions) | Automatically inserting voice transcripts into the current app's text field | Reads and locates non-password input fields, then delivers the transcript through Accessibility APIs or `Cmd+V`. Without authorization, the transcript is still copied to the clipboard. |
| Microphone | Voice input or enabling the studio microphone | Captures the selected microphone for recording or enabled monitoring. |
| Speech Recognition | Converting recorded speech to text | Processes only actively recorded speech. Voice input requires both Microphone and Speech Recognition authorization. |
| Full Disk Access | Viewing mail while Mail.app is not running | Reads the local index in `~/Library/Mail` to show accounts, senders, subjects, summaries, timestamps, and read status. This Mail index access path requires authorization. |
| Automation | Reading, composing, replying to, marking, or deleting Mail.app messages; reading and writing Apple Notes | Allows zisla to control the corresponding system apps. Mail and Notes authorization can be revoked separately in System Settings. |
| Calendars; Reminders | Using the schedule module | Reads and manages calendar events and reminders with separate authorizations. |
| Location Services | Using current-location weather | Requests the current location once without continuous tracking. Manually added locations do not require location access. |
| Camera | Opening the mirror or enabling studio camera preview/recording | Uses the selected camera while the corresponding feature is active. |
| Input Monitoring | Keyboard sounds, typing statistics, keyboard cleaning, and modifier-only or mouse-side shortcuts | Observes events for the enabled feature; typing statistics remain local. Ordinary global shortcuts do not require this authorization. |
| Bluetooth | Viewing accessory battery levels under System → Battery | Reads only publicly available battery information for connected or paired devices. |
| Screen & System Audio Recording (shown as Screen Recording on older macOS versions) | Screenshots, window previews, recording, system-audio waveforms, and the application mixer | Reads screen images and selected audio sources. Recording saves enabled sources locally; the mixer needs macOS 14.4+. |
| Notifications | Using Pomodoro alerts | Plays one audible alert and shows a local notification when a timer ends. |
| User-selected folders (no manual authorization required) | File handoff, imports and exports, or choosing a download directory | The system file picker grants access to the selected directory. These features do not require Full Disk Access. |

Revoking a permission disables only the corresponding feature. If a feature remains unavailable after changing a setting, quit and reopen zisla, then try again.

The [macOS guide](mac/README.md#permissions-and-privacy) documents the complete permission and network behavior.

## Documentation

| Document | Purpose |
| --- | --- |
| [macOS development guide](mac/README.md) | Modules, AI integration, builds, tests, debug/release performance recording to JSONL, permissions, and system limitations. |
| [Website guide](web/README.md) | Local development, production builds, and current download links. |
| [Launch film guide](promo/README.md) | Remotion preview, rendering, compositions, soundtracks, and asset licenses. |
| [Architecture and performance design](mac/Docs/architecture.md) | Top-edge triggering, window behavior, concurrency, media, and download safety. |
| [CLI integration reference](mac/Docs/cli-reference.md) | `zislactl` providers, commands, fields, and exit codes. |
| [Signing and release design](mac/Docs/releasing.md) | Signing, notarization, DMGs, update channels, and release acceptance. |
| [Contributing guide](CONTRIBUTING.md) | Development environment, branches, commits, and pull request requirements. |

## Contributing

Issues and pull requests are welcome. Read the [contributing guide](CONTRIBUTING.md) first. Report security issues privately through [GitHub Security Advisories](https://github.com/wzz6423/zisla/security/advisories/new) rather than opening a public issue.

## License

[PolyForm Noncommercial License 1.0.0](LICENSE.md). Noncommercial use is permitted; selling this software, or any other commercial use, is not.
