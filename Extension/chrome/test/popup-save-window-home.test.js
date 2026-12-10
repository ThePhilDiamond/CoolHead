// Save this window on the Tools screen (popup/render.js toolsList, popup/popup.js): a last row that opens the same
// save dialog over Tools that Saved windows has, with the same words, the same save, and the same results. The dialog's
// own steps are in popup-save-window.test.js; this file is what Tools adds: where the row is, what is under the dialog
// while it is open, where focus goes, and that nothing redraws under the words being typed.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { H, root, say, key, click, flush, timers } from './popup-harness.mjs';

const { buildView } = await import('../src/logic/view.js');
const { LOCAL_DEFAULTS, SESSION_DEFAULTS } = await import('../src/store.js');
const { tab, NOW } = await import('./helpers.js');
const W = await import('../src/logic/words.js');
const { SAVED_CLOSE_MS } = await import('../src/logic/windows.js');

function view(over = {}) {
  const s = { ...structuredClone(LOCAL_DEFAULTS), ...structuredClone(SESSION_DEFAULTS), level: 'light', levelChosen: true, link: { status: 'notLinked' } };
  const v = buildView({ tabs: [tab({ active: true })], s, now: NOW, focusedWindowId: 1, isMac: true, memInfo: null, version: '1.0.0' });
  return Object.assign(v, { windows: { saved: [], others: [], granted: true, risky: [], tabsHere: 3, defaultWords: 'mail.example.com and 2 more', day: '1 December 2026', ...over }, migrate: { count: 0 }, merge: { others: [] } });
}
H.view = view();
await import('../popup/popup.js');
await flush();
const saves = () => H.sent.filter((m) => m.type === 'act' && m.action === 'saveWindow');
const views = () => H.sent.filter((m) => m.type === 'view').length;
const focused = () => document.activeElement?.attrs?.['data-key'];
const field = () => key('window-words');
const rowKeys = () => root.querySelector('.lcard').children.map((c) => c.attrs['data-key']).filter(Boolean);
const letGo = async (reply) => { H.reply = () => ({ view: H.view, ...reply }); H.hold.shift()(); H.hold = null; await flush(); };
const type = (v) => { field().value = v; field().fire('input', { target: field() }); };

test('Save this window is the last row in the tools list, after Session, with its words', () => {
  assert.deepEqual(rowKeys(), ['sleep-tab', 'sleep-others', 'merge', 'start', 'save-window']);
  const row = key('save-window');
  assert.equal(row.attrs['aria-haspopup'], 'dialog', 'screen readers hear that it opens a dialog');
  assert.match(row.textContent, new RegExp(W.TOOL.saveWindow[0]));
  assert.match(row.textContent, new RegExp(W.TOOL.saveWindow[1]));
  assert.equal(key('window-open'), null, 'the Saved tab\'s own button is not on Tools');
});

test('it stays last while Merge is open and while a session is on', async () => {
  await click('merge');
  assert.deepEqual(rowKeys(), ['sleep-tab', 'sleep-others', 'merge', 'start', 'save-window']);
  await click('merge');
  H.view = Object.assign(view(), { session: { title: 'Session', note: 'n', tabs: [], defaultName: 'x' } });
  await click('tools');
  H.storageChanged(); await flush();
  assert.equal(rowKeys().at(-1), 'save-window');
  H.view = view();
  H.storageChanged(); await flush();
});

test('pressed: the dialog opens over Tools with focus in its words; the page under it is out of reach', async () => {
  await click('save-window');
  assert.ok(field(), 'the dialog is open');
  assert.equal(focused(), 'window-words');
  assert.ok(key('tools').attrs['aria-current'], 'still on Tools');
  const [band, main, bottom, dialog] = root.children;
  assert.equal(dialog.className, 'veil');
  assert.ok(band.inert && main.inert && bottom.inert, 'band, tools, and bottom bar are inert under it');
  assert.equal(dialog.children[0].attrs['aria-modal'], 'true');
  type('Trip planning');
  assert.equal(root.querySelector('.savedas').textContent, W.windowsWillSaveAs('Trip planning · 3 tabs · 1 December 2026'));
});

test('the X goes back to Tools with focus on the row that opened it; the words stay for next time', async () => {
  await click('close-dialog');
  assert.equal(field(), null);
  assert.equal(focused(), 'save-window');
  assert.ok(root.children.every((c) => !c.inert), 'nothing is inert once it is closed');
  await click('save-window');
  assert.equal(field().value, 'Trip planning');
  await click('close-dialog');
});

test('a change in Chrome with the dialog open does not redraw under the words; once closed, Tools keeps up', async () => {
  await click('save-window');
  // a redraw replaces every element, so the field itself is the witness (the words' caret lives in it)
  H.view = view({ tabsHere: 4 });   // something that changed, so a refresh would draw
  const was = field();
  H.storageChanged();
  await new Promise((r) => setTimeout(r, 300));
  assert.equal(field(), was, 'not redrawn while the dialog is open on Tools');
  await click('close-dialog');
  H.storageChanged();
  await new Promise((r) => setTimeout(r, 300));
  await click('save-window');
  assert.equal(root.querySelector('.savedas').textContent, W.windowsWillSaveAs('Trip planning · 4 tabs · 1 December 2026'), 'with it closed, Tools kept up with the new count');
  await click('close-dialog');
  H.view = view();
  H.storageChanged();
  await new Promise((r) => setTimeout(r, 300));
});

test('Save and close from Tools sends one save with the words; saved says what was saved, and the popup goes back to a clean Tools', async () => {
  await click('save-window');
  type('Trip planning');
  H.hold = [];
  const n = saves().length;
  await click('window-save');
  assert.equal(saves().length, n + 1);
  assert.equal(saves().at(-1).words, 'Trip planning');
  assert.equal(key('window-saving').textContent, W.windowsSaving(3));
  await click('save-window').catch(() => {});   // the row is under the dialog: nothing more is sent
  assert.equal(saves().length, n + 1);
  await letGo({ said: W.windowsSaved(3), saved: true, name: 'Trip planning · 3 tabs · 1 December 2026', windowId: 1 });
  assert.equal(key('window-saving').textContent, W.windowsSaved(3));
  const gone = timers.filter((t) => t.live && t.ms === 3 * SAVED_CLOSE_MS);
  assert.equal(gone.length, 1);
  gone[0].live = false; gone[0].fn(); await flush();
  assert.equal(field(), null, 'the dialog is closed');
  assert.ok(key('save-window'), 'back on Tools, ready for another window');
  await click('save-window');
  assert.equal(field().value, '', 'a second save starts with empty words, not the first window\'s');
  assert.equal(saves().length, n + 1, 'and nothing was sent by opening it');
  await click('close-dialog');
});

test('nothing to save: the worker\'s answer shows in the dialog on Tools, and the button is back', async () => {
  H.view = view({ tabsHere: 0 });
  await click('save-window');
  H.reply = () => ({ view: H.view, said: W.WINDOWS_NOTHING, saved: false });
  await click('window-save');
  assert.equal(key('window-said')?.textContent, W.WINDOWS_NOTHING);
  assert.ok(key('window-save'));
  assert.equal(focused(), 'window-save');
  await click('close-dialog');
  H.view = view();
});

test('leaving Tools closes the dialog; the button is gone from Saved windows, where the saved ones are listed', async () => {
  await click('save-window');
  type('Kitchen plans');
  await click('windows');
  assert.equal(field(), null, 'closed by changing tool');
  assert.equal(key('window-open'), null, 'no Save this window button on Saved windows: it moved to Tools');
  assert.equal(key('save-window'), null);
  assert.ok(key('tool-back'), 'the Saved windows screen is there');
  await click('tools');
  assert.ok(key('save-window'));
});

test('the shortcut opens the popup on Tools with the dialog open, ready for the words', async () => {
  H.view = Object.assign(view(), { openScreen: 'windows' });
  H.storageChanged(); await flush();
  await new Promise((r) => setTimeout(r, 300));
  assert.ok(field(), 'the dialog is open');
  assert.equal(focused(), 'window-words');
  assert.ok(key('save-window'), 'over Tools, not Saved windows');
  assert.equal(key('tool-back'), null);
  await click('close-dialog');
  H.view = view();
});

test('a tool\'s late answer, and its result\'s timer, do not redraw under the words being typed; the dialog closing shows them', async () => {
  H.view = view();
  H.storageChanged(); await flush();
  H.hold = [];
  await click('sleep-others');            // the answer is held back, as a slow worker's would be
  await click('save-window');
  type('Kept words');
  const was = field();
  H.reply = (m) => ({ said: `did ${m.action}`, undo: 'token', view: H.view });
  H.hold.shift()(); H.hold = null; await flush();
  assert.equal(field(), was, 'the late answer left the field alone');
  assert.equal(focused(), 'window-words');
  await click('close-dialog');
  assert.ok(key('undo'), 'and the result shows once the dialog is closed');
  // the result's own timer, with the dialog open again
  await click('save-window');
  type('Kept words');
  const again = field();
  const t = timers.filter((x) => x.live && x.ms >= 30000).at(-1);
  assert.ok(t, 'the result has a timer');
  t.live = false; t.fn(); await flush();
  assert.equal(field(), again, 'its timer left the field alone');
  await click('close-dialog');
  assert.equal(key('undo'), null, 'the result is gone once the dialog is closed');
});

test('Saved windows follows changes in Chrome; its empty message sends the person to Tools', async () => {
  H.view = view();
  await click('windows');
  assert.equal(root.textContent.includes(W.WINDOWS_EMPTY), true);
  assert.match(W.WINDOWS_EMPTY, /on Tools/);
  H.view = view({ saved: [{ id: 'f1', name: 'Trip · 3 tabs · 1 December 2026', words: 'Trip', n: 3, ago: 'today' }] });
  H.storageChanged();
  await new Promise((r) => setTimeout(r, 300));
  assert.equal(root.textContent.includes('Trip'), true, 'a folder saved meanwhile shows without reopening');
  await click('tools');
});
