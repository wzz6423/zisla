// Gemini Library batch image downloader (DevTools Console script)
//
// Usage:
//   1. Open https://gemini.google.com/library in Chrome.
//   2. Set Site Settings -> Automatic downloads -> Allow (refresh once if prompted).
//   3. Open DevTools Console (Option+Cmd+J). If Chrome blocks pasting, type `allow pasting` first.
//   4. Paste this entire script and press Enter.
//   5. Run `window.__stop = true` in Console at any time to stop cleanly.

(async () => {
  const DELAY_MS = 1500;
  const MAX_SCROLL_ROUNDS = 120;
  const STALE_LIMIT = 6;
  const SCROLL_WAIT_MS = 900;

  window.__stop = false;
  const sleep = ms => new Promise(r => setTimeout(r, ms));

  const walkImgs = (root, out = []) => {
    for (const el of root.querySelectorAll('*')) {
      if (el.tagName === 'IMG' && el.src && el.src.includes('lh3.google.com/gg/')) {
        out.push(el.src);
      }
      if (el.shadowRoot) walkImgs(el.shadowRoot, out);
    }
    return out;
  };

  const scroller =
    [...document.querySelectorAll('*')].find(el => {
      const s = getComputedStyle(el);
      return /(auto|scroll)/.test(s.overflowY) && el.scrollHeight > el.clientHeight + 200;
    }) || document.scrollingElement;

  const seen = new Set();
  const collect = () => {
    for (const src of walkImgs(document)) {
      seen.add(src.split('=')[0]);
    }
  };

  console.log('1/2 Auto-scrolling to collect all library images...');
  let stale = 0;
  let last = 0;
  for (let i = 0; i < MAX_SCROLL_ROUNDS && stale < STALE_LIMIT && !window.__stop; i++) {
    collect();
    if (seen.size === last) {
      stale++;
    } else {
      stale = 0;
      last = seen.size;
      console.log(`Collected ${seen.size} image(s)...`);
    }
    scroller.scrollTop = scroller.scrollHeight;
    window.scrollTo(0, document.body.scrollHeight);
    await sleep(SCROLL_WAIT_MS);
  }
  collect();

  const bases = [...seen];
  window.__geminiBases = bases;
  console.log(`2/2 Collected ${bases.length} full-res image(s). Starting downloads (run window.__stop = true to stop)...`);

  // Trigger anchor downloads with =s0-d to fetch uncropped originals without CORS fetch or CSP iframe blocks.
  for (let i = 0; i < bases.length && !window.__stop; i++) {
    const a = document.createElement('a');
    a.href = `${bases[i]}=s0-d`;
    document.body.appendChild(a);
    a.click();
    a.remove();
    if ((i + 1) % 20 === 0 || i === 2 || i === bases.length - 1) {
      console.log(`Triggered download: ${i + 1}/${bases.length}`);
    }
    await sleep(DELAY_MS);
  }

  console.log(window.__stop ? 'Stopped manually.' : `Finished triggering ${bases.length} download(s).`);
})();
