// Draws the real popup (popup/render.js and src/logic/view.js) from made-up tabs, for screenshots and design
// review without Chrome's extension APIs. Open preview.html?screen=home&theme=dark; &level= and &look= set Effort and
// Appearance. All data here is invented.
import { render, showMerge, measureScrollbar } from '../popup/render.js';
import * as W from '../src/logic/words.js';
import { buildView, buildStart, contextFrom } from '../src/logic/view.js';
import { findDuplicates } from '../src/logic/duplicates.js';
import { LOCAL_DEFAULTS, SESSION_DEFAULTS } from '../src/store.js';
import { columns } from '../src/logic/extensions.js';

const q = new URLSearchParams(location.search);
const screen = q.get('screen') || 'home';
document.documentElement.className = q.get('theme') === 'dark' ? 'dark' : 'light';

const NOW = Date.now();
const MIN = 60000;
let id = 0;
const T = (title, url, over = {}) => ({ id: ++id, windowId: 1, index: id, title, url, active: false, pinned: false, audible: false, discarded: false, groupId: -1, autoDiscardable: true, lastAccessed: NOW - 3 * 60 * MIN, ...over });

const front = T('Re: Spring proposal for Harbor & Pine', 'https://mail.example.com/mail/u/0/#inbox/1', { active: true, lastAccessed: NOW });
const call = T('Client call', 'https://meet.google.com/abc-defg-hij');
const budget = T('Spring budget', 'https://sheets.example.com/d/budget');
const deck = T('Spring proposal deck', 'https://slides.example.com/d/deck');
const music = T('Lo-fi beats to focus to', 'https://video.example.com/watch?v=lofi', { audible: true });
const sync = T('Weekly team sync', 'https://zoom.us/wc/123/join');
const form = T('Travel expense form', 'https://forms.example.com/expenses');
const calendar = T('Team calendar', 'https://calendar.example.com/week', { pinned: true });
const tracker = T('Project tracker board', 'https://tracker.example.com/board/7');
const inbox1 = T('Inbox', 'https://mail.example.com/mail/u/0/#inbox');
const inbox2 = T('Inbox', 'https://mail.example.com/mail/u/0/#inbox');
const budget2 = T('Spring budget', 'https://sheets.example.com/d/budget');
const hiring = T('Hiring plan', 'https://docs.example.com/hiring', { lastAccessed: NOW - 40 * MIN });
const notes = T('Supplier research notes', 'https://notes.example.com/supplier', { lastAccessed: NOW - 60 * MIN });
const wiki = T('Team wiki', 'https://wiki.example.com/home', { lastAccessed: NOW - 120 * MIN, windowId: 2 });
const asleep = Array.from({ length: Number(q.get('asleep')) || 23 }, (_, n) => T(`Article ${n + 1}`, `https://news.example.com/${n}`, { discarded: true, lastAccessed: NOW - (200 + n) * MIN, windowId: n % 2 ? 2 : 1 }));
const tabs = [front, call, budget, deck, music, sync, form, calendar, tracker, inbox1, inbox2, budget2, hiring, notes, wiki, ...asleep];

const use = {
  [budget.id]: { last: NOW - 4 * MIN, left: NOW - 4 * MIN, switches: [NOW - 4 * MIN] },
  [deck.id]: { last: NOW - 9 * MIN, left: NOW - 9 * MIN, switches: [NOW - 9 * MIN] },
  [inbox2.id]: { last: NOW - 50 * MIN, left: NOW - 50 * MIN, switches: [] },
  [budget2.id]: { last: NOW - 70 * MIN, left: NOW - 70 * MIN, switches: [] },
};

const linkedState = (memory) => ({ status: 'linked', app: '0.16.0', state: { memory, auto: true }, stateAt: NOW, attemptAt: null });
const s = {
  ...structuredClone(LOCAL_DEFAULTS),
  ...structuredClone(SESSION_DEFAULTS),
  level: q.get('level') || 'auto',
  look: q.get('look') || 'system',
  keepSites: q.get('sites') ? q.get('sites').split(',') : [],
  use,
  asleep: asleep.map((t) => t.id),
  kept: [{ tabId: tracker.id, url: tracker.url, title: tracker.title, index: tracker.index, windowOrdinal: 0 }],
  typing: { [form.id]: { 0: true } },
  media: { [sync.id]: { 0: { call: true, screen: false } } },
  link: linkedState('tight'),
  auto: { mode: 'off', fineSince: null },
};

const ui = {
  screen: 'home', levelSet: null, confirm: null, ending: false, groupName: null, start: null,
  ticked: new Set(), windowOnly: false, beforeWindowOnly: null, showAllOthers: false, safe: null,
};

let sessionTabs = tabs;
if (screen === 'session' || screen === 'ending') {
  // A session started with four tabs; everything else unticked went to sleep.
  s.session = { active: true, tabIds: [front.id, call.id, budget.id, deck.id], startedAt: NOW - 25 * MIN };
  s.link = linkedState('fine');
  sessionTabs = tabs.map((t) => (s.session.tabIds.includes(t.id) || t.audible || t.pinned || t.id === sync.id || t.id === form.id || t.id === tracker.id ? t : { ...t, discarded: true }));
  s.asleep = sessionTabs.filter((t) => t.discarded).map((t) => t.id);
  ui.ending = screen === 'ending';
}
if (screen === 'alone') {
  s.link = { status: 'notInstalled', app: '', state: null, stateAt: null, attemptAt: null };
  s.level = 'balanced';
}
const protectedScreen = ['held', 'confirm', 'protected-ext'].includes(screen);
if (protectedScreen) { ui.screen = 'protected'; s.restEnabled = true; }
// The cards' page: ?screen=suggestions, and the screens that show a card (tabs open for days, Close duplicates pressed)
if (['suggestions', 'days', 'dups-closed', 'dups-gone', 'dups-failed'].includes(screen)) ui.screen = 'suggestions';
if (screen === 'confirm') ui.confirm = { tabId: form.id, action: 'close' };

// Close duplicates pressed: ?screen=dups-closed (1 second after, the result showing), dups-gone (5 seconds after: the
// card has gone and the next option is blue), dups-failed (Chrome closed none: the card stays, with a line saying so and its button to try again). The copies that
// close are the ones findDuplicates picks from the made-up tabs.
if (['dups-closed', 'dups-gone', 'dups-failed'].includes(screen)) {
  const groups = findDuplicates(sessionTabs, contextFrom(s, sessionTabs, 1, NOW));
  if (screen === 'dups-failed') s.closedDups = { at: NOW - 1000, failed: true };
  else {
    const gone = new Set(groups.flatMap((g) => g.closeIds));
    sessionTabs = sessionTabs.filter((t) => !gone.has(t.id));
    s.closedDups = { at: NOW - (screen === 'dups-gone' ? 5000 : 1000), groups: groups.map((g) => ({ title: g.title, n: g.closeIds.length })) };
  }
}

const view = buildView({
  tabs: sessionTabs, s, now: NOW, focusedWindowId: 1, isMac: q.get('os') !== 'other',
  memInfo: { capacity: 16 * 1024 ** 3, availableCapacity: 2.5 * 1024 ** 3 }, version: '1.0.0',
  sitesGranted: true, managementGranted: protectedScreen, shortcuts: { tab: q.get('key') || '', others: '' }, online: q.get('offline') !== '1',
});

if (screen === 'start') {
  ui.screen = 'start';
  ui.start = buildStart({ tabs, s, now: NOW, focusedWindowId: 1 });
  ui.ticked = new Set(ui.start.suggested);
}
if (screen === 'settings') ui.screen = 'settings';
// Moving a suspender's tabs (made-up suspender and counts): ?screen=migrate, migrate-running, migrate-done, home-later
view.migrate = { count: 37, from: 'Tab Napper', later: false, running: false, done: 0, total: 0, result: null };
if (screen === 'dups') view.duplicates = W.duplicatesCard([{ title: 'Harbor & Pine budget', closeIds: [801] }, { title: 'Team calendar', closeIds: [802, 803] }]);
// Tabs open for days, and Gmail's Chat (made-up tabs): ?screen=days
if (screen === 'days') {
  view.duplicates = null;
  view.reload = W.reloadCard([{ id: inbox1.id, title: 'Inbox (1,204)', days: 6 }, { id: calendar.id, title: 'Team calendar', days: 3 }]);
  view.gmailChat = W.chatCard(1);
  view.recommended = { id: 'reload', why: W.recommendsLine(null) };
}
if (screen === 'migrate') ui.screen = 'migrate';
if (screen === 'migrate-stuck') { ui.screen = 'migrate'; Object.assign(view.migrate, { count: 0, result: { moved: 36, failed: 0, stuck: 1, removeId: 'x', removeName: 'The Marvellous Suspender' } }); }
if (screen === 'settings-migrating') { ui.screen = 'settings'; Object.assign(view.migrate, { running: true, done: 12, total: 37 }); }
if (screen === 'migrate-running') { ui.screen = 'migrate'; Object.assign(view.migrate, { running: true, done: 12, total: 37 }); }
if (screen === 'migrate-done') { ui.screen = 'migrate'; Object.assign(view.migrate, { count: 0, result: { moved: 36, failed: 1, removeId: 'x', removeName: 'Tab Napper' } }); }
if (screen === 'home-later') ui.laterNote = true;
if (protectedScreen) {
  const ext = (name, permissions = [], over = {}) => ({ id: name, name, type: 'extension', enabled: true, mayDisable: true, installType: 'normal', permissions, ...over });
  ui.safe = columns([
    ext('Vaultly Password Manager'), ext('Quiet Ad Blocker', ['declarativeNetRequest']), ext('Company sign-in', [], { installType: 'admin', mayDisable: false }),
    ext('Harbor Credit Union Shield'), ext('Northgate single sign-on'),
    ext('Writing helper', [], { hostPermissions: ['<all_urls>'] }), ext('Coupon finder', [], { hostPermissions: ['*://*/*'] }), ext('Screenshot tool'), ext('Read later'), ext('Tab napper'),
  ], null, 'self', new Set(['Tab napper']));
}

// Saved windows (made-up folders), and the save dialog over Tools (&here=N: how many tabs the window holds): ?screen=windows, windows-reopen, windows-remove, windows-empty, and the save dialog:
// windows-dialog, windows-dialog-risky (a tab with unsent typing), windows-dialog-failed (a tab not saved)
view.windows = {
  tabsHere: 12, defaultWords: 'mail.example.com and 4 more', day: '24 November 2026', granted: screen !== 'windows-empty',
  saved: screen === 'windows-empty' ? [] : [
    { id: 'f1', name: 'Kitchen renovation · 18 tabs · 21 November 2026', words: 'Kitchen renovation', n: 18, ago: '3 days ago' },
    { id: 'f2', name: 'Spring proposal research · 9 tabs · 17 November 2026', words: 'Spring proposal research', n: 9, ago: 'a week ago' },
    { id: 'f3', name: 'docs.example.com and 2 more · 4 tabs · 2 November 2026', words: 'docs.example.com and 2 more', n: 4, ago: '3 weeks ago' },
  ],
  others: screen === 'windows-empty' ? [] : [{ id: 'o1', title: 'Recipe ideas' }, { id: 'o2', title: 'Holiday gift list' }],
};
if (q.get('here')) view.windows.tabsHere = Number(q.get('here'));
// the save dialog is over Tools; the other windows- screens are Saved windows
if (screen.startsWith('windows') && !screen.startsWith('windows-dialog')) ui.screen = 'windows';
if (screen === 'windows-reopen') { ui.confirmWindow = { id: 'f1', action: 'reopen' }; ui.windowWords = 'Trip planning'; }
if (screen === 'windows-remove') ui.confirmWindow = { id: 'f2', action: 'remove' };
if (screen.startsWith('windows-dialog')) { ui.saveDialog = true; ui.windowWords = 'Trip planning'; }
if (screen === 'windows-dialog-risky') { view.windows.risky = ['Travel expense form']; ui.windowRisky = true; }
if (screen === 'windows-dialog-failed') ui.windowSaid = W.WINDOWS_FAILED;
// Save and close pressed: ?screen=windows-dialog-saving, windows-dialog-saved
if (screen === 'windows-dialog-saving') ui.windowSaving = 'saving';
if (screen === 'windows-dialog-saved') { ui.windowSaving = 'saved'; ui.windowSaved = { said: W.windowsSaved(view.windows.tabsHere), name: W.windowFolderName('Trip planning', view.windows.tabsHere, view.windows.day) }; }

// Merge's choice of windows (made-up windows): ?screen=merge opens it under the tools
// &windows=N makes N of them (1 to 30), &h=N caps the popup's height in pixels (the real cap is 600)
const MERGE_TITLES = ['Team wiki', 'Kitchen renovation ideas', 'Quarterly numbers', 'Trip to Lisbon', 'Garden plans', 'Reading list', 'Recipes to try', 'School forms', 'Bike repair guides', 'Gift ideas'];
const windowCount = Math.min(30, Math.max(0, Number(q.get('windows')) || 2));
view.merge = { others: Array.from({ length: windowCount }, (_, n) => ({ id: n + 2, title: n < MERGE_TITLES.length ? MERGE_TITLES[n] : `Window ${n + 1}`, n: [8, 5, 12, 3, 6][n % 5] })) };
if (screen === 'merge') ui.merge = true;
if (Number(q.get('h'))) document.getElementById('app').style.maxHeight = `${Number(q.get('h'))}px`;
// What a tool just did (made-up results): ?screen=slept, slept-none, merged
if (screen === 'slept') ui.done = { text: W.sleptOthers(8), undo: { kind: 'wake', tabIds: [] } };
if (screen === 'slept-none') ui.done = { text: W.noneToSleep({ asleep: 5, kept: 2, chrome: 1 }), undo: null };
if (screen === 'merged') ui.done = { text: W.merged(8, 'Team wiki'), undo: { kind: 'unmerge' } };

// &sug=N: how many suggestions the row says (0: no row), for the renders
if (q.get('sug') != null) view.suggestions = Number(q.get('sug')) ? { count: Number(q.get('sug')), recommended: view.suggestions.recommended || 'Reload 1 tab' } : { count: 0, recommended: null };

measureScrollbar(document);
const noop = () => {};
const on = new Proxy({}, { get: () => noop });
const root = document.getElementById('app');
render(root, view, ui, on);
// How tall the drawn popup is, for the store images (store/make-images.py)
document.body.dataset.height = String(Math.ceil(root.getBoundingClientRect().bottom));
if (ui.merge) showMerge(root);
// ?scroll=end, or a number of pixels, or the id of a part to show at the top
{ const m = root.querySelector('main'); const v = q.get('scroll'); if (m && v) m.scrollTop = v === 'end' ? m.scrollHeight : /^\d+$/.test(v) ? Number(v) : (root.querySelector(`#${v}`)?.offsetTop ?? 0) - m.offsetTop; }

if (screen.startsWith('windows-dialog') && !ui.windowSaving) { const i = root.querySelector('[data-key="window-words"]'); i.focus(); i.setSelectionRange(i.value.length, i.value.length); }
if (ui.windowSaving) root.querySelector('[data-key="window-saving"]').focus();
if (screen === 'confirm') root.querySelector(`[data-key="close-${form.id}"]`).focus();
// ?focus=<a control's data-key>: that control focused as by the keyboard (its focus ring drawn), e.g. focus=merge, focus=save-window
{ const k = q.get('focus'); if (k) root.querySelector(`[data-key="${k}"]`)?.focus(); }
if (screen === 'protected-ext') {
  const main = root.querySelector('main');
  main.scrollTop = root.querySelector('#p-ext-part').offsetTop - main.offsetTop - 6;
}
// the layout test (dev/layout-probe.html) drives the real render from here
window.__preview = { view, ui, root, render: () => render(root, view, ui, on), showMerge: () => showMerge(root) };
document.body.dataset.ready = 'yes';
