// The activity log: what the extension did and why, kept in this computer's Chrome storage for 30 days and read on the
// Log page (log/log.html), opened from Settings, so something that happened can be traced afterward. Every build keeps
// what it did (tabs slept and why, tabs woken or unloaded, closes, reloads, paused extensions, Cool Head's requests,
// errors); the test build (build.js) also keeps each routine check and reading, which would fill Chrome's storage in
// days. Entries older than 30 days, and past the newest 20,000, are dropped.
//
// Sites appear by host name only (logic/explain.js, host), never a full address, a page title, or anything typed.
import { TEST_BUILD } from './build.js';

export const LOG_KEY = 'testLog';
export const LOG_MAX = 20000;
export const LOG_DAYS = 30;
// Kept only by the test build: every check, Cool Head's readings, the link's comings and goings, and pages' typing
// and call reports, many a minute.
export const ROUTINE = new Set(['check', 'memory', 'link', 'page']);

let queue = Promise.resolve();

// kind: a short word the Log page can filter on (slept, check, link, memory, coolHead, you, rest, page, chrome, error).
export function log(kind, text, data) {
  if (!TEST_BUILD && ROUTINE.has(kind)) return Promise.resolve();
  const entry = { at: Date.now(), kind, text, ...(data ? { data } : {}) };
  // One write at a time, so two events at once can't drop each other.
  queue = queue.then(async () => {
    const got = await chrome.storage.local.get(LOG_KEY);
    const all = Array.isArray(got[LOG_KEY]) ? got[LOG_KEY] : [];
    all.push(entry);
    await chrome.storage.local.set({ [LOG_KEY]: kept(all, entry.at) });
  }).catch(() => {});
  return queue;
}

// The entries kept: the last 30 days, at most the newest LOG_MAX. One from a time ahead of the clock is kept, so a
// clock set back loses nothing.
export function kept(all, now) {
  const since = now - LOG_DAYS * 24 * 60 * 60 * 1000;
  return all.filter((e) => typeof e?.at === 'number' && e.at >= since).slice(-LOG_MAX);
}

// For promise chains: logs the error as well as printing it, so a failure in a test shows up on the Log page.
export function oops(e) {
  console.error(e);
  const where = String(e?.stack || '').split('\n').slice(1, 2).join('').trim();
  log('error', String(e?.message || e), where ? { where } : null);
}

export const testBuild = TEST_BUILD;
