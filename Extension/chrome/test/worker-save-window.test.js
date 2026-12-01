// Save and close, as the worker carries it out (src/worker.js, saveWindow): the folder is written and the answer comes
// back while the window is still open, so the dialog can show it saved; the window closes SAVED_CLOSE_MS later. One
// save of a window at a time: a second press, while the first writes or waits to close, is refused and writes nothing.
// The popup's side is in popup-save-window.test.js.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { install, loadWorker } from './fake-chrome.mjs';
import * as Words from '../src/logic/words.js';
import { SAVED_CLOSE_MS } from '../src/logic/windows.js';

const W = install();
W.local.level = 'light'; W.local.levelChosen = true;

// Bookmarks, enough for saving: the tree with Other bookmarks, folders, and pages. `hold` keeps each page's create
// waiting until let go, so a test can press again while the first save is writing; `drop` loses pages, as a save
// that fails partway does.
const marks = new Map([['0', { id: '0', title: '', children: ['1', '2'] }], ['1', { id: '1', title: 'Bookmarks bar', children: [] }], ['2', { id: '2', title: 'Other bookmarks', folderType: 'other', children: [] }]]);
let nextMark = 10;
const B = { hold: null, drop: false };
const node = (id, deep) => { const n = marks.get(id); const out = { id: n.id, title: n.title, parentId: n.parentId, folderType: n.folderType }; if (n.url) out.url = n.url; else if (deep) out.children = n.children.map((c) => node(c, true)); return out; };
globalThis.chrome.permissions.contains = async () => true;
globalThis.chrome.bookmarks = {
  getTree: async () => [node('0', true)],
  get: async (id) => { if (!marks.has(id)) throw new Error('no bookmark'); return [node(id)]; },
  getSubTree: async (id) => { if (!marks.has(id)) throw new Error('no bookmark'); return [node(id, true)]; },
  getChildren: async (id) => marks.get(id).children.map((c) => node(c)),
  create: async (p) => {
    if (p.url && B.hold) await new Promise((r) => B.hold.push(r));
    if (p.url && B.drop) throw new Error('refused');
    const id = String(nextMark++);
    marks.set(id, { id, parentId: p.parentId, title: p.title, url: p.url, children: [] });
    const kids = marks.get(p.parentId).children;
    kids.splice(p.index ?? kids.length, 0, id);
    return node(id);
  },
};
// Chrome's populate: the window's tabs with it
const lastFocused = globalThis.chrome.windows.getLastFocused;
globalThis.chrome.windows.getLastFocused = async (q) => { const w = await lastFocused(q); return w && q?.populate ? { ...w, tabs: await chrome.tabs.query({ windowId: w.id }) } : w; };

const CH = await loadWorker(W);
const folders = async () => { const id = (await CH.store.load()).windowsFolderId; return id ? marks.get(id).children.length : 0; };
const open = async (id) => (await chrome.windows.getAll({})).some((w) => w.id === id);
const flush = async () => { for (let i = 0; i < 20; i++) await new Promise((r) => setImmediate(r)); };
let nextWin = 1;
function windowOf(n, { focused = true } = {}) {
  const id = nextWin++;
  W.win(id, 'normal', focused);
  for (let i = 0; i < n; i++) W.tab({ windowId: id, active: i === 0 });
  return id;
}

test('Save answers saved, with the folder\'s name, while the window is still open; it closes SAVED_CLOSE_MS later', async () => {
  const other = windowOf(1, { focused: false });
  const win = windowOf(3);
  const r = await CH.act({ action: 'saveWindow', words: 'Trip planning' });
  assert.equal(r.saved, true);
  assert.equal(r.said, Words.windowsSaved(3));
  assert.match(r.name, /^Trip planning · 3 tabs · \d+ [A-Z][a-z]+ \d{4}$/);
  assert.equal(await folders(), 1);
  assert.ok(await open(win), 'still open when the answer comes');
  await W.advance(SAVED_CLOSE_MS - 1);
  assert.ok(await open(win), 'still open just before');
  await W.advance(1); await flush();
  assert.ok(!(await open(win)), 'closed after SAVED_CLOSE_MS');
  assert.ok(await open(other), 'another window is left alone');
});

test('a second press while the first save is writing is refused and writes nothing; after the window closes, nothing is held', async () => {
  const win = windowOf(2);
  const before = await folders();
  B.hold = [];
  const first = CH.act({ action: 'saveWindow', words: 'First' });
  await flush();
  assert.equal(B.hold.length, 1, 'the first save is writing');
  const second = await CH.act({ action: 'saveWindow', words: 'Second' });
  assert.deepEqual([second.saved, second.said], [false, Words.WINDOWS_SAVING_ALREADY]);
  while (B.hold.length) { B.hold.shift()(); await flush(); }
  B.hold = null;
  const r = await first;
  assert.equal(r.saved, true);
  assert.equal(await folders(), before + 1, 'one folder, not two');
  // and while it waits to close
  const third = await CH.act({ action: 'saveWindow', words: 'Third' });
  assert.equal(third.said, Words.WINDOWS_SAVING_ALREADY, 'refused while waiting to close too');
  assert.equal(await folders(), before + 1);
  await W.advance(SAVED_CLOSE_MS); await flush();
  assert.ok(!(await open(win)));
  // Chrome never gives a closed window's ID to a new one, but if it did, it would not still be held
  W.win(win, 'normal', true); W.tab({ windowId: win, active: true });
  const fourth = await CH.act({ action: 'saveWindow', words: 'Fourth' });
  assert.equal(fourth.saved, true, 'let go once the window closed');
  await W.advance(SAVED_CLOSE_MS); await flush();
});

test('a save that fails lets go of the window at once, so the next press saves', async () => {
  const win = windowOf(2);
  const before = await folders();
  B.drop = true;
  const r = await CH.act({ action: 'saveWindow', words: 'Fails' });
  B.drop = false;
  assert.deepEqual([r.saved, r.said], [false, Words.WINDOWS_FAILED]);
  await W.advance(SAVED_CLOSE_MS); await flush();
  assert.ok(await open(win), 'a failed save leaves the window open');
  const again = await CH.act({ action: 'saveWindow', words: 'Works' });
  assert.equal(again.saved, true, 'not refused as already saving');
  assert.equal(await folders(), before + 2, 'the failed folder stays, as it always has, and the new one is added');
  await W.advance(SAVED_CLOSE_MS); await flush();
  assert.ok(!(await open(win)));
});

test('the last window: a new window opens before it closes, so Chrome stays open', async () => {
  for (const w of await chrome.windows.getAll({})) await chrome.windows.remove(w.id);
  const win = windowOf(2);
  const r = await CH.act({ action: 'saveWindow', words: 'Last' });
  assert.equal(r.saved, true);
  assert.deepEqual((await chrome.windows.getAll({})).map((w) => w.id), [win], 'no new window until it closes');
  await W.advance(SAVED_CLOSE_MS); await flush();
  const left = await chrome.windows.getAll({});
  assert.equal(left.length, 1);
  assert.notEqual(left[0].id, win, 'a new window in its place');
});

test('a window the person closed meanwhile: nothing more is closed, and no new window opens', async () => {
  for (const w of await chrome.windows.getAll({})) await chrome.windows.remove(w.id);
  const win = windowOf(2);
  const r = await CH.act({ action: 'saveWindow', words: 'Closed meanwhile' });
  assert.equal(r.saved, true);
  await chrome.windows.remove(win);
  await W.advance(SAVED_CLOSE_MS); await flush();
  assert.deepEqual(await chrome.windows.getAll({}), [], 'no window opened for it');
});
