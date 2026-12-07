// Saved windows: a window saved as a bookmark folder and closed, then reopened with every tab asleep (decided 24
// November 2026). The folders live in one parent folder, "Cool Head windows", under Other bookmarks, so they work
// with Chrome's own Open all in new window even without this extension. Reopening one removes it, so they never pile
// up. Pure functions here; the worker does the bookmark and tab calls (src/worker.js).
import { windowFolderName } from './words.js';

const MONTHS = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];

// How long the save dialog shows a window saved before the window closes, so the person sees it worked.
export const SAVED_CLOSE_MS = 2000;   // long enough to read, or hear, "Saved 12 tabs. Closing the window."
// How long after that a close left by a stopped worker is still carried out; Chrome's soonest alarm is 30 seconds.
export const SAVED_LATE_MS = 40000;

// "24 November 2026", the way dates read everywhere else in Cool Head.
export function dayText(at) {
  const d = new Date(at);
  return `${d.getDate()} ${MONTHS[d.getMonth()]} ${d.getFullYear()}`;
}

// Only pages that open again from a bookmark: no blank new tabs, and nothing without an address.
export function savable(url) {
  if (!url) return false;
  if (/^chrome:\/\/(newtab|new-tab-page)\b/.test(url) || url === 'about:blank') return false;
  return /^(https?|file|ftp|chrome|chrome-extension):/.test(url);
}

// Whether `now` is the page saved at `saved`: the same address, or one a redirect gives it, http to https, www added
// or dropped, or a closing slash. Port, path, query, and fragment must match, and https never counts as http.
export function samePage(saved, now) {
  if (saved === now) return true;
  const parts = (url) => {
    try {
      const u = new URL(url);
      if (!/^https?:$/.test(u.protocol)) return null;
      return { secure: u.protocol === 'https:', rest: [u.username, u.password, u.host.replace(/^www\./, ''), u.pathname.replace(/\/$/, ''), u.search, u.hash].join('\n') };
    } catch { return null; }
  };
  const a = parts(saved);
  const b = parts(now);
  return Boolean(a && b) && a.rest === b.rest && (b.secure || !a.secure);
}

function hostOf(url) {
  try { return new URL(url).hostname.replace(/^www\./, '') || url; } catch { return url; }
}

// The folder's words when none are given: the window's main site, and how many others ("mail.example.com and 4
// more"), so no folder is ever named by its date alone.
export function defaultWords(urls) {
  const counts = new Map();
  for (const u of urls) { const host = hostOf(u); counts.set(host, (counts.get(host) || 0) + 1); }
  const hosts = [...counts.entries()].sort((a, b) => b[1] - a[1]).map(([host]) => host);
  if (!hosts.length) return 'Saved window';
  return hosts.length === 1 ? hosts[0] : `${hosts[0]} and ${hosts.length - 1} more`;
}

// At most 40 characters of the person's words, on one line.
export function cleanWords(words) {
  return String(words || '').replace(/\s+/g, ' ').trim().slice(0, 40).trim();
}

export function folderTitle(words, n, at) {
  return windowFolderName(words, n, dayText(at));
}

// The folder's own words: its title up to the first " · ", so a folder the person renamed still shows their name.
export function wordsOf(title) {
  return String(title || '').split(' · ')[0] || title;
}

// "today", "yesterday", "3 days ago", "a week ago", "3 weeks ago", "2 months ago".
export function savedAgo(at, now) {
  const days = Math.floor(Math.max(0, now - at) / 86400000);
  if (days < 1) return 'today';
  if (days < 2) return 'yesterday';
  if (days < 7) return `${days} days ago`;
  const weeks = Math.floor(days / 7);
  if (days < 31) return weeks === 1 ? 'a week ago' : `${weeks} weeks ago`;
  const months = Math.floor(days / 30);
  return months <= 1 ? 'a month ago' : `${months} months ago`;
}

// Every address in a saved folder, in order, including any in folders inside it, so links the person added
// anywhere in it come back too.
export function urlsIn(node) {
  return pagesIn(node).map((p) => p.url);
}

// Each saved page's address and title, in order: reopening puts each to sleep before it has loaded, so its title
// comes from the bookmark.
export function pagesIn(node) {
  const out = [];
  const walk = (n) => { if (n.url) out.push({ url: n.url, title: n.title || '' }); for (const c of n.children || []) walk(c); };
  for (const c of node.children || []) walk(c);
  return out;
}

// The parent folder's children, split: folders Cool Head saved (by the IDs it remembers), newest first, and anything
// else, which Tidy moves out and nothing ever deletes. `records` is [{ id, savedAt }].
export function splitParent(children, records, now) {
  const byId = new Map(records.map((r) => [r.id, r]));
  const saved = [];
  const others = [];
  for (const c of children || []) {
    const r = byId.get(c.id);
    if (r && !c.url) {
      saved.push({ id: c.id, name: c.title, words: wordsOf(c.title), n: urlsIn(c).length, savedAt: r.savedAt, ago: savedAgo(r.savedAt, now) });
    } else {
      others.push({ id: c.id, title: c.title || c.url || 'Untitled' });
    }
  }
  saved.sort((a, b) => b.savedAt - a.savedAt);
  return { saved, others };
}

// ---------- Merge: another window's tabs into this one ----------

// How to move a window's tabs, in its own order: its pinned tabs first, as one move to the end of this window's pinned
// tabs (Chrome keeps pinned tabs pinned); then each group whole, by Chrome's group move, so it stays a group with its
// name and color; and the tabs between groups, each run as one move. `tabs` is the window's tabs in tab-bar order.
export function mergeSteps(tabs) {
  const sorted = [...tabs].sort((a, b) => a.index - b.index);
  const pinned = sorted.filter((t) => t.pinned).map((t) => t.id);
  const units = [];
  for (const t of sorted.filter((x) => !x.pinned)) {
    const g = typeof t.groupId === 'number' && t.groupId >= 0 ? t.groupId : null;
    const last = units[units.length - 1];
    if (last && last.group === g) last.ids.push(t.id);
    else units.push({ group: g, ids: [t.id] });
  }
  return { pinned, units, all: sorted.map((t) => t.id) };
}

// The windows this one can take tabs from: every other normal window of the same kind (never an Incognito window
// into a normal one, or the other way), each named by the tab in front and how many tabs it has, in Chrome's order.
// windows: [{ id, incognito }] from chrome.windows.getAll({ windowTypes: ['normal'] }); tabs: every tab.
export function mergeChoices(windows, tabs, intoId) {
  const into = windows.find((w) => w.id === intoId);
  if (!into) return [];
  return windows.filter((w) => w.id !== intoId && Boolean(w.incognito) === Boolean(into.incognito)).map((w) => {
    const here = tabs.filter((t) => t.windowId === w.id);
    const front = here.find((t) => t.active) || here[0];
    return here.length ? { id: w.id, title: windowName(front), n: here.length } : null;
  }).filter(Boolean);
}

// A window's name, in Merge's list and its result: the title of its tab in front, or its address without one.
export function windowName(front) {
  return front?.title || front?.url || 'Untitled tab';
}
