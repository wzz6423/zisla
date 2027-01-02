# Architecture and performance design

**English** | [简体中文](architecture.zh-CN.md) | [Other languages](../../docs/locales/README.md)

## Top-edge triggering

The hidden state has no transparent window. `PointerEdgeMonitor` installs global and local `NSEvent` monitors for mouse movement and drag events; `ScreenLayoutEngine` uses geometry alone to determine whether the pointer enters the top-center 6 px area of each display.

Each display has a stable identity by pairing `NSScreenNumber` with its `CGDirectDisplayID`. Layout is anchored to `screen.frame.maxY`, so negative coordinates, vertically stacked displays, and external displays without a notch are supported.

When multiple displays are connected, Settings → General → Display Modes lets you choose Dynamic Island Mode (camera or custom position), Notch Mode, or Hide on This Display for each screen. With one screen, this setting is hidden and the global appearance applies; reconnecting restores each display’s saved configuration. Expanding the island, opening Quick Actions, recording, or showing a temporary message affects only that display. Choose where activity notifications appear independently of the island layout. Choose Black, Frosted Glass or Liquid Glass independently for each visible display’s collapsed island. Displays without a material selection use the global material.

In Settings → Notifications and Wellbeing, turn on “Show Island When Idle” for an island using the selected collapsed material between activities in Notch Mode or at Camera Position. Turn it off to hide the idle island. Custom-position islands stay visible. In a mixed setup, the switch names the displays it affects.

“Collapsed Floating Islands” is off by default. At the notch or camera position, temporary tips, quotas and download progress appear in side capsules. Each side holds at most one capsule; microphone mute is a temporary tip that follows transient-reminder priority and automatically withdraws after the existing feedback duration. A muted device has no permanent icon. All capsules match the height of the mute capsule. Long-running AI tasks and media stay in the main island. Both quota styles center the provider’s own icon inside the ring. Compact shows the ring and icon; Detailed adds values. The detailed capsule adjusts its width to fit its contents. The pet moves outward on its occupied side. In the iPhone-style animation, a capsule pulls away from the main island, stretching a bridge that is thicker at the main island and tapers toward the capsule, mirrored on the left and right, before pinching off. It rests fully detached and reverses the motion to rejoin the main island when it disappears. Capsules remain visible in screenshots. All floating islands and temporary bridges inherit the selected collapsed material—Black, Frosted Glass or Liquid Glass—including each display’s material choice.

In debug builds, `ZISLA_DEBUG_COLLAPSED_BUBBLES=1 make run` injects synthetic AI, quota and download activity. Use `ZISLA_DEBUG_COLLAPSED_BUBBLES=detailed make update` for detailed quota values. `make run` and `make update` forward this environment variable only for debug builds. Use `ZISLA_DEBUG_COLLAPSED_BUBBLES_LOOP=1 make update` to repeat the same entrance and exit sequence with a pause between phases. Combine it with `ZISLA_DEBUG_COLLAPSED_BUBBLES=detailed` to show quota values. The animation does not change the macOS Reduce Motion setting.

Run `ZISLA_DEBUG_DOWNLOAD_PROGRESS=1 make update` to preview a simulated download at the notch or camera position. The outline fills clockwise from the left in four seconds, stays full for one second, then repeats. Run `make update` to end the preview.

Run `ZISLA_DEBUG_THIRD_PARTY_PLUGINS=1 make update` to inject sample GitHub, Gitee, GitLab, and non-Git website entries into Settings → Plugins (Third-Party) for testing the repository Star guide button. Run `make update` to end the preview.

Run `ZISLA_DEBUG_GLIDE_CURSOR=1 make update` to keep Glider’s execution cursor parked at the center of the main screen while idle in debug builds (normal cursor tracking still takes over during tasks). Run `make update` to end the preview.

## Window

A new headphone connection replaces any pending connection notice, so it cannot occupy both side capsules.

The main island keeps one `.borderless + .nonactivatingPanel`:

- It uses the `.statusBar` level and does not cover the system lock screen or system menu.
- `.canJoinAllSpaces + .fullScreenAuxiliary` supports Spaces and ordinary full-screen apps.
- Hover expansion never calls `NSApp.activate`, so it does not take focus from the current app.
- Hidden state uses `orderOut`, so the menu bar area is not consumed by a transparent window.

Left and right notification panels are created on demand and are hidden as soon as their queues are empty.

Desktop pins use nonactivating panels. By default, they sit above desktop icons and below ordinary windows. Pins are stored in desktop-pins under Zisla’s application support folder. Shelf, Notes, and Calendar pins retain a reference to the original item. Clipboard pins retain a local copy of the entry.

The command palette uses its own nonactivating panel. It takes keyboard focus on explicit opening. With the Apple Shortcuts integration on, selection invokes `/usr/bin/shortcuts` with the selected UUID as a separate argument. Zisla captures the palette in the display frames and closes the live panel before showing the screenshot selection overlays.

`SystemNotificationMirror` (off by default) attaches a coalesced, event-driven `AXObserver` to `com.apple.notificationcenterui` only while Accessibility permission is already granted, skips sidebar/history markers and widget windows, sanitizes untrusted text, excludes Zisla’s own alerts, and feeds live banners into `SideNoticeQueue` (collapsed capsules via `SideNoticePresenter` and `CompactStatusBarView`) and `MirroredNotificationInbox` (expanded Home cards in `IslandDashboardView` with 30-minute single-timer expiry paused while expanded, same-source stacking/expanding, per-item/group dismiss, and a one-click clear-all button on the Home toolbar).

## LAN Transfer

The shelf opens an incoming HTTP listener only when the user starts sharing. It binds a Wi-Fi or Ethernet IPv4 address and checks the peer subnet. The random URL authorizes repeat downloads until it expires. Each download closes its own connection. Expiry, cancellation, a listener or file read failure, or app exit releases the listener and file handle. Temporary ZIP files are unlinked after opening.

## State and concurrency

Select Global and China independently on the same Qoder row. Each website credential keeps its title, input and actions on one line. As you scroll, expanded rows shrink slightly at the top and grow at the bottom. Reduce Motion turns off these scroll effects.

- AppKit, SwiftUI state, and window control stay on `MainActor`.
- Cleanup excludes deletion-protected items, communication files such as sockets, and inaccessible directories owned by another account. Full Disk Access does not remove these restrictions. Protected directories are not emptied recursively; actual access failures remain visible.
- Quit saves typing statistics and Daily Briefing activity before closing, without waiting for a blocked application-mixer hardware stop. Turning off mixing while zisla stays open still restores playback before returning.
- Background monitoring opens the lid sensor and creates the animation overlay only when the lid animation is enabled; disabling it or suspending the session stops polling. Media detection and application mixing share one playback monitor, and inactive audio processes skip microphone PID lookups.
- Cleanup treats a confirmed missing item as already absent, without adding to moved-item counts or freed bytes. An interrupted Trash move retries once only after rechecking the original file identity and cleanup eligibility. Permission failures remain failures.
- The debug LaunchAgent starts with `make run` or `make update`, restarts after abnormal exits, and stays stopped after a successful Quit. `make stop` still removes its managed runtime resources.
- `CodexSessionActivityDetector` resolves each shared process ancestor once per scan. Results do not survive into the next scan, so process changes are checked again.
- Cleanup checks the current Full Disk Access status after a file access failure. Only denied or not-yet-requested access opens the authorization helper; existing grants and unknown states retain the file error without another request.
- `AIStateMonitor` releases temporary Foundation objects after each activity detector pass, including failed passes. Detector results and watched paths remain available after the release.
- Downloads, weather, and GitHub requests use actors.
- `VideoDownloadFaviconStore` shares an in-flight request for each normalized host. A canceled waiter does not cancel the shared request; completion removes it while retaining the existing cache and fallback order.
- `FocusModeStatusStore.Reader` reuses parsed JSON while the file identity, size and modification/change times stay unchanged. Every poll still evaluates expiry against the current time. During polling, availability is published only when it changes, so unchanged polls do not trigger application view refreshes.
- AI state written by hooks is monitored through directory filesystem events. Each AI session source compares the latest local session or activity file by mtime and size and reuses the parse cache when nothing changed.
- Automatic detection reads only structured events, fixed status markers, and activity metadata needed to determine task state. It does not read prompt or answer bodies, and a provider parser failure does not block other providers.
- When Zed and Delta are both monitored, zisla queries their shared budget once per refresh. Antigravity’s Gemini and Claude/GPT pools keep independent reset windows and low-quota notices. Gemini App ordinary-chat allowance uses the selected Google account’s saved web Cookie; Gemini CLI keeps its local OAuth source. Missing quotas are never estimated. “Low quota alerts” are temporary and close automatically. To keep quota visible, enable “Persistent quota information” in Settings → AI. This option is available for custom-position islands, and for Notch Mode or Camera Position with “Collapsed Floating Islands” enabled. Persistent quota remains enabled when AI tasks finish. Quota switches stay selectable without credentials; the provider status explains whether login or billing is required. Install the app or CLI before enabling monitoring. Save website Cookies before enabling the corresponding quota switch. Antigravity Gemini and Claude/GPT monitoring and display remain separate. For Gemini App, save a Cookie from gemini.google.com/usage for any Google account you want to monitor; Gemini CLI is independent. Delta and Zed share a budget for hosted models. Under “Zed / Delta”, save the Cookie from dashboard.zed.dev for the account you use in Delta. Saving a new Cookie replaces the previous one and sets the monitored account for both Zed and Delta. With quota monitoring off, Settings shows the detected sign-in status. GPT and Codex use the proxy in Settings → Network when enabled. Cursor appears as Grok Build and keeps its existing settings. Install or update Antigravity CLI (agy) separately from Gemini CLI. Check agy quotas under Antigravity. Copilot CLI and Qoder can use local sign-ins. Click the key icon to grant access for the selected account or region. Antigravity.app takes priority over Gemini.app when both are running, falling back to Gemini.app or agy CLI only when Antigravity.app is unavailable. Signed-in Google AI Ultra third-party monthly allowances appear separately as OpenCode · Gemini, Pi · Gemini, Hermes Agent · Gemini, omp · Gemini, OpenClaw · Gemini, and fx · Gemini (key authorization is supported when fx uses Keychain); Amp · Gemini has no verified local quota endpoint. Live Antigravity conversations (conversation_summaries.db, bubbling active subagents to their root chat) and OpenCode v2 sessions (session_v2) are monitored directly from local read-only SQLite databases. Configure automatic power switching in Settings → System Status and Cleanup → Power Mode.
- Collapse delays use cancellable `Task`s and a generation token so an old task cannot hide an island that has already reopened.
- The hidden state has no `TimelineView`, 60 Hz timer, or continuous animation submission.
- Quick Actions saved-content matching (`ClipboardAssistantSavedContentMatcher`) runs lazily only when no higher-specificity detector claims the copied text, checks Quick Notes and SQLite-backed Clipboard History in the configured priority order while excluding exact self-matches, gates silent Apple Notes access on existing Automation permission so background copies never prompt or launch Notes, and suppresses re-triggering via the pasteboard change count when copying a matched result.

The [plugin system design (Simplified Chinese)](plugin-system-design.zh-CN.md) documents local plugin packages and the planned extension points for expanded pages, collapsed statuses, and settings.

## Media detection

MediaRemote provides the title, artwork, progress, and controls. Process-object properties from Core Audio 14.4+ confirm whether an app has an active output stream and provide a fallback source app when metadata is missing. Process lists and output state use property listeners plus bounded periodic verification; audio content is never captured, and Screen Recording or Accessibility permission is not requested. Paused, stopped, and muted sources are not kept in the media area. Core Audio process-list and output listeners are added and removed serially off the main thread, and results from stale sessions are discarded. Collapsed detailed mode falls back to compact mode when synced lyrics are unavailable (including video). When global MediaRemote metadata is unavailable or points to another app, zisla queries the active audio app by bundle identifier to show its playing content title before falling back to the app name.

## Recording and application mixing

Screen recording and the application volume mixer are separate from metadata detection. Recording requests Screen Recording and the enabled microphone/camera permissions, stores selected media locally, and manages projects in its selected recording folder. The application mixer uses Core Audio taps on macOS 14.4+ and requires System Audio Recording permission.

The recording teleprompter stores its own script locally. The ScreenCaptureKit filter includes its window ID only for a recording that explicitly opts in. Single-window capture includes only the selected window.

Single-track and multitrack GIF exports use `RecordingExportFrameProviding` for frame reading and composition. `RecordingExportGIFWriter` shares the frame loop, progress reporting and finalization; output and save rules remain unchanged. GIF compression uses a fixed 32 KiB lookup table for its bounded 12-bit codes, while retaining the existing palette, timing and cancellation checks.

MP4 export completes when audio ends before the video, preserving the full edited duration and silent gaps.

Replacing the system volume and brightness HUD requires Input Monitoring and Accessibility. Keyboard feedback requires Input Monitoring. App volume mixing uses System Audio Recording. View permission status and open System Settings from Settings → Permissions. Camera and microphone use alerts appear in the collapsed island. Device-use alerts read only activity state. A red slashed microphone shows confirmed mute on the default input. With the mixer open and microphone mute control enabled, existing microphone permission enables a horizontal volume meter that fills with speech loudness and keeps unreached ticks gray. Capture stops when the page closes, the control is disabled, the microphone is muted, the screen locks, or permission is revoked. No audio is saved. The meter fills the available row width with narrow ticks. Use the microphone icon to mute or unmute. The microphone-use alert shows a white icon on the left and only “In Use” on the right, without a close button. Brief activity-state interruptions do not repeat the alert. When the island is expanded, mute and unmute feedback appears inside it. The microphone indicator shows input status: off when muted and on when unmuted.

When another app uses the microphone while it is muted, the island briefly shows the muted microphone status.

## Materials

In Settings → General → Dynamic Island Style, zisla Style offers Skeuomorphic or Flat (default); Skeuomorphic provides a mechanical timer with a graduated metal drum and fixed pointer, set by dragging or scrolling, while keeping clean island button shapes with subtle glass shading, hover and active luminous accents, and a recessed pressed state; highlights remain subdued. The drum cannot change the duration while the timer is running or paused. Clean Screen spreads black from the click to full screen (instant with Reduce Motion); Skeuomorphic Keep Display Awake keeps the sun icon and label on the left and a diffused golden light flow on the right, flowing gently only while enabled and staying still with Reduce Motion. In the Skeuomorphic Toolbox, screen-cleaning, keyboard-cleaning, junk-cleanup and Trash icons stay pure white at rest. Screen, keyboard and Trash icon interiors remain transparent until hover, activation or animation.

macOS 26 uses a single-layer SwiftUI `glassEffect`; macOS 14/15 use a single-layer `NSVisualEffectView`. Reduce Transparency switches to an opaque background. The island does not stack multiple blur or material layers.

The expanded island and shared glass surfaces (such as Command Palette and Quick Actions) follow Settings → General → Appearance in both Liquid Glass and Frosted Glass modes: Light mode transitions to a lighter off-white translucent bottom, while Dark mode transitions to a smoked gray bottom (with matching opaque gradients when Reduce Transparency is enabled).

The expanded island and shared glass surfaces (such as Command Palette and Quick Actions) follow Settings → General → Appearance in both Liquid Glass and Frosted Glass modes: Light mode transitions to a lighter off-white translucent bottom, while Dark mode transitions to a smoked gray bottom (with matching opaque gradients when Reduce Transparency is enabled).

Double-click the content of a clipboard-history item to copy it; a checkmark briefly appears on that row. A Force Touch trackpad may also provide haptic feedback. Adding or removing a favourite shows a brief confirmation at the top, even when the last favourite disappears. Quick Notes uses the Settings sidebar’s moving glass selection. Flat action buttons show a pressed background and shrink; unmuted mixer percentages use higher-contrast text. Clipboard filters sit in its title bar. In Liquid Glass mode, dragging uses the same chromatic refraction as Settings. Pages appear as the island expands, while module changes keep their slide and fade. A soft wave of color shows the direction of power flow. With Reduce Motion on, the battery power flow stays still while readings update, and flat buttons retain their pressed background without scaling. If a place-name lookup fails after positioning, weather keeps the coordinates; cancelling still stops the request. The scrollbar overlays the history without reserving a blank column when more items load. Changing pages returns the list to the top. Deleting one entry fades it out; Reduce Motion removes it immediately.

## Download safety boundary

Swift starts `yt-dlp` with `Process.executableURL` and an argument array; the URL is always a separate argv value after `--`. Runtime configuration, plugins, and exec are disabled, output pipes are drained concurrently, and progress is parsed through a JSON sentinel.

A task succeeds only when the exit code is 0, the output path exists, and the resolved path remains inside the authorized directory. Each task cleans only its own UUID-named temporary directory.

## Update and onboarding motion previews

- Run `ZISLA_DEBUG_MOTION=updates make update` from the repository root. In Settings → Feedback & Updates, check for an update. A blue wave crosses the button when the sample release appears and again when the simulated download is ready. Click × to cancel or “Restart to finish updating” to reset the preview. Neither action installs software or restarts the app.
- Run `ZISLA_DEBUG_MOTION=onboarding make update` to open the permissions page. Each simulated grant lights a segment of the green semicircular progress ring. Page changes use a short blue step highlight; Reduce Motion keeps the final page still. After the last grant, the arc reaches the top and the x/xx counter reaches the total. Permissions change only in memory.
- To preview the import animation, choose a local image, GIF or video in Settings → Pet. The first frame resolves from a dot pattern into a full-color preview. Cancel to leave the library unchanged.
- Run `make update` to return to normal behavior.

## Update checks and downloads

The selected update channel resolves the public egress country code once per app run, then uses Sparkle to retrieve the signed appcast for the installed build, download the referenced ZIP over HTTPS, verify the EdDSA archive and feed signatures before extraction, replace the app, and relaunch it. `CN` starts with Gitee (`update-release` for Release, `preview` for Preview) and retries the matching GitHub feed once; other country codes start with GitHub and retry Gitee once. An unavailable lookup preserves the Gitee-first order; each feed points to a signed ZIP on its own host. A release publishes one appcast per architecture next to the shared `appcast.xml`, and a single-architecture install asks for the one matching its own slice (a translated x86_64 slice asks for `arm64`), so it is never replaced by the universal build; a universal install counts the slices in its own executable and stays on `appcast.xml`, which also serves apps released before per-architecture updates. Switching the setting affects automatic and manual checks and resets Sparkle's next update cycle. The embedded public key contains no account information; the private signing key stays in the release maintainer's macOS Keychain or separately secured private key file.
