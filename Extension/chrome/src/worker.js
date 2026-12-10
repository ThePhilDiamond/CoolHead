// Cool Head for Chrome's service worker. Chrome may stop it at any moment and start it again for the next event,
// so every handler reads its state from storage (store.js) and nothing depends on a variable surviving.
// The rules themselves are pure functions in logic/, tested in Node; this file only gathers, acts, and records.
import * as store from './store.js';
import * as W from './logic/words.js';
import { planSleep, planSleepHidden, nextDueAt, canSleepOnItsOwn, whyAwake, LEVELS, LEAVE_DELAYS_MS, WOKEN_MS } from './logic/plan.js';
import { recordActivation, pruneUse, replaceId, lastUsed, tabToShowInstead } from './logic/usage.js';
import { nextAuto, autoAllowed, AUTO_OFF, currentMemory } from './logic/auto.js';
import { toolbarLevel, drawToolbarIcon, iconStyleOf } from './logic/toolbar-icon.js';
import { lookOf } from './logic/look.js';
import { findDuplicates, duplicateCount, awakeCopies } from './logic/duplicates.js';
import { startPlan, join, leave, groupPlan } from './logic/session.js';
import { rematch, keepRecord, windowOrdinals } from './logic/keep.js';
import { restPlan, shouldWake, columns, move, withOpenTabs } from './logic/extensions.js';
import { migrationPlan, suspenders, suspendedAt } from './logic/migrate.js';
import { heldCounts, siteOf, siteRuleFor, heldReasons, risk } from './logic/reasons.js';
import { savable, defaultWords, cleanWords, folderTitle, dayText, splitParent, urlsIn, pagesIn, mergeSteps, mergeChoices, windowName, samePage, SAVED_CLOSE_MS, SAVED_LATE_MS } from './logic/windows.js';
import { report, sameReport, reportDue, REPORT_EVERY_MS } from './logic/protocol.js';
import { buildView, buildStart, contextFrom, asleepCount } from './logic/view.js';
import { toFold, midnightOf } from './logic/groups.js';
import { reloadable, chatTabs, chatHeld, chatSettingsUrl, isGmail, originOf, hostOf, CHAT, CHAT_SETTINGS_URL } from './logic/days.js';
import { LinkClient } from './link-client.js';
import * as sites from './sites.js';
import { log, oops, testBuild, trimLog } from './log.js';
import { host, explainCheck, checkSentence, ago } from './logic/explain.js';
import { SLEEP_MARK, withRealTitle, markInPage, unmarkInPage } from './logic/mark.js';
import { noteWindows, restorePlan, RESTORE_CHECK_MS } from './logic/minimized.js';

const VERSION = chrome.runtime.getManifest().version;
const ALL_SITES = { origins: ['<all_urls>'] };
const MANAGEMENT = { permissions: ['management'] };
const BOOKMARKS = { permissions: ['bookmarks'] };

// The activity log drops what's older than 30 days each time the worker starts, not only when it next writes.
trimLog();

// ---------- gathering ----------

// Every tab this worker looks at comes through these two, with the page's own title: a sleeping tab's title starts with
// Cool Head's mark (logic/mark.js), which must never reach a bookmark, a list in the popup, or a kept tab's record.
function tabsNow(query) { return chrome.tabs.query(query).then((tabs) => tabs.map(withRealTitle)); }
function tabNow(tabId) { return chrome.tabs.get(tabId).then(withRealTitle); }

async function gather() {
  const [tabs, s, win, windows] = await Promise.all([
    tabsNow({}),
    store.load(),
    chrome.windows.getLastFocused().catch(() => null),
    chrome.windows.getAll({ windowTypes: ['normal'] }).catch(() => []),
  ]);
  const now = Date.now();
  const minimizedIds = windows.filter((w) => w.state === 'minimized').map((w) => w.id);
  return { tabs, s, now, focusedWindowId: win?.id ?? null, minimizedIds, ctx: contextFrom(s, tabs, win?.id ?? null, now, minimizedIds) };
}

// Whether a window is minimized now, for the check just before a tab sleeps.
function isMinimized(windowId) {
  return chrome.windows.get(windowId).then((w) => w.state === 'minimized', () => false);
}

function planCtx(s, ctx, now) {
  return { ...ctx, autoMode: s.auto?.mode || 'off', autoAllowed: autoAllowed(s.link, now) };
}

// ---------- sleeping ----------

// Each tab is checked again just before it sleeps: it may have come to the front or started playing sound
// since the plan was made. Every sleep is chrome.tabs.discard, never a stand-in page, so a tab keeps its place and
// icon, and its title with "zzZ" before it (logic/mark.js), and still works if this extension is removed. Extensions that swap in a page of their own, as The
// Marvellous Suspender does, leave tabs pointing at a page that's gone once the extension is removed or broken.
// Tabs this worker is unloading right now, so the test log can tell its own sleeps from Chrome's.
const unloading = new Set();

// shown: a title for the mark to go before when the page has none of its own.
async function sleepTab(tabId, { force = false, shown = '' } = {}) {
  const t = await tabNow(tabId).catch(() => null);
  if (!t) return { why: 'it closed meanwhile' };
  // the tab in front sleeps only when its window is minimized (logic/minimized.js)
  const front = t.active;
  if (front && !(await isMinimized(t.windowId))) return { why: 'it came to the front', t };
  if (t.discarded) return { why: 'it was already asleep', t };
  if (!force && t.audible) return { why: 'it started playing sound', t };
  marking.add(tabId);
  try {
    await titleMark(tabId, true, shown || t.title);
    // Marking can take up to a second on a busy page, and Chrome unloads even the tab in front, so the checks above
    // are made again; a tab that stays awake gets its own title back.
    const now = await tabNow(tabId).catch(() => null);
    const onScreen = now && now.active && !(await isMinimized(now.windowId));
    const why = !now ? 'it closed meanwhile' : now.discarded ? 'it was already asleep' : onScreen ? 'it came to the front'
      : (!force && now.audible) ? 'it started playing sound' : null;
    if (why) {
      if (now && !now.discarded) await titleMark(tabId, false);
      return { why, t };
    }
    unloading.add(tabId);
    setTimeout(() => unloading.delete(tabId), 5000);
    const d = await chrome.tabs.discard(tabId).catch(() => null);
    if (d && d.discarded !== false) {
      // a minimized window's front tab: noted at once, whoever asked for the sleep, so it's woken as soon as its window
      // comes back; Chrome unloaded it in place when the ID stays the same (test T23), and then won't reload it itself
      if (now.active) await store.change((s) => ({ frontAsleep: { ...s.frontAsleep, [d.id]: { inPlace: d.id === tabId } } }));
      return { id: d.id, t };
    }
    // still awake, so its title goes back to the page's own
    await titleMark(tabId, false);
    return { why: 'Chrome refused', t };
  } finally {
    marking.delete(tabId);
  }
}

// Tabs being marked and put to sleep right now, so the start-up check below leaves their mark alone.
const marking = new Set();

// A mark on a tab that's awake: left by a worker that stopped between marking a tab and putting it to sleep (an
// update, or Chrome ending the worker). It comes off each time the worker starts.
async function unmarkAwake() {
  const awake = await chrome.tabs.query({ discarded: false });
  for (const t of awake) {
    if (t.title?.includes(SLEEP_MARK) && !marking.has(t.id)) await titleMark(t.id, false);
  }
}

// Puts Cool Head's mark before the title of a tab about to sleep, or takes it off one that didn't (logic/mark.js).
// It needs access to the site, which the person gives for typing and calls; without it, or on a page no extension may
// change (Chrome's own pages, the Web Store), the tab sleeps unmarked. A page that doesn't answer within a second
// sleeps unmarked too, so a stuck page never holds up sleeping.
// `shown` is the title Chrome shows now, for a page with no title of its own.
async function titleMark(tabId, on, shown = '') {
  const run = chrome.scripting.executeScript({ target: { tabId }, injectImmediately: true, func: on ? markInPage : unmarkInPage, args: on ? [SLEEP_MARK, shown] : [SLEEP_MARK] })
    .then((r) => r?.[0]?.result === true).catch(() => false);
  return Promise.race([run, new Promise((res) => setTimeout(() => res(false), 1000))]);
}

// opts.why(tab): the test log's reason for each sleep.
async function sleepMany(ids, opts = {}) {
  const slept = [];
  for (const id of ids) {
    const r = await sleepTab(id, opts);
    const site = r.t ? host(r.t.url) : 'a tab';
    if (r.id != null) {
      slept.push(r.id);
      log('slept', `Slept ${site}: ${opts.why ? opts.why(r.t) : 'asked'}`, { tab: r.id });
    } else {
      log('spared', `Did not sleep ${site}: ${r.why}`, { tab: id });
    }
  }
  if (slept.length) {
    await store.change((s) => ({ asleep: [...new Set([...s.asleep, ...slept])] }));
  }
  return slept;
}

let sweepTimer = null;
function sweepSoon(ms) {
  clearTimeout(sweepTimer);
  // setTimeout covers the usual case while the worker is awake; the alarm covers a worker that stopped meanwhile.
  sweepTimer = setTimeout(() => sweep().catch(oops), Math.max(0, ms));
  chrome.alarms.create('sweep', { when: Date.now() + Math.max(ms, 30000) });
}

// The last check's sentence in the test log, so an unchanged check isn't written again every minute.
let lastCheck = '';

async function sweep() {
  await windowsChanged();
  const { tabs, s, now, ctx } = await gather();
  const pc = planCtx(s, ctx, now);
  if (testBuild) {
    const sentence = checkSentence(explainCheck(tabs, pc), pc);
    if (sentence !== lastCheck) { lastCheck = sentence; log('check', sentence); }
  }
  // While Chrome is offline a sleeping tab couldn't reload, so nothing sleeps on its own (Settings, Offline).
  const held = s.offlineHold !== false && self.navigator.onLine === false;
  const ids = held ? [] : planSleep(tabs, pc);
  if (ids.length) await sleepMany(ids, { why: (t) => sleepWhy(pc, t, now) });
  const due = nextDueAt(tabs, pc);
  if (due != null) sweepSoon(due - Date.now() + 500);
  await refreshBadge();
  await maybeReport();
}

function sleepWhy(pc, t, now) {
  const used = `last used ${ago(lastUsed(t, pc.use), now)}`;
  if (pc.sessionIds) return `outside the session, ${used}`;
  if (pc.level === 'auto') return `Auto with memory ${pc.autoMode}, ${used}`;
  return `${pc.level}, not among the most used, ${used}`;
}

// ---------- the badge and the right-click item ----------

// The toolbar icon, like Cool Head's menu bar icon: the melting snowflake with a badge for memory's level (see
// logic/toolbar-icon.js), redrawn only when the level or the toolbar's light or dark changes. No number on it: a count
// of tabs asleep says nothing about whether to act, so it's in the title and the popup instead.
let iconKey = null;
async function refreshBadge() {
  const [tabs, s] = await Promise.all([tabsNow({}), store.load()]);
  const n = asleepCount(tabs, s.asleep);
  const memory = currentMemory(s.link, Date.now());
  const level = toolbarLevel(memory);
  const style = iconStyleOf(s.iconStyle);
  const key = `${level}|${s.toolbarDark ? 'dark' : 'light'}|${style}`;
  if (key !== iconKey && typeof OffscreenCanvas === 'function') {
    const imageData = {};
    for (const size of [16, 32]) {
      const c = new OffscreenCanvas(size, size);
      const ctx = c.getContext('2d');
      drawToolbarIcon(ctx, size, level, Boolean(s.toolbarDark), style);
      imageData[size] = ctx.getImageData(0, 0, size, size);
    }
    await chrome.action.setIcon({ imageData }).then(() => { iconKey = key; }, () => {});
  }
  await chrome.action.setBadgeText({ text: '' });
  // The badge is a picture; the title is what a screen reader says for the toolbar button.
  await chrome.action.setTitle({ title: `${W.NAME}. ${memory ? `${W.MEMORY_TITLE[memory]}. ` : ''}${W.asleepLine(n)}` });
}

function ensureMenu() {
  chrome.contextMenus.removeAll(() => {
    // Install and a new run of Chrome can both ask for the menu at once; the second create is then a duplicate,
    // which is harmless, so its error is read and dropped.
    chrome.contextMenus.create({ id: 'keep', title: W.MENU_KEEP, type: 'checkbox', contexts: ['page', 'frame', 'action'] }, () => void chrome.runtime.lastError);
    chrome.contextMenus.create({ id: 'site', title: W.menuSite('this site'), type: 'checkbox', contexts: ['page', 'frame', 'action'] }, () => void chrome.runtime.lastError);
    // The test build only: the Log page from the toolbar button's right-click menu too (every build has it in Settings).
    if (testBuild) chrome.contextMenus.create({ id: 'log', title: 'Open the activity log', contexts: ['action'] }, () => void chrome.runtime.lastError);
  });
}

async function refreshMenu(tab) {
  if (!tab) return;
  const s = await store.load();
  const kept = s.kept.some((r) => r.tabId === tab.id);
  // Hidden for a pinned tab, as in the popup: pinned tabs stay loaded already.
  chrome.contextMenus.update('keep', { checked: kept, visible: !tab.pinned }, () => void chrome.runtime.lastError);
  // The site's own name in the item, for web pages only.
  const host = siteOf(tab.url);
  chrome.contextMenus.update('site', { title: W.menuSite(host || 'this site'), checked: Boolean(siteRuleFor(tab.url, s.keepSites)), visible: Boolean(host) }, () => void chrome.runtime.lastError);
}

// ---------- keep ----------

async function setKeep(tabId, on) {
  const tab = await tabNow(tabId).catch(() => null);
  if (!tab) return null;
  const all = await tabsNow({});
  await store.change((s) => {
    const others = s.kept.filter((r) => r.tabId !== tabId);
    return { kept: on ? [...others, keepRecord(tab, windowOrdinals(all))] : others };
  });
  // Also tells Chrome's own Memory Saver to leave it: "stays loaded until you un-keep it" (design, "Keep").
  await chrome.tabs.update(tabId, { autoDiscardable: !on }).catch(() => {});
  await refreshMenu(tab);
  return tab;
}

async function refreshKeptPositions() {
  const tabs = await tabsNow({});
  const byId = new Map(tabs.map((t) => [t.id, t]));
  const ord = windowOrdinals(tabs);
  await store.change((s) => {
    let changed = false;
    const kept = s.kept.map((r) => {
      const t = byId.get(r.tabId);
      if (!t) return r;
      const next = { ...r, url: t.url, title: t.title || r.title, index: t.index, windowOrdinal: ord.get(t.windowId) ?? r.windowOrdinal };
      if (JSON.stringify(next) !== JSON.stringify(r)) changed = true;
      return next;
    });
    return changed ? { kept } : null;
  });
}

async function findKeptAgain() {
  const tabs = await tabsNow({});
  await store.change((s) => {
    const pendingRecords = [...s.kept, ...s.keepQuestions.map((q) => q.record)];
    const { kept, questions, lost } = rematch(pendingRecords, tabs);
    // A kept tab that isn't open yet may still be on its way back (Chrome restores windows over a few seconds);
    // it is kept in the list until the check a minute later, then let go.
    const late = Date.now() - (s.runStartedAt || 0) < 60000 ? lost : [];
    return { kept: [...kept, ...late], keepQuestions: questions };
  });
  const s = await store.load();
  for (const r of s.kept) chrome.tabs.update(r.tabId, { autoDiscardable: false }).catch(() => {});
}

// ---------- the session ----------

async function startSession(tabIds) {
  const { tabs, s, now, ctx } = await gather();
  // offline, with the hold on (Settings, Offline), a session doesn't start: its other tabs would sleep and could not
  // reload until Chrome is back online
  if (offlineHeld(s)) { log('you', 'Start a session: Chrome is offline, so it did not start'); return W.DONE.sessionOffline; }
  const plan = startPlan(tabs, tabIds, ctx);
  await store.change(() => ({ session: { active: true, tabIds: plan.sessionIds, startedAt: now } }));
  const slept = await sleepMany(plan.sleep, { why: () => 'outside the session you started' });
  log('you', `Started a session with ${plan.sessionIds.length} tabs; ${slept.length} slept`);
  await restExtensions('session');
  await refreshBadge();
  await maybeReport(true);
  return W.DONE.started(plan.sessionIds.length, slept.length);
}

async function endSession(save, name) {
  const s = await store.load();
  if (!s.session?.active) return W.DONE.ended;
  let message = W.DONE.ended;
  if (save) {
    const tabs = await tabsNow({});
    const plan = groupPlan(tabs, s.session.tabIds);
    const title = (name || '').trim() || W.defaultGroupName(new Date(s.session.startedAt || Date.now()));
    let grouped = 0;
    for (const ids of Object.values(plan.byWindow)) {
      try {
        const groupId = await chrome.tabs.group({ tabIds: ids });
        await chrome.tabGroups.update(groupId, { title });
        grouped += ids.length;
      } catch { /* a window closed meanwhile: its tabs simply are not grouped */ }
    }
    message = W.DONE.saved(grouped, title, plan.alreadyGrouped.length);
  }
  log('you', save ? `Ended the session and saved it as a group` : 'Ended the session');
  await store.change(() => ({ session: null }));
  await store.change((st) => ({ rest: { ...st.rest, session: false } }));
  await wakeExtensionsIfDone();
  await maybeReport(true);
  return message;
}

// ---------- rest extensions ----------

async function hasManagement() {
  return chrome.permissions.contains(MANAGEMENT);
}

function hasSites() {
  return chrome.permissions.contains(ALL_SITES).catch(() => false);
}

// Reloads the tabs open for days that can reload without losing anything (logic/days.js, reloadable), checked again
// now rather than taken from the popup. Each one's start time is forgotten at once, so the card does not offer it
// again before the new page says when it started; only the time read here, since a page that reloads quickly may
// have said its own new start meanwhile.
async function reloadOld() {
  const [{ tabs, s, ctx }, sites] = await Promise.all([gather(), hasSites()]);
  // offline, with the hold on, nothing reloads, whether Cool Head or the popup asks: the pages could not load again
  if (offlineHeld(s)) { log('you', 'Reload tabs open for days: Chrome is offline, so none reloaded'); return { ok: false, count: 0, done: W.DONE.offlineNoReload }; }
  const rows = reloadable(tabs, s, ctx, sites);
  const done = (await Promise.all(rows.map((r) => chrome.tabs.reload(r.id).then(() => r, () => null)))).filter(Boolean);
  if (done.length) {
    await store.change((st) => {
      const loadedAt = { ...st.loadedAt };
      for (const r of done) if (loadedAt[r.id]?.at === r.at && loadedAt[r.id]?.origin === r.origin) delete loadedAt[r.id];
      return { loadedAt };
    });
  }
  log('closed', rows.length ? `Reloaded ${done.length} of ${rows.length} tabs open for days` : 'No tabs open for days to reload');
  return { ok: rows.length === 0 || done.length > 0, count: done.length, done: W.DONE.reloaded(done.length, rows.length) };
}

// Gmail's settings at Chat and Meet, in a Gmail tab with Chat, brought forward: only the part of its address after
// "#" changes (logic/days.js, chatSettingsUrl), so Gmail does not reload and stays on that tab's account. A tab with
// a call, screen sharing, or typing not sent is left as it is. Asked by Cool Head, which asks every linked profile,
// only a profile whose own report counts a Gmail tab with Chat acts, so "I use Chat", and Chat already off, hold
// there too; the others answer not done, with no words, so the profile that acted speaks. From the popup, any Gmail
// tab if none is counted, and a new one only when no Gmail tab is open. Once opened, the card goes without site
// access (`chatOpened`), since only Gmail knows whether Chat was turned off.
async function openChatSettings({ create = true } = {}) {
  const [{ tabs, s, ctx }, sites] = await Promise.all([gather(), hasSites()]);
  const withChat = chatTabs(tabs, s, sites);
  // from the popup: the counted ones first, then any other Gmail tab, awake ones before sleeping ones
  const others = create ? tabs.filter((t) => isGmail(t.url) && !withChat.includes(t)).sort((a, b) => Number(a.discarded) - Number(b.discarded)) : [];
  const candidates = [...withChat, ...others];
  if (!candidates.length && !create) return { ok: false, count: 0, done: '' };
  const tab = candidates.find((t) => !chatHeld(t, ctx));
  if (candidates.length && !tab) return { ok: false, count: 0, done: W.DONE.chatHeld };
  const opened = tab
    ? await chrome.tabs.update(tab.id, { url: chatSettingsUrl(tab.url), active: true }).catch(() => null)
    : await chrome.tabs.create({ url: CHAT_SETTINGS_URL }).catch(() => null);
  if (!opened) return { ok: false, count: 0, done: W.DONE.failed };
  await chrome.windows.update(opened.windowId, { focused: true }).catch(() => {});
  await store.save({ chatOpened: true });
  maybeReport().catch(oops);
  return { ok: true, count: 0, done: W.DONE.chatOpened };
}

// Why extensions may not pause now, or '' when they may: only with Pause extensions on (the person's own setting),
// and for memory only while Auto says memory is short, since the pause ends when Auto goes back to off; started with
// Auto already off, nothing would end it.
const restRefused = (st, reason) => {
  if (!st.restEnabled) return W.PAUSE_OFF;
  if (reason === 'memory' && (st.auto?.mode || 'off') === 'off') return W.PAUSE_NOT_NEEDED;
  // a session ended before its pause was recorded: nothing would end the pause
  if (reason === 'session' && !st.session?.active) return W.DONE.ended;
  return '';
};
// Whether the pause for this reason is still on: an ended session or a memory pause ended by Auto clears it.
const restLive = (st, reason) => (reason === 'session' ? st.rest.session : st.rest.memory);

// Pausing and waking take turns: each runs to its end before the next starts, so a wake never runs while a pause is
// still turning extensions off, and the last word on each extension is the record's.
let managing = Promise.resolve();
const takingTurns = (fn) => {
  const run = managing.then(fn);
  managing = run.catch(() => {});
  return run;
};
// Calls to Chrome inside a turn wait as long as Chrome takes: one given up on could still land later, a turn-off
// after the wake that turned it back on, and leave an extension off with no record of it. If one never answers, the
// queue waits until Chrome stops the worker; the record survives, and the next worker turns paused ones back on.

// Every way to pause extensions comes through here, so the checks live here rather than in each caller. They are
// checked again as the pause is recorded and before each extension is turned off, since the person can change a
// setting, end the session, or memory can clear, while Chrome answers; a wake asked for meanwhile runs after.
// The report goes after the turn, and is not waited for: its reads of tabs and groups have nothing to do with
// extensions, so one that is slow never holds a wake.
async function restExtensions(reason) {
  const r = await takingTurns(() => restNow(reason));
  maybeReport().catch(oops);
  return r;
}

async function restNow(reason) {
  const s = await store.load();
  const refused = restRefused(s, reason);
  if (refused) return { ok: false, count: 0, done: refused };
  if (!(await hasManagement())) return { ok: false, count: 0, done: W.DONE.restNeedsYes };
  const [exts, tabs] = await Promise.all([chrome.management.getAll(), tabsNow({})]);
  const open = withOpenTabs(tabs);
  // Recorded before any is turned off, so a worker stopped halfway still knows to turn them back on. Turning on
  // one that was never turned off does nothing, so recording too many is harmless; recording too few isn't.
  let ids = [];
  let spared = [];
  let late = '';
  await store.change((st) => {
    late = restRefused(st, reason);
    if (late) return null;
    ids = restPlan(exts, st.safeList, chrome.runtime.id, open);
    spared = restPlan(exts, st.safeList, chrome.runtime.id).filter((id) => !ids.includes(id));
    return { rest: { ids: [...new Set([...st.rest.ids, ...ids])], session: st.rest.session || reason === 'session', memory: st.rest.memory || reason === 'memory' } };
  });
  if (late) return { ok: false, count: 0, done: late };
  if (spared.length) log('rest', `Left on ${exts.filter((e) => spared.includes(e.id)).map((e) => e.name).join(', ')}: its tabs are open`);
  const rested = [];
  let skipped = 0;
  for (const id of ids) {
    // The pause ended (Pause extensions turned off, the session ended, or memory cleared), or this one moved to
    // Always on, since the last one: it stays on.
    const now = await store.load();
    if (!restLive(now, reason) || !now.rest.ids.includes(id)) { skipped++; continue; }
    try {
      await chrome.management.setEnabled(id, false);
      rested.push(id);
    } catch { /* Chrome refused (it may be required by policy): leave it on */ }
  }
  const names = exts.filter((e) => rested.includes(e.id)).map((e) => e.name);
  const refusedBy = ids.length - rested.length - skipped;
  log('rest', `Turned off ${W.plural(rested.length, 'extension')} (${reason === 'session' ? 'a session' : 'memory'})${names.length ? `: ${names.join(', ')}` : ''}${skipped ? `; ${skipped} stayed on, as the pause ended or a setting changed meanwhile` : ''}${refusedBy ? `; Chrome kept ${refusedBy} on` : ''}`);
  // the pause ended meanwhile: the ones turned off come back on with the wake that follows, so the answer says so
  const after = await store.load();
  const ended = restRefused(after, reason) || (restLive(after, reason) ? '' : W.DONE.ended);
  if (ended && reason === 'memory') return { ok: false, count: 0, done: restRefused(after, reason) || W.PAUSE_NOT_NEEDED };
  return { ok: true, count: rested.length, done: W.DONE.rested(rested.length) };
}

// Rested extensions come back as soon as no reason to rest is left, so a dropped link or an ended session never
// leaves the person's extensions off.
async function wakeExtensionsIfDone() {
  await takingTurns(wakeNow);
  maybeReport().catch(oops);
}

async function wakeNow() {
  const s = await store.load();
  if (!shouldWake(s.rest)) return;
  // Without the permission they can't be turned on; the list is kept, so they come back if it is given again.
  if (!(await hasManagement())) return;
  // One uninstalled meanwhile leaves the list; one Chrome refuses to turn on stays on it, so the next wake tries again
  // and the popup still counts it as paused. If Chrome cannot list them, every one is tried.
  const installed = await chrome.management.getAll().then((all) => new Set(all.map((e) => e.id)), () => null);
  const done = [];
  let woken = 0;
  let keptOff = 0;
  for (const id of s.rest.ids) {
    if (installed && !installed.has(id)) { done.push(id); continue; }
    try {
      await chrome.management.setEnabled(id, true);
      done.push(id);
      woken++;
    } catch { keptOff++; }
  }
  if (woken) log('rest', `Turned ${W.plural(woken, 'extension')} back on`);
  if (keptOff) log('rest', `Chrome kept ${W.plural(keptOff, 'extension')} off, to try again at the next wake`);
  // Only these leave the list: a rest that started meanwhile keeps its own.
  await store.change((st) => ({ rest: { ...st.rest, ids: st.rest.ids.filter((id) => !done.includes(id)) } }));
}

// ---------- the link to Cool Head ----------

const link = new LinkClient({
  connect: (name) => chrome.runtime.connectNative(name),
  lastError: () => chrome.runtime.lastError?.message,
  helloInfo: () => ({ version: VERSION, level: cachedLevel }),
  onStatus: (status, app) => onLinkStatus(status, app).catch(oops),
  onState: (state) => onLinkState(state),
  onRequest: (req) => onLinkRequest(req),
});
let cachedLevel = 'balanced';

async function onLinkStatus(status, app) {
  const s = await store.change((st) => {
    if (st.link.status !== status) log('link', `Link to Cool Head: ${status}${app ? ` (${app})` : ''}`);
    const patch = { link: { ...st.link, status, app: app || st.link.app } };
    if (status !== 'linked') {
      // Carry on alone, with nothing lost: Auto stops acting on an old reading, the level stays as chosen,
      // and extensions rested because memory was tight come back on.
      patch.link.state = null;
      patch.link.stateAt = null;
      patch.auto = AUTO_OFF;
      patch.rest = { ...st.rest, memory: false };
      // A level the person never chose went to Auto only because Cool Head was there; alone, it goes back, so
      // tabs keep sleeping instead of waiting for Cool Head.
      if (!st.levelChosen && st.level === 'auto') patch.level = 'balanced';
    } else if (!st.levelChosen && st.level !== 'auto') {
      // The person never picked a level: Auto is the better start once Cool Head can say when memory is short.
      patch.level = 'auto';
    }
    return patch;
  });
  cachedLevel = s.level;
  if (status !== 'linked') {
    await wakeExtensionsIfDone();
    if (status === 'notRunning' || status === 'notLinked') scheduleReconnect(10000);
  } else {
    await maybeReport(true);
  }
}

async function onLinkState(state) {
  const now = Date.now();
  let before;
  const s = await store.change((st) => {
    before = st.auto?.mode || 'off';
    if (st.link.state?.memory !== state.memory || st.link.state?.auto !== state.auto) {
      log('memory', `Cool Head says memory is ${state.memory}${state.auto === false ? ', and Auto may not follow it' : ''}`, state);
    }
    return { link: { ...st.link, state, stateAt: now }, auto: nextAuto(st.auto, state.memory, now) };
  });
  await refreshBadge();
  const after = s.auto.mode;
  if (after !== before) {
    log('memory', `Auto went from ${before} to ${after}`);
    // Resting on tight memory is part of Auto, and only when the person lets Auto follow Cool Head.
    if (after === 'veryTight' && s.level === 'auto' && autoAllowed(s.link, now)) await restExtensions('memory');
  }
  // Memory has cleared: extensions rested for memory come back, whoever asked (Auto or Cool Head's card). Checked on
  // every reading with Auto off, not only the one that turned it off, so a pause for memory never outlasts it.
  if (after === 'off' && s.rest.memory) {
    await store.change((st) => ({ rest: { ...st.rest, memory: false } }));
    await wakeExtensionsIfDone();
  }
  // Auto sleeps one tab per reading, oldest first; the next reading, 10 seconds on, decides whether another goes.
  if (s.level === 'auto' && !s.session?.active) await sweep();
  else await maybeReport();
}

// While Chrome is offline with the hold on (Settings, Offline), nothing sleeps or reloads, whoever asks (Cool Head,
// the popup, or a shortcut; reloadOld and startSession check it themselves): a tab could not load again until Chrome
// is back online.
const offlineHeld = (s) => s.offlineHold !== false && self.navigator.onLine === false;

async function onLinkRequest(req) {
  log('coolHead', `Cool Head asked: ${req.action}`);
  const r = await answerLinkRequest(req);
  log('coolHead', `Answered ${req.action}: ${r.ok ? 'done' : 'not done'}, ${r.count}${r.done ? `. ${r.done}` : ''}`);
  return r;
}

async function answerLinkRequest({ action }) {
  const { tabs, s, now, ctx } = await gather();
  switch (action) {
    case 'sleepHidden': {
      // offline, with the hold on (Settings, Offline), nothing sleeps on Cool Head's asking either: a sleeping tab could
      // not reload until Chrome is back online
      if (offlineHeld(s)) return { ok: false, count: 0, done: W.DONE.offlineHeld };
      const slept = await sleepMany(planSleepHidden(tabs, planCtx(s, ctx, now)), { why: () => "Cool Head's card asked to sleep tabs you are not looking at" });
      await refreshBadge();
      return { ok: true, count: slept.length, done: W.DONE.sleptMany(slept.length) };
    }
    case 'closeDuplicates': {
      const r = await closeDuplicates();
      // Chrome closed none of them: Cool Head says it didn't work, and keeps the option (its done-then-next journey)
      return { ok: !(r.tried && !r.n), count: r.n, done: dupsSaid(r) };
    }
    case 'hideUnusedGroups':
      if (offlineHeld(s)) return { ok: false, count: 0, done: W.DONE.offlineHeld };
      return hideUnusedGroups(tabs, ctx);
    case 'restExtensions':
      // only with Pause extensions on, and only while memory is short: restExtensions checks both
      return restExtensions('memory');
    case 'openExtensionsList': {
      await store.save({ popupScreen: 'safe' });
      const r = await openPopup();
      return r.ok ? { ...r, done: W.DONE.openedExtensions } : r;
    }
    case 'openPopup':
      return openPopup();
    case 'reloadOld':
      return reloadOld();
    case 'openChatSettings':
      return openChatSettings({ create: false });
    default:
      return { ok: false, count: 0, done: '' };
  }
}

async function openPopup() {
  if (await showPopup()) return { ok: true, count: 0, done: '' };
  return { ok: false, count: 0, done: `Click ${W.NAME} in Chrome's toolbar to open it.` };
}

// Opens the popup, in the given window or the one in front. Chrome shows it only in a normal window that's in front
// ("Could not find an active browser window" otherwise: a shortcut pressed in an app's own window, or Chrome behind
// another app), so then it brings the last normal window used to the front and opens it there. False when no Chrome
// window can show it; that's no fault of the extension's, so it isn't an error.
async function showPopup(windowId) {
  try { await chrome.action.openPopup(windowId ? { windowId } : undefined); return true; } catch { /* no window in front */ }
  const win = await chrome.windows.getLastFocused({ windowTypes: ['normal'] }).catch(() => null);
  if (!win) return false;
  try {
    await chrome.windows.update(win.id, { focused: true });
    await chrome.action.openPopup({ windowId: win.id });
    return true;
  } catch { return false; }
}

// "Fold tab groups not used today": folds each group none of whose tabs was used since midnight and puts its tabs
// to sleep, the same groups the report counts (logic/groups.js toFold), so the sentence matches the count Cool Head
// showed: a group already folded whose tabs are asleep or protected is left as it is. Folding, not closing: whether Chrome keeps a closed group saved is untested on Chrome 158 (design),
// and folding loses nothing.
// The tabs folding puts to sleep: loaded and not protected. One rule for the press and the report's count.
const foldSleeps = (ctx) => (t) => !t.discarded && canSleepOnItsOwn(t, ctx);

async function hideUnusedGroups(tabs, ctx) {
  const groups = await chrome.tabGroups.query({});
  if (!groups.length) return { ok: true, count: 0, done: W.DONE.noGroups };
  let folded = 0;
  const toSleep = [];
  const sleeps = foldSleeps(ctx);
  for (const g of toFold(groups, tabs, ctx.use, midnightOf(Date.now()), sleeps)) {
    const inGroup = tabs.filter((t) => t.groupId === g.id);
    try {
      await chrome.tabGroups.update(g.id, { collapsed: true });
      folded += 1;
    } catch { continue; }
    toSleep.push(...inGroup.filter(sleeps).map((t) => t.id));
  }
  const slept = await sleepMany(toSleep, { why: () => 'in a group not used today' });
  await refreshBadge();
  return { ok: true, count: slept.length, done: W.DONE.foldedGroups(folded, slept.length) };
}

// Returns how many closed, and how many it tried. What closed is read back from Chrome, not assumed, since Chrome can
// refuse some or all of them.
async function closeDuplicates() {
  const { tabs, ctx } = await gather();
  const groups = findDuplicates(tabs, ctx);
  const ids = groups.flatMap((g) => g.closeIds);
  if (!ids.length) return { n: 0, tried: 0 };
  await chrome.tabs.remove(ids).catch(() => {});
  // each copy asked for by its id: Chrome answers with the tab if it's still open, and fails if it's gone, so a
  // failed read can't be taken for a refusal
  const stillOpen = new Set((await Promise.all(ids.map((id) => tabNow(id).then(() => id, () => null)))).filter((id) => id != null));
  const closed = groups.map((g) => ({ title: g.title || 'Untitled tab', n: g.closeIds.filter((id) => !stillOpen.has(id)).length })).filter((g) => g.n > 0);
  const n = closed.reduce((a, g) => a + g.n, 0);
  // What closed, with when, for the popup (src/logic/view.js, dupsResult): shown for a few seconds, then the card goes.
  // A failure (none closed) is a line on the duplicates card, which keeps its button. Replaced by the next close.
  await store.save({ closedDups: n ? { at: Date.now(), groups: closed } : { at: Date.now(), failed: true } });
  log('closed', n ? `Closed ${n} duplicate tabs` : `Chrome closed none of ${ids.length} duplicate tabs`);
  return { n, tried: ids.length };
}
const dupsSaid = (r) => (r.tried && !r.n ? W.DONE.dupsFailed : r.n < r.tried ? W.DONE.closedSomeDuplicates(r.n, r.tried - r.n) : W.DONE.closedDuplicates(r.n));

function scheduleReconnect(ms) {
  setTimeout(() => connectLink().catch(oops), ms);
}

// The host isn't there on Windows or Linux, or before Cool Head sets up the link, so a missing host is tried again
// only every 5 minutes; a host that is there but lost Cool Head is tried every 10 seconds (and keeps itself
// trying the socket meanwhile, per the protocol).
async function connectLink() {
  if (link.connected) return;
  const s = await store.load();
  const now = Date.now();
  if (s.link.status === 'notInstalled' && s.link.attemptAt && now - s.link.attemptAt < 5 * 60 * 1000) return;
  await store.change((st) => ({ link: { ...st.link, attemptAt: now } }));
  link.start();
}

let reportTimer = null;
async function maybeReport(force = false) {
  if (link.status !== 'linked') return;
  const [{ tabs, s, now, ctx }, sites, groups] = await Promise.all([gather(), hasSites(), chrome.tabGroups.query({}).catch(() => null)]);
  const dups = findDuplicates(tabs, ctx);
  const r = report({
    asleep: asleepCount(tabs, s.asleep),
    held: heldCounts(tabs, ctx),
    session: { active: Boolean(s.session?.active), tabs: s.session?.tabIds?.length || 0 },
    duplicates: duplicateCount(dups),
    // the copies whose page is loaded, so Cool Head offers Close duplicates only when it frees memory, as the popup tags it
    duplicatesAwake: awakeCopies(dups, tabs),
    extensionsResting: s.rest.ids.length,
    level: s.level,
    // what "Sleep tabs you aren't looking at" would sleep now, so Cool Head's card can say how many, never how much
    toSleep: planSleepHidden(tabs, planCtx(s, ctx, now)).length,
    // the reload card's tabs and the Chat card's Gmail tabs, so Cool Head's card offers the same (logic/days.js)
    toReload: reloadable(tabs, s, ctx, sites).length,
    chatTabs: chatTabs(tabs, s, sites).length,
    // the groups "Fold tab groups not used today" would change, so Cool Head offers it only when there is one
    groupsToFold: groups ? toFold(groups, tabs, ctx.use, midnightOf(now), foldSleeps(ctx)).length : null,
    // whether unsent typing and calls are checked (access to all sites), so Cool Head promises only what is checked
    checksTyping: sites,
  });
  if (!force && sameReport(r, s.lastReport)) return;
  // On change, at most every 10 seconds (protocol, "report").
  if (!force && !reportDue(s.lastReportAt, now)) {
    clearTimeout(reportTimer);
    reportTimer = setTimeout(() => maybeReport().catch(oops), REPORT_EVERY_MS - (now - s.lastReportAt));
    return;
  }
  if (link.send(r)) await store.save({ lastReport: r, lastReportAt: now });
}

// ---------- a new run of Chrome ----------

// Session storage starts empty with each run of Chrome (and when the extension is reloaded or updated), so a
// missing "run" mark means tab IDs may all have changed: find kept tabs again, end a session that belonged to
// the last run, and bring back any extensions left resting.
let runChecked = null;
function newBrowserRun() {
  // The worker's start and Chrome's onStartup can both call this; one check per worker is enough.
  runChecked ||= checkBrowserRun();
  return runChecked;
}

async function checkBrowserRun() {
  const s = await store.load();
  if (s.run) return;
  await store.save({ run: true, runStartedAt: Date.now() });
  const tabs = await tabsNow({});
  const live = new Set(tabs.map((t) => t.id));
  await store.change((st) => ({
    session: st.session?.active && st.session.tabIds.some((id) => live.has(id)) ? st.session : null,
    asleep: st.asleep.filter((id) => live.has(id)),
    rest: { ...st.rest, memory: false, session: Boolean(st.session?.active && st.session.tabIds.some((id) => live.has(id))) },
  }));
  await findKeptAgain();
  const after = await store.load();
  log('chrome', `A new run of Chrome: ${tabs.length} tabs, ${after.kept.length} kept tabs found again, ${after.keepQuestions.length} to ask about`);
  chrome.alarms.create('find-kept', { delayInMinutes: 1 });
  await wakeExtensionsIfDone();
  await sites.ensure({ injectOpenPages: true });
  ensureMenu();
  await refreshBadge();
}

// ---------- saved windows ----------

// A window saved as a bookmark folder and closed, then reopened asleep (logic/windows.js). Bookmarks is an optional
// permission, asked for in the popup the first time a window is saved.
async function hasBookmarks() {
  return chrome.permissions.contains(BOOKMARKS);
}

async function otherBookmarksId() {
  const [root] = await chrome.bookmarks.getTree();
  const kids = root.children || [];
  return (kids.find((n) => n.folderType === 'other') || kids[1] || kids[0]).id;
}

// The "Cool Head windows" folder, made under Other bookmarks when first needed, and again if it was deleted.
async function windowsParent(s, make) {
  if (s.windowsFolderId) {
    const [got] = await chrome.bookmarks.get(s.windowsFolderId).catch(() => []);
    if (got && !got.url) return got.id;
  }
  if (!make) return null;
  const made = await chrome.bookmarks.create({ parentId: await otherBookmarksId(), title: W.WINDOWS_FOLDER });
  await store.save({ windowsFolderId: made.id });
  return made.id;
}

// The window to save: the last one used, never a popup or an app window.
async function windowToSave() {
  const win = await chrome.windows.getLastFocused({ windowTypes: ['normal'], populate: true }).catch(() => null);
  return win ? { id: win.id, tabs: (win.tabs || []).map(withRealTitle).sort((a, b) => a.index - b.index) } : null;
}

async function windowsView(tabs, s, now) {
  const win = await windowToSave();
  const here = win ? win.tabs : [];
  const urls = here.map((t) => t.url || t.pendingUrl).filter(savable);
  const ctx = contextFrom(s, tabs, win?.id ?? null, now);
  const risky = here.filter((t) => risk(heldReasons(t, { ...ctx, sessionIds: null }))).map((t) => t.title || host(t.url));
  const granted = await hasBookmarks();
  let saved = [];
  let others = [];
  if (granted) {
    const parent = await windowsParent(s, false);
    const [tree] = parent ? await chrome.bookmarks.getSubTree(parent).catch(() => []) : [];
    if (tree) ({ saved, others } = splitParent(tree.children, s.savedWindows || [], now));
  }
  return { tabsHere: urls.length, defaultWords: defaultWords(urls), day: dayText(now), granted, risky, saved, others };
}

// Windows being saved right now, by window ID, from Save and close until the window has closed or the save has failed:
// a second press meanwhile, from this popup or another, would write a second folder.
const saving = new Set();

// Saves every page in the window to a new folder, checks they're all there, and only then closes the window, after
// SAVED_CLOSE_MS, so the dialog can show it saved first. When it's the only window, a new one opens first, so Chrome
// stays open. Answers { said, saved, name }: saved only once the folder holds every page, and name is the folder's.
async function saveWindow(m) {
  const no = (said) => ({ said, saved: false });
  if (!(await hasBookmarks())) return no(W.WINDOWS_ASKS);
  await resumed;   // a window a stopped worker left waiting to close is held again first
  const s = await store.load();
  const now = Date.now();
  const win = await windowToSave();
  if (!win) return no(W.WINDOWS_NOTHING);
  if (saving.has(win.id)) return no(W.WINDOWS_SAVING_ALREADY);
  saving.add(win.id);
  let closing = false;
  try {
    const r = await saveNow(win, m, s, now);
    closing = r.saved;
    if (closing) await closeSoon(win.id, r.folder);
    const { folder, ...answer } = r;
    return closing ? { ...answer, windowId: win.id } : answer;
  } finally {
    if (!closing) saving.delete(win.id);
  }
}

// The close waits in a timer, which ends if Chrome stops the worker first, so it is written down too: the next start
// of the worker carries it out (resumeCloses), and the alarm, the soonest Chrome allows, makes sure there is one.
// Session storage clears when Chrome quits or the extension reloads, as window and tab IDs end then.
async function closeSoon(id, folder) {
  const due = Date.now() + SAVED_CLOSE_MS;
  await store.change((st) => ({ closingWindows: [...st.closingWindows, { windowId: id, due, folder }] })).catch(oops);
  chrome.alarms.create('close-saved', { delayInMinutes: 0.5 });
  setTimeout(() => finishClose(id, folder), SAVED_CLOSE_MS);
}

// One close at a time: two at once would each count the other's window as left, and could leave Chrome with none. The
// note is removed before closing, so a window that stays open, or a stop partway, isn't taken up by a later start.
let closes = Promise.resolve();
const forgetClose = (id) => store.change((st) => ({ closingWindows: st.closingWindows.filter((c) => c.windowId !== id) }));
function finishClose(id, folder, late = false) {
  closes = closes
    .then(() => forgetClose(id).catch(oops))
    .then(() => closeSaved(id, folder, late))
    .catch(oops)
    .finally(() => saving.delete(id));
}

// What a worker that stopped left waiting to close. A start after it was due is `late`, and closes only a window
// nobody has touched since; more than SAVED_LATE_MS after, the window is left open.
async function resumeCloses() {
  const { closingWindows } = await store.load();
  for (const c of closingWindows) {
    const wait = c.due - Date.now();
    if (wait < -SAVED_LATE_MS) {
      await forgetClose(c.windowId);
      log('windows', 'A saved window was not closed in time, so it stays open');
      continue;
    }
    saving.add(c.windowId);
    setTimeout(() => finishClose(c.windowId, c.folder, wait <= 0), Math.max(0, wait));
  }
}

// Writes the window's folder; the caller closes the window once the person has seen it saved.
async function saveNow(win, m, s, now) {
  const no = (said) => ({ said, saved: false });
  const pages = win.tabs.map((t) => ({ url: t.url || t.pendingUrl, title: t.title })).filter((p) => savable(p.url));
  if (!pages.length) return no(W.WINDOWS_NOTHING);
  const ctx = contextFrom(s, await tabsNow({}), win.id, now);
  const risky = win.tabs.filter((t) => risk(heldReasons(t, { ...ctx, sessionIds: null })));
  if (risky.length && !m.anyway) return no(W.windowsRisky(risky.map((t) => t.title || host(t.url))));
  const words = cleanWords(m.words) || defaultWords(pages.map((p) => p.url));
  const parent = await windowsParent(s, true);
  const folder = await chrome.bookmarks.create({ parentId: parent, index: 0, title: folderTitle(words, pages.length, now) });
  for (const p of pages) await chrome.bookmarks.create({ parentId: folder.id, title: p.title || host(p.url), url: p.url }).catch(() => null);
  const inFolder = await chrome.bookmarks.getChildren(folder.id).catch(() => []);
  if (inFolder.length !== pages.length) {
    log('windows', `Saved ${inFolder.length} of ${pages.length} tabs, so the window stays open`);
    return no(W.WINDOWS_FAILED);
  }
  await store.change((st) => ({ savedWindows: [...(st.savedWindows || []), { id: folder.id, savedAt: now }] }));
  log('windows', `Saved a window of ${pages.length} tabs as a bookmark folder`);
  return { said: W.windowsSaved(pages.length), saved: true, name: folder.title,
    folder: { id: folder.id, urls: pages.map((p) => p.url), tabs: win.tabs.map((t) => [t.id, t.url || t.pendingUrl]), words, at: now } };
}

// Closes a saved window, opening a new one first if it was the last, so Chrome doesn't quit. A tab opened, or a page
// moved to, in the moment since the folder was written goes into the folder first, so closing loses nothing. When it
// can't close safely (the folder was removed meanwhile, a page can't be added, or Chrome can't say what the window
// holds), the window stays open, and the popup, which said it would close, is told why. `saved` is the folder:
// { id, urls, tabs: [[tab ID, address]], words, at }. A `late` close, one a stopped worker left, changes nothing and
// leaves a window that has been used since, without a word: by then the popup is gone.
async function closeSaved(id, saved, late = false) {
  const stay = (why, said) => {
    log('windows', why);
    chrome.runtime.sendMessage({ type: 'windowStayed', windowId: id, said }).catch(() => {});
  };
  // a failed call is not an empty answer: only a window missing from a real answer was closed by the person
  const normal = await chrome.windows.getAll({ windowTypes: ['normal'] }).catch(() => null);
  if (normal && !normal.some((w) => w.id === id)) return;
  if (!(await chrome.bookmarks.getChildren(saved.id).catch(() => null))) return stay('The saved window\'s folder was removed, so it stays open', W.WINDOWS_STAYED_GONE);
  const tabs = await tabsNow({ windowId: id }).catch(() => null);
  if (!tabs) return stay('Could not read the saved window\'s tabs, so it stays open', W.WINDOWS_STAYED_UNREAD);
  if (late && !(await untouched(id, tabs, saved))) return log('windows', 'The saved window was used since, so it stays open');
  const extra = notSaved(tabs, saved.urls);
  let added = 0;
  for (const p of extra) {
    if (!(await chrome.bookmarks.create({ parentId: saved.id, title: p.title, url: p.url }).catch(() => null))) break;
    added++;
  }
  // the folder's count follows what is in it, even when not every late tab could be added
  if (added) {
    const ok = await chrome.bookmarks.update(saved.id, { title: folderTitle(saved.words, saved.urls.length + added, saved.at) }).then(() => true, () => false);
    log('windows', `Added ${added} tabs opened after saving to its folder${ok ? '' : ', but could not change the count in its name'}`);
  }
  if (added < extra.length) return stay(`Could not add ${extra.length - added} tabs opened after saving, so the window stays open`, W.WINDOWS_STAYED);
  if (!normal || normal.length <= 1) await chrome.windows.create({ focused: true }).catch(() => {});
  await chrome.windows.remove(id).catch(() => {});
  log('windows', 'Closed the saved window');
}

// The pages in the window its folder doesn't hold, one saved address for each tab. Exact addresses are matched first;
// then a page redirected since to the same address over https, with or without www, counts as held, since the saved
// address leads there. Any other change of address is added: it may be another page, and the saved one is kept.
function notSaved(tabs, urls) {
  const left = [...urls];
  let open = tabs.sort((a, b) => a.index - b.index)
    .map((t) => ({ url: t.url || t.pendingUrl, title: t.title }))
    .filter((t) => savable(t.url));
  for (const same of [(a, b) => a === b, samePage]) {
    open = open.filter((t) => {
      const at = left.findIndex((u) => same(u, t.url));
      if (at >= 0) left.splice(at, 1);
      return at < 0;
    });
  }
  return open.map((t) => ({ url: t.url, title: t.title || host(t.url) }));
}

// Whether the window is as it was saved: the same tabs, each at its page, none switched to since, and none with sound,
// unsent typing, or a call. Without access to sites, typing can't be seen, so no window counts as untouched.
async function untouched(id, tabs, saved) {
  if (!(await chrome.permissions.contains(ALL_SITES).catch(() => false))) return false;
  const was = new Map(saved.tabs);
  const ctx = contextFrom(await store.load(), await tabsNow({}), id, Date.now());
  return tabs.length === was.size && tabs.every((t) => was.has(t.id) && samePage(was.get(t.id), t.pendingUrl || t.url)
    && !(t.lastAccessed > saved.at) && !t.audible && !risk(heldReasons(t, { ...ctx, sessionIds: null })));
}

// Opens a saved folder in a new window: its first page in front, the rest asleep until clicked. The folder is
// removed only once every page is open, so a failure halfway leaves it in the bookmarks.
// Saved windows being reopened right now: a second Reopen while the first waits for its pages would open it twice.
const reopening = new Set();

async function reopenWindow(id) {
  if (reopening.has(id)) return W.WINDOWS_REOPENING;
  reopening.add(id);
  try { return await reopenNow(id); } finally { reopening.delete(id); }
}

async function reopenNow(id) {
  const [node] = await chrome.bookmarks.getSubTree(id).catch(() => []);
  if (!node) { await forgetWindow(id); return W.WINDOWS_GONE; }
  const pages = pagesIn(node);
  const urls = pages.map((p) => p.url);
  if (!urls.length) { await chrome.bookmarks.removeTree(id).catch(() => {}); await forgetWindow(id); return W.WINDOWS_REMOVED; }
  const win = await chrome.windows.create({ url: urls[0], focused: true });
  const asleep = [];
  let failed = 0;
  // Each tab sleeps once its page has loaded, or after 15 seconds, as Moving tabs does: one put to sleep before its
  // page answers keeps no address or title, and shows as Untitled. They open together and each sleeps as soon as it's
  // ready, recorded as asleep then, so a tab clicked meanwhile or a worker stopped partway leaves the list right; one
  // with no address yet at 15 seconds stays awake and loads, rather than sleeping blank.
  const opened = [];
  for (const p of pages.slice(1)) {
    const t = await chrome.tabs.create({ windowId: win.id, url: p.url, active: false }).catch(() => null);
    if (!t) failed++;
    else opened.push({ t, p });
  }
  await Promise.all(opened.map(async ({ t, p }) => {
    await loaded(t.id, 15000);
    const now = await tabNow(t.id).catch(() => null);
    if (!now?.url) return;
    const r = await sleepTab(t.id, { force: true, shown: p.title });
    if (r.id == null) return;
    asleep.push(r.id);
    await store.change((st) => ({ asleep: [...new Set([...st.asleep, r.id])] }));
  }));
  if (failed) {
    log('windows', `Reopened ${urls.length - failed} of ${urls.length} tabs; the folder stays`);
    return W.WINDOWS_REOPEN_FAILED;
  }
  await chrome.bookmarks.removeTree(id).catch(() => {});
  await forgetWindow(id);
  log('windows', `Reopened a saved window of ${urls.length} tabs, ${asleep.length} asleep, and removed its folder`);
  return W.windowsReopened(urls.length);
}

async function removeWindow(id) {
  await chrome.bookmarks.removeTree(id).catch(() => {});
  await forgetWindow(id);
  log('windows', 'Removed a saved window');
  return W.WINDOWS_REMOVED;
}

async function forgetWindow(id) {
  await store.change((st) => ({ savedWindows: (st.savedWindows || []).filter((r) => r.id !== id) }));
}

// Moves what Cool Head didn't save out of its folder, to Other bookmarks; it never deletes them.
async function tidyWindows() {
  const s = await store.load();
  const parent = await windowsParent(s, false);
  const [tree] = parent ? await chrome.bookmarks.getSubTree(parent).catch(() => []) : [];
  if (!tree) return W.windowsTidied(0);
  const { others } = splitParent(tree.children, s.savedWindows || [], Date.now());
  const other = await otherBookmarksId();
  for (const o of others) await chrome.bookmarks.move(o.id, { parentId: other }).catch(() => {});
  log('windows', `Moved ${others.length} bookmarks out of the saved windows folder`);
  return W.windowsTidied(others.length);
}

// ---------- the popup's tools ----------

// The window the popup belongs to: the last one used, never a popup or an app window. Its tabs come through tabsNow,
// like every tab the worker reads, so none carries the sleep mark.
async function frontWindow() {
  const win = await chrome.windows.getLastFocused({ windowTypes: ['normal'] }).catch(() => null);
  return win ? { ...win, tabs: await tabsNow({ windowId: win.id }) } : null;
}

async function mergeView(tabs) {
  const [into, windows] = await Promise.all([frontWindow(), chrome.windows.getAll({ windowTypes: ['normal'] }).catch(() => [])]);
  return { others: into ? mergeChoices(windows, tabs, into.id) : [] };
}

// How long Undo is offered after a tool: as long as the popup shows it.
const UNDO_MS = 60000;

// Keeps a tool's undo record in the worker, where tab IDs are followed as Chrome replaces them, and gives the popup a
// token for it: the newest tool's record replaces the one before.
// Written through the store's one queue, like every change, so a replaced tab's change in between cannot put back the
// record before it.
async function offerUndo(said, record) {
  const token = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  await store.change(() => ({ undo: { token, at: Date.now(), ...record } }));
  return { said, undo: token };
}

// Sleep tab: the tab in front sleeps whatever keeps it awake otherwise, since the person asked while looking at it, as
// the keyboard shortcut does. Chrome can't unload the tab in front, so the next tab comes forward first; if it still
// won't sleep, it comes back to the front. Undo brings it back, which reloads it.
async function toolSleepTab() {
  if (offlineHeld(await store.load())) return { said: W.DONE.offlineHeld };
  const win = await frontWindow();
  const tab = win?.tabs?.find((t) => t.active);
  if (!tab || tab.discarded) return { said: W.DONE.failed };
  const show = tabToShowInstead(win.tabs, tab.id);
  if (show == null) return { said: W.SLEEP_TAB_ALONE };
  if (!(await chrome.tabs.update(show, { active: true }).then(() => true, () => false))) return { said: W.DONE.failed };
  const [id] = await sleepMany([tab.id], { force: true, why: () => "the popup's Sleep tab" });
  await refreshBadge();
  if (id == null) {
    await chrome.tabs.update(tab.id, { active: true }).catch(() => {});
    return { said: W.DONE.failed };
  }
  return offerUndo(W.sleptTab(tab.title), { kind: 'wake', tabIds: [id], front: id });
}

// Sleep others: every other tab in this window that could sleep on its own, keeping their protections, as the
// keyboard shortcut does. When none could, the answer says why, counted, rather than only that nothing happened; read
// again after trying, so a second press while the first was at work says why too.
async function toolSleepOthers() {
  const { tabs, s, now, ctx } = await gather();
  if (offlineHeld(s)) return { said: W.DONE.offlineHeld };
  const win = await frontWindow();
  if (!win) return { said: W.DONE.failed };
  const frontId = win.tabs?.find((t) => t.active)?.id;
  const inWindow = (all) => all.filter((t) => t.windowId === win.id && t.id !== frontId);
  const pc = planCtx(s, ctx, now);
  const ids = planSleepHidden(inWindow(tabs), pc);
  const slept = ids.length ? await sleepMany(ids, { why: () => "the popup's Sleep others" }) : [];
  await refreshBadge();
  if (!slept.length) {
    // read again: a second press finds them asleep (and says why); tabs that could still sleep mean Chrome refused
    const fresh = await gather();
    const fc = planCtx(fresh.s, fresh.ctx, fresh.now);
    const others = inWindow(fresh.tabs);
    return { said: planSleepHidden(others, fc).length ? W.DONE.failed : W.noneToSleep(whyAwake(others, fc)) };
  }
  return offerUndo(W.sleptOthers(slept.length), { kind: 'wake', tabIds: slept });
}

// Merge: another window's tabs go after this window's tabs, in their own order, pinned tabs with this window's
// pinned ones and each group whole; the other window closes by itself once it is empty. Tabs keep their IDs, so
// tabs asleep stay on the list of tabs asleep. The undo record holds only what moved, and each group's name and color,
// so Undo can make the group again if it changed meanwhile. Undo moves them back to a window of their own, where that
// window was.
async function toolMerge(fromId) {
  const into = await frontWindow();
  const from = await chrome.windows.get(fromId).catch(() => null);
  if (!into || !from || from.id === into.id || from.type !== 'normal' || Boolean(from.incognito) !== Boolean(into.incognito)) return { said: W.MERGE_GONE };
  const tabs = await tabsNow({ windowId: from.id });
  if (!tabs.length) return { said: W.MERGE_GONE };
  const front = tabs.find((t) => t.active) || tabs[0];
  const name = windowName(front);
  const steps = mergeSteps(tabs);
  const moved = { pinned: [], units: [] };
  if (steps.pinned.length) {
    const pinnedHere = (into.tabs || []).filter((t) => t.pinned).length;
    if (await chrome.tabs.move(steps.pinned, { windowId: into.id, index: pinnedHere }).then(() => true, () => false)) moved.pinned = steps.pinned;
  }
  for (const u of steps.units) {
    if (u.group != null) {
      const g = await chrome.tabGroups.get(u.group).catch(() => null);
      if (await chrome.tabGroups.move(u.group, { windowId: into.id, index: -1 }).then(() => true, () => false)) {
        moved.units.push({ ...u, title: g?.title ?? '', color: g?.color ?? null, collapsed: Boolean(g?.collapsed) });
      }
      continue;
    }
    // a run moved tab by tab if it fails as a whole (a tab in it closed meanwhile), so the record holds what moved
    if (await chrome.tabs.move(u.ids, { windowId: into.id, index: -1 }).then(() => true, () => false)) moved.units.push(u);
    else {
      const ids = [];
      for (const id of u.ids) if (await chrome.tabs.move(id, { windowId: into.id, index: -1 }).then(() => true, () => false)) ids.push(id);
      if (ids.length) moved.units.push({ group: null, ids });
    }
  }
  const n = moved.pinned.length + moved.units.reduce((a, u) => a + u.ids.length, 0);
  log('windows', `Merged ${n} of ${tabs.length} tabs from another window into this one`);
  if (!n) return { said: W.DONE.failed };
  const bounds = { left: from.left, top: from.top, width: from.width, height: from.height };
  return offerUndo(W.merged(n, name), { kind: 'unmerge', moved, bounds });
}

// Undo: wake tabs a tool put to sleep (bringing back the one that was in front), or move merged tabs back to a window
// of their own. Offline with the hold on, nothing reloads: they could not load, so the Undo stays offered. Woken tabs
// are left awake by the level for WOKEN_MS, so Undo is not reversed by the next check.
async function toolUndo(token) {
  const s = await store.load();
  const u = s.undo;
  if (!u || u.token !== token || Date.now() - u.at > UNDO_MS) return { said: W.UNDO_EXPIRED };
  const used = () => store.change((st) => (st.undo?.token === token ? { undo: null } : null));
  if (u.kind === 'wake') {
    // offline, Undo stays offered for another minute, as the popup shows it again
    if (offlineHeld(s)) {
      await store.change((st) => (st.undo?.token === token ? { undo: { ...st.undo, at: Date.now() } } : null));
      return { said: W.DONE.offlineNoReload, undo: token };
    }
    const here = (await Promise.all((u.tabIds || []).map((id) => tabNow(id).catch(() => null)))).filter(Boolean);
    await used();
    if (!here.length) return { said: W.UNDO_GONE };
    const now = Date.now();
    await store.change((st) => {
      const use = { ...st.use };
      const wokenUntil = Object.fromEntries(Object.entries(st.wokenUntil || {}).filter(([, until]) => until > now));
      for (const t of here) {
        use[t.id] = { ...(use[t.id] || { left: null, switches: [] }), last: now };
        wokenUntil[t.id] = now + WOKEN_MS;
      }
      return { use, wokenUntil, asleep: st.asleep.filter((id) => !here.some((t) => t.id === id)) };
    });
    for (const t of here) if (t.discarded && t.id !== u.front) await chrome.tabs.reload(t.id).catch(() => {});
    if (u.front != null && here.some((t) => t.id === u.front)) await chrome.tabs.update(u.front, { active: true }).catch(() => {});
    await refreshBadge();
    log('you', `Undo: woke ${here.length} tabs`);
    return { said: W.woke(here.length) };
  }
  if (u.kind === 'unmerge') {
    await used();
    const moved = u.moved || { pinned: [], units: [] };
    const all = [...moved.pinned, ...moved.units.flatMap((x) => x.ids)];
    const tabs = (await Promise.all(all.map((id) => tabNow(id).catch(() => null)))).filter(Boolean);
    const still = new Set(tabs.map((t) => t.id));
    if (!still.size) return { said: W.UNDO_GONE };
    // a new window, where the merged one was, holding a new tab until the merged tabs are in it
    const b = u.bounds || {};
    const win = await chrome.windows.create({ focused: false, ...(Number.isFinite(b.width) ? { left: b.left, top: b.top, width: b.width, height: b.height } : {}) }).catch(() => null);
    if (!win) return { said: W.DONE.failed };
    const placeholder = win.tabs?.[0]?.id;
    const pinned = moved.pinned.filter((id) => still.has(id));
    if (pinned.length) await chrome.tabs.move(pinned, { windowId: win.id, index: 0 }).catch(() => {});
    const byId = new Map(tabs.map((t) => [t.id, t]));
    for (const unit of moved.units) {
      const ids = unit.ids.filter((id) => still.has(id));
      if (!ids.length) continue;
      if (unit.group == null) { await chrome.tabs.move(ids, { windowId: win.id, index: -1 }).catch(() => {}); continue; }
      // the group moves whole only if it holds exactly the tabs merged; otherwise those tabs move, and a group with its
      // name and color is made again around them, so a tab added to it meanwhile stays, and one taken out comes back
      const inGroup = (await tabsNow({})).filter((t) => t.groupId === unit.group).map((t) => t.id);
      const same = inGroup.length === ids.length && ids.every((id) => inGroup.includes(id)) && ids.every((id) => byId.get(id)?.groupId === unit.group);
      if (same && await chrome.tabGroups.move(unit.group, { windowId: win.id, index: -1 }).then(() => true, () => false)) continue;
      if (!(await chrome.tabs.move(ids, { windowId: win.id, index: -1 }).then(() => true, () => false))) continue;
      const g = await chrome.tabs.group({ tabIds: ids, createProperties: { windowId: win.id } }).catch(() => null);
      if (g != null) await chrome.tabGroups.update(g, { title: unit.title || '', ...(unit.color ? { color: unit.color } : {}), collapsed: Boolean(unit.collapsed) }).catch(() => {});
    }
    // what is in the new window now, rather than what was asked for
    const there = (await tabsNow({ windowId: win.id })).filter((t) => still.has(t.id)).length;
    if (!there) { await chrome.windows.remove(win.id).catch(() => {}); return { said: W.DONE.failed }; }
    if (placeholder != null) await chrome.tabs.remove(placeholder).catch(() => {});
    log('windows', `Undo: moved ${there} merged tabs back to a window of their own`);
    return { said: W.unmerged(there) };
  }
  return { said: W.DONE.failed };
}

// ---------- popup messages ----------

async function viewFor() {
  const { tabs, s, now, focusedWindowId } = await gather();
  const [isMac, memInfo, sitesGranted, managementGranted, shortcuts] = await Promise.all([
    chrome.runtime.getPlatformInfo().then((p) => p.os === 'mac'),
    chrome.system.memory.getInfo().catch(() => null),
    chrome.permissions.contains(ALL_SITES),
    hasManagement(),
    chrome.commands.getAll().then((cs) => ({ tab: cs.find((c) => c.name === 'sleep-tab')?.shortcut || '', others: cs.find((c) => c.name === 'sleep-others')?.shortcut || '', window: cs.find((c) => c.name === 'save-window')?.shortcut || '' })).catch(() => ({ tab: '', others: '', window: '' })),
  ]);
  const view = buildView({ tabs, s, now, focusedWindowId, isMac, memInfo, version: VERSION, sitesGranted, managementGranted, favicon, shortcuts, online: self.navigator.onLine !== false });
  view.migrate = await migrateView(tabs, s, managementGranted);
  view.windows = await windowsView(tabs, s, now);
  view.merge = await mergeView(tabs);
  view.openScreen = s.popupScreen;
  if (s.popupScreen) await store.save({ popupScreen: null });
  return view;
}

function favicon(url) {
  // Chrome's own favicon cache, read locally: loading a site's icon from the web would be network use.
  const u = new URL(chrome.runtime.getURL('/_favicon/'));
  u.searchParams.set('pageUrl', url);
  u.searchParams.set('size', '32');
  return u.toString();
}

async function act(m) {
  const tab = m.tabId != null ? await tabNow(m.tabId).catch(() => null) : null;
  log('you', actLine(m, tab));
  switch (m.action) {
    case 'level': {
      if (!LEVELS.includes(m.level)) return W.DONE.failed;
      await store.change((s) => ({ level: m.level, levelChosen: true, rest: m.level === 'auto' ? s.rest : { ...s.rest, memory: false } }));
      cachedLevel = m.level;
      await wakeExtensionsIfDone();
      sweepSoon(0);
      return W.DONE.levelSet(m.level);
    }
    case 'keep': {
      if (!tab) return W.DONE.failed;
      await setKeep(m.tabId, m.on);
      await maybeReport();
      return m.on ? W.DONE.kept(tab.title) : W.DONE.unkept(tab.title);
    }
    case 'sleep': {
      if (!tab) return W.DONE.failed;
      // offline, with the hold on, the popup's Sleep waits like the keyboard shortcut: the tab could not reload
      if (offlineHeld(await store.load())) return W.DONE.offlineHeld;
      // The person chose this tab, so sound and pinning don't stop it; the popup has already asked once about a
      // call or typing.
      const ids = await sleepMany([m.tabId], { force: true });
      await refreshBadge();
      return ids.length ? W.DONE.slept(tab.title) : W.DONE.failed;
    }
    case 'close': {
      if (!tab) return W.DONE.failed;
      await chrome.tabs.remove(m.tabId);
      return W.DONE.closed(tab.title);
    }
    case 'closeDuplicates':
      return dupsSaid(await closeDuplicates());
    case 'closedDupsSeen':
      await store.save({ closedDups: null });
      return '';
    case 'startSession':
      return startSession(m.tabIds || []);
    case 'endSession':
      return endSession(Boolean(m.save), m.name);
    case 'keepAnswer': {
      await store.change((s) => {
        const q = s.keepQuestions[m.key];
        if (!q) return null;
        const keepQuestions = s.keepQuestions.filter((_, n) => n !== m.key);
        const kept = m.tabId != null ? [...s.kept, { ...q.record, tabId: m.tabId }] : s.kept;
        return { keepQuestions, kept };
      });
      if (m.tabId != null) await chrome.tabs.update(m.tabId, { autoDiscardable: false }).catch(() => {});
      await refreshKeptPositions();
      return '';
    }
    case 'leaveDelay':
      if (!LEAVE_DELAYS_MS.includes(m.ms)) return W.DONE.failed;
      await store.change(() => ({ leaveDelayMs: m.ms }));
      return '';
    case 'glanceSleep':
      await store.save({ glanceSleep: Boolean(m.on) });
      return '';
    case 'iconStyle':
      await store.save({ iconStyle: iconStyleOf(m.style) });
      await refreshBadge();
      return '';
    case 'look':
      await store.save({ look: lookOf(m.look) });
      return '';
    case 'theme':
      await store.save({ toolbarDark: Boolean(m.dark) });
      await refreshBadge();
      return '';
    case 'sites':
      // The popup asks Chrome for the permission itself (Chrome needs the person's click); this only follows it.
      if (!m.on) await chrome.permissions.remove(ALL_SITES).catch(() => {});
      await sites.ensure();
      await store.change(() => ({ setupDone: true }));
      return '';
    case 'extRecLater':
      await store.save({ extRecDismissed: true });
      return '';
    case 'reloadOld':
      return (await reloadOld()).done;
    case 'chatOpen':
      return (await openChatSettings()).done;
    case 'chatKeep':
      await store.save({ chatKept: true });
      return '';
    case 'restEnabled':
      await store.change(() => ({ restEnabled: Boolean(m.on) }));
      if (!m.on) {
        await store.change((s) => ({ rest: { ...s.rest, session: false, memory: false } }));
        await wakeExtensionsIfDone();
      }
      return '';
    case 'safeMove': {
      // Kept on now: one paused earlier comes back at once, rather than when its pause ends. It leaves the list at
      // once, so a pause still turning extensions off skips it; it is turned on in turn with pausing, so that pause
      // cannot turn it off after this turns it on. Without Chrome's permission it stays on the list, to come back
      // with the rest once the permission is given again.
      const canTurnOn = Boolean(m.toAlwaysOn) && (await hasManagement());
      let paused = false;
      await store.change((st) => {
        paused = canTurnOn && st.rest.ids.includes(m.id);
        const safeList = move(st.safeList, m.id, m.toAlwaysOn);
        return paused ? { safeList, rest: { ...st.rest, ids: st.rest.ids.filter((x) => x !== m.id) } } : { safeList };
      });
      if (paused) {
        await takingTurns(async () => {
          // a pause that reached it after the move skipped it, so it may never have been turned off
          const e = await Promise.resolve().then(() => chrome.management.get(m.id)).catch(() => null);
          if (e?.enabled) { log('rest', 'Kept 1 extension on: you moved it to Always on'); return; }
          try {
            await chrome.management.setEnabled(m.id, true);
            log('rest', 'Turned 1 extension back on: you moved it to Always on');
          } catch {
            // Chrome refused: back on the list, so the next wake tries again, unless it is no longer installed
            const all = await chrome.management.getAll().catch(() => null);
            if (all && !all.some((x) => x.id === m.id)) return;
            log('rest', 'Chrome kept 1 extension off after you moved it to Always on, to try again later');
            await store.change((st) => ({ rest: { ...st.rest, ids: [...new Set([...st.rest.ids, m.id])] } }));
          }
        });
        maybeReport().catch(oops);
      }
      return '';
    }
    case 'keepSite': {
      const host = String(m.host || '').toLowerCase();
      if (!host) return W.DONE.failed;
      await store.change((s) => ({ keepSites: m.on ? [...new Set([...(s.keepSites || []), host])] : (s.keepSites || []).filter((x) => x !== host) }));
      sweepSoon(0);
      return '';
    }
    case 'offlineHold':
      await store.change(() => ({ offlineHold: Boolean(m.on) }));
      sweepSoon(0);
      return '';
    case 'migrate':
      // Minutes for many tabs, so it runs on after this answer; the popup follows it through storage.
      runMigration().catch(oops);
      return '';
    case 'migrateLater':
      await store.change(() => ({ migrateLater: true }));
      return '';
    case 'migrateClose':
      await store.change(() => ({ migrated: null }));
      return '';
    case 'sleepTab': return toolSleepTab();
    case 'sleepOthers': return toolSleepOthers();
    case 'merge': return toolMerge(m.from);
    case 'undo': return toolUndo(m.token);
    case 'saveWindow': return saveWindow(m);
    case 'reopenWindow': return reopenWindow(m.id);
    case 'removeWindow': return removeWindow(m.id);
    case 'tidyWindows': return tidyWindows();
    case 'openCoolHead':
      await chrome.tabs.create({ url: W.COOL_HEAD_URL });
      return '';
    default:
      return W.DONE.failed;
  }
}

function actLine(m, tab) {
  const site = tab ? host(tab.url) : 'a tab';
  switch (m.action) {
    case 'level': return `Chose ${m.level}`;
    case 'keep': return `${m.on ? 'Kept' : 'Stopped keeping'} ${site}`;
    case 'sleep': return `Slept ${site} from the popup`;
    case 'close': return `Closed ${site} from the popup`;
    case 'leaveDelay': return `Set the delay after leaving a tab to ${m.ms / 1000} seconds`;
    case 'keepSite': return `${m.on ? 'Kept' : 'Stopped keeping'} the site ${m.host}`;
    case 'offlineHold': return `Do not sleep while offline: ${m.on ? 'on' : 'off'}`;
    case 'sites': return `Access to all sites: ${m.on ? 'on' : 'off'}`;
    case 'restEnabled': return `Rest extensions: ${m.on ? 'on' : 'off'}`;
    case 'reloadOld': return 'Reload tabs open for days';
    case 'sleepTab': return "Sleep tab, from the popup";
    case 'sleepOthers': return 'Sleep others, from the popup';
    case 'merge': return 'Merge another window into this one';
    case 'undo': return 'Undo, from the popup';
    case 'chatOpen': return "Open Gmail's Chat settings";
    case 'chatKeep': return 'I use Chat';
    default: return `Pressed ${m.action}`;
  }
}

async function safeColumns() {
  if (!(await hasManagement())) return null;
  const [exts, s, tabs] = await Promise.all([chrome.management.getAll(), store.load(), tabsNow({})]);
  return columns(exts, s.safeList, chrome.runtime.id, withOpenTabs(tabs));
}

chrome.runtime.onMessage.addListener((m, sender, reply) => {
  // The popup and the setup page are the extension's own pages; anything else in a tab is a content script.
  const ownPage = sender.id === chrome.runtime.id && typeof sender.url === 'string' && sender.url.startsWith(chrome.runtime.getURL(''));
  // From web pages: when a page started, from its top frame, and Gmail's Chat frame saying it is there, checked
  // against the sender's own frame and address as Chrome gives them (logic/days.js). A time from the future, or not a
  // time, is not kept. The start goes with the page's origin, so it counts only while the tab stays on that origin.
  if (!ownPage && sender.tab && sender.id === chrome.runtime.id && m?.type === 'loaded' && sender.frameId === 0) {
    const tabId = sender.tab.id;
    const at = Number(m.at);
    const origin = originOf(sender.url || sender.tab.url);
    if (!Number.isFinite(at) || at > Date.now() + 60000) return false;
    store.change((s) => {
      // a new page: its Chat frame says so again if it has one. A Chat report from after this page started is this
      // page's own, sent first (frames report in any order when typing.js is injected again), so it stays.
      const chat = { ...s.chatTabs };
      if (!(Number(chat[tabId]) >= at)) delete chat[tabId];
      return { loadedAt: { ...s.loadedAt, [tabId]: { at, origin } }, chatTabs: chat };
    }).then(() => maybeReport()).catch(oops);
    return false;
  }
  if (!ownPage && sender.tab && sender.id === chrome.runtime.id && m?.type === 'chat' && sender.frameId !== 0
      && hostOf(sender.url) === CHAT && isGmail(sender.tab.url)) {
    const tabId = sender.tab.id;
    // when it said so, the latest: a page that starts after it is a new one, whose Chat says so again
    const at = Date.now();
    store.change((s) => (Number(s.chatTabs?.[tabId]) >= at ? null : { chatTabs: { ...s.chatTabs, [tabId]: at } })).then(() => maybeReport()).catch(oops);
    return false;
  }
  // From web pages: only the two content scripts' yes-or-no reports, keyed by the sender's own tab and frame.
  if (!ownPage && sender.tab && sender.id === chrome.runtime.id && (m?.type === 'typing' || m?.type === 'media')) {
    const tabId = sender.tab.id;
    const frame = String(sender.frameId ?? 0);
    const key = m.type;
    store.change((s) => {
      // Most pages report "nothing" when they start; with nothing on record, there is nothing to write.
      const off = key === 'typing' ? !m.dirty : !(m.call || m.screen);
      if (off && !s[key]?.[tabId]?.[frame]) return null;
      const was = s[key]?.[tabId]?.[frame];
      const now = key === 'typing' ? Boolean(m.dirty) : (m.call || m.screen ? { call: Boolean(m.call), screen: Boolean(m.screen) } : undefined);
      if (JSON.stringify(was) !== JSON.stringify(now)) {
        const what = key === 'typing' ? (m.dirty ? 'unsent typing seen' : 'typing sent or cleared')
          : (m.call || m.screen ? `${m.call ? 'call' : ''}${m.call && m.screen ? ' and ' : ''}${m.screen ? 'screen sharing' : ''} seen` : 'call ended');
        log('page', `${host(sender.tab.url)}: ${what}`, { tab: tabId, frame });
      }
      const byTab = { ...(s[key] || {}) };
      const frames = { ...(byTab[tabId] || {}) };
      if (key === 'typing') { if (m.dirty) frames[frame] = true; else delete frames[frame]; }
      else if (m.call || m.screen) frames[frame] = { call: Boolean(m.call), screen: Boolean(m.screen) };
      else delete frames[frame];
      if (Object.keys(frames).length) byTab[tabId] = frames; else delete byTab[tabId];
      return { [key]: byTab };
    }).then(() => maybeReport()).catch(oops);
    return false;
  }
  if (!ownPage) return false;
  (async () => {
    switch (m?.type) {
      case 'view': return viewFor();
      case 'start': {
        const { tabs, s, now, focusedWindowId, minimizedIds } = await gather();
        return buildStart({ tabs, s, now, focusedWindowId, minimizedIds, favicon });
      }
      case 'safe': return safeColumns();
      case 'act': {
        // most actions answer with words; Save this window also says whether it saved
        const r = await act(m);
        await refreshBadge();
        await maybeReport();
        return r && typeof r === 'object' ? { ...r, view: await viewFor() } : { said: r, view: await viewFor() };
      }
      default: return null;
    }
  })().then(reply, (e) => reply({ error: String(e?.message || e) }));
  return true; // replies later
});

// ---------- moving a suspender's tabs ----------

async function extensionNames(ids) {
  if (!ids.length || !(await hasManagement())) return {};
  const all = await chrome.management.getAll().catch(() => []);
  return Object.fromEntries(all.filter((e) => ids.includes(e.id)).map((e) => [e.id, e.name]));
}

async function migrateView(tabs, s, managementGranted) {
  const plan = migrationPlan(tabs, chrome.runtime.id);
  const from = suspenders(plan);
  const doneFrom = s.migrated?.extIds || [];
  const names = await extensionNames([...new Set([...from, ...doneFrom])]);
  // A suspender still installed after the move, which could suspend the tabs again; known only with the permission.
  const installed = managementGranted ? doneFrom.filter((id) => names[id]) : doneFrom;
  return {
    count: plan.length, from: from[0] ? names[from[0]] || null : null, later: Boolean(s.migrateLater),
    running: Boolean(s.migrating?.running), done: s.migrating?.done || 0, total: s.migrating?.total || 0,
    result: s.migrated ? { moved: s.migrated.moved, failed: s.migrated.failed, stuck: s.migrated.stuck || 0, removeId: installed[0] || null, removeName: names[installed[0]] || null } : null,
  };
}

// Resolves when the tab has finished loading, is closed, or after the time given. A tab that finished before the
// listeners were on (Reopen opens every tab first, then waits) resolves at once rather than at the time limit.
function loaded(tabId, ms) {
  return new Promise((done) => {
    let over = false;
    const finish = () => { if (over) return; over = true; clearTimeout(timer); chrome.tabs.onUpdated.removeListener(upd); chrome.tabs.onRemoved.removeListener(rem); done(); };
    const upd = (id, change) => { if (id === tabId && change.status === 'complete') finish(); };
    const rem = (id) => { if (id === tabId) finish(); };
    const timer = setTimeout(finish, ms);
    chrome.tabs.onUpdated.addListener(upd);
    chrome.tabs.onRemoved.addListener(rem);
    tabNow(tabId).then((t) => { if (t.status === 'complete' && t.url) finish(); }, finish);
  });
}

// One tab at a time: open its real address, wait for it to load (so it keeps its title and icon), then unload it.
// The tab in front only opens. Picked up again by the alarm if Chrome stops the worker partway.
let migrating = false;
async function runMigration() {
  if (migrating) return;
  migrating = true;
  try {
    const first = migrationPlan(await tabsNow({}), chrome.runtime.id);
    const extIds = suspenders(first);
    const s0 = await store.load();
    const resumed = s0.migrating?.running ? s0.migrating : null;
    let { total, done, failed } = resumed || { total: first.length, done: 0, failed: 0 };
    await store.save({ migrating: { running: true, total, done, failed }, migrated: null });
    log('migrate', `Moving ${first.length} tabs from ${extIds.length} suspender(s)`);
    const moved = [];
    const stuckAt = [];
    for (const p of first) {
      const ok = await chrome.tabs.update(p.tabId, { url: p.url }).then(() => true, () => false);
      // checked after opening: an address that downloads a file leaves the tab on the suspender's page, so it isn't
      // counted as moved, and it's remembered so the next move doesn't download the file again
      let stayed = false;
      if (ok) {
        await loaded(p.tabId, 15000);
        const now = await tabNow(p.tabId).catch(() => null);
        stayed = Boolean(now && suspendedAt(now.url || now.pendingUrl, chrome.runtime.id));
        // a page of this extension's own takes it over, holding its title and address, so the suspender can go
        if (stayed) {
          const title = (now.title && !now.title.startsWith('chrome-extension://')) ? now.title : '';
          await chrome.tabs.update(p.tabId, { url: chrome.runtime.getURL(`parked/parked.html#${new URLSearchParams({ title, url: p.url })}`) }).catch(() => {});
          stuckAt.push(p.at);
        } else if (!p.active) {
          const r = await sleepTab(p.tabId, { force: true });
          if (r.id != null) moved.push(r.id);
        }
      }
      if (ok && !stayed) done++; else if (!stayed) failed++;
      await store.save({ migrating: { running: true, total, done: done + failed + stuckAt.length, failed } });
    }
    if (moved.length) await store.change((s) => ({ asleep: [...new Set([...s.asleep, ...moved])] }));
    const doneFrom = [...new Set([...(s0.migrated?.extIds || []), ...extIds])];
    await store.save({ migrating: null, migrated: { moved: done, failed, stuck: stuckAt.length, extIds: doneFrom } });
    log('migrate', `Moved ${done} tabs${failed ? `; ${failed} could not be moved` : ''}${stuckAt.length ? `; ${stuckAt.length} open a download, now on a page of this extension's` : ''}`);
    await refreshBadge();
  } finally {
    migrating = false;
  }
}

// ---------- Chrome's events ----------

// A quick glance: a tab that was asleep, switched to and left again within this long, is taken as looked at, not used.
const GLANCE_MS = 10000;

chrome.tabs.onActivated.addListener(({ tabId, windowId }) => {
  const now = Date.now();
  let glanced = null;
  store.change((s) => {
    const prev = s.activeByWindow[windowId];
    const woke = { ...(s.woke || {}) };
    if (prev != null && prev !== tabId && s.glanceSleep !== false && woke[prev] && now - woke[prev] < GLANCE_MS) glanced = prev;
    if (prev != null && prev !== tabId) delete woke[prev];
    // Chrome may say the tab woke before saying it was switched to, or after; either way it's noted as woken now
    if (s.asleep.includes(tabId) && !woke[tabId]) woke[tabId] = now;
    let use = recordActivation(s.use, tabId, prev, now);
    // a glance doesn't count toward a tab's use, so it doesn't climb into the tabs kept loaded
    if (glanced && use[glanced]) use = { ...use, [glanced]: { ...use[glanced], switches: use[glanced].switches.slice(0, -1) } };
    return {
      use,
      woke,
      activeByWindow: { ...s.activeByWindow, [windowId]: tabId },
      session: join(s.session, tabId),
      asleep: s.asleep.filter((id) => id !== tabId),
    };
  }).then(async (s) => {
    tabNow(tabId).then(refreshMenu).catch(() => {});
    if (glanced != null) await sleepGlanced(glanced);
    sweepSoon(s.leaveDelayMs + 250);
    await refreshBadge();
  }).catch(oops);
});

// Puts a glanced-at tab straight back to sleep, unless something now holds it awake (a call, typing, sound, kept), or
// Chrome is offline with the hold on, as for every other sleep.
async function sleepGlanced(tabId) {
  const { tabs, s, ctx } = await gather();
  if (offlineHeld(s)) return;
  const t = tabs.find((x) => x.id === tabId);
  if (!t || !canSleepOnItsOwn(t, ctx)) return;
  const r = await sleepTab(tabId);
  if (r.id == null) return;
  await store.change((s) => ({ asleep: [...new Set([...s.asleep, r.id])] }));
  log('slept', `Slept ${host(t.url)}: looked at for under ${GLANCE_MS / 1000} seconds`, { tab: r.id });
}

chrome.tabs.onCreated.addListener((tab) => {
  const now = Date.now();
  store.change((s) => ({
    // A tab you open during a session joins it (design, "Sessions").
    session: s.session?.active ? join(s.session, tab.id) : s.session,
    // Opening a tab counts as using it, so one opened in the background isn't taken for long idle and put to
    // sleep while it is still loading.
    use: s.use[tab.id] ? s.use : { ...s.use, [tab.id]: { last: null, left: now, switches: [] } },
  })).catch(oops);
});

chrome.tabs.onRemoved.addListener((tabId, info) => {
  store.change((s) => {
    const drop = (map) => { const n = { ...map }; delete n[tabId]; return n; };
    return {
      use: drop(s.use), audibleAt: drop(s.audibleAt), media: drop(s.media), typing: drop(s.typing), frontAsleep: drop(s.frontAsleep),
      loadedAt: drop(s.loadedAt), chatTabs: drop(s.chatTabs), wokenUntil: drop(s.wokenUntil),
      session: leave(s.session, tabId),
      asleep: s.asleep.filter((id) => id !== tabId),
      // A kept tab closing with its window may be Chrome quitting: keep the record so it can be found after the
      // restart. A kept tab closed on its own was closed on purpose.
      kept: info.isWindowClosing ? s.kept : s.kept.filter((r) => r.tabId !== tabId),
    };
  }).then(() => refreshBadge()).then(() => maybeReport()).catch(oops);
});

// Chrome can swap a tab for a new one with a new ID (when it unloads or prerenders a page). Everything
// recorded about the old ID moves to the new one.
// The undo record's tab IDs, as Chrome replaced one.
function undoSwap(u, swap) {
  if (u.kind === 'wake') return { ...u, tabIds: u.tabIds.map(swap), front: u.front != null ? swap(u.front) : u.front };
  if (u.kind === 'unmerge') return { ...u, moved: { pinned: u.moved.pinned.map(swap), units: u.moved.units.map((x) => ({ ...x, ids: x.ids.map(swap) })) } };
  return u;
}

chrome.tabs.onReplaced.addListener((addedId, removedId) => {
  store.change((s) => {
    const swap = (id) => (id === removedId ? addedId : id);
    return {
      use: replaceId(s.use, removedId, addedId),
      audibleAt: replaceId(s.audibleAt, removedId, addedId),
      media: replaceId(s.media, removedId, addedId),
      typing: replaceId(s.typing, removedId, addedId),
      activeByWindow: Object.fromEntries(Object.entries(s.activeByWindow).map(([w, id]) => [w, swap(id)])),
      session: s.session ? { ...s.session, tabIds: s.session.tabIds.map(swap) } : null,
      asleep: [...new Set(s.asleep.map(swap))],
      frontAsleep: replaceId(s.frontAsleep, removedId, addedId),
      kept: s.kept.map((r) => ({ ...r, tabId: swap(r.tabId) })),
      wokenUntil: replaceId(s.wokenUntil, removedId, addedId),
      undo: s.undo ? undoSwap(s.undo, swap) : null,
    };
  }).catch(oops);
});

chrome.tabs.onUpdated.addListener((tabId, change, tab) => {
  tab = withRealTitle(tab);
  const now = Date.now();
  const touches = 'audible' in change || 'url' in change || 'discarded' in change;
  if (touches) {
    store.change((s) => {
      const patch = {};
      // When sound stops is what matters: a quiet call stays protected for 10 minutes after (logic/reasons.js).
      // Chrome can also say audible: false for a tab that never played anything; only a tab that played counts.
      if (change.audible === true || (change.audible === false && tabId in s.audibleAt)) {
        patch.audibleAt = { ...s.audibleAt, [tabId]: now };
      }
      if ('url' in change) {
        // Typing and calls are not cleared here: a page can change its address without reloading (Gmail, Slack),
        // keeping its draft or call. Each new document's content script reports its own state when it starts.
        patch.kept = s.kept.map((r) => (r.tabId === tabId ? { ...r, url: change.url, title: tab.title || r.title } : r));
      }
      if (change.discarded === true && !unloading.has(tabId)) log('chrome', `${host(tab.url)} was unloaded by Chrome or another extension`, { tab: tabId });
      if (change.discarded === false && s.asleep.includes(tabId)) log('woke', `${host(tab.url)} woke`, { tab: tabId });
      if (change.discarded === true) {
        // An unloaded page has no typing or call left; holding on to them would keep the tab held after it wakes.
        const typing = { ...s.typing }; delete typing[tabId];
        const media = { ...s.media }; delete media[tabId];
        patch.typing = typing;
        patch.media = media;
        // nor a page start or a Chat frame: the page that wakes says its own
        const loadedAt = { ...s.loadedAt }; delete loadedAt[tabId];
        const chat = { ...s.chatTabs }; delete chat[tabId];
        patch.loadedAt = loadedAt;
        patch.chatTabs = chat;
      }
      if (change.discarded === false) {
        patch.asleep = s.asleep.filter((id) => id !== tabId);
        // woken from this extension's sleep: noted, so leaving it again within GLANCE_MS puts it back (onActivated)
        if (s.asleep.includes(tabId) && !waking.has(tabId) && !s.frontAsleep?.[tabId]) patch.woke = { ...(s.woke || {}), [tabId]: Date.now() };
      }
      return patch;
    }).then(() => refreshBadge()).then(() => maybeReport()).catch(oops);
  }
  if ('pinned' in change && tab.active) refreshMenu(tab).catch(() => {});
});

chrome.tabs.onMoved.addListener(() => refreshKeptPositions().catch(oops));
chrome.tabs.onAttached.addListener(() => refreshKeptPositions().catch(oops));

chrome.contextMenus.onClicked.addListener((info, tab) => {
  if (info.menuItemId === 'log') { chrome.tabs.create({ url: chrome.runtime.getURL('log/log.html') }); return; }
  if (info.menuItemId === 'site' && tab) {
    const host = siteOf(tab.url);
    if (!host) return;
    store.load().then((s) => { const rule = siteRuleFor(tab.url, s.keepSites); return act({ action: 'keepSite', host: rule || host, on: !rule }); }).then(() => refreshMenu(tab)).then(() => maybeReport()).catch(oops);
    return;
  }
  if (info.menuItemId !== 'keep' || !tab) return;
  // From the stored state, not the menu's tick, which can be out of date after a switch between windows.
  store.load().then((s) => setKeep(tab.id, !s.kept.some((r) => r.tabId === tab.id))).then(() => maybeReport()).catch(oops);
});

// The keyboard shortcut (no key until the person picks one in Chrome's shortcuts page): the tab in front sleeps
// whatever keeps it awake otherwise, since the person asked while looking at it. Chrome can't unload the tab in
// front, so the next awake tab to its right comes to the front first, and pressing it again sleeps tab after tab.
async function sleepFrontTab(tab) {
  if (!tab || tab.discarded) return;
  if (offlineHeld(await store.load())) { log('you', 'Sleep this tab: Chrome is offline, so it did not sleep'); return; }
  const tabs = await tabsNow({ windowId: tab.windowId });
  const show = tabToShowInstead(tabs, tab.id);
  if (show == null) { log('spared', `Did not sleep ${host(tab.url)}: it's the only tab in its window`, { tab: tab.id }); return; }
  await chrome.tabs.update(show, { active: true });
  await sleepMany([tab.id], { force: true, why: () => 'the keyboard shortcut' });
  await refreshBadge();
}

// The other shortcut: every other tab in this window that could sleep on its own, keeping their protections.
async function sleepOtherTabs(tab) {
  if (!tab) return;
  const { tabs, s, now, ctx } = await gather();
  if (offlineHeld(s)) { log('you', 'Sleep other tabs: Chrome is offline, so none slept'); return; }
  const ids = planSleepHidden(tabs.filter((t) => t.windowId === tab.windowId && t.id !== tab.id), planCtx(s, ctx, now));
  await sleepMany(ids, { why: () => 'the keyboard shortcut for other tabs' });
  await refreshBadge();
}

chrome.commands.onCommand.addListener((command, tab) => {
  // Save this window opens the popup on Tools with its save dialog open (popupScreen 'windows' is the stored name of it), for its few words and, the first
  // time, Chrome's question about bookmarks, which only a page can ask
  if (command === 'save-window') {
    store.save({ popupScreen: 'windows' }).then(() => showPopup(tab?.windowId)).then((shown) => {
      if (!shown) log('you', 'Save this window: no Chrome window could show the popup');
    }).catch(oops);
    return;
  }
  const run = { 'sleep-tab': sleepFrontTab, 'sleep-others': sleepOtherTabs }[command];
  if (!run) return;
  const front = tab ? Promise.resolve(tab) : tabsNow({ active: true, lastFocusedWindow: true }).then(([t]) => t);
  front.then(run).catch(oops);
});

self.addEventListener('online', () => sweepSoon(0));

// a window minimized or back changes what may sleep: the next check comes after the usual wait
// Read again half a second later too, in case Chrome reports the window's new state a little after the event.
function windowsChangedThenCheck() {
  const once = () => windowsChanged().then((s) => { if (s) sweepSoon(s.leaveDelayMs + 250); }).catch(oops);
  once();
  setTimeout(once, 500);
}

chrome.windows.onFocusChanged.addListener((windowId) => {
  windowsChangedThenCheck();
  if (windowId === chrome.windows.WINDOW_ID_NONE) return;
  tabsNow({ active: true, windowId }).then(([t]) => refreshMenu(t)).catch(() => {});
});
chrome.windows.onBoundsChanged.addListener(windowsChangedThenCheck);

// A window minimized or brought back (logic/minimized.js): a minimized window's front tab counts as left from then,
// so it can sleep by the same rules as any tab out of sight; a window back counts its front tab as in use again, and
// a front tab this worker slept while it was minimized is woken if Chrome won't reload it by itself.
async function windowsChanged() {
  // the tabs in front come through tabsNow, like every tab the worker looks at, so they never carry the sleep mark
  const [plain, actives] = await Promise.all([chrome.windows.getAll({ windowTypes: ['normal'] }).catch(() => []), tabsNow({ active: true }).catch(() => [])]);
  const windows = plain.map((w) => ({ ...w, front: actives.find((t) => t.windowId === w.id) }));
  const fronts = Object.fromEntries(windows.filter((w) => w.front).map((w) => [w.id, w.front.id]));
  const now = Date.now();
  // which front tabs to wake is decided inside the one queued change, so two window events at once wake a tab once
  let wake = [];
  let changed = false;
  const s = await store.change((st) => {
    const patch = noteWindows(windows, fronts, st.minimizedAt, st.use, now) || {};
    const plan = restorePlan(windows, st.frontAsleep);
    wake = plan.wake;
    if (plan.frontAsleep) patch.frontAsleep = plan.frontAsleep;
    changed = Object.keys(patch).length > 0;
    return patch;
  });
  const byId = new Map(windows.filter((w) => w.front).map((w) => [w.front.id, w.front]));
  for (const { id, what } of wake) {
    if (what === 'reload') { await wakeFront(byId.get(id), 'its window came back'); continue; }
    if (checking.has(id)) continue;
    checking.add(id);
    setTimeout(() => {
      checking.delete(id);
      tabNow(id).then(async (t) => {
        // still blank, still in front, and its window still on screen (not minimized again meanwhile)
        if (t.status !== 'unloaded' || !t.active || (await isMinimized(t.windowId))) return null;
        return wakeFront(t, 'still blank after its window came back');
      }).catch(() => {});
    }, RESTORE_CHECK_MS);
  }
  return changed ? s : null;
}

// Front tabs with a check pending (see windowsChanged), so several window events schedule one check.
const checking = new Set();
// Front tabs the worker is reloading because their window came back. Their waking isn't the person's: it doesn't
// count toward the quick-glance rule, so switching to another tab right after doesn't put them straight back to sleep.
const waking = new Set();
async function wakeFront(tab, why) {
  if (!tab) return;
  waking.add(tab.id);
  setTimeout(() => waking.delete(tab.id), GLANCE_MS);
  log('woke', `${host(tab.url)} reloaded: ${why}`, { tab: tab.id });
  await chrome.tabs.reload(tab.id).catch(() => {});
}

chrome.alarms.onAlarm.addListener((a) => {
  if (a.name === 'tick') {
    // Cool Head sends a reading every 10 seconds; if none has come for 35, act as if the link dropped.
    store.load().then(async (s) => {
      if (s.link.status === 'linked' && !autoAllowed(s.link, Date.now()) && (s.auto.mode !== 'off' || s.rest.memory)) {
        await store.change((st) => ({ auto: AUTO_OFF, rest: { ...st.rest, memory: false } }));
        await wakeExtensionsIfDone();
      }
      await connectLink();
      await sweep();
      if (s.migrating?.running) runMigration().catch(oops);
    }).catch(oops);
  } else if (a.name === 'sweep') {
    sweep().catch(oops);
  } else if (a.name === 'find-kept') {
    findKeptAgain().catch(oops);
  }
});

chrome.permissions.onAdded.addListener(() => sites.ensure().catch(oops));
chrome.permissions.onRemoved.addListener(() => sites.ensure().catch(oops));

chrome.runtime.onInstalled.addListener(async ({ reason, previousVersion }) => {
  log('chrome', reason === 'update' ? `Updated from ${previousVersion} to ${VERSION}` : `${reason}: version ${VERSION}`);
  ensureMenu();
  await sites.ensure();
  if (reason === 'install') {
    // Asked at setup, with the cost of saying no; never assumed.
    chrome.tabs.create({ url: chrome.runtime.getURL('setup/setup.html') });
  }
});

// Chrome itself started (not just this worker or the extension): tab IDs from the last run mean nothing now, and
// Chrome can hand the same numbers out again, so the last run's session and asleep list end here outright.
chrome.runtime.onStartup.addListener(() => {
  newBrowserRun()
    .then(() => store.change((s) => ({ session: null, asleep: [], rest: { ...s.rest, session: false, memory: false } })))
    .then(() => wakeExtensionsIfDone())
    .then(() => refreshBadge())
    .catch(oops);
});

// ---------- every time the worker starts ----------

// Anything that fails without a catch of its own still reaches the test log.
self.addEventListener('unhandledrejection', (e) => oops(e.reason));

chrome.alarms.get('tick').then((a) => { if (!a) chrome.alarms.create('tick', { periodInMinutes: 1 }); });
store.load().then((s) => { cachedLevel = s.level; }).catch(() => {});
newBrowserRun().then(() => connectLink()).catch(oops);
unmarkAwake().catch(oops);
const resumed = resumeCloses().catch(oops);

// For the browser tests (test/browser/run.mjs), which drive the worker through Chrome's debugging protocol.
globalThis.coolHead = { sweep, gather, act, store, link, viewFor, unmarkAwake, answerLinkRequest };
