# Gemini Utility Scripts

Browser DevTools Console helper scripts for batch-downloading generated images from Gemini Library and cleaning up temporary Gemini conversations.

| Script | Purpose | Target Page | Stop Switch |
| :--- | :--- | :--- | :--- |
| [`gemini-library-batch-download.js`](./gemini-library-batch-download.js) | Auto-scrolls the library, collects `lh3.google.com/gg/` image URLs (including Shadow DOM), and downloads full-resolution originals via `=s0-d` anchor clicks | `https://gemini.google.com/library` | `window.__stop = true` |
| [`gemini-chats-batch-delete.js`](./gemini-chats-batch-delete.js) | Deletes conversations from the top of the expanded sidebar using inner `<button>` clicks and fixed-overlay visibility checks | `https://gemini.google.com` | `window.__stopDel = true` |

## Usage

### 1. Open DevTools Console
In Chrome, press `Option + Cmd + J` (macOS) or `Ctrl + Shift + J` (Windows/Linux). If Chrome warns about pasting scripts, type `allow pasting` and press Enter first.

### 2. Batch-download Gemini Library images
1. Open `https://gemini.google.com/library`.
2. Click the site settings icon in the address bar → **Site settings** → **Automatic downloads** → **Allow** (refresh once if prompted).
3. Copy the contents of `gemini-library-batch-download.js`, paste into Console, and press Enter.
4. Wait for all downloads to finish in your Chrome downloads folder. Run `window.__stop = true` anytime to stop.

> Notes:
> - Uses `<a href="...=s0-d">` clicks instead of `fetch` or hidden `<iframe>` elements to avoid CORS and CSP `frame-src` blocks.
> - Adjust `DELAY_MS` (default `1500`) if your connection needs more time between 302 redirects.

### 3. Batch-delete temporary Gemini chats
1. Expand the conversation sidebar on `https://gemini.google.com`.
2. Run `gemini-chats-batch-delete.js` first with the default `MAX_DELETE = 2` to verify it matches the current Gemini UI.
3. Optionally set `STOP_AT_TITLE` to a keyword from the first older conversation you want to keep; the script stops immediately when it sees that title.
4. Change `MAX_DELETE` (e.g. `260`) and re-run. Run `window.__stopDel = true` anytime to stop.

> Notes:
> - Uses `getBoundingClientRect()` instead of `offsetParent` so items inside `position: fixed` overlays (`.cdk-overlay-container`) are detected properly.
> - If Gemini updates its UI and a step fails, the script stops safely and prints the visible overlay buttons in JSON for selector updates.
