// Save and close, as the worker carries it out (src/worker.js, saveWindow): the folder is written and the answer comes
// back while the window is still open, so the dialog can show it saved; the window closes SAVED_CLOSE_MS later. One
// save of a window at a time: a second press, while the first writes or waits to close, is refused and writes nothing.
// The popup's side is in popup-save-window.test.js.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { install, loadWorker } from './fake-chrome.mjs';
import * as Words from '../src/logic/words.js';
import { SAVED_CLOSE_MS, SAVED_LATE_MS, samePage } from '../src/logic/windows.js';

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
  update: async (id, p) => { Object.assign(marks.get(id), p); return node(id); },
};
// Chrome's populate: the window's tabs with it
const lastFocused = globalThis.chrome.windows.getLastFocused;
globalThis.chrome.windows.getLastFocused = async (q) => { const w = await lastFocused(q); return w && q?.populate ? { ...w, tabs: await chrome.tabs.query({ windowId: w.id }) } : w; };

// what the worker tells the popup
const told = [];
globalThis.chrome.runtime.sendMessage = async (m) => { told.push(m); };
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
  assert.equal(r.folder, undefined, 'the folder\'s details stay in the worker');
  assert.equal(r.windowId, win, 'the window it will close, so only its popup hears if it stays open');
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

const urlsIn = async () => { const id = (await CH.store.load()).windowsFolderId; const f = marks.get(marks.get(id).children[0]); return { title: f.title, urls: f.children.map((c) => marks.get(c).url) }; };

test('a tab opened in the moment before the window closes goes into the folder, and its count follows; then it closes', async () => {
  const win = windowOf(2);
  const r = await CH.act({ action: 'saveWindow', words: 'Late tab' });
  assert.match(r.name, /^Late tab · 2 tabs · /);
  W.tab({ windowId: win, url: 'https://late.example.com/form' });
  W.tab({ windowId: win, url: 'chrome://newtab/' });
  await W.advance(SAVED_CLOSE_MS); await flush();
  const f = await urlsIn();
  assert.equal(f.urls.length, 3, 'the late page added, a new tab page not');
  assert.equal(f.urls[2], 'https://late.example.com/form');
  assert.match(f.title, /^Late tab · 3 tabs · /);
  assert.ok(!(await open(win)), 'closed, with nothing lost');
});

test('a tab the folder already holds twice is not added again; a page moved to in a tab is', async () => {
  const win = nextWin++;
  W.win(win, 'normal', true);
  const a = W.tab({ windowId: win, active: true, url: 'https://same.example/' });
  W.tab({ windowId: win, url: 'https://same.example/' });
  await CH.act({ action: 'saveWindow', words: 'Twice' });
  a.url = 'https://moved.example/';
  await W.advance(SAVED_CLOSE_MS); await flush();
  assert.deepEqual((await urlsIn()).urls, ['https://same.example/', 'https://same.example/', 'https://moved.example/']);
  assert.ok(!(await open(win)));
});

test('a late tab that cannot be added keeps the window open, so nothing is lost', async () => {
  const win = windowOf(1);
  await CH.act({ action: 'saveWindow', words: 'Cannot add' });
  W.tab({ windowId: win, url: 'https://late.example.com/2' });
  B.drop = true;
  await W.advance(SAVED_CLOSE_MS); await flush();
  B.drop = false;
  assert.ok(await open(win), 'left open');
  assert.deepEqual(told.at(-1), { type: 'windowStayed', windowId: win, said: Words.WINDOWS_STAYED }, 'and the popup told why');
  await chrome.windows.remove(win);
});

test('two late tabs, the second not added: the folder\'s count says the one that was, and the window stays open', async () => {
  const win = windowOf(1);
  await CH.act({ action: 'saveWindow', words: 'Partial' });
  W.tab({ windowId: win, url: 'https://late.example.com/a' });
  W.tab({ windowId: win, url: 'https://late.example.com/b' });
  const create = chrome.bookmarks.create;
  let n = 0;
  chrome.bookmarks.create = async (p) => { if (p.url && ++n === 2) throw new Error('refused'); return create(p); };
  try { await W.advance(SAVED_CLOSE_MS); await flush(); } finally { chrome.bookmarks.create = create; }
  const f = await urlsIn();
  assert.equal(f.urls.length, 2);
  assert.match(f.title, /^Partial · 2 tabs · /);
  assert.ok(await open(win));
  assert.equal(told.at(-1).said, Words.WINDOWS_STAYED);
  await chrome.windows.remove(win);
});

test('the folder\'s count that cannot be changed does not keep the window open: its pages are all saved', async () => {
  const win = windowOf(1);
  await CH.act({ action: 'saveWindow', words: 'No rename' });
  W.tab({ windowId: win, url: 'https://late.example.com/c' });
  const update = chrome.bookmarks.update;
  chrome.bookmarks.update = async () => { throw new Error('no'); };
  try { await W.advance(SAVED_CLOSE_MS); await flush(); } finally { chrome.bookmarks.update = update; }
  assert.equal((await urlsIn()).urls.length, 2);
  assert.ok(!(await open(win)));
});

test('a folder removed by hand in the moment before closing keeps the window open, and the popup is told', async () => {
  const win = windowOf(2);
  await CH.act({ action: 'saveWindow', words: 'Removed' });
  const parent = marks.get((await CH.store.load()).windowsFolderId);
  marks.delete(parent.children.shift());
  await W.advance(SAVED_CLOSE_MS); await flush();
  assert.ok(await open(win), 'nothing would hold its tabs');
  assert.deepEqual(told.at(-1), { type: 'windowStayed', windowId: win, said: Words.WINDOWS_STAYED_GONE });
  await chrome.windows.remove(win);
});

test('the window\'s tabs that cannot be read keep it open', async () => {
  const win = windowOf(1);
  await CH.act({ action: 'saveWindow', words: 'Unread' });
  const real = chrome.tabs.query;
  chrome.tabs.query = async (q) => { if (q.windowId === win) throw new Error('no'); return real(q); };
  try { await W.advance(SAVED_CLOSE_MS); await flush(); } finally { chrome.tabs.query = real; }
  assert.ok(await open(win), 'left open');
  assert.equal(told.at(-1).said, Words.WINDOWS_STAYED_UNREAD);
  await chrome.windows.remove(win);
});

test('a list of windows Chrome fails to give is not taken for a window closed: it still closes, with a new window first', async () => {
  for (const w of await chrome.windows.getAll({})) await chrome.windows.remove(w.id);
  const win = windowOf(1);
  await CH.act({ action: 'saveWindow', words: 'No list' });
  const real = chrome.windows.getAll;
  chrome.windows.getAll = async () => { throw new Error('no'); };
  try { await W.advance(SAVED_CLOSE_MS); await flush(); } finally { chrome.windows.getAll = real; }
  const left = await chrome.windows.getAll({});
  assert.ok(!left.some((w) => w.id === win), 'closed');
  assert.equal(left.length, 1, 'a new window opened first, since none could be counted');
});

test('a second tab opened at a page the folder already holds is added too: each saved page matches one tab', async () => {
  const win = nextWin++;
  W.win(win, 'normal', true);
  W.tab({ windowId: win, active: true, url: 'https://once.example/' });
  await CH.act({ action: 'saveWindow', words: 'Once' });
  W.tab({ windowId: win, url: 'https://once.example/' });
  await W.advance(SAVED_CLOSE_MS); await flush();
  assert.deepEqual((await urlsIn()).urls, ['https://once.example/', 'https://once.example/']);
  assert.ok(!(await open(win)));
});

const folder = async () => { const f = await urlsIn(); return [f.title.split(' · ')[1], f.urls]; };
function windowAt(...urls) {
  const id = nextWin++;
  W.win(id, 'normal', true);
  return [id, ...urls.map((url, i) => W.tab({ windowId: id, active: i === 0, url }))];
}

test('a page redirected to https in that moment is saved once', async () => {
  const [win, a, b] = windowAt('http://y.example/', 'http://z.example/docs?q=1');
  await CH.act({ action: 'saveWindow', words: 'Redirected' });
  a.url = 'https://www.y.example/';
  b.url = 'https://z.example/docs/?q=1';
  await W.advance(SAVED_CLOSE_MS); await flush();
  assert.deepEqual(await folder(), ['2 tabs', ['http://y.example/', 'http://z.example/docs?q=1']]);
  assert.ok(!(await open(win)));
});

test('any other change of address keeps both: the saved page is never given up', async () => {
  const [win, a, b] = windowAt('https://video.example/watch?v=AAA', 'http://x.example/article');
  await CH.act({ action: 'saveWindow', words: 'Moved on' });
  a.url = 'https://video.example/watch?v=BBB';
  b.url = 'https://x.example/login?next=article';
  await W.advance(SAVED_CLOSE_MS); await flush();
  assert.equal((await folder())[0], '4 tabs');
  assert.ok(!(await open(win)));
});

test('an exact address is matched before a redirected one: a tab opened at the https page ahead of the http tab is the one added', async () => {
  const [win] = windowAt('http://e.example/');
  await CH.act({ action: 'saveWindow', words: 'Both kinds' });
  W.tab({ windowId: win, url: 'https://e.example/', index: -1 });
  await W.advance(SAVED_CLOSE_MS); await flush();
  assert.deepEqual(await folder(), ['2 tabs', ['http://e.example/', 'https://e.example/']]);
});

test('samePage: only what a redirect changes', () => {
  const same = [['http://a.example/', 'https://a.example/'], ['https://a.example/x', 'https://www.a.example/x/'], ['file:///a', 'file:///a']];
  const other = [['https://a.example/', 'http://a.example/'], ['http://a.example:3000/', 'http://a.example:8080/'], ['https://a.example/x', 'https://a.example/y'],
    ['https://a.example/?v=1', 'https://a.example/?v=2'], ['https://a.example/#in', 'https://a.example/#out'], ['https://a.example/', 'https://b.example/'],
    ['file:///a', 'file:///a/'], ['https://me@a.example/', 'https://a.example/'], ['https://me:one@a.example/', 'https://me:two@a.example/'], ['chrome://settings', 'chrome://settings/'], [undefined, 'https://a.example/']];
  for (const [a, b] of same) assert.ok(samePage(a, b), `${a} ${b}`);
  for (const [a, b] of other) assert.ok(!samePage(a, b), `${a} ${b}`);
});

// Chrome stops the worker: its timers go with it, and the next start is a new copy of worker.js.
let starts = 0;
async function restart({ after = 0, settle = true } = {}) {
  W.timers.length = 0;
  await W.advance(after);
  await import(`../src/worker.js?start=${++starts}`);
  if (settle) await W.settle(200);
  return globalThis.coolHead;
}
const pending = async () => (await CH.store.load()).closingWindows.length;
const run = async () => { await W.advance(0); await flush(); };

test('the worker stopped before the close: its next start closes the window, once, and holds it until then', async () => {
  const win = windowOf(2);
  const before = await folders();
  await globalThis.coolHead.act({ action: 'saveWindow', words: 'Stopped' });
  const next = await restart();
  assert.ok(await open(win));
  const second = await next.act({ action: 'saveWindow', words: 'Again' });
  assert.equal(second.said, Words.WINDOWS_SAVING_ALREADY, 'held again, so no second folder');
  await W.advance(SAVED_CLOSE_MS); await flush();
  assert.ok(!(await open(win)), 'closed');
  assert.equal(await folders(), before + 1);
  assert.equal(await pending(), 0, 'nothing left waiting');
});

test('a start before the close is due closes as usual: a tab opened meanwhile is saved too', async () => {
  const win = windowOf(1);
  await globalThis.coolHead.act({ action: 'saveWindow', words: 'Early start' });
  await restart();
  W.tab({ windowId: win, url: 'https://soon.example/' });
  await W.advance(SAVED_CLOSE_MS); await flush();
  assert.ok(!(await open(win)));
  assert.equal((await urlsIn()).urls.length, 2);
});

test('a late start closes a window nobody has touched', async () => {
  const win = windowOf(2);
  await globalThis.coolHead.act({ action: 'saveWindow', words: 'Untouched' });
  await restart({ after: 30000 });
  await run();
  assert.ok(!(await open(win)));
});

test('a late start leaves open a window used since, and adds nothing to its folder', async () => {
  const uses = {
    'a new tab': (win) => W.tab({ windowId: win, url: 'https://new.example/' }),
    'another page': (win, [a]) => { a.url = 'https://elsewhere.example/'; },
    'a page on its way': (win, [a]) => { a.pendingUrl = 'https://going.example/'; },
    'a tab switched to': (win, [, b]) => { b.lastAccessed = W.clock() + 5000; },
    'a tab closed': (win, [, b]) => chrome.tabs.remove(b.id),
    'sound': (win, [a]) => { a.audible = true; },
    'typing': async (win, [a]) => { await CH.store.save({ typing: { [a.id]: { 0: true } } }); },
  };
  for (const [what, use] of Object.entries(uses)) {
    const win = windowOf(2);
    await globalThis.coolHead.act({ action: 'saveWindow', words: 'Used' });
    await use(win, W.tabs().filter((t) => t.windowId === win));
    const held = (await urlsIn()).urls.length;
    await restart({ after: 30000 });
    await run();
    assert.ok(await open(win), `left open: ${what}`);
    assert.equal((await urlsIn()).urls.length, held, `nothing added: ${what}`);
    assert.equal(await pending(), 0);
    await chrome.windows.remove(win);
  }
});

test('a late start without access to sites leaves the window open: typing there could not be seen', async () => {
  const win = windowOf(2);
  await globalThis.coolHead.act({ action: 'saveWindow', words: 'No access' });
  const contains = chrome.permissions.contains;
  chrome.permissions.contains = async (p) => !p.origins;
  try { await restart({ after: 30000 }); await run(); } finally { chrome.permissions.contains = contains; }
  assert.ok(await open(win));
  await chrome.windows.remove(win);
});

test('a start long after leaves the window open and forgets the close', async () => {
  const win = windowOf(1);
  await globalThis.coolHead.act({ action: 'saveWindow', words: 'Long after' });
  await restart({ after: SAVED_CLOSE_MS + SAVED_LATE_MS + 1 });
  await W.advance(SAVED_CLOSE_MS); await flush();
  assert.ok(await open(win));
  assert.equal(await pending(), 0);
  await chrome.windows.remove(win);
});

test('a window that stayed open is forgotten first, so no later start closes it', async () => {
  const win = windowOf(1);
  await globalThis.coolHead.act({ action: 'saveWindow', words: 'Unread once' });
  const real = chrome.tabs.query;
  let asked = false;
  chrome.tabs.query = (q) => { if (q.windowId !== win) return real(q); asked = true; return new Promise(() => {}); };   // stopped here
  await W.advance(SAVED_CLOSE_MS); await flush();
  chrome.tabs.query = real;
  assert.ok(asked);
  await restart();
  await run();
  assert.ok(await open(win));
  assert.equal(await pending(), 0);
  await chrome.windows.remove(win);
});

test('two closes left at once are carried out one after the other, so one window is left', async () => {
  for (const w of await chrome.windows.getAll({})) await chrome.windows.remove(w.id);
  const a = windowOf(1);
  await globalThis.coolHead.act({ action: 'saveWindow', words: 'One' });
  const b = windowOf(1);
  await globalThis.coolHead.act({ action: 'saveWindow', words: 'Two' });
  await restart({ after: 30000 });
  for (const t of W.timers.splice(0)) t.fn();   // both at once, as Chrome would
  await flush(); await flush();
  const left = (await chrome.windows.getAll({})).map((w) => w.id);
  assert.equal(left.length, 1);
  assert.ok(![a, b].includes(left[0]), 'a new window, the saved ones closed');
});

test('a press the moment the new worker starts is refused too, and an alarm sees that a stopped worker starts again', async () => {
  const win = windowOf(2);
  const before = await folders();
  const alarms = [];
  const create = chrome.alarms.create;
  chrome.alarms.create = (name, when) => alarms.push([name, when]);
  try { await globalThis.coolHead.act({ action: 'saveWindow', words: 'At once' }); } finally { chrome.alarms.create = create; }
  assert.deepEqual(alarms.filter(([n]) => n === 'close-saved'), [['close-saved', { delayInMinutes: 0.5 }]]);
  // storage slow to answer what the new worker asks as it starts, so the press can't win by being quick
  const get = chrome.storage.session.get;
  let starting = true;
  chrome.storage.session.get = async (keys) => { if (starting) await W.settle(100); return get(keys); };
  const next = await restart({ settle: false });
  starting = false;
  const second = await next.act({ action: 'saveWindow', words: 'Pressed at once' });
  chrome.storage.session.get = get;
  assert.equal(second.said, Words.WINDOWS_SAVING_ALREADY);
  assert.equal(await folders(), before + 1);
  await W.advance(SAVED_CLOSE_MS); await flush();
  assert.ok(!(await open(win)));
});
