// The popup: asks the worker for a view, draws it, and passes the person's choices back. The worker does all
// the work, so the popup can close at any moment without leaving anything half done.
import { render, showMerge, measureScrollbar } from './render.js';
import { applyLook } from '../src/logic/look.js';
import { windowOnly } from '../src/logic/session.js';
import * as W from '../src/logic/words.js';
import { SAVED_CLOSE_MS } from '../src/logic/windows.js';

const root = document.getElementById('app');
measureScrollbar(document);
const say = document.getElementById('say');
const ALL_SITES = { origins: ['<all_urls>'] };

const ui = {
  screen: 'home',
  confirm: null,
  merge: false,     // Merge's choice of window, open under the tools
  // What a tool just did: { text, undo, from }, where undo is the worker's token for it (worker.js, offerUndo) and from
  // the tool's key, for focus. Set by the newest tool's result, only while home shows; cleared by the next tool, by
  // Undo, by leaving home (a tool or Start a session), after DONE_MS, or when the popup closes (it lives only here).
  done: null,
  busy: false,      // a tool is at work: another press waits for it, so a double click runs it once
  ending: false,
  groupName: null,
  start: null,
  ticked: new Set(),
  windowOnly: false,
  beforeWindowOnly: null,
  showAllOthers: false,
  safe: null,
  laterNote: false, // after "Do it later": home says where to find the move again, until the popup closes
  offered: false,   // the move was offered on this opening already
  windowWords: '',      // the save dialog: the words typed for the folder's name
  confirmWindow: null,  // { id, action: 'reopen' | 'remove' }: the saved window asking in its row
  windowRisky: false,   // Save and close was pressed with tabs that have unsent typing or a call; the next press closes
  // The save dialog over Tools: opened by its row or the shortcut, closed by its X, Escape, a click
  // outside it, leaving the tool, or the window closing with the popup. windowSaid is why a save didn't close the
  // window (nothing to save, a tab not saved), shown in the dialog until it closes or Save is pressed again.
  saveDialog: false,
  windowSaid: null,
  // Save and close pressed: 'saving' while the worker writes the folder, then 'saved' until the window closes, and
  // the popup with it; null again if the save fails. One save at a time: a press meanwhile does nothing. Closing the
  // dialog leaves it, so opening it again shows the save still going. windowSaved is the worker's answer, { said,
  // name }, shown once saved.
  windowSaving: null,
  windowSaved: null,
  // why a save didn't go through, when it failed after the person had left Tools: shown, and cleared, when
  // the dialog next opens, rather than pulling them away from what they were doing
  windowSaidLater: null,
};
const BOOKMARKS = { permissions: ['bookmarks'] };
let view = null;
let doneTimer = null;
let toolRun = 0;  // the newest tool run, so an older run's result arriving late is said but not shown
let savePressed = false;  // Save and close is waiting for Chrome's question about bookmarks
// the timer that takes a popup back to the list after its window was saved; one at a time, cleared when that save
// turns out not to have closed the window, so an old one never ends a later save
let savedTimer = null;
const DONE_MS = 60000;
// A popup still open this long after its window was saved isn't in that window: back to the list.
const SAVED_GONE_MS = 3 * SAVED_CLOSE_MS;

function ask(msg) {
  return chrome.runtime.sendMessage(msg).then((r) => {
    if (r && r.error) throw new Error(r.error);
    return r;
  });
}

function announce(text) {
  if (!text) return;
  // Cleared first, so saying the same thing twice is still heard.
  say.textContent = '';
  setTimeout(() => { say.textContent = text; }, 50);
}

function draw() {
  if (!view) return;
  // Not while the words are typed in the save dialog: a redraw (a tool's late answer, its result's timer) would replace
  // the field and lose the caret. What changed shows when the dialog closes, which draws.
  if (ui.saveDialog && !ui.windowSaving && document.activeElement?.dataset?.key === 'window-words') return;
  // Appearance first: the toolbar icon drawings in Settings take their colors from the page's (render.js, iconCard)
  applyLook(document.documentElement, view.settings?.look);
  render(root, view, ui, on);
  followResult();
}

// A duplicates result shows until its time is up (view.closedDups.until, src/logic/view.js); then the view is asked
// for again, so the card goes and the next option turns blue without waiting for a change in tabs or storage.
let resultTimer = null;
let resultUntil = null;
function followResult() {
  const until = view?.closedDups?.until ?? null;
  if (until === resultUntil) return;
  clearTimeout(resultTimer);
  resultUntil = until;
  if (until != null) resultTimer = setTimeout(() => { resultUntil = null; soon(); }, Math.max(0, until - Date.now()) + 50);
}

async function refresh() {
  const before = view;
  view = await ask({ type: 'view' });
  // A change in memory while the popup is open is said aloud, once, through the lasting live region.
  if (before && before.band.title !== view.band.title) announce(`${view.band.title}. ${view.band.line}`);
  // Cool Head's "Turn off extensions" opens Protected, at its extensions; Chrome only asks for a permission after a
  // click, so without it yet, the part shows its Allow button.
  if (view.openScreen === 'safe') {
    await loadSafe();
    ui.screen = 'protected';
    dropDialog();
  }
  // Tabs a suspender holds are offered once, when the popup first finds them, unless the person put it off; a move
  // under way, or its result, shows whenever the popup opens.
  // the shortcut for saving a window opens the popup on Tools with its dialog open, ready for the words
  if (view.openScreen === 'windows') {
    ui.screen = 'home';
    on.saveDialog();
    return;
  }
  const m = view.migrate;
  if (!before && m && ui.screen === 'home' && (m.running || m.result || (m.count && !m.later))) ui.screen = 'migrate';
  // Nothing the popup shows has changed (a tab finished loading, the worker saved its own bookkeeping): no redraw,
  // so nothing moves under the person's pointer.
  if (before && !view.openScreen && JSON.stringify(before) === JSON.stringify(view)) return;
  draw();
}

async function act(m) {
  const r = await ask({ type: 'act', ...m });
  view = r.view;
  announce(r.said);
  draw();
  return r;
}

// Protected's extensions, read when pausing is on and Chrome allows reading them.
async function loadSafe() {
  ui.safe = view.settings.restEnabled && view.settings.managementGranted ? await ask({ type: 'safe' }) : null;
}

async function openSafe() {
  // Chrome's "Manage your apps, extensions, and themes" permission is asked for only here, when first used.
  const granted = await chrome.permissions.request({ permissions: ['management'] }).catch(() => false);
  if (!granted) { announce(W.PAUSE_REFUSED); return; }
  view = await ask({ type: 'view' });
  await loadSafe();
  ui.screen = 'protected';
}

// A tool in the bottom bar: pressing the open one again goes back home, as in Cool Head. Focus stays on the tool.
// The save dialog belongs to Tools: any change of screen leaves it closed, with nothing it said kept.
// A save that didn't go through, or a window that stays open after all: Save and close comes back, with why in the
// dialog and focus on it. A tab found risky only now (the view was a moment old) asks as the first press does, so the
// next press saves. With the dialog closed but Saved windows or Tools still open, the dialog opens again to say why, since the
// window is still open; on another tool, why waits for the dialog's next opening.
function notSaved(said, riskyNow) {
  clearTimeout(savedTimer);
  savedTimer = null;
  ui.windowSaving = null;
  ui.windowSaved = null;
  if (said && !ui.saveDialog) {
    if (ui.screen === 'home') ui.saveDialog = true;
    else ui.windowSaidLater = said;
  }
  if (ui.saveDialog && said) {
    if (riskyNow && !ui.windowRisky) ui.windowRisky = true;
    else ui.windowSaid = said;
  }
  draw();
  if (ui.saveDialog) root.querySelector('[data-key="window-save"]')?.focus();
}

function dropDialog() {
  ui.saveDialog = false;
  ui.windowRisky = false;
  ui.windowSaid = null;
}

function clearDone() {
  clearTimeout(doneTimer);
  toolRun++;
  ui.done = null;
}

// every caller clears the line first (clearDone), timer included
function showDone(done) {
  ui.done = done;
  doneTimer = setTimeout(() => { ui.done = null; draw(); }, DONE_MS);
}

// A tool's result: said aloud, and shown under the tools with Undo where it can be undone, focus on Undo, or back on
// the tool. A result that arrives after the person left home, or after a newer tool, is said but not shown.
async function runTool(m, from) {
  if (ui.busy) { announce(W.TOOL_BUSY); return; }
  clearDone();
  ui.merge = false;
  ui.busy = true;
  const mine = toolRun;
  try {
    const r = await act(m);
    if (mine !== toolRun || ui.screen !== 'home') return;
    showDone({ text: r.said, undo: r.undo || null, from });
    draw();
    root.querySelector(`[data-key="${r.undo ? 'undo' : from}"]`)?.focus({ preventScroll: true });
  } finally {
    ui.busy = false;
    // A tool that failed, or whose result came too late to show, still closed Merge's choice: draw it closed
    if (!ui.merge && root.querySelector('[data-key="merge-cancel"]')) draw();
  }
}

async function openTool(screen) {
  if (ui.screen === screen) { on.home(); return; }
  if (screen === 'protected') await loadSafe();
  clearDone();
  ui.merge = false;
  ui.screen = screen;
  ui.confirm = null;
  ui.confirmWindow = null;
  dropDialog();
  draw();
}

const on = {
  openSettings() { openTool('settings').catch(console.error); },
  openProtected() { openTool('protected').catch(console.error); },
  openWindows() { openTool('windows').catch(console.error); },
  openSuggestions() { openTool('suggestions').catch(console.error); },
  // The tools on home (render.js, toolsList). Sleep tab may close the popup: Chrome moves to the next tab first.
  sleepTab() { runTool({ action: 'sleepTab' }, 'sleep-tab').catch(console.error); },
  sleepOthers() { runTool({ action: 'sleepOthers' }, 'sleep-others').catch(console.error); },
  mergeOpen() {
    ui.merge = !ui.merge;
    draw();
    // Opened: focus goes to the first window's Merge here (Cancel when there is no other window), so Tab walks the
    // choice in order and the focus is in view; closed: back on the Merge row. Opening is said aloud, as focus leaves the row.
    const first = view?.merge?.others?.[0];
    root.querySelector(`[data-key="${ui.merge ? (first ? `merge-${first.id}` : 'merge-cancel') : 'merge'}"]`)?.focus({ preventScroll: true });
    if (ui.merge) {
      showMerge(root);
      announce(`${W.MERGE_TITLE}. ${first ? W.MERGE_LINE : W.MERGE_NONE}`);
    }
  },
  merge(from) { runTool({ action: 'merge', from }, 'merge').catch(console.error); },
  // Undo, by the worker's token; offline it answers with the token again, so Undo stays offered. Focus goes back to
  // the tool that was undone.
  async undo() {
    const d = ui.done;
    if (!d?.undo) return;
    if (ui.busy) { announce(W.TOOL_BUSY); return; }
    clearDone();
    ui.busy = true;
    const mine = toolRun;
    try {
      const r = await act({ action: 'undo', token: d.undo });
      if (mine !== toolRun || ui.screen !== 'home') return;
      showDone({ text: r.said, undo: r.undo || null, from: d.from });
      draw();
      root.querySelector(`[data-key="${r.undo ? 'undo' : d.from}"]`)?.focus({ preventScroll: true });
    } finally {
      ui.busy = false;
    }
  },
  // During a session, the Session row brings its card into view, at End session, or at the group's name while the
  // session's save form shows.
  showSession() {
    const end = root.querySelector('[data-key="end"]') || root.querySelector('[data-key="group-name"]');
    end?.scrollIntoView({ block: 'nearest' });
    end?.focus({ preventScroll: true });
  },
  // The corner icon in the band: opens Settings, and stays there if it is open already.
  showSettings() { if (ui.screen !== 'settings') openTool('settings').catch(console.error); },
  // The dialog opens with the words typed before, if any, and focus in its field; closing it goes back to the tool,
  // focus on the button that opens it again.
  saveDialog() {
    ui.saveDialog = true;
    ui.confirmWindow = null;
    ui.windowRisky = false;
    ui.windowSaid = ui.windowSaidLater;
    ui.windowSaidLater = null;
    draw();
    // while a save goes on, focus goes to what it says, not to a field that can't change
    root.querySelector(`[data-key="${ui.windowSaving ? 'window-saving' : 'window-words'}"]`)?.focus();
  },
  closeDialog() {
    if (!ui.saveDialog) return;
    dropDialog();
    draw();
    // back to the row that opened it
    root.querySelector('[data-key="save-window"]')?.focus({ preventScroll: true });
  },
  // Typing updates the folder's name shown under the field, without a redraw, which would move the caret.
  windowWords(v) {
    ui.windowWords = v;
    const w = view.windows;
    const words = v.replace(/\s+/g, ' ').trim() || w.defaultWords;
    const line = root.querySelector('.savedas');
    if (line) line.textContent = W.windowsWillSaveAs(W.windowFolderName(words, w.tabsHere, w.day));
  },
  // The first time, Chrome asks about bookmarks; with tabs that have unsent typing or a call, the first press says so
  // and the second saves. Once saved, the worker closes the window a moment later, and this popup with it. One press
  // at a time: a press while Chrome asks, or while saving, does nothing (and the worker refuses a second save too).
  async saveWindow(words) {
    if (ui.windowSaving || savePressed) return;
    if (!view.windows.granted) {
      savePressed = true;
      const ok = await chrome.permissions.request(BOOKMARKS).catch(() => false);
      if (ok) view = await ask({ type: 'view' }).catch(() => view);
      savePressed = false;
      if (!ok) return;
    }
    ui.windowSaid = null;
    if (view.windows.risky.length && !ui.windowRisky) {
      ui.windowRisky = true;
      draw();
      announce(W.windowsRisky(view.windows.risky));
      return;
    }
    // Saving shows in Save and close's place, and focus moves there, since the button is gone.
    ui.windowSaving = 'saving';
    stayedEarly.clear();
    draw();
    root.querySelector('[data-key="window-saving"]')?.focus();
    announce(W.windowsSaving(view.windows.tabsHere));
    let r;
    try {
      r = await act({ action: 'saveWindow', words, anyway: ui.windowRisky });
    } catch (e) {
      console.error(e);
      r = { said: W.WINDOWS_FAILED, saved: false, view };
      announce(r.said);
    }
    // Saved: the dialog says so, and the worker closes the window, and this popup with it, a moment later. A popup
    // in another window outlives it, and goes back to the list after a while.
    if (r.saved) {
      ui.windowSaving = 'saved';
      ui.windowSaved = { said: r.said, name: r.name, windowId: r.windowId };
      if (stayedEarly.has(r.windowId)) { stayedOpen(stayedEarly.get(r.windowId)); return; }
      draw();
      savedTimer = setTimeout(() => {
        if (ui.windowSaving !== 'saved') return;
        ui.windowSaving = null;
        ui.windowSaved = null;
        ui.windowWords = '';   // they named the window just saved, not the next one
        if (ui.saveDialog) on.closeDialog(); else draw();
        refresh().catch(console.error);
      }, SAVED_GONE_MS);
      return;
    }
    notSaved(r.said, r.view.windows.risky.length > 0);
  },
  // Asking in a row; Cancel puts focus back on the button that asked.
  askWindow(id, action) {
    const was = ui.confirmWindow;
    ui.confirmWindow = id ? { id, action } : null;
    draw();
    const back = was ? `win-${was.action}-${was.id}` : '';
    root.querySelector(`[data-key="${id ? `win-yes-${id}` : back}"]`)?.focus({ preventScroll: true });
  },
  reopenWindow(id) { ui.confirmWindow = null; act({ action: 'reopenWindow', id }); },
  removeWindow(id) { ui.confirmWindow = null; act({ action: 'removeWindow', id }); },
  tidyWindows() { act({ action: 'tidyWindows' }); },
  // Back home from a tool, by the band's pill, the band, or the open tool again; focus goes to the tool that was open.
  home() {
    const from = ui.screen;
    if (from === 'home') return;
    ui.screen = 'home';
    ui.confirm = null;
    dropDialog();
    draw();
    root.querySelector(`[data-key="${from}"]`)?.focus({ preventScroll: true });
  },
  // A click on the Effort bar sets the level at once; the line under the bar says what it does, and so does the
  // live region, with what the level does now.
  async level(id) {
    if (id === view.levels.chosen) return;
    const r = await act({ action: 'level', level: id });
    announce(`${r.said} ${r.view.levels.line}`);
  },
  keep(tabId, keep) { ui.confirm = null; act({ action: 'keep', tabId, on: keep }); },
  sleep(row) { tryRisky(row, 'sleep'); },
  // Brings the tab forward and its window to the front; the popup closes as Chrome's focus moves.
  async show(tabId) {
    const tab = await chrome.tabs.update(tabId, { active: true }).catch(() => null);
    if (tab) await chrome.windows.update(tab.windowId, { focused: true }).catch(() => {});
  },
  close(row) { tryRisky(row, 'close'); },
  closeDuplicates() { act({ action: 'closeDuplicates' }); },
  closedDupsSeen() { act({ action: 'closedDupsSeen' }); },
  // turns pausing on (saved first, since Chrome's question can close the popup), asks Chrome, then opens the lists
  async extRecAllow() { await act({ action: 'restEnabled', on: true }); await openSafe(); draw(); },
  extRecLater() { act({ action: 'extRecLater' }); },
  reloadOld() { act({ action: 'reloadOld' }); },
  chatOpen() { act({ action: 'chatOpen' }); },
  chatKeep() { act({ action: 'chatKeep' }); },
  getCoolHead() { act({ action: 'openCoolHead' }); },
  keepAnswer(key, tabId) { act({ action: 'keepAnswer', key, tabId }); },

  async openStart() {
    clearDone();
    ui.merge = false;
    ui.start = await ask({ type: 'start' });
    ui.ticked = new Set(ui.start.suggested);
    ui.windowOnly = false;
    ui.beforeWindowOnly = null;
    ui.showAllOthers = false;
    ui.screen = 'start';
    draw();
    root.querySelector('[data-key="close-start"]')?.focus();
  },
  closeStart() { ui.screen = 'home'; draw(); root.querySelector('[data-key="start"]')?.focus(); },
  tick(id, checked) {
    if (checked) ui.ticked.add(id); else ui.ticked.delete(id);
    draw();
  },
  windowOnly(checked) {
    ui.windowOnly = checked;
    if (checked) {
      ui.beforeWindowOnly = new Set(ui.ticked);
      ui.ticked = windowOnly(ui.start.rows, ui.start.windowId);
    } else {
      ui.ticked = ui.beforeWindowOnly || new Set(ui.start.suggested);
    }
    draw();
  },
  showMore() { ui.showAllOthers = !ui.showAllOthers; draw(); },
  async startSession() {
    await act({ action: 'startSession', tabIds: [...ui.ticked] });
    ui.screen = 'home';
    draw();
    // End session once it started; Start a session when it did not (Chrome offline with the hold on)
    (root.querySelector('[data-key="end"]') || root.querySelector('[data-key="start"]'))?.focus();
  },
  endSession() { ui.ending = true; ui.groupName = null; draw(); root.querySelector('[data-key="group-name"]')?.focus(); },
  groupName(v) { ui.groupName = v; },
  async save(name) { ui.ending = false; await act({ action: 'endSession', save: true, name }); root.querySelector('[data-key="start"]')?.focus(); },
  async endWithout() { ui.ending = false; await act({ action: 'endSession', save: false }); root.querySelector('[data-key="start"]')?.focus(); },

  leaveDelay(ms) { act({ action: 'leaveDelay', ms }); },
  glanceSleep(on) { act({ action: 'glanceSleep', on }); },
  iconStyle(style) { act({ action: 'iconStyle', style }); },
  look(look) { act({ action: 'look', look }); },
  // Chrome keeps the keys for every extension on one page of its own; an extension can open it but not set a key.
  keepSite(host, on) { act({ action: 'keepSite', host, on }); },
  offlineHold(on) { act({ action: 'offlineHold', on }); },
  openMigrate() { ui.screen = 'migrate'; draw(); },
  migrate() { act({ action: 'migrate' }); },
  async migrateLater() {
    await act({ action: 'migrateLater' });
    ui.screen = 'home';
    ui.laterNote = true;
    draw();
    announce(W.MIGRATE_LATER_NOTE);
  },
  async migrateClose() { await act({ action: 'migrateClose' }); ui.screen = 'home'; draw(); },
  // Chrome asks the person to confirm; the permission is asked for here, on the click, if it isn't given yet.
  async migrateRemove(id) {
    const ok = await chrome.permissions.request({ permissions: ['management'] }).catch(() => false);
    if (!ok) return;
    await chrome.management.uninstall(id, { showConfirmDialog: true }).catch(() => {});
    await refresh();
  },
  shortcut() { chrome.tabs.create({ url: 'chrome://extensions/shortcuts' }).catch(console.error); window.close(); },
  openLog() { chrome.tabs.create({ url: chrome.runtime.getURL('log/log.html') }).catch(console.error); window.close(); },
  async sites(turnOn) {
    if (turnOn) {
      // Chrome shows its own question; the worker also hears of the answer if this popup closes meanwhile.
      const granted = await chrome.permissions.request(ALL_SITES).catch(() => false);
      if (!granted) { announce(W.SETUP_REFUSED); draw(); return; }
    }
    await act({ action: 'sites', on: turnOn });
  },
  async restEnabled(turnOn) {
    // Saved first: Chrome's permission question can close the popup before anything after it runs.
    await act({ action: 'restEnabled', on: turnOn });
    if (turnOn && !view.settings.managementGranted) {
      const granted = await chrome.permissions.request({ permissions: ['management'] }).catch(() => false);
      if (!granted) { await act({ action: 'restEnabled', on: false }); announce(W.PAUSE_REFUSED); return; }
    }
    // Protected's lists appear under the switch once pausing is on and allowed.
    if (ui.screen === 'protected') { view = await ask({ type: 'view' }); await loadSafe(); draw(); }
  },
  async openSafe() { await openSafe(); draw(); },
  async safeMove(id, toAlwaysOn) {
    await act({ action: 'safeMove', id, toAlwaysOn });
    ui.safe = await ask({ type: 'safe' });
    draw();
  },
};

// Sleep or Close on a tab on a call, sharing the screen, or with unsent typing asks once; the second press does
// it. Focus stays on the button, and the warning is said aloud.
function tryRisky(row, action) {
  if (row.risk && !(ui.confirm && ui.confirm.tabId === row.id && ui.confirm.action === action)) {
    ui.confirm = { tabId: row.id, action };
    draw();
    announce(W.warning(action, row.risk));
    return;
  }
  ui.confirm = null;
  act({ action, tabId: row.id });
}

// Redraw when tabs or state change while the popup is open, at most every 200 ms.
// Not while the person is scrolling either: replacing the list mid-scroll stops it; the redraw waits for a pause.
let pending = null;
let scrolledAt = 0;
document.addEventListener('scroll', () => { scrolledAt = Date.now(); }, { capture: true, passive: true });
function soon() {
  clearTimeout(pending);
  pending = setTimeout(() => {
    // not while the dialog shows a save: it draws each step itself, and a redraw would have it read again
    if (ui.windowSaving && ui.saveDialog) return;
    if (Date.now() - scrolledAt < 400) { soon(); return; }
    // Not while the group name is being typed: a redraw would move the caret and break input methods.
    // nor while a saved window's words are being typed
    const typingWords = document.activeElement?.dataset?.key === 'window-words';
    // Asking for the view uses up a screen the shortcut left for the popup, so it isn't left for the next opening;
    // while the words are typed, the dialog is already open and nothing is redrawn.
    if (typingWords) ask({ type: 'view' }).catch(() => {});
    // nor on Tools while the words are typed in the save dialog
    if ((ui.screen === 'home' && !ui.ending && !typingWords) || ['settings', 'protected', 'suggestions', 'migrate', 'windows'].includes(ui.screen)) refresh().catch(console.error);
  }, 200);
}
chrome.storage.onChanged.addListener(soon);

// The worker said a saved window stays open after all (its folder removed meanwhile, a late tab not added): this
// popup, which said the window would close, says why instead.
// It can arrive before the save's own answer does (a slow worker), so until then it is kept by window.
const stayedEarly = new Map();
function stayedOpen(said) {
  announce(said);
  notSaved(said, false);
  refresh().catch(console.error);
}
chrome.runtime.onMessage.addListener((m) => {
  if (m?.type !== 'windowStayed') return;
  if (ui.windowSaving === 'saving') stayedEarly.set(m.windowId, m.said);
  else if (ui.windowSaving === 'saved' && ui.windowSaved?.windowId === m.windowId) stayedOpen(m.said);
});

// Escape closes the save dialog, back to the tool, rather than the whole popup; Tab stays inside the dialog, since
// what is under it is inert.
document.addEventListener('keydown', (e) => {
  // not while an input method is composing, where Escape cancels the composition
  if (e.key === 'Escape' && ui.saveDialog && !e.isComposing) {
    e.preventDefault();
    e.stopPropagation();
    on.closeDialog();
  }
}, { capture: true });
for (const ev of [chrome.tabs.onUpdated, chrome.tabs.onRemoved, chrome.tabs.onCreated, chrome.tabs.onActivated]) ev.addListener(soon);

refresh().catch((e) => {
  root.textContent = `${W.NAME} could not load: ${e.message}`;
});

// Chrome's toolbar follows the system's light or dark; only a page can tell which, so the popup passes it on for the
// toolbar icon's color (src/worker.js, refreshBadge).
{
  const dark = window.matchMedia('(prefers-color-scheme: dark)');
  const tell = () => chrome.runtime.sendMessage({ type: 'act', action: 'theme', dark: dark.matches }).catch(() => {});
  tell();
  dark.addEventListener('change', tell);
}
