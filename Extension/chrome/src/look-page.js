// A page other than the popup (setup, the activity log, a parked tab's page) in the Appearance chosen in Settings: at
// once, and again if it changes while the page is open. The popup takes it from its view instead (popup.js, draw), so
// its toolbar icon drawings, which read the page's colors, are drawn in the right ones.
import { applyLook } from './logic/look.js';

export function followLook(root = document.documentElement) {
  chrome.storage.local.get({ look: 'system' }).then((r) => applyLook(root, r.look)).catch(() => {});
  chrome.storage.onChanged.addListener((changes, area) => {
    if (area === 'local' && 'look' in changes) applyLook(root, changes.look.newValue);
  });
}
