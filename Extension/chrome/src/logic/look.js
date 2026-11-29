// Appearance in Settings: System, Light, or Dark, for the extension's own pages (the popup, the setup page, the activity
// log, and a parked tab's page). System follows Chrome, which follows the Mac unless it's set in Chrome's own settings.
// Only the pages change: the toolbar icon follows Chrome's toolbar, which the popup reads from prefers-color-scheme
// (popup.js), and a page's color-scheme never changes what prefers-color-scheme reports.
export const LOOKS = ['system', 'light', 'dark'];

// Anything else stored (an older build's value, or none) is System.
export const lookOf = (v) => (LOOKS.includes(v) ? v : 'system');

// :root.light and :root.dark set the page's color-scheme (popup.css, log.css), which every light-dark() color follows;
// neither class follows Chrome.
export function applyLook(root, v) {
  const look = lookOf(v);
  root.classList.toggle('light', look === 'light');
  root.classList.toggle('dark', look === 'dark');
}
