// Gemini sidebar conversation batch deleter (DevTools Console script)
//
// Usage:
//   1. Open https://gemini.google.com with the conversation sidebar expanded.
//   2. Keep MAX_DELETE = 2 for your first test run to confirm selectors match the current UI.
//   3. Optionally set STOP_AT_TITLE to a substring of the first older chat you want to keep.
//   4. Once confirmed, raise MAX_DELETE (e.g. 260) and paste into DevTools Console (Option+Cmd+J).
//   5. Run `window.__stopDel = true` in Console at any time to stop cleanly.

(async () => {
  const MAX_DELETE = 2;      // Test with 2 first; raise to e.g. 260 after verifying
  const STOP_AT_TITLE = '';  // Optional: stop immediately when reaching a chat title containing this text
  const MENU_WAIT_MS = 420;
  const DELETE_WAIT_MS = 750;

  window.__stopDel = false;
  const sleep = ms => new Promise(r => setTimeout(r, ms));

  // Use bounding rect instead of offsetParent because .cdk-overlay-container uses position: fixed.
  const isVisible = el => {
    if (!el) return false;
    const s = getComputedStyle(el);
    if (s.display === 'none' || s.visibility === 'hidden' || s.opacity === '0') return false;
    const r = el.getBoundingClientRect();
    return r.width > 0 && r.height > 0;
  };

  // Unwrap Angular/custom wrapper tags so clicks hit the real inner <button>.
  const clickReal = el => {
    const target = (el.tagName === 'BUTTON' ? el : el.querySelector('button')) || el;
    target.click();
  };

  const findMenuOrDialogBtn = (root, selectors, textRe) => {
    if (!root) return null;
    for (const sel of selectors) {
      for (const el of root.querySelectorAll(sel)) {
        if (isVisible(el)) return el;
      }
    }
    if (textRe) {
      for (const el of root.querySelectorAll('button, [role="menuitem"]')) {
        if (!isVisible(el)) continue;
        const label = ((el.getAttribute('aria-label') || '') + ' ' + (el.innerText || '')).trim();
        if (textRe.test(label)) return el;
      }
    }
    return null;
  };

  let deleted = 0;
  for (let i = 0; i < MAX_DELETE && !window.__stopDel; i++) {
    const moreBtn = document.querySelector(
      'button[aria-label*="的更多选项"], button[aria-label*="More options"], [data-test-id="actions-menu-button"] button'
    );
    if (!moreBtn) {
      console.log('No more conversation menu buttons found. Done.');
      break;
    }

    const aria = moreBtn.getAttribute('aria-label') || '';
    const title = aria.replace(/^“|”的更多选项$|More options for /g, '').trim() || `Item ${i + 1}`;

    if (STOP_AT_TITLE && title.includes(STOP_AT_TITLE)) {
      console.log(`Stopped safely at protected chat "${title}". Deleted ${deleted} chat(s).`);
      break;
    }

    moreBtn.click();
    await sleep(MENU_WAIT_MS);

    const overlay = document.querySelector('.cdk-overlay-container') || document.body;
    const delItem = findMenuOrDialogBtn(
      overlay,
      ['[data-test-id="delete-button"] button', '[data-test-id="delete-button"]'],
      /删除|移除|Delete|Remove/i
    );
    if (!delItem) {
      const items = [...overlay.querySelectorAll('button, [role="menuitem"]')]
        .filter(isVisible)
        .map(e => ({ text: e.innerText.trim(), aria: e.getAttribute('aria-label'), testId: e.getAttribute('data-test-id') }));
      console.error('Delete menu item not found. Visible overlay items:', JSON.stringify(items));
      break;
    }
    clickReal(delItem);
    await sleep(MENU_WAIT_MS);

    const dialog = document.querySelector('mat-dialog-container, [role="dialog"], .cdk-overlay-container') || document.body;
    const confirmBtn = findMenuOrDialogBtn(
      dialog,
      ['[data-test-id="confirm-button"] button', '[data-test-id="confirm-button"]'],
      /^(删除|确认|Delete|Confirm)$/i
    );
    if (!confirmBtn) {
      const btns = [...dialog.querySelectorAll('button')]
        .filter(isVisible)
        .map(e => ({ text: e.innerText.trim(), aria: e.getAttribute('aria-label'), testId: e.getAttribute('data-test-id') }));
      console.error('Confirm delete button not found. Visible dialog buttons:', JSON.stringify(btns));
      break;
    }
    clickReal(confirmBtn);
    deleted++;
    if (deleted % 10 === 0 || deleted <= 3) {
      console.log(`Deleted ${deleted}/${MAX_DELETE}: ${title}`);
    }
    await sleep(DELETE_WAIT_MS);
  }

  console.log(window.__stopDel ? `Stopped manually after deleting ${deleted} chat(s).` : `Cleanup complete. Deleted ${deleted} chat(s).`);
})();
