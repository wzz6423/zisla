# zisla for macOS

**English** | [简体中文](README.zh-CN.md) | [Other languages](../docs/locales/README.md)

This directory contains zisla's macOS implementation. Move the pointer to the top center of the screen to expand the island; move it away to hide it. The app uses AppKit `NSPanel`, SwiftUI, and event-driven services without a permanent transparent hit-area window or a frame loop while hidden.

These features reflect the current source, including work not yet released. Check your installed version’s release notes for availability.

Swift targets, the bundle ID, local data directory, and `zislactl` all use the zisla identifier. Upgrades migrate local data and preferences from earlier versions automatically.

macOS 14 and later are supported. macOS 26 uses Liquid Glass; macOS 14/15 fall back to the native system material.

When Settings opens, a thin scrollbar appears if the sidebar content exceeds the visible area. It stays hidden when all sidebar content fits. Choose Quit at the bottom of the Settings sidebar. Pending typing statistics and Daily Briefing activity are saved before closing. If saving fails, the app stays open so you can retry.

## Features

### 12 island modules

Select Global and China independently on the same Qoder row. Each website credential keeps its title, input and actions on one line. As you scroll, expanded rows shrink slightly at the top and grow at the bottom. Reduce Motion turns off these scroll effects.

| Module | Implemented capabilities |
| --- | --- |
| Home | Summarizes the current Pomodoro timer, first active AI task, native downloads, and multiple browser download progresses on demand. |
| Keyboard sounds and stats | 20 built-in keyboard voices; independently switch local typing statistics, trends, application timeline, and per-key heatmap. |
| Handoff | Drag files, media, or links to the top trigger area to keep them in the handoff tray, reveal them in Finder, or open the system share menu. Stashed screenshots have blue, double-width cards and their own category, with image copy, PNG export, and deletion. Compress selected files and folders to ZIP, resize or convert selected images in Image Tools and return successful outputs to the tray, or import selected images, video and audio into the recording media library while keeping its current project and timeline. Smart Redaction finds selected sensitive text on this Mac and covers it with blur or mosaic. Adjust the strength; blur starts at medium. Review marks before sharing. Mosaic replaces covered areas with opaque synthetic blocks instead of sampling original pixels. |
| Clipboard | Stores a searchable local history, filters by image, URL, and file, and marks favorites; history and Quick Actions (including local link detection) are independent switches. New history images are queued for on-device text recognition; search their text to find the original image, or right-click an image to recognize or copy its text. Running recognition can be cancelled; background recognition does not copy text automatically. |
| AI monitoring | Aggregates activity tasks, status, token trends, contribution heatmaps, and side notices from supported CLIs, desktop apps, and IDEs. Settings → AI → Activity and Usage Monitoring lists only detected agents. Each provider switch controls its activity and usage collection; turning off AI monitoring stops background work. Detection reads existing local agent paths. After its first 168-day import, Grok Build reads incrementally with a 24-hour overlap. Caches have fixed bounds. |
| Downloads | Uses `yt-dlp` for video and audio; without `ffmpeg`, AVFoundation wraps compatible tracks and a read-only Bilibili fallback is available. Downloads show percentage progress and a water-ripple animation on completion. |
| Schedule | Shows weather for the current location and up to six saved locations; view, create, and delete calendar events and reminders and mark reminders complete. The weather list shows its update time to the left of the refresh button in the header. Incomplete weather is supplemented from other sources using the most complete result; available partial data is retained when the rest cannot be fetched. |
| Mail | Reads selected Mail.app accounts to view inboxes, mark messages read, reply, compose, and move messages to the trash. The inbox refreshes in the background every 5 minutes. Bulk marking applies to messages already shown in the current list. The mail list scrolls vertically only; long senders, subjects, and previews are truncated at the end. The scrollbar stays visible when the list can scroll, without changing row widths. If the selected message is still in the list, reopening the island returns to it. |
| Notes | Uses Apple Notes as the sole data source for viewing, editing, creating, and deleting Markdown notes with live preview and automatic write-back. |
| Application volume mixer | On macOS 14.4+, adjust and mute each playing application and remember its volume; requires System Audio Recording permission. |
| Utilities | Provides a Pomodoro timer that plays one audible alert and shows a local notification when a session ends, keep-awake mode, idle-sleep prevention, screen and keyboard cleaning, teleprompter, camera mirror, and confirmed trash emptying. Timer names apply only to the current session and return to the default when it ends or is canceled. In the collapsed island, a sun means the display stays on and a laptop means idle sleep is blocked. Keep Display Awake disables the system sleep setting when turned on and re-enables it when turned off and no Timed Keep Awake session is active. When you quit zisla with this feature on, system sleep remains disabled. To restore normal sleep after reopening zisla, turn the feature off directly. Settings → Features → Tools and monitoring. Enable “Toolbox” to use “Timed Keep Awake”; it has no separate switch. Open Toolbox and click “Timed Keep Awake”. Set the duration and click “Start”. The default is 30 minutes. Check the time left in Toolbox. When you turn off “Keep Display Awake”, the timer still keeps the display on and prevents sleep while idle or with the lid closed. Click × to end it early, or wait for it to expire. Grant administrator approval if asked. The built-in display may turn off when the lid is closed. The timer restores any sleep setting it changed when it expires, is canceled, is switched off, or when you quit zisla if Keep Display Awake is off. |
| System | Shows CPU, GPU, memory, disk, network, temperature, and fan status; releases memory and scans caches, logs, and temporary data that are safe to remove; also includes battery health and accessory levels. History charts load the selected date range; exports retain the complete archive.  Configure automatic power switching in Settings → System Status and Cleanup → Power Mode. |

Like the mirror, the teleprompter closes with the × button in the top-right corner. Closing either tool fades its content out and the island content in while the surface stays horizontally centered as its width and height change. With Reduce Motion enabled, the content switches immediately. Both the Toolbox and Recording Studio teleprompters also support optional Voice Follow in three modes from the mode selector beside the follow button: Voice Only, Voice + Lip Reading, and Lip Reading Only. Audio modes use system dictation with contextual script boosting on macOS 26+ (falling back automatically to `SFSpeechRecognizer`), apply Traditional-to-Simplified normalization, Mandarin Pinyin homophone and fuzzy matching, progressive recovery for long scripts, and seamless auto-restart across session boundaries; Lip Reading modes reuse LipSense with a rolling camera window (falling back to audio only if LipSense is disabled, missing a model, or camera access is denied in combined mode). Required Microphone, Speech Recognition, or Camera permissions are requested only when starting the selected mode, and audio or video is never saved. Enabling Voice Follow pauses fixed-speed auto-scroll and vice versa, pauses automatically on silence, honors Reduce Motion, and re-anchors to your visible line only on genuine manual scrolling.

**System audio and video controls**

Settings → System Audio and Video Settings

The switches default to on. Use Settings → Features → App Volume Mixer to turn the whole feature on or off. Use this page to manage each control, including App Volume. Enable DDC/CI in the external display’s menu. The mixer shows only the brightness and speaker volume controls that the display and its connection report. Under Display Style, choose Collapsed or Compact Expanded for the volume and brightness indicator. Keyboard backlight and Caps Lock feedback have separate switches. macOS handles keys when the island indicator is unavailable. Each app uses one row for its icon, name, volume slider and mute button. External displays put volume on the left and brightness on the right. Volume and brightness feedback follows the “Temporary tip” priority. It temporarily replaces lower-priority collapsed content on the target display and restores it when the feedback ends. Both Notch Mode and Dynamic Island Mode are supported.

Press Control–Option–Command–X to toggle microphone mute. Record a new shortcut in the same settings section. Saved shortcuts are preserved. Replacing the system volume and brightness HUD requires Input Monitoring and Accessibility. Keyboard feedback requires Input Monitoring. App volume mixing uses System Audio Recording. View permission status and open System Settings from Settings → Permissions. The ring in Settings → Permissions shows granted permissions out of the total. Camera and microphone use alerts appear in the collapsed island. Device-use alerts read only activity state. A red slashed microphone shows confirmed mute on the default input. With the mixer open and microphone mute control enabled, existing microphone permission enables a horizontal volume meter that fills with speech loudness and keeps unreached ticks gray. Capture stops when the page closes, the control is disabled, the microphone is muted, the screen locks, or permission is revoked. No audio is saved. The meter fills the available row width with narrow ticks. Use the microphone icon to mute or unmute. The microphone-use alert shows a white icon on the left and only “In Use” on the right, without a close button. Brief activity-state interruptions do not repeat the alert. When the island is expanded, mute and unmute feedback appears inside it. The microphone indicator shows input status: off when muted and on when unmuted.

When another app uses the microphone while it is muted, the island briefly shows the muted microphone status. Requires macOS 14.4+.

Keyboard backlight changes show its brightness in the island. Requires a keyboard with a readable backlight level. Toggling Caps Lock shows its on or off state in the island.
- “Mirror System Notifications” (off by default, under Settings → Info → Other) mirrors macOS notification banners from other apps into the Dynamic Island using event-driven Accessibility access without polling. Click the notice to open its source app, or press × to dismiss it; Zisla’s own alerts are excluded. Expanded Home keeps recent notifications for 30 minutes (paused while expanded), stacks and expands same-source alerts, and adds a one-click Clear All button to the Home toolbar.

### LAN Transfer

1. LAN Transfer is on by default. You can turn it off in Settings → Info → Other → Shelf. On the Shelf, right-click a file, folder, or stashed screenshot, or use Actions after selecting several. Choose LAN Transfer, enter how long the link should last, from 1 to 60 minutes (10 by default), and click Start Sharing. The sharing window opens centered on the display under the pointer and stays centered as its content resizes.
2. Click Copy Link to share the URL. On an iPhone, Android device, or Windows PC on the same trusted local network, scan the QR code or open the copied link in a browser, then click Download. A folder or multiple items download as a ZIP.

You can reuse the link until it expires. Disconnecting either device from the local network makes the link unreachable. If both devices reconnect before expiry and the Mac keeps the same address, the link can work again. Use the title-bar close button, press Esc, or turn off LAN Transfer to revoke the link. Files travel over unencrypted HTTP.

### Sequential Paste

Collect text, images, and files with duplicates, then paste them one at a time in copy order. Sequential Paste is off by default. When collection stops and after each paste, the Dynamic Island previews the next item and shows the remaining count.

Enable Sequential Paste in Settings → Features → Media and files. Customize its shortcuts in Settings → Info → Other.

1. Press the Start or Stop Collecting shortcut once, or choose Start Collecting from the zisla menu bar icon.
2. Copy the items in order, then press the same shortcut again or finish collecting from the menu bar. The Dynamic Island confirms when collection starts, when each item joins the queue, and when collection stops.
3. Focus a destination that supports Paste and choose Paste Next from the menu bar or press its shortcut once per item. Use the menu bar or your Clear Queue shortcut to clear remaining items.

Start or Stop Collecting defaults to ⌃⇧⌘D, Paste Next to ⌃⇧⌘P, and Clear Queue to ⌃⇧⌘R. Each shortcut requires Control, Shift, Command, and an available letter key, and can be cleared anytime. Invalid, conflicting, or unavailable shortcuts are cleared automatically and reported in the Dynamic Island. Command+V remains the system paste shortcut. Pasting requires macOS Accessibility access. Command+V pastes into the current input, including password fields and custom editors. Collection skips source apps excluded in Quick Actions and copies marked private or transient.

Quick Actions for copied content pause during collection and resume with the next copy after collection ends. The queue lives in memory. Turning off the feature clears it. If the target or clipboard changes before submission, or submission fails, the item stays queued for retry. A new copy takes precedence over restoring the clipboard. Copies overwritten between clipboard checks cannot be recovered.

### Cross-module capabilities

- **Desktop Pins** — Settings → Features → Window → Desktop Pins. Right-click an item in Shelf, Clipboard history, Quick Notes, or Calendar Events and choose Pin to Desktop. Drag the card by its header. Drag the bottom-right handle or a card edge to resize the card. Images keep their original proportions. Drag a pinned file from its preview to Finder or another app. Select text in the card and press Command+C to copy it. Click a card to highlight it. Click an empty area of the desktop to highlight all cards. With transparency enabled, cards use Liquid Glass on macOS 26 or later and frosted glass on earlier versions when you return to an app window. Compact previews show the beginning and end of long text. Click the card and scroll inside it to read the full text. Choose Edit to edit the full content. When editing text on a card, press Command+S or Command+Return to save or Esc to cancel. Copy with Command+C and paste with Command+V. Undo with Command+Z and redo with Command+Shift+Z. Choose Always on top to keep a card in front of app windows. Choose Unpin from top to return it to the desktop. Choose Close to remove a card. Turn off Desktop Pins to hide all cards. Turning it on again restores them. Press Command+W to close the card. Saving changes to a clipboard card updates the card and adds a new history entry. Shelf text, Quick Notes, and calendar edits save to the original item. Images, videos, and other files are read-only.
- **Now Playing:** MediaRemote shows artwork, title, progress, scrolling lyrics, and controls, including skip backward/forward buttons (15 s by default; choose 5, 10, 15, 30, 60 s, or Off in Settings → System Information → Skip Interval), separate shuffle and repeat buttons when reported, and a native MediaRemote playback speed selector (`1x`/`2x` via MediaRemote Adapter, `0.75x`–`2x` on direct MediaRemote, with no AppleScript fallback) for browsers, Apple Podcasts, QuickTime Player, IINA, video sources, or players reporting a non-`1x` rate; Core Audio identifies the actual audio source as a fallback. Paused, stopped, and muted sources are hidden. Collapsed detailed mode falls back to compact mode when synced lyrics are unavailable (including video). When global MediaRemote metadata is unavailable or points to another app, zisla queries the active audio app by bundle identifier to show its playing content title before falling back to the app name.
- **Bluetooth audio & Lock Screen polish:** CPU → Device Battery offers quick Connect/Disconnect actions and runtime-detected AirPods listening modes (ANC, Transparency, Adaptive, Off) gated by Bluetooth permission with no extra polling. Settings → Notifications and Wellbeing adds independent Lock Screen toggles—available only when Lock Screen Info is enabled under Settings → Features → Info and Notifications—for the active Pomodoro timer card (on by default, omits custom timer names), privacy-safe AI task status summary pill (off by default, shows provider icon, status, and count only), and connected Bluetooth accessory battery badges (on by default).
- **Browser downloads:** Shows download source and progress for Safari, Chrome, Edge, Firefox, Brave, Vivaldi, Opera, and Arc in the home view, collapsed state, and side notices. A `.crdownload` file in the system temporary folder alone does not trigger a download card.
- **Voice input:** Supports toggle or push-to-talk shortcuts, custom global shortcuts, system speech recognition, local or remote transcript organization, an optional official **LipSense** plugin (`dev.zisla.lip-reading`, off by default, separate local English and Mandarin lip-reading models with INT8 ONNX inference and automatic idle unload after 30 s up to 5 min), and local recording history. Configure the shortcut and recording mode in Settings → Voice Input. Enable LipSense once in Settings → Plugins. The Voice Input page shows combination status and model controls. System speech recognition supports Chinese and English. LipSense offers lip-reading models for both English and Mandarin. The Mandarin model is about 1.1 GB and is licensed for non-commercial research only. For the lip-reading model and vocabulary, zisla tries ModelScope first if the Mac region is set to mainland China and Hugging Face elsewhere. If the first source fails, zisla tries the other. Download the model in Settings → Voice Input. The download continues when you close Settings. Follow its progress on a separate card on the Dynamic Island Home page. In Settings → Voice Input, choose a recognition language or follow the system. Download each lip-reading model separately. When the matching model is installed and camera access is granted, LipSense combines audio and lip reading in global voice input, Glider, and Luma / Orbit. When LipSense is enabled, Settings → Voice Input also offers the default recognition mode (Audio + Lip reading / Voice only / Lip reading only) and optional dedicated shortcuts for combined, voice-only, and lip-reading-only input. The Mandarin weights are for non-commercial research only. It also supports Direct Voice Translation (with a target language and a dedicated shortcut defaulting to ⌥T; uses a configured voice cleanup model when available and automatically falls back to built-in/system translation otherwise, shows a translation badge on the Dynamic Island, and keeps both raw and translated text in history) and Per-App Style rules (nested under Voice Cleanup Model when an AI cleanup model is selected; matches the frontmost app bundle identifier at recording start with Faithful, Casual Chat, Formal Email, Technical Code, Concise Note, or Custom presets capped at 300 characters as untrusted hints).
- **Quick Actions:** After every copy, a small island-style toast shows a rich preview and smart next actions — open links, reveal files in Finder, search (engine selectable), translate, calculate, create calendar events from recognized dates, and save long text or images. After a browser download completes or an AirDrop file is received, the same shortcut can open the containing folder; this is controlled by Quick Actions independently of browser download progress. Recognizes URLs, file paths, emails, phone numbers, CSS colors with live swatches, arithmetic, dates and times, text in a non-system language, code snippets, plain text with counts, images with thumbnails, and file references. Triggers: action buttons, the additional default Command+N shortcut, or a configured modifier-key/mouse-side trigger. Also offers a hold-left + right-click quick-copy mouse gesture (off by default), an app blacklist, per-type recognition switches, and a lightweight reminder mode.
  “Notify When macOS Cannot Open an App” is on by default and requires Accessibility permission.
  Choose a search engine in Settings → Quick Actions → Search Engine. The default search engine is Yuanbao Search when the macOS region is mainland China and Google elsewhere. Upgrades keep the saved search engine.
  Quick Actions can match copied text against Quick Notes and clipboard history (excluding exact self-matches) using your chosen Match Priority in Settings → Quick Actions (Quick Notes First or Clipboard First). The default action copies the matched entry back to the clipboard without re-triggering Quick Actions, so you can paste it where needed.
- **CLI and Skills management:** Detects, installs, updates, and removes common AI CLIs and manages local Skills from Settings.
- **Desktop pets:** In Settings → Pet, preview built-in or imported pets. Fixed Pet keeps one pet. Random Rotation draws from all pets unless you narrow the Random Pool. By default it picks at local midnight. Set Rotation Interval to Custom for a timer from 1 second to 99:59:59, initially set to 1 hour. Place your pet on either side of the island. When you expand the island on one display, pets on the other displays stay in place. Review a first-frame preview before importing a pet. Pets stay visible in a 6-column grid, with imported pets first and vertical scrolling inside a 300-point-high area. Import pets from the top of this area and remove imported pets from their cards. Selected cards use the same neutral Liquid Glass surface as Appearance settings. The internal scrollbar stays visible, and the top and bottom edges use the settings page fade and scale effects. In Random Rotation, Rotation Interval sits directly below Pet Mode, followed by the side selector. In Random Rotation, Select All becomes Deselect All once every pet is selected. Clearing the pool hides the pet until you select one again.
- **Updates:** The selected Release or Preview channel resolves the public egress country code once per app run. `CN` checks its signed Gitee appcast first and retries GitHub once; other country codes check GitHub first and retry Gitee once. An unavailable lookup preserves the Gitee-first order. Sparkle then downloads, verifies, installs, and relaunches updates. Changing the channel applies to both automatic and manual checks. Automatic app and CLI version checks run daily through one shared CLI schedule. Manual checks remain available. Settings → Feedback & Updates brings feedback, GitHub and Gitee links, update policy, version information and update actions together. Read the release-notes timeline on this page, with 3 versions per page and text in the selected language from all 17 languages. A completed update gives a brief notification; open this page to read the notes, and no release-notes window opens automatically at startup. Cancel the download with ×. When the update is ready, choose “Restart to finish updating”. Choose “Check for Updates” in the compact control on this page, then “Download update” if a new version is found; checking, download progress and restart stay on this page without separate update windows.
- **Appearance and interaction:** Settings can follow the system, light, or dark appearance. The island supports transparent or frosted surfaces, pinned expansion, multiple displays, Spaces, and external displays without a notch. With a browser in full screen, hover over the island to expand it in the same Space. “Collapsed Floating Islands” is off by default. At the notch or camera position, temporary tips, quotas and download progress appear in side capsules. Each side holds at most one capsule; microphone mute is a temporary tip that follows transient-reminder priority and automatically withdraws after the existing feedback duration. A muted device has no permanent icon. Long-running AI tasks and media stay in the main island. Both quota styles center the provider’s own icon inside the ring. Compact shows the ring and icon; Detailed adds values. The pet moves outward on its occupied side. Capsules split and merge with an iPhone-style motion along bridges that taper from the thicker main-island end toward the capsule, mirrored on both sides, and remain visible in screenshots. All floating islands and temporary bridges inherit the selected collapsed material—Black, Frosted Glass or Liquid Glass—including each display’s material choice.
- In Settings → General → Dynamic Island Style, zisla Style offers Skeuomorphic or Flat (default); Skeuomorphic provides a mechanical timer with a graduated metal drum and fixed pointer, set by dragging or scrolling, while keeping clean island button shapes with subtle glass shading, hover and active luminous accents, and a recessed pressed state; highlights remain subdued. The drum cannot change the duration while the timer is running or paused. Clean Screen spreads black from the click to full screen (instant with Reduce Motion); Skeuomorphic Keep Display Awake keeps the sun icon and label on the left and a diffused golden light flow on the right, flowing gently only while enabled and staying still with Reduce Motion. In the Skeuomorphic Toolbox, screen-cleaning, keyboard-cleaning, junk-cleanup and Trash icons stay pure white at rest. Screen, keyboard and Trash icon interiors remain transparent until hover, activation or animation.
- **Defaults:** New installations enable feature modules by default. Each feature, collapsed-state indicator, side notice, menu-bar metric, and update behavior can be adjusted independently; existing installations keep their current configuration.
- When multiple displays are connected, Settings → General → Display Modes lets you choose Dynamic Island Mode (camera or custom position), Notch Mode, or Hide on This Display for each screen. With one screen, this setting is hidden and the global appearance applies; reconnecting restores each display’s saved configuration. Expanding the island, opening Quick Actions, recording, or showing a temporary message affects only that display. Choose where activity notifications appear independently of the island layout. Choose Black, Frosted Glass or Liquid Glass independently for each visible display’s collapsed island. Displays without a material selection use the global material.
- In Settings → Notifications and Wellbeing, turn on “Show Island When Idle” for an island using the selected collapsed material between activities in Notch Mode or at Camera Position. Turn it off to hide the idle island. Custom-position islands stay visible. In a mixed setup, the switch names the displays it affects.

### Standalone tools and workflows

Image, PDF and audio tasks show operation-specific animations: a closing lock for encryption, a stamp for watermarks, contracting content for file compression, and changing waveforms for audio edits. Progress counts remain visible. Reduce Motion keeps the illustration still. Run `ZISLA_DEBUG_MOTION=processing make update` from the repository root to open Settings with Image Tools selected. Every operation shows its processing animation while its tool page is selected. Switch between Image Tools, PDF Tools and Audio Tools in Settings to inspect all 49 animations. The preview does not process files. Run `make update` without the variable to return to normal behavior.

- **Plugins:** Open Settings → Plugins to filter official and third-party entries by source or category, search by name, ID, URL, summary, tags, or capabilities, and open a detail sheet with metadata and license links. Maintain the catalog in `mac/Resources/PluginDirectory.json` (optional `summary`, `category`, `tags`, and `capabilities` remain backward compatible with `schemaVersion: 1`). To import a local third-party test package, choose a folder or ZIP, or drag it into the section. Use Try to display its manifest message or Delete to remove its local registration. Place `plugin.json` at the folder root. A ZIP can contain the manifest at its root or inside one enclosing folder. Third-party plugins linking to GitHub, Gitee, GitLab, Codeberg, Bitbucket, or GitCode repositories show a Star guide button next to their actions that opens the plugin's repository link.
- **Live Activity (official plugin, off by default):** Enable **Live Activity** under Settings → Plugins (`Developer` category) to open its dedicated settings page (`Settings → Plugins → Live Activity`), which provides the opt-in loopback-only (`127.0.0.1`) HTTP API toggle, bearer token show/copy/rotate controls, and a collapsible Connection Guide with the `0600` Unix socket path and copyable bundled `zislactl` / `curl` examples.
- **Glider (official plugin, off by default):** Open Settings → Plugins to enable Glider (temporary name). The default shortcuts are ⌃⇧A for voice, ⌃⇧B for text, and ⌃⇧C to select a target. The input field appears centered below the Dynamic Island. The input field predicts your next action from local context and history; press Tab to fill it in. On a Mac with Apple silicon running macOS 27 or later, download Qwen3-VL 2B in Settings → Glider. Each download has its own progress card on the Dynamic Island Home page. Glider opens the app you name and checks the target window’s image and accessible controls before each step. Check Glider’s status in AI Info → Run task. Use voice (`⌘D` while the panel is focused) or text with a vision-capable local model or API-key channel to guide or operate your Mac. Requires Screen Recording and Accessibility permissions. The model receives images of the target window only. Image requests block HTTP redirects, sensitive actions pause for confirmation by default, and pressing Esc once closes Glider and stops the task only while the Glider panel has keyboard focus. Off by default. Uses the official ID `dev.wzz.zisla.desktop-assistant`, which local manifests cannot override. Action speed supports Deliberate, Balanced (default), and Fast. Glider keeps running while you use other apps. Esc stops the task only while the Glider panel has keyboard focus. Voice input is transcript-only and does not save audio files. Supported protocols are OpenAI compatible, OpenAI Responses, Anthropic-Compatible, and Gemini-Compatible. Sensitive actions (such as sending, submitting, deleting, purchasing, sharing, terminal/settings/passwords apps, return/delete/save/close keys, drags, or model-flagged steps) wait for confirmation. Tasks also stop on Secure Input, screen lock, sleep, or display changes. The floating bar excludes Zisla itself from capture. Enabled plugins with settings appear under a Plugins group below Others. Under “Action approval”, choose “Smart approval” (the default) or “Act directly”. Voice turns wait for a brief pause to finish transcription before sending, and keep listening for the next voice command after a turn finishes until you stop or close Glider.
  - “Show Action Cursor” (`showCursor`) is on by default. It marks the target and current step. The overlay stays out of screenshots and disappears on stop, Esc, or Secure Input.
  - In apps that support background actions, Glider sends input only to the verified target without moving your mouse pointer. It stops if it cannot verify the target.
  - Select a target and enter “click here 10 times” or “keep clicking here”. While Glider clicks, enter a new instruction or use “pause”, “resume” or “stop”. If you start by voice, Glider keeps listening during clicks. Collapse the panel to mute it.
  - In Glider settings, click “Import Skill” and choose a file (`.md`/`.markdown`/`.txt`) or folder. Enable, disable, or delete each skill separately. To limit a skill to specific apps, list app names or bundle IDs under `apps` in the optional YAML header. A blank list applies to all apps. Skills provide tips only. Safety, privacy, and review rules still apply.
  - In Glider settings, add `.app` bundles under “Blocked apps” to prevent Glider from capturing, launching, or controlling them (matched case-insensitively by bundle ID).
- **Luma · Agent Chat** (`dev.zisla.agent-chat`) Official plugin, off by default. Enable it in Settings → Plugins, then open it from the Luma page on the Dynamic Island or Command Palette. Tools run automatically with an expandable timeline showing inputs and results; when a task needs desktop control, `operate_mac` automatically calls Glider if enabled and configured, following the chat’s permission mode, and tune thinking effort (or off), context window size and 3-tier permission modes (Ask Every Time / Auto-Approve / Full Access) per chat. Right-click a chat to rename it, group it by Finder folder path or archive it, and restore or delete it under “Archived chats”. Powered 100% by self-implemented Swift HTTP, supporting local models, 4 remote protocols (OpenAI compatible, OpenAI Responses, Anthropic-Compatible, Gemini-Compatible) with a Magpie-style provider editor (protocol detection, probe model, per-model testing, multi-model list, custom/fetched icon, show/hide API key, discovered context windows), and CC Switch (port 15721) or magpie (port 3425) local gateways (refresh or enter a model manually; Zisla does not copy gateway credentials). Automations (scheduled tasks) are accessible from the Luma sidebar, supporting one-time, interval (every N minutes), daily, and weekly schedules with per-task model, permission mode, enable/disable toggle, Run Now, and dedicated chat thread history (saved in `Luma/sessions.json`). Chats and archives are saved on this Mac. Select message text to comment or reply, fork from a turn, and paste or attach images and files. The new chat shortcut (default: ⌃⇧N) expands the Dynamic Island and opens the new chat in Luma. Choose the model below the input field. Use + on the left for attachments, App Snapshot, and Pick Snapshot (Glider-style snapping picker), and the microphone next to Send for dictation (⌘D). Default App Snapshot shortcuts: triple-press U for Luma and triple-press R for Orbit. Re-record them in Luma or Orbit settings (a single plain key triple-taps, a single modifier key double-taps, and a key combination fires on press; single-key shortcuts need Input Monitoring access, and pressed keys are still typed into the front app). Captures need Screen Recording access, and Accessibility text requires Accessibility access. The field grows from 1 to 5 lines, then scrolls internally.
- **Orbit · Desktop assistants (temporary name)** (`dev.zisla.orbit`) Official plugin, off by default. Enable it in Settings → Plugins (Orbit has no separate Settings page or archive action), then open Orbit on the Dynamic Island to create Bots using official (offline official.json) or third-party (third-party.json) presets. Each Bot keeps one long-term conversation, editable persistent Long-term memory (also updatable via `update_memory`), and a built-in or custom image/GIF avatar (animates while working, respects Reduce Motion), plus collapsible sidebar groups (create, rename, delete, move to group; deleting a group ungroups its Bots without deleting them), voice chat, meeting note drafts, attachments, App Snapshot / Pick Snapshot (Glider-style snapping picker; default: triple-press U for Luma and R for Orbit; configurable in Luma or Orbit settings where a single plain key triple-taps and a single modifier key double-taps with Input Monitoring access while keys are still typed into the front app, and a combo fires on press; Screen Recording and Accessibility permissions apply), and one-time or daily scheduled tasks. Delete confirmation uses a modal alert. Saved locally in SQLite at Orbit/bots.sqlite, separately from Luma. Each Bot supports thinking effort (or off), context window size, and 3-tier permission modes (Ask Every Time / Auto-Approve / Full Access), automatically invoking `operate_mac` via Glider when enabled and configured or built-in Computer Use when Glider is off. Add custom presets in ~/Library/Application Support/zisla/Orbit/bots/third-party.json pointing to relative or direct HTTPS .md files, then click Refresh in the editor; remote files load only on selection. [Guide](https://wzz6423.github.io/zisla/help.html?lang=en#guide-orbit)
- **Beam** (`dev.zisla.cloud-share`) Official plugin, off by default. Enable it in Settings → Plugins to add a Beam action beside LAN Transfer in the Shelf right-click and multi-select menus. Upload files (or auto-cleaned temporary ZIP archives for folders/multi-select) to your own S3-compatible / Cloudflare R2 bucket via pure Swift AWS SigV4 (HTTPS only, redirects blocked, Secret Access Key stored exclusively in macOS Keychain, optional custom CDN URL or 15m/1h/24h/7d presigned GET links — which include the non-secret Access Key ID in local history when no custom CDN is set — and remote delete), then copy the link or scan the QR code. No central server. Single-PUT uploads are capped at 5 GiB and S3 / R2 credentials are stored atomically in a single Keychain item.
- **Harbor** (`dev.zisla.dev-ports`) Official plugin, off by default. Enable it in Settings → Plugins to inspect local dev server listening TCP ports via native Darwin `libproc` (no subprocess or shell) with framework/runtime hints (Next.js, Vite, Node.js, Bun, Deno, Python/Uvicorn/Django/Flask, Ruby/Rails, Go, Rust, Swift, Docker, Java, PHP, PostgreSQL, Redis), search/filter, open the loopback URL (`http://127.0.0.1:<port>`, `http://[::1]:<port>`, or `http://localhost:<port>`), copy URL, reveal verified project folders in Finder, and stop same-UID user processes with a confirmation alert, PID/process safety guards, and post-signal port-closure polling. Configure port range (default `1024–65535`), ignored ports, Show System Ports (default off), and Show Port Count When Collapsed (default off) in Settings → Harbor. Background refresh runs every 15 seconds while the panel or collapsed badge is active, with a manual refresh button in the panel.
- **Relay** (`dev.zisla.shortcuts-panel`) Official plugin, off by default. Enable it in Settings → Plugins; opening Settings → Relay or the island module (`plugin:dev.zisla.shortcuts-panel`, large layout) automatically loads Apple Shortcuts once (never run at launch or while disabled), with manual Refresh available. Pin, unpin, reorder via drag or up/down buttons, customize each pinned shortcut's SF Symbol and accent color, filter pins with quick search in a two-column list layout, and run shortcuts asynchronously via a pseudo-terminal (`isatty` on stdin/stdout) with a spinner, duplicate-launch guard, missing-shortcut handling, dismissible run-error banner, and transient collapsed-island running/completed/error notices. Pinned configuration persists atomically in `~/Library/Application Support/zisla/ShortcutsPanel/pins.json` (legacy `layout` keys are ignored on decode).
- **Invert** (`dev.zisla.scroll-reverser`) Official plugin, off by default. Enable it in Settings → Plugins to independently reverse vertical and horizontal scrolling for discrete mouse wheels and continuous trackpads/Magic Mouse, with per-app exclusions matched against the target window's PID (falling back to the frontmost app, case-insensitive bundle ID) and an inline warning banner shown only when Accessibility permission is missing or tap startup fails. Permissions are requested only when you enable the plugin or click Open System Settings.
- **Recording studio:** Open it from the menu bar or Settings. Record a display, window, or region with optional system audio, microphone, and camera. Edit video, audio, images, and text across tracks, including captions, zooms, animations, portrait and voice effects; preview before exporting video, GIF, Live Photo, or audio. Some formats require FFmpeg; HDR recording depends on device support. Import images, video and audio from the shelf into the media library while keeping the current project and timeline. In the studio timeline, Delete/Forward Delete/Command+Delete removes selected clips; Command+A selects all, Command+C copies, Command+X cuts, Command+V pastes, Command+Z undoes, and Command+Shift+Z redoes. Command+S saves the project. Editing shortcuts act on text while a text field has focus. Command-click toggles a clip’s selection.
  Open the teleprompter on the capture bar and type or paste your script. Drag the top handle to move it or the edges to resize it. Hover to adjust speed, font size, line spacing and text or background opacity, center the text or mirror it horizontally. To include the panel in this display or region recording, select “Record Teleprompter” before you start. It is off by default.
- **Image, audio, and PDF tools:** Open the standalone tools from Settings. Images have 9 local operations and batch/ZIP export. Audio has 27 operations including mixing, LUFS normalization, and noise processing, and requires FFmpeg and ffprobe. Scroll the audio operation list to see its labels and icons shrink near the top and grow near the bottom. PDF has 13 operations; Office conversion requires LibreOffice or OpenOffice. In Image Tools or PDF Tools, choose Add watermark, select text or an image, then use single placement or full-page tiling. Adjust colour (text only), position (single placement), size, opacity, rotation and tile spacing, then export a separate file; PDF document text remains selectable. Watermark export preserves links within the PDF, including their target page, position and zoom.
- **Daily briefing:** Choose among 8 templates and select metrics in Settings, preview, then export PNG manually or at a daily time. Unavailable metrics are not presented as measured zero. Automatic export runs at the configured time and reuses existing system sampling events.
- **Window previews:** Hover the Dock or switch with Command+Tab, then click a preview to activate its window. Previews are ordered from oldest on the left to newest on the right, and hovering a Dock preview card temporarily peeks that window on screen before you click. Manage the feature and permissions in Settings.
- **Context notes and meetings:** Hold the configured note shortcut and shake the pointer to attach a note to a webpage, window, or desktop. Calendar events with meeting links show a countdown 10 minutes before starting; join, create a note, or link an existing note. Manage context notes on the shelf.
- **Shake to drop:** Shake the pointer while dragging files to reveal the drop target; switch this gesture independently in Settings.
- **Audio output and player preferences:** Choose an output device in the media area. Settings select an automatic source or preferred player, compact media layout, and ambient-sound stop conditions.
- **AI allowances and resets:** AI monitoring and Settings show supported account allowances, sampling times, reset times, and low-quota notices, including available 5h/7d windows and Grok Build USD budgets. These are separate from locally recorded token history. Antigravity’s Gemini and Claude/GPT pools have independent monitoring, display and alerts. Gemini App chat allowances use a web Cookie for a selected Google account; Gemini CLI remains separate. Token history includes usage saved in Antigravity’s local conversation databases. AI monitoring shows running Rakazo Desktop bots. Zisla imports the native installation’s saved token usage under Pi even when the desktop app is closed. Grok Build imports completed turns from ~/.grok/sessions. Both retain original dates and models without counting repeated scans again. “Low quota alerts” are temporary and close automatically. To keep quota visible, enable “Persistent quota information” in Settings → AI. This option is available for custom-position islands, and for Notch Mode or Camera Position with “Collapsed Floating Islands” enabled. Persistent quota remains enabled when AI tasks finish. Quota switches stay selectable without credentials; the provider status explains whether login or billing is required. Install the app or CLI before enabling monitoring. Save website Cookies before enabling the corresponding quota switch. Antigravity Gemini and Claude/GPT monitoring and display remain separate. For Gemini App, save a Cookie from gemini.google.com/usage for any Google account you want to monitor; Gemini CLI is independent. Delta and Zed share a budget for hosted models. Under “Zed / Delta”, save the Cookie from dashboard.zed.dev for the account you use in Delta. Saving a new Cookie replaces the previous one and sets the monitored account for both Zed and Delta. With quota monitoring off, Settings shows the detected sign-in status. GPT and Codex use the proxy in Settings → Network when enabled. Cursor appears as Grok Build and keeps its existing settings. Install or update Antigravity CLI (agy) separately from Gemini CLI. Check agy quotas under Antigravity. Copilot CLI and Qoder can use local sign-ins. Click the key icon to grant access for the selected account or region. Antigravity.app takes priority over Gemini.app when both are running, falling back to Gemini.app or agy CLI only when Antigravity.app is unavailable. Signed-in Google AI Ultra third-party monthly allowances appear separately as OpenCode · Gemini, Pi · Gemini, Hermes Agent · Gemini, omp · Gemini, OpenClaw · Gemini, and fx · Gemini (key authorization is supported when fx uses Keychain); Amp · Gemini has no verified local quota endpoint. Live Antigravity conversations (conversation_summaries.db, bubbling active subagents to their root chat) and OpenCode v2 sessions (session_v2) are monitored directly from local read-only SQLite databases.
- **Drop Presets** — Drop Presets are on by default. Configure them in Settings → Info → Other → Shelf. Name a preset and choose Copy to Folder, Move to Folder, Move to Trash, ZIP, image conversion, image resizing, audio conversion, or LAN Transfer. Choose a destination folder for file output. Drop files onto the preset in the shelf or shake window, or select shelf files and click the preset. Move and Trash accept original files only. Trash asks for confirmation, and successful moves or trash operations remove the shelf references. Resizing reduces images proportionally to the chosen longest edge, keeps smaller images at their original size, and saves PNG. Audio conversion uses the selected format, with M4A as the default. LAN Transfer opens its sharing window. Click Start Sharing there to create the link. Existing destination files are preserved by numbering new filenames. Image conversion and resizing require libvips from Dependency Components. Audio conversion requires FFmpeg and ffprobe.
- Click “Clear Shelf” on the shelf toolbar and confirm to remove all entries. Your original files stay in Finder.

- Command Palette is on by default. Manage its switch in Settings → Features → Window. Configure its shortcut and Apple Shortcuts on the last page in Settings → Info → Other. Saved choices and shortcuts are kept. Use ⇧⌘S by default, or record a different global shortcut such as ⌘K. Press this shortcut again or press Esc to close the command palette. Use ↑ and ↓ to move and Return to select. Search in any supported language or use Chinese pinyin, such as baochiliangping, bao chi liang ping, or the initials bclp. Select Keep Display Awake to open its switch in the Toolbox. Click × to clear the search and show the full list. The palette follows the island’s frosted or Liquid Glass setting, with a black top and a translucent bottom. To include the open palette in a screenshot, press the Zisla screenshot shortcut and drag around the palette. [Command Palette](https://wzz6423.github.io/zisla/help.html?lang=en#guide-command-palette) The × button stays visible when search is empty. Clearing keeps focus in the search field. In Settings → Info → Other, turn on Apple Shortcuts to list the shortcuts already on this Mac. Select a shortcut to run it.

- The expanded island and shared glass surfaces (such as Command Palette and Quick Actions) follow Settings → General → Appearance in both Liquid Glass and Frosted Glass modes: Light mode transitions to a lighter off-white translucent bottom, while Dark mode transitions to a smoked gray bottom (with matching opaque gradients when Reduce Transparency is enabled).
- In Settings → General → Dynamic Island Style, “Seasonal, Festival & City Scenery” (off by default) adds compact, subtle corner accents on the expanded island that automatically follow the current season, global and local festivals, and app language (with live weather accents on the Settings search field and header when weather is enabled), staying still with Reduce Motion.
- Under Settings → General → Trackpad Gestures, all three two-finger gestures are enabled by default and can be toggled individually: swipe left or right on the expanded header to switch enabled modules (RTL-aware), swipe horizontally on the collapsed media pill to skip tracks, and swipe horizontally on a collapsed transient notice or HUD to dismiss it immediately. Inner scrollable lists, sliders, and mechanical dials are never hijacked, and Reduce Motion is respected.

- The expanded island and shared glass surfaces (such as Command Palette and Quick Actions) follow Settings → General → Appearance in both Liquid Glass and Frosted Glass modes: Light mode transitions to a lighter off-white translucent bottom, while Dark mode transitions to a smoked gray bottom (with matching opaque gradients when Reduce Transparency is enabled).

- In Settings → AI → CLI and Skills, enable auto-updates for installed CLIs with supported version checks as needed. In Skills, select sync destinations and choose “Symlink” or “File copy”; use “Sync Skills Now” to refresh copies. CLI auto-updates and sync destinations are off in new configurations. The switches for sync destinations and discovered Skills are at the right edge of each row.
- Skills sync targets cover every managed Agent’s default user directory and remain off by default. GLM Coding shares Claude Code (~/.claude/skills). Grok uses ~/.grok/skills; OpenCode uses ~/.config/opencode/skills; Pi uses ~/.pi/agent/skills.
- In Settings → System Information, enable “Separate”, “Merged” (two rows), or both. “Combined Status Icon” groups battery, Wi-Fi and a live metric; click it to open system monitoring. Custom-position islands can show these icons instead of the menu bar.
- In Settings → Network, enable an http, https, socks5 or socks5h proxy for AI CLI commands and update checks, dependency components and recommended-tool management, and media downloads. Connection status tests the proxy host and port. GPT and Codex quota requests use this proxy when enabled.
- After copying a shell command, choose “Run in Foreground” for Terminal or iTerm, or “Run in Background” for silent execution. Copying alone does not execute it. Foreground execution may request Automation access.

### Quick Actions keyboard order

The Quick Actions popup assigns `Command+1` through `Command+9`, then `Command+0`, in the current action order. The additional default trigger for new configurations is `Command+N`, which runs the first action; `Command+Delete` dismisses the popup. Configure the trigger, mouse side button, and action order in Settings. Upgrades retain every explicitly saved combination, including the old `Command+1`, custom shortcuts, and cleared triggers; only new configurations or an absent trigger field adopt `Command+N`.

### Save locations

Settings → Save Location selects separate folders for downloads, screenshots, image tools, recordings, PDF, Quick Actions, and daily briefings. New configurations default to `~/Downloads` subfolders: `picture` for screenshots/images, `video` for recordings, `pdf`, `quick`, and `daily`. Audio tools use an export dialog to select a file or folder. Shelf files retain references to the originals; stashed screenshots and context-note state are managed locally under `~/Library/Application Support/zisla`, while recording projects use the recording folder. Quick Notes text lives in Apple Notes.

[User help and step-by-step guides](https://wzz6423.github.io/zisla/help.html?lang=en#help) — Entry points, steps, permissions and save locations are documented in the user help.

### Screenshot shortcuts and stashing

After pinning an image, start another screenshot and hover over the pin to snap the selection to its window.

Text recognition results leave space below the icon and on both sides, and wrap long lines. The dialog has a maximum height; longer results scroll vertically inside it. Copy preserves the complete text. The result icon has rounded corners. Scroll edges in OCR results and settings blur progressively; scroll to either end to read the first or last line clearly. Dynamic Island mail lists, note lists and note editors use the same soft scroll edges. Blurred text also fades smoothly into the background, without a visible divider or hard clipping. The transition is wider in note editors and also covers the top of every Dynamic Island page and both settings panes. OCR result windows open in the center of the current screen’s usable area. Screenshot window snapping also includes the zisla Settings window.

Arrows default to Tapered. The style picker shows Tapered on the left and Line on the right.

The screenshot toolbar's **Stash** action sits between **Pin** and **Copy**. It stores the final edited image, including annotations and completed scrolling captures, in the handoff tray without copying it to the clipboard. The PNG and capture metadata, including the original application and capture time, are stored locally in SQLite and survive app restarts. The **Stashed screenshots** category shows only these cards.

“Keep stashed screenshots editable” is on by default. Choose “Continue editing” on the screenshot’s shelf card. “Apply edits” updates the same item and keeps the editor open. When enabled, the original image and annotations stay on this Mac. Deleting the stashed screenshot also deletes them. Copy and export use the rendered PNG. Turning the setting off limits new stashes to PNG and keeps existing originals. Use “Eyedropper” to sample a color and copy its HEX code. The Dynamic Island shows “Copied to the clipboard” after copying an image or color.

**Highlighter** follows **Brush** and draws a translucent highlight; end lines and circular markers are kept by default and can be disabled in its menu. **Extract** follows **Blur** and supports macOS subject or background extraction, plus freehand selection of arbitrary areas. Multiple loops retain their combined areas, with Select All and Clear controls; unselected pixels become transparent and extraction can be undone. Screenshot corners default to a radius of 0. Drag the radius handle above the selection or use the **Corner radius** slider; the size badge shows `r`. PNG exports have transparent corners, and resetting the radius to 0 restores the original corner pixels. Open **Frame** in the toolbar to place screenshots inside six vector-rendered hardware frames—**MacBook Pro**, **MacBook Pro (Island)**, **MacBook Air**, **MacBook Neo**, **iMac**, and **Studio Display**—with model-specific Apple finishes (Space Black, Silver, Sky Blue, Midnight, Starlight, Blush, Citrus, Indigo, Blue, Purple, Pink, Orange, Yellow, and Green), a transparent default backdrop (plus solid colors and six studio gradients), and padding (0–160 pt, default 0 pt). The screen viewport adapts within authentic hardware aspect bounds—filling edge-to-edge for standard ratios and centering ultra-tall or ultra-wide captures inside a dark glass display—while keeping live preview and export aligned through the same CoreGraphics renderer. Changes support Undo/Redo, export through Copy/Save/Stash, remain editable in stashed screenshots, fall back non-RGB color spaces to sRGB, and cap huge outputs to prevent excessive memory use.

When selecting a screenshot, point to a color and press `C` to copy its HEX value; the color badge shows the shortcut. After copying, “Copied” temporarily replaces the hint, which then returns.

In the screenshot or image editor, select Rectangle or Highlighter. Press `Control+C` to toggle Smart region selection. Hover to preview text, links or rectangular areas detected on this Mac. Click a candidate. Drag from one line of text to another to follow the line breaks. Drag on the image to draw a simple rectangle when no text range is selected. The Corner radius control sits in the same row as color and line width in the Rectangle options. The default is square corners. The shape stays intact in PNG exports and editable stashes. After smart-selecting text, drag the two endpoint handles to adjust the range; they snap to text boundaries. Rectangles and ellipses start with a red border and transparent fill. Select the border or fill, then use a preset, the palette or the eyedropper. You can also drag the radius handle directly on a selected rectangle. Ellipses can be rotated with the rotation handle. Selecting an arrow loads its current line width; changing the slider updates the arrow immediately.

Open Blur in the screenshot editor toolbar, then choose Smart Redaction. The scan starts immediately. If the scan finds no matches, Smart Redaction stays selected and the screenshot stays unchanged. Filter matches under Categories on the right. Move or delete each mark separately. Select email, phone number, IP address, web address, payment card or access key. Choose Blur or Mosaic and adjust the strength. The fast text scan runs on this Mac and only when you start it. Text recognition can miss content, so review every mark before sharing. Copy and export use the rendered image. When editable stashing is enabled, the original image and annotations stay on this Mac. Mosaic replaces covered areas with opaque synthetic blocks instead of sampling original pixels.

| Context | Action | Default shortcut |
| --- | --- | --- |
| Global | Screenshot | `Control+1` |
| Global | Scrolling screenshot | `Control+2` |
| Screenshot editor | Pin | `Control+1` |
| Screenshot editor | Stash | `Control+2` |
| Screenshot editor | Rectangle | `Control+3` |
| Screenshot editor | Ellipse | `Control+4` |
| Screenshot editor | Brush | `Control+5` |
| Screenshot editor | Highlighter | `Control+6` |
| Screenshot editor | Arrow | `Control+7` |
| Screenshot editor | Number | `Control+8` |
| Screenshot editor | Text | `Control+9` |
| Screenshot editor | Blur | `Control+0` |
| Screenshot editor | Extraction | `Control+A` |
| Screenshot editor | Scrolling capture | `Control+B` |
| Screenshot editor | Smart region selection | `Control+C` |
| Screenshot editor | Copy | `Enter` |
| Screenshot editor | Save | `Command+S` |
| Screenshot editor | Undo | `Command+Z` |
| Screenshot editor | Redo | `Command+Shift+Z` |

Screenshot settings show and record the global and editor shortcuts. Copy, Save, Undo, and Redo are displayed but cannot be re-recorded. User-recorded shortcuts are retained when upgrading; Pin is an editor action rather than a separate global shortcut, while its menu entry remains available.

Default editor shortcuts follow toolbar order: `Control+1` through `Control+9`, then `Control+0`, `Control+A`, `Control+B`, and subsequent letters. Default allocation skips `Q`, `M`, `N`, and `W`: pressing Command by mistake could quit the app, minimize a window, open a new window, or close a window. User-recorded combinations are still allowed.

On upgrade, untouched legacy layouts, including the previous Pin/Stash layout, move to the defaults above once. If any screenshot shortcut was customized, the existing layout is kept; new actions choose an unused Control combination in the same safe order when their default conflicts. These initial combinations can also be re-recorded.

### Motion and interaction

Double-click the content of a clipboard-history item to copy it; a checkmark briefly appears on that row. A Force Touch trackpad may also provide haptic feedback. Adding or removing a favourite shows a brief confirmation at the top, even when the last favourite disappears. Quick Notes uses the Settings sidebar’s moving glass selection. Flat action buttons show a pressed background and shrink; unmuted mixer percentages use higher-contrast text. Clipboard filters sit in its title bar. In Liquid Glass mode, dragging uses the same chromatic refraction as Settings. Pages appear as the island expands, while module changes keep their slide and fade. A soft wave of color shows the direction of power flow. With Reduce Motion on, the battery power flow stays still while readings update, and flat buttons retain their pressed background without scaling. If a place-name lookup fails after positioning, weather keeps the coordinates; cancelling still stops the request. The scrollbar overlays the history without reserving a blank column when more items load. Changing pages returns the list to the top. Deleting one entry fades it out; Reduce Motion removes it immediately.

## Quick start

Unless a command says otherwise, run the SwiftPM and `Scripts/` commands below from the `mac/` directory.

### Environment

- macOS 14+ for running the app
- Use Xcode 27.2 (Swift 6.4.2 and the macOS 27.2 SDK) and the Metal Toolchain on an Apple silicon Mac to match CI builds and tests.
- Optional: `yt-dlp` and `ffmpeg`; Office-to-PDF conversion also requires LibreOffice or OpenOffice

If `xcrun --find metal` cannot find the compiler, run `xcodebuild -downloadComponent MetalToolchain`.

With Homebrew:

```bash
brew install yt-dlp ffmpeg
brew install --cask libreoffice
```

### Run from source

```bash
swift run zisla
```

The app starts as a menu-bar accessory. Move the pointer into the 6 px area at the top center of the current display to expand it, or choose “Show Island” from the menu bar icon.

To test a 5-second interval in a debug build, run `ZISLA_DEBUG_PET_ROTATION_SECONDS=5 make run` from the repository root, choose Random Rotation and include at least two pets. Run `make update` without the variable to restore the saved interval.

### Record app performance

Run from the repository root on macOS with Python 3. Start the debug app with `make run`, or open the installed release. When selecting by variant, the recorder writes `waiting` samples if no app matches and follows later launches and restarts.

```bash
python3 -B mac/Scripts/monitor-performance.py --variant debug --output ~/Desktop/zisla-debug.jsonl
python3 -B mac/Scripts/monitor-performance.py --variant release --interval 2 --samples 60 --output ~/Desktop/zisla-release.jsonl
```

Omit `--variant` for both builds. `--pid 12345` selects a running, readable process and its descendants. Recording stops if that process exits or its PID is reused. The default interval is one second; `--samples` limits the number of windows. Stop with `Ctrl+C` or `SIGTERM`. Parent folders are created, existing files are rejected, and new logs have owner-only permissions (`0600`).

JSONL contains metadata and flushed timestamped samples. Per-process values include CPU usage (100% = one core), CPU times, cycles, instructions, interval CPI (cycles per instruction), resident/physical/wired/virtual/peak memory, disk read/write totals and rates, logical writes, TCP/UDP deltas and rates, threads/running threads, priority, page faults/page-ins, context switches, Mach/Unix syscalls, IPC messages and wakeups. The `total_fields` metadata lists the metrics in `totals`. `libproc` supplies process metrics, with Mach CPU ticks converted to seconds; `nettop` supplies network deltas over the configured interval.

Unavailable counters, absent network rows and incomplete totals are `null`; samples retain errors. CPI depends on hardware/macOS support. Descendants are discovered each interval; detached/XPC services and processes exiting between samples are not fully attributed. GPU/FPS and power in watts are unavailable. Recording adds overhead. Logs include executable paths, without command arguments or network addresses.

### Build an `.app`

```bash
Scripts/generate-icon.sh
Scripts/build-app.sh
open "dist/zisla.app"
```

To package the official `yt-dlp` helper:

```bash
Scripts/fetch-yt-dlp.sh
Scripts/build-app.sh
```

`fetch-yt-dlp.sh` downloads a pinned official `yt-dlp_macos` standalone file, verifies the official `SHA2-256SUMS`, and checks browser impersonation offline before installing it at `Tools/yt-dlp`. This build includes `curl_cffi` and curl-impersonate; Homebrew installs curl-impersonate as a dependency of its own yt-dlp formula. Zisla checks impersonation before replacing a managed helper and preserves the existing copy if validation fails.

## AI tool integration

### Automatic detection

zisla reads public or stable local session state from supported tools and extracts only structured events and local activity metadata needed to determine task state. It does not read prompts or answer bodies.

| Environment | Automatic detection |
| --- | --- |
| OpenAI / Anthropic | Codex CLI and Desktop, Claude Code, and their host environments |
| GitHub / Google / xAI | GitHub Copilot CLI and VS Code, Gemini CLI and Desktop, and Grok CLI |
| Independent and regional tools | Pi, Kimi Code, Qwen Code, Qoder, ZCode Desktop and CLI, TRAE, OpenCode, Harnext/Harness, and WorkBuddy |

Waiting for approval or a user answer is yellow, tool or command errors are red, and normal execution is green; simultaneous sources are grouped in red, yellow, green order. The Qwen runtime sidecar is considered active only while its PID is alive, avoiding stale reports after exit.

If a chat-oriented desktop app does not persist structured activity events, the system cannot reliably distinguish an idle open app from an actively generating model. Such tools, including ChatGPT, should use the `zislactl` hook below; zisla does not fake activity with a resident process.

### Local `zislactl` protocol

`zislactl` writes task state and usage history to SQLite:

```text
~/Library/Application Support/zisla/ai-state.sqlite
```

Usage history survives app restarts, replacement updates, and task clearing. It is lost only when the user deletes the application data manually.

Example:

```bash
swift run zislactl update \
  --id build-42 \
  --provider claude \
  --title "Refactor index" \
  --progress 68 \
  --detail "17/25"

swift run zislactl usage \
  --provider claude \
  --input-tokens 12400 \
  --output-tokens 2100 \
  --model claude-opus-4-8

swift run zislactl finish --id build-42 --detail "Complete"
```

Canonical providers include `claude`, `codex`, `gemini`, `grok`, `gpt`, `copilot`, `kimi`, `qwen`, `coder`, `zcode`, `trae`, `opencode`, `pi`, `harness`, and `doubao`; common aliases are normalized automatically. Call it from any tool hook, shell wrapper, or task script.

The AI run list and collapsed state use each tool's official logo to identify its source.

See the [CLI integration reference](Docs/cli-reference.md) for the protocol.

Status cards pushed via zislactl appear directly on the island’s Home tab, with an optional quick action.

For richer structured cards with optional collapsed-island projection, enable the **Live Activity** official plugin in Settings → Plugins and use `zislactl live-activity push|update|remove|list` (bundled at `Contents/Helpers/zislactl` inside the app; delivers over `~/Library/Application Support/zisla/live-activity.sock` with `0600` permissions and falls back to SQLite when Zisla is not running; `zisla-debug.app/Contents/Helpers/zislactl` targets `zisla-debug` automatically, or set `ZISLA_DEBUG=1` with a standalone binary). An opt-in loopback-only (`127.0.0.1`) HTTP JSON API protected by a rotatable bearer token (`~/Library/Application Support/zisla/live-activity.token`, `0600`) can be enabled in Settings → Plugins → Live Activity.

Optional “Inline AI Approval and Quick Reply” (Settings → AI) is off by default. When enabled, waiting (`blocked`) AI task rows show Allow, Deny, and quick-reply controls that queue structured responses locally for `zislactl` hooks without reading prompts or answer bodies.

## Browser download progress

zisla listens to macOS public file-progress information in the Downloads directory and combines temporary-file extensions, download-source extended attributes, and running browser information to identify the source. It does not read browser history databases or make network requests to identify progress; the progress completion mark remains visible for about three seconds. Quick Actions uses the same event source and offers Open Folder after a successful transfer reaches its final location. Its prompt duration follows the Quick Actions setting, and the latest copy or transfer prompt replaces the previous one.

Shared .part files are attributed to Firefox after a background check of writable file handles. If process inspection is unavailable, Firefox must be running. A missing temporary file hides its card after about 0.5 seconds while retaining the details needed for a later confirmed completion.

## Downloader

Executables are resolved in this order:

1. `zisla.app/Contents/Helpers/yt-dlp`
2. `/opt/homebrew/bin/yt-dlp`
3. `/usr/local/bin/yt-dlp`
4. `~/.local/bin/yt-dlp`

The URL is passed to `Process` as a separate argv value rather than through a shell. Runtime configuration and plugins are ignored, `--exec` is disabled, single-item limits are enforced, and the final file is verified to remain inside the authorized directory.

Without `ffmpeg`:

- Video prefers AVC/MP4 video and M4A audio tracks, then wraps them into MP4 with AVFoundation; a single-file format is kept as-is.
- Audio prefers M4A and otherwise keeps the original audio format.
- If yt-dlp receives HTTP 412, cannot find a format, or is unavailable locally, Bilibili uses its read-only API to obtain DASH tracks and follows the same native wrapping path without installing another tool.

## Notes

Markdown notes inside the island use Apple Notes as their only data source. You can create, view, edit, and delete existing notes rather than only adding new ones.

- **List:** On entry, JXA (`osascript -l JavaScript`) reads titles and modification dates for non-deleted notes and sorts by latest modification. Returning from Notes refreshes the list; notes in Recently Deleted are hidden. Select a note to edit it, refresh, create a note, or delete it from the context menu.
- **View and edit:** AppleScript reads the selected note's `plaintext` (the Markdown source) into the editor. Native `TextEditor` writes changes back after about 0.8 seconds of inactivity to avoid an AppleScript call for every keystroke. New notes are created in Apple Notes and selected.
- **Preview:** The built-in block parser renders headings, unordered/ordered/task lists, quotes, fenced code, rules, bold, italic, inline code, strikethrough, and links as `AttributedString`.
- **Storage:** The Markdown source is stored as ordinary text in the note's `body` with HTML escaping and blank lines preserved. Reading `plaintext` restores the source; Apple Notes displays plain text rather than rendering Markdown.
- **Permissions:** The first read or write triggers macOS automation authorization for Apple Notes; a denial returns a failure notice from the list or editor.

The Notes module does not keep a second local copy; Apple Notes is the storage backend.

## Permissions and privacy

- **Calendar:** Calendar and Reminders permissions are requested separately on first entry; events and reminders refresh after creation, deletion, or completion.
- **Location:** Weather uses a one-time current-location request and does not track continuously; other locations can be searched, saved, and removed in Settings.
- **Files and Downloads:** User-selected directories use security-scoped bookmarks; file handoff does not copy the original.
- **Clipboard:** New installations enable history and Quick Actions (which governs local link detection) by default, with independent switches. On each `changeCount`, at most one link is recognized locally; query parameters are not logged and no clear, declare-type, or write API is called, so the universal clipboard is not replaced.
- **Quick Actions:** Runs locally on each `changeCount` when enabled and also handles completed browser downloads and received AirDrop files. The quick trigger may use Input Monitoring for modifier-only keys and mouse side buttons; the optional quick-copy gesture also posts a synthetic ⌘C and therefore requires Accessibility. Recognition never connects to the network; opening links, searching, translating, and saving happen only after an explicit click or trigger press. The app blacklist and per-type switches control copied-content prompts; the Quick Actions switch also controls completed-transfer prompts.
- **AI state:** Automatic detection reads only structured events and local activity metadata needed to determine task state.
- **Voice:** Microphone and speech recognition are accessed only after an explicit user action. Recordings, raw transcripts, and organized text are managed locally; organized text is sent only to the selected local model, remote provider, or CLI profile, and remote credentials are kept in a private database.
- **Bluetooth and devices:** Accessory and trusted Apple mobile-device battery levels are read only when the battery view under System is open.
- **Camera and Input Monitoring:** The mirror and recording-studio camera preview/recording request camera access. Manage camera access for LipSense in Settings → Permissions. Keyboard sounds, typing statistics, keyboard cleaning, and modifier-only/mouse-side triggers use Input Monitoring; statistics stay local and the switches are independent.
- **Screen and system audio:** Screenshots, recording, and window previews read screen content with Screen Recording permission. Recording saves selected sources locally; optional microphone/camera access is requested only for enabled sources. The application volume mixer requires macOS 14.4+ and System Audio Recording permission, and uses local Core Audio taps.
- **Browser downloads:** Public system file progress, download temporary files, and local process information about writable file handles are inspected. Process queries use macOS libproc APIs in the background. Browser history and page content are not read.
- **Media:** MediaRemote supplies metadata and Core Audio process output state confirms playback. When synced lyrics are missing, the current track title and artist are sent to LRCLIB; when no matching track is found, NetEase Cloud Music, Kuwo Music, Kugou Music, and QQ Music are also queried for lyrics and complete artist credits. MediaRemote is a private framework, so the current build is not suitable for direct Mac App Store submission; missing metadata falls back to the active audio source app.
- **Network:** Forecasts query China Weather, Open-Meteo, and MET Norway as appropriate for the region, consulting further sources when data is incomplete. Official alerts are fetched separately from China Weather or WeatherKit. The selected update channel resolves the public egress country code once per app run through `ipinfo.io/country`: `CN` uses Gitee then GitHub, other country codes use GitHub then Gitee, and an unavailable lookup preserves Gitee first. The Bilibili fallback uses read-only video information, playback URLs, and its media CDN; recognizing clipboard links does not connect to the network. Enabled account-allowance checks contact the selected providers; optional translation, AI recording edits, and transcript cleanup contact the selected model or CLI. Speech recognition may use Apple services depending on system/language support. Installing or updating dependency components and CLIs, public-IP lookup, and network actions explicitly selected by the user also make requests.
- **Automation:** Notes uses AppleScript/JXA to list, view, edit, create, and delete Apple Notes. It requires automation authorization, does not use the network, and keeps data in Apple Notes.

## Tests

```bash
swift test
```

## Documentation

- [Architecture and performance design](Docs/architecture.md)
- [CLI integration reference](Docs/cli-reference.md)
- [Signing and release design](Docs/releasing.md)
- [Vendored dependencies](Vendor/README.md)
- [Third-party notices](Resources/ThirdPartyLicenses/README.md)

## System limitations

- macOS has no public Dynamic Island API; a physical notch is inferred from `safeAreaInsets` and the top auxiliary area, while displays without a notch use the same custom overlay simulation.
- DRM video, login windows, the lock screen, and some exclusive full-screen apps may not expose Now Playing data or allow an overlay.
- Apps that do not integrate with the system media center may still expose their audio source but cannot guarantee title, artwork, or progress; paused, stopped, and muted video is intentionally hidden.
- A browser must publish macOS file progress or use recognizable temporary files in Downloads for zisla to show a percentage.
- Battery health, temperature, live power, and accessory levels depend on hardware, connection method, and data exposed by macOS; missing fields are shown as unavailable.
- Office-to-PDF conversion requires LibreOffice or OpenOffice; other PDF operations run locally.
- Packages are not notarized and may require **Open Anyway** on first launch. Stable releases use one self-signed certificate so macOS permission grants survive later updates; Sparkle separately verifies every update with the embedded EdDSA public key before extracting, replacing, and relaunching the app.

## License

[PolyForm Noncommercial License 1.0.0](../LICENSE.md). Noncommercial use is permitted; selling this software, or any other commercial use, is not.
