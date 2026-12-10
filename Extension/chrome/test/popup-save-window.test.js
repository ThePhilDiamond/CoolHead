// Save and close in the save dialog (popup/popup.js, render.js), through a stand-in page: the line under the field
// says what the folder will be called; once pressed, the button gives way to a bar and the count, at its place, with
// focus there, and a second press does nothing; once saved, a tick, what was saved, and the folder's name as saved,
// until the window closes; a save that fails brings the button back with why. The worker's side is in
// worker-save-window.test.js.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { H, root, say, key, click, flush, timers } from './popup-harness.mjs';

const { buildView } = await import('../src/logic/view.js');
const { LOCAL_DEFAULTS, SESSION_DEFAULTS } = await import('../src/store.js');
const { tab, NOW } = await import('./helpers.js');
const W = await import('../src/logic/words.js');
const { SAVED_CLOSE_MS } = await import('../src/logic/windows.js');

function view() {
  const s = { ...structuredClone(LOCAL_DEFAULTS), ...structuredClone(SESSION_DEFAULTS), level: 'light', levelChosen: true, link: { status: 'notLinked' } };
  const v = buildView({ tabs: [tab({ active: true })], s, now: NOW, focusedWindowId: 1, isMac: true, memInfo: null, version: '1.0.0' });
  return Object.assign(v, { windows: { saved: [], others: [], granted: true, risky: [], tabsHere: 3, defaultWords: 'mail.example.com and 2 more', day: '1 December 2026' }, migrate: { count: 0 }, merge: { others: [] } });
}
H.view = view();
await import('../popup/popup.js');
await flush();
const saves = () => H.sent.filter((m) => m.type === 'act' && m.action === 'saveWindow');
const focused = () => document.activeElement?.attrs?.['data-key'];
const line = () => root.querySelector('.savedas')?.textContent;
const status = () => key('window-saving')?.textContent ?? null;
const field = () => key('window-words');
const byId = (id) => [...root.walk()].find((e) => e.attrs?.id === id) ?? null;
// the worker's name for the folder, which can differ from the dialog's guess (a tab closed meanwhile): shown as given
const SAVED = { said: W.windowsSaved(2), saved: true, name: 'Trip planning · 2 tabs · 1 December 2026' };
async function dialog() {
  if (!field()) await click('save-window');
  field().value = 'Trip planning';
  field().fire('input', { target: field() });
}
const press = () => click('window-save');
const letGo = async (reply) => { H.reply = () => ({ view: H.view, ...reply }); H.hold.shift()(); H.hold = null; await flush(); };

test('before the press, the line under the field says what the folder will be called', async () => {
  await dialog();
  assert.equal(line(), W.windowsWillSaveAs('Trip planning · 3 tabs · 1 December 2026'));
  assert.equal(status(), null);
  assert.ok(key('window-save'), 'Save and close is there');
});

test('the line under the field describes the field, and is not a live region a screen reader speaks on every key', async () => {
  await dialog();
  const el = root.querySelector('.savedas');
  assert.equal(el.attrs['aria-live'], undefined, 'not live');
  assert.equal(el.attrs.role, undefined, 'no status or alert role either');
  assert.ok(el.attrs.id, 'it can be pointed at');
  assert.equal(field().attrs['aria-describedby'], el.attrs.id, 'the field is described by it');
  assert.equal(byId(field().attrs['aria-describedby']), el, 'the id names exactly this line');
  assert.equal(el.textContent, W.windowsWillSaveAs('Trip planning · 3 tabs · 1 December 2026'), 'and the text stays on screen');
  // typing again changes the description (what a person hears when they next reach the field), and nothing is said aloud
  const before = say.textContent;
  field().value = 'Gift ideas';
  field().fire('input', { target: field() });
  await flush();
  assert.equal(root.querySelector('.savedas').textContent, W.windowsWillSaveAs('Gift ideas · 3 tabs · 1 December 2026'));
  assert.equal(say.textContent, before, 'nothing said aloud for a key');
});

test('pressed: a bar and the count in the button\'s place, focus there, the field held; a second press sends nothing', async () => {
  await dialog();
  H.hold = [];
  await press();
  assert.equal(key('window-save'), null, 'the button is gone');
  assert.equal(status(), W.windowsSaving(3));
  assert.ok(root.querySelector('progress'), 'a bar');
  assert.equal(focused(), 'window-saving', 'focus waits where the button was');
  assert.equal(field().attrs.readonly, '', 'the field holds still');
  assert.equal(key('close-dialog').attrs['aria-label'], W.CLOSE_DIALOG_SAVING, 'the X says it closes, not cancels');
  assert.equal(root.querySelector('.savedas').attrs['aria-live'], undefined, 'the line is not read again while the popup says what happens');
  // the bar has a role and a name: the words beside it, found by id, which are the count the popup says aloud
  const bar = root.querySelector('progress');
  assert.equal(bar.attrs.role, 'progressbar');
  assert.notEqual(bar.attrs['aria-hidden'], 'true', 'not hidden from a screen reader');
  assert.equal(byId(bar.attrs['aria-labelledby'])?.textContent, W.windowsSaving(3), 'named by the words beside it');
  // the part focus lands on names itself
  assert.equal(key('window-saving').attrs.role, 'group');
  assert.equal(byId(key('window-saving').attrs['aria-labelledby'])?.textContent, W.windowsSaving(3));
  await flush();
  assert.equal(say.textContent, W.windowsSaving(3), 'said aloud');
  const sent = saves().length;
  field().fire('keydown', { key: 'Enter', isComposing: false, target: field() });
  await flush();
  assert.equal(saves().length, sent, 'Enter in the field sends nothing more');
  await letGo(SAVED);
});

test('saved: a tick and what was saved, the line says the folder\'s name as saved, and focus stays; the window closes it', async () => {
  // left from the test before, which let the save go as saved
  assert.equal(status(), W.windowsSaved(2), 'what the worker said');
  assert.equal(root.querySelector('progress'), null, 'no bar once saved');
  assert.equal(byId(key('window-saving').attrs['aria-labelledby'])?.textContent, W.windowsSaved(2), 'still named, now by what was saved');
  assert.equal(line(), W.windowsSavedAs(SAVED.name), 'past tense, with the name the worker gave the folder');
  assert.equal(key('window-save'), null, 'no button to press again');
  assert.equal(focused(), 'window-saving');
  assert.equal(key('close-dialog').attrs['aria-label'], W.CLOSE_DIALOG_DONE, 'the X only closes now');
  await flush();
  assert.equal(say.textContent, W.windowsSaved(2));
  // a popup in another window outlives the closing: after SAVED_GONE_MS it goes back to the list
  const gone = timers.filter((t) => t.live && t.ms === 3 * SAVED_CLOSE_MS);
  assert.equal(gone.length, 1, 'one timer for it');
  gone[0].live = false; gone[0].fn(); await flush();
  assert.equal(field(), null, 'the dialog is closed');
  assert.ok(key('save-window'), 'back on Tools, Save this window ready again');
  await click('save-window');
  assert.ok(key('window-save'), 'and a new save can start');
  assert.equal(field().value, '', 'with the words cleared: they named the window just saved');
});

test('a save that fails brings Save and close back, with why, and focus on it; the line is a preview again', async () => {
  await dialog();
  H.hold = [];
  await press();
  await letGo({ said: W.WINDOWS_FAILED, saved: false });
  assert.equal(status(), null);
  assert.ok(key('window-save'));
  assert.equal(focused(), 'window-save');
  assert.equal(key('window-said')?.textContent, W.WINDOWS_FAILED);
  assert.equal(line(), W.windowsWillSaveAs('Trip planning · 3 tabs · 1 December 2026'));
  assert.equal(field().attrs.readonly, undefined, 'the field can change again');
  assert.equal(key('close-dialog').attrs['aria-label'], W.CLOSE_DIALOG, 'the X cancels again');
  assert.equal(root.querySelector('.savedas').attrs['aria-live'], undefined, 'the line is never live');
  assert.equal(field().attrs['aria-describedby'], root.querySelector('.savedas').attrs.id, 'and still describes the field');
});

test('a worker that throws: the button comes back with the failure said, not left saving forever', async () => {
  await dialog();
  const real = chrome.runtime.sendMessage;
  chrome.runtime.sendMessage = (m) => (m.type === 'act' && m.action === 'saveWindow' ? Promise.reject(new Error('worker gone')) : real(m));
  const quiet = console.error; console.error = () => {};
  try { await press(); } finally { chrome.runtime.sendMessage = real; console.error = quiet; }
  assert.equal(status(), null);
  assert.ok(key('window-save'));
  assert.equal(key('window-said')?.textContent, W.WINDOWS_FAILED);
});

test('the dialog closed while saving opens again still saving, and a press then sends nothing', async () => {
  await dialog();
  H.hold = [];
  await press();
  await click('close-dialog');
  assert.equal(field(), null);
  await click('save-window');
  assert.equal(status(), W.windowsSaving(3), 'still saving');
  assert.equal(focused(), 'window-saving', 'focus on what the save is doing, not the held field');
  assert.equal(key('window-save'), null);
  const sent = saves().length;
  field().fire('keydown', { key: 'Enter', isComposing: false, target: field() });
  await flush();
  assert.equal(saves().length, sent);
  await letGo({ said: W.WINDOWS_FAILED, saved: false });
  assert.ok(key('window-save'), 'the button back once the save is over');
});

test('a press while Chrome asks about bookmarks does nothing: one question, and one save once allowed', async () => {
  await dialog();
  H.view.windows.granted = false;
  const asked = [];
  const real = chrome.permissions.request;
  chrome.permissions.request = () => new Promise((res) => asked.push(res));
  try {
    const sent = saves().length;
    await press();
    field().fire('keydown', { key: 'Enter', isComposing: false, target: field() });
    await flush();
    assert.equal(asked.length, 1, 'Chrome asked once');
    H.view.windows.granted = true;
    H.hold = [];
    asked[0](true); await flush();
    assert.equal(saves().length, sent + 1, 'one save');
    await letGo({ said: W.WINDOWS_FAILED, saved: false });
  } finally { chrome.permissions.request = real; }
});

test('a save that fails after the dialog was closed, still on Tools, opens it again with why and focus on Save and close', async () => {
  await dialog();
  H.hold = [];
  await press();
  await click('close-dialog');
  assert.equal(field(), null);
  await letGo({ said: W.WINDOWS_FAILED, saved: false });
  assert.ok(field(), 'the dialog is open again');
  assert.equal(key('window-said')?.textContent, W.WINDOWS_FAILED);
  assert.equal(focused(), 'window-save');
  assert.equal(key('window-save').attrs['aria-describedby'], 'win-said', 'the reason is read with the button');
});

test('on another tool when a save fails: the person stays there, hears why, and sees it when the dialog next opens', async () => {
  await dialog();
  H.hold = [];
  await press();
  await click('close-dialog');
  await click('windows');
  await letGo({ said: W.WINDOWS_FAILED, saved: false });
  assert.equal(field(), null, 'still on Saved windows, nothing opened over it');
  await flush();
  assert.equal(say.textContent, W.WINDOWS_FAILED, 'said aloud');
  await click('tools');
  await click('save-window');
  assert.equal(key('window-said')?.textContent, W.WINDOWS_FAILED, 'shown on opening the dialog');
  await click('close-dialog');
  await click('save-window');
  assert.equal(key('window-said'), null, 'once');
});

test('a change in Chrome while saving does not redraw the dialog; the save\'s own steps do', async () => {
  await dialog();
  H.hold = [];
  await press();
  const views = () => H.sent.filter((m) => m.type === 'view').length;
  const before = views();
  H.storageChanged();
  await new Promise((r) => setTimeout(r, 300));
  assert.equal(views(), before, 'no refresh while the dialog shows the save');
  await click('close-dialog');
  H.storageChanged();
  await new Promise((r) => setTimeout(r, 300));
  assert.ok(views() > before, 'with the dialog closed, the list keeps up');
  const after = views();
  await click('save-window');
  await letGo({ said: W.WINDOWS_FAILED, saved: false });
  H.storageChanged();
  await new Promise((r) => setTimeout(r, 300));
  assert.ok(views() > after, 'and refreshes again after');
});

test('with nothing to count, saving says no number', async () => {
  assert.equal(W.windowsSaving(0), 'Saving…');
  assert.equal(W.windowsSaving(1), 'Saving 1 tab…');
});

test('the worker says the window stays open after all: Save and close comes back with why; a message about another window is not for this popup', async () => {
  await dialog();
  H.hold = [];
  await press();
  await letGo({ ...SAVED, windowId: 7 });
  assert.equal(status(), W.windowsSaved(2));
  H.onMessage({ type: 'windowStayed', windowId: 8, said: W.WINDOWS_STAYED });
  await flush();
  assert.equal(status(), W.windowsSaved(2), 'another window\'s message changes nothing here');
  H.onMessage({ type: 'windowStayed', windowId: 7, said: W.WINDOWS_STAYED_GONE });
  await flush();
  assert.equal(status(), null);
  assert.equal(key('window-said')?.textContent, W.WINDOWS_STAYED_GONE);
  assert.equal(focused(), 'window-save');
  assert.equal(say.textContent, W.WINDOWS_STAYED_GONE, 'said aloud');
  // the timer for a popup that outlives its window finds nothing to clear
  for (const t of timers.filter((x) => x.live && x.ms === 3 * SAVED_CLOSE_MS)) { t.live = false; t.fn(); }
  await flush();
  assert.equal(key('window-said')?.textContent, W.WINDOWS_STAYED_GONE, 'still showing why');
});

test('a save that stayed open, then a second save: the first one\'s timer is gone, so it never ends the second', async () => {
  await dialog();
  H.hold = [];
  await press();
  await letGo({ ...SAVED, windowId: 9 });
  const first = timers.filter((t) => t.live && t.ms === 3 * SAVED_CLOSE_MS);
  assert.equal(first.length, 1);
  H.onMessage({ type: 'windowStayed', windowId: 9, said: W.WINDOWS_STAYED });
  await flush();
  assert.equal(first[0].live, false, 'cleared when the window stayed open');
  H.hold = [];
  await press();
  await letGo({ ...SAVED, windowId: 9 });
  assert.equal(timers.filter((t) => t.live && t.ms === 3 * SAVED_CLOSE_MS).length, 1, 'one timer, the second save\'s');
  assert.equal(status(), W.windowsSaved(2));
  H.onMessage({ type: 'windowStayed', windowId: 9, said: W.WINDOWS_STAYED_GONE });
  await flush();
  assert.equal(key('window-said')?.textContent, W.WINDOWS_STAYED_GONE, 'the second stay is heard too');
});

test('the worker\'s word that the window stays open, arriving before the Save reply, is kept and shown with the reply', async () => {
  await dialog();
  H.hold = [];
  await press();
  H.onMessage({ type: 'windowStayed', windowId: 11, said: W.WINDOWS_STAYED });
  H.onMessage({ type: 'windowStayed', windowId: 12, said: W.WINDOWS_STAYED_GONE });
  await flush();
  assert.equal(status(), W.windowsSaving(3), 'still saving until the reply says which window');
  await letGo({ ...SAVED, windowId: 11 });
  assert.equal(status(), null);
  assert.equal(key('window-said')?.textContent, W.WINDOWS_STAYED, 'this window\'s reason, not the other\'s');
  assert.ok(key('window-save'));
  assert.equal(say.textContent, W.WINDOWS_STAYED, 'said aloud');
  assert.equal(timers.filter((t) => t.live && t.ms === 3 * SAVED_CLOSE_MS).length, 0, 'nothing set to clear it');
});

test('a reason kept from one save is gone at the next', async () => {
  await dialog();
  H.hold = [];
  await press();
  H.onMessage({ type: 'windowStayed', windowId: 13, said: W.WINDOWS_STAYED });
  await letGo({ said: W.WINDOWS_FAILED, saved: false });
  H.hold = [];
  await press();
  await letGo({ ...SAVED, windowId: 13 });
  assert.equal(status(), W.windowsSaved(2), 'the old message does not end this save');
});
