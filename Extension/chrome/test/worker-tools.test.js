// The popup's tools (render.js, toolsList), as the worker carries them out: Sleep tab, Sleep others, Merge, and Undo
// after each. Each answers with what it did and, where it can be undone, a token for its undo record, which the worker
// keeps (store `undo`) so its tab IDs follow Chrome's replacements.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { install, loadWorker } from './fake-chrome.mjs';
import * as Words from '../src/logic/words.js';
import { WOKEN_MS } from '../src/logic/plan.js';

async function start(setup, { inPlace = true, level = 'focus', leaveDelayMs = 30000 } = {}) {
  const W = install({ inPlace });
  W.local.level = level; W.local.levelChosen = true; W.local.leaveDelayMs = leaveDelayMs;
  setup(W);
  const CH = await loadWorker(W);
  return { W, CH };
}
const awake = (W, id) => !W.byId(id).discarded;
const inWindow = (W, w) => W.tabs().filter((t) => t.windowId === w).sort((a, b) => a.index - b.index);
const undo = (CH, r) => CH.act({ action: 'undo', token: r.undo });

test('Sleep others sleeps every other tab in this window that can sleep, and Undo wakes them as just used', async () => {
  let ids;
  const { W, CH } = await start((W) => {
    W.win(1, 'normal', true); W.win(2, 'normal');
    ids = {
      front: W.tab({ windowId: 1, active: true }).id,
      a: W.tab({ windowId: 1 }).id,
      b: W.tab({ windowId: 1 }).id,
      pinned: W.tab({ windowId: 1, pinned: true }).id,
      other: W.tab({ windowId: 2, active: true }).id,
      otherBehind: W.tab({ windowId: 2 }).id,
    };
  });
  const r = await CH.act({ action: 'sleepOthers' });
  assert.equal(r.said, '2 tabs in this window are asleep.');
  assert.equal(typeof r.undo, 'string', 'a token for its undo');
  assert.deepEqual((await CH.store.load()).undo.tabIds, [ids.a, ids.b]);
  assert.ok(awake(W, ids.front) && awake(W, ids.pinned), 'the tab in front and a pinned tab stay awake');
  assert.ok(awake(W, ids.otherBehind), 'another window is left alone');
  assert.ok(!awake(W, ids.a) && !awake(W, ids.b));
  const before = W.clock();
  const u = await undo(CH, r);
  assert.equal(u.said, '2 tabs are awake again. Effort leaves them awake for 10 minutes.');
  assert.deepEqual(W.calls.reload.map((x) => x.id).sort(), [ids.a, ids.b].sort());
  const s = await CH.store.load();
  assert.ok(!s.asleep.includes(ids.a) && !s.asleep.includes(ids.b), 'off the list of tabs asleep');
  assert.ok(s.use[ids.a].last >= before && s.use[ids.b].last >= before, 'counted as just used');
  assert.equal(s.undo, null, 'used once');
  assert.equal((await undo(CH, r)).said, Words.UNDO_EXPIRED, 'a second Undo finds nothing');
});

test('woken tabs stay awake for 10 minutes, then the level applies again', async () => {
  let a;
  const { W, CH } = await start((W) => { W.win(1, 'normal', true); W.tab({ windowId: 1, active: true }); a = W.tab({ windowId: 1 }).id; }, { level: 'focus', leaveDelayMs: 0 });
  const r = await CH.act({ action: 'sleepOthers' });
  await undo(CH, r);
  assert.equal(WOKEN_MS, 10 * 60 * 1000, 'the words say 10 minutes');
  await CH.sweep();
  assert.ok(awake(W, a), 'the next check leaves it awake');
  await W.advance(WOKEN_MS + 1000);
  await CH.sweep();
  assert.ok(!awake(W, a), 'after 10 minutes the level puts it to sleep again');
});

test('Sleep others that finds nothing to sleep says why, counted, and offers no Undo; so does a second press', async () => {
  const { CH } = await start((W) => {
    W.win(1, 'normal', true);
    W.tab({ windowId: 1, active: true });
    W.tab({ windowId: 1, discarded: true });
    W.tab({ windowId: 1, discarded: true });
    W.tab({ windowId: 1, audible: true });
    W.tab({ windowId: 1, url: 'chrome://settings/' });
  });
  const r = await CH.act({ action: 'sleepOthers' });
  assert.equal(r.said, 'No other tab could sleep: 2 are already asleep, 1 is kept awake, and 1 is a page Chrome does not put to sleep.');
  assert.equal(r.undo, undefined);
  assert.equal(Words.noneToSleep({ asleep: 1 }), 'No other tab could sleep: 1 is already asleep.');
  assert.equal(Words.noneToSleep({ asleep: 0, kept: 0, chrome: 0 }), 'No other tabs are open in this window.');
});

test('two presses of Sleep others at once: one puts the tabs to sleep with Undo, the other says why it found none', async () => {
  const { CH } = await start((W) => { W.win(1, 'normal', true); W.tab({ windowId: 1, active: true }); W.tab({ windowId: 1 }); W.tab({ windowId: 1 }); });
  const [a, b] = await Promise.all([CH.act({ action: 'sleepOthers' }), CH.act({ action: 'sleepOthers' })]);
  const said = [a.said, b.said].sort();
  assert.deepEqual(said, ['2 tabs in this window are asleep.', 'No other tab could sleep: 2 are already asleep.'].sort());
  assert.ok(!said.includes(Words.DONE.failed), 'never that Chrome refused');
});

test('Sleep others when Chrome refuses every discard says Chrome refused, not that no tabs are open', async () => {
  let ids;
  const { W, CH } = await start((W) => { W.win(1, 'normal', true); W.tab({ windowId: 1, active: true }); ids = [W.tab({ windowId: 1 }).id, W.tab({ windowId: 1 }).id]; });
  for (const id of ids) W.refuse.discard.add(id);
  assert.equal((await CH.act({ action: 'sleepOthers' })).said, Words.DONE.failed);
});

test('offline Undo stays offered for another minute: pressed again online past the first minute, it works', async () => {
  const { W, CH } = await start((W) => { W.win(1, 'normal', true); W.tab({ windowId: 1, active: true }); W.tab({ windowId: 1 }); });
  const r = await CH.act({ action: 'sleepOthers' });
  await W.advance(50000);
  globalThis.navigator.onLine = false;
  try { assert.equal((await undo(CH, r)).said, Words.DONE.offlineNoReload); } finally { globalThis.navigator.onLine = true; }
  await W.advance(20000);
  assert.equal((await undo(CH, r)).said, '1 tab is awake again. Effort leaves it awake for 10 minutes.', '70 seconds after the tool, 20 after it was offered again');
});

test('offline with the hold on: neither sleep runs, and Undo keeps its offer rather than reloading', async () => {
  const { W, CH } = await start((W) => { W.win(1, 'normal', true); W.tab({ windowId: 1, active: true }); W.tab({ windowId: 1 }); });
  const r = await CH.act({ action: 'sleepOthers' });
  globalThis.navigator.onLine = false;
  try {
    assert.equal((await CH.act({ action: 'sleepTab' })).said, Words.DONE.offlineHeld);
    assert.equal((await CH.act({ action: 'sleepOthers' })).said, Words.DONE.offlineHeld);
    const u = await undo(CH, r);
    assert.equal(u.said, Words.DONE.offlineNoReload);
    assert.equal(u.undo, r.undo, 'Undo still offered');
    assert.equal(W.calls.reload.length, 0, 'nothing reloaded');
  } finally {
    globalThis.navigator.onLine = true;
  }
  assert.equal((await undo(CH, r)).said, '1 tab is awake again. Effort leaves it awake for 10 minutes.', 'online again, the same Undo works');
});

test('Sleep tab brings the next tab forward, sleeps the one you were on, and Undo brings it back', async () => {
  let ids;
  const { W, CH } = await start((W) => {
    W.win(1, 'normal', true);
    ids = { front: W.tab({ windowId: 1, active: true, title: 'Inbox' }).id, next: W.tab({ windowId: 1 }).id };
  });
  const r = await CH.act({ action: 'sleepTab' });
  assert.equal(r.said, Words.sleptTab('Inbox'));
  assert.ok(W.byId(ids.next).active, 'the next tab is in front');
  assert.ok(!awake(W, ids.front), 'the tab you were on is asleep');
  assert.deepEqual((await CH.store.load()).undo.front, ids.front);
  await undo(CH, r);
  assert.ok(W.byId(ids.front).active, 'Undo brings it back to the front, which reloads it');
});

test('Sleep tab that Chrome will not sleep puts the tab back in front; one whose next tab is gone says so', async () => {
  let ids;
  const { W, CH } = await start((W) => { W.win(1, 'normal', true); ids = { front: W.tab({ windowId: 1, active: true }).id, next: W.tab({ windowId: 1 }).id }; });
  W.refuse.discard.add(ids.front);
  const r = await CH.act({ action: 'sleepTab' });
  assert.equal(r.said, Words.DONE.failed);
  assert.equal(r.undo, undefined);
  assert.ok(W.byId(ids.front).active && awake(W, ids.front), 'back in front, awake');
  W.refuse.discard.clear(); W.refuse.update.add(ids.next);
  const g = await CH.act({ action: 'sleepTab' });
  assert.equal(g.said, Words.DONE.failed, 'an answer, not an error');
  assert.ok(awake(W, ids.front));
});

test('Sleep tab on the only tab in its window says so, and changes nothing', async () => {
  let id;
  const { W, CH } = await start((W) => { W.win(1, 'normal', true); id = W.tab({ windowId: 1, active: true }).id; });
  const r = await CH.act({ action: 'sleepTab' });
  assert.equal(r.said, Words.SLEEP_TAB_ALONE);
  assert.equal(r.undo, undefined);
  assert.ok(awake(W, id) && W.byId(id).active);
});

function mergeSetup(W) {
  W.win(1, 'normal', true); W.win(2, 'normal');
  const ids = {
    herePin: W.tab({ windowId: 1, pinned: true }).id,
    here: W.tab({ windowId: 1, active: true }).id,
    pin: W.tab({ windowId: 2, pinned: true }).id,
    g1: W.tab({ windowId: 2, groupId: 7 }).id,
    g2: W.tab({ windowId: 2, groupId: 7, active: true, title: 'Team wiki' }).id,
    loose: W.tab({ windowId: 2, discarded: true }).id,
  };
  W.groups.set(7, { title: 'Research', color: 'green', collapsed: false });
  W.setWin(2, { left: 40, top: 50, width: 900, height: 700 });
  return ids;
}

test('Merge brings another window\'s tabs here, pinned with pinned and groups whole, and Undo moves them back', async () => {
  let ids;
  const { W, CH } = await start((W) => { ids = mergeSetup(W); });
  const view = await CH.viewFor();
  assert.deepEqual(view.merge.others, [{ id: 2, title: 'Team wiki', n: 4 }]);
  const r = await CH.act({ action: 'merge', from: 2 });
  assert.equal(r.said, Words.merged(4, 'Team wiki'));
  assert.deepEqual(inWindow(W, 1).map((t) => t.id), [ids.herePin, ids.pin, ids.here, ids.g1, ids.g2, ids.loose], 'pinned with pinned, then in their own order');
  assert.ok(W.byId(ids.pin).pinned, 'a pinned tab stays pinned');
  assert.equal(W.byId(ids.g1).groupId, 7, 'a group stays a group');
  assert.ok(W.byId(ids.loose).discarded, 'a tab asleep stays asleep');
  const u = await undo(CH, r);
  assert.equal(u.said, Words.unmerged(4));
  const w = W.tabs().find((t) => t.id === ids.pin).windowId;
  assert.deepEqual(inWindow(W, w).map((t) => t.id), [ids.pin, ids.g1, ids.g2, ids.loose], 'back in their order, with no new tab left over');
  assert.equal(W.byId(ids.g1).groupId, 7, 'the group, whole');
  assert.deepEqual(W.calls.windowsCreated.at(-1), { focused: false, left: 40, top: 50, width: 900, height: 700 }, 'where the window was');
  assert.deepEqual(inWindow(W, 1).map((t) => t.id), [ids.herePin, ids.here]);
});

test('Undo of a merge moves only the tabs merged: a tab dragged into the group stays, one taken out goes back grouped', async () => {
  let ids;
  const { W, CH } = await start((W) => { ids = mergeSetup(W); });
  const r = await CH.act({ action: 'merge', from: 2 });
  // this window's own tab dragged into the merged group, and one of the group's taken out of it
  W.byId(ids.here).groupId = 7;
  W.byId(ids.g1).groupId = -1;
  const u = await undo(CH, r);
  assert.equal(u.said, Words.unmerged(4));
  assert.equal(W.byId(ids.here).windowId, 1, 'the tab that was here stays here');
  const w = W.byId(ids.pin).windowId;
  assert.deepEqual(inWindow(W, w).map((t) => t.id).sort(), [ids.pin, ids.g1, ids.g2, ids.loose].sort());
  const g = W.byId(ids.g1).groupId;
  assert.ok(g > 0 && W.byId(ids.g2).groupId === g, 'the merged group made again around its own tabs');
  assert.deepEqual({ title: W.groups.get(g).title, color: W.groups.get(g).color }, { title: 'Research', color: 'green' }, 'with its name and color');
});

test('Merge records only what moved; Undo after every move fails leaves no window behind', async () => {
  let ids;
  const { W, CH } = await start((W) => { ids = mergeSetup(W); });
  W.refuse.move.add(ids.loose);
  const r = await CH.act({ action: 'merge', from: 2 });
  assert.equal(r.said, Words.merged(3, 'Team wiki'), 'the tab that would not move is not counted');
  assert.equal(W.byId(ids.loose).windowId, 2);
  assert.ok(!JSON.stringify((await CH.store.load()).undo).includes(`${ids.loose}`), 'and is not in the undo record');
  for (const id of [ids.pin, ids.g1, ids.g2]) W.refuse.move.add(id);
  const windows = (await chrome.windows.getAll({})).length;
  assert.equal((await undo(CH, r)).said, Words.DONE.failed);
  assert.equal((await chrome.windows.getAll({})).length, windows, 'its new window removed');
});

test('Undo of a merge after its tabs closed says so, and opens no window', async () => {
  let ids;
  const { W, CH } = await start((W) => { ids = mergeSetup(W); });
  const r = await CH.act({ action: 'merge', from: 2 });
  await chrome.tabs.remove([ids.pin, ids.g1, ids.g2, ids.loose]);
  assert.equal((await undo(CH, r)).said, Words.UNDO_GONE);
  assert.equal(W.calls.windowsCreated.length, 0);
});

test('Merge moves a run tab by tab when one tab in it will not move, and records the ones that did', async () => {
  let ids;
  const { W, CH } = await start((W) => {
    W.win(1, 'normal', true); W.win(2, 'normal');
    W.tab({ windowId: 1, active: true });
    ids = [W.tab({ windowId: 2, active: true }).id, W.tab({ windowId: 2 }).id, W.tab({ windowId: 2 }).id];
  });
  W.refuse.move.add(ids[1]);
  const r = await CH.act({ action: 'merge', from: 2 });
  assert.equal(W.byId(ids[0]).windowId, 1);
  assert.equal(W.byId(ids[2]).windowId, 1);
  assert.equal(W.byId(ids[1]).windowId, 2);
  assert.deepEqual((await CH.store.load()).undo.moved.units, [{ group: null, ids: [ids[0], ids[2]] }]);
  assert.match(r.said, /^2 tabs from/);
});

test('Merge names a window whose tab in front has no title by its address, in its row and in its result', async () => {
  const { CH } = await start((W) => {
    W.win(1, 'normal', true); W.win(2, 'normal');
    W.tab({ windowId: 1, active: true });
    W.tab({ windowId: 2, active: true, title: '', url: 'https://docs.example/x' });
  });
  assert.equal((await CH.viewFor()).merge.others[0].title, 'https://docs.example/x');
  assert.equal((await CH.act({ action: 'merge', from: 2 })).said, Words.merged(1, 'https://docs.example/x'));
});

test('Merge never takes from the same window, an Incognito window into a normal one, or a window that closed', async () => {
  const { W, CH } = await start((W) => {
    W.win(1, 'normal', true); W.win(3, 'normal');
    W.tab({ windowId: 1, active: true });
    W.tab({ windowId: 3, active: true });
    W.setWin(3, { incognito: true });
  });
  assert.deepEqual((await CH.viewFor()).merge.others, [], 'an Incognito window is not offered');
  for (const from of [1, 3, 99]) {
    const r = await CH.act({ action: 'merge', from });
    assert.equal(r.said, Words.MERGE_GONE, `window ${from}`);
    assert.equal(r.undo, undefined);
  }
  assert.equal(W.calls.moved.length, 0, 'nothing moved');
});

test('Undo after the tabs closed says so; a token from before, or older than a minute, finds nothing', async () => {
  let a;
  const { W, CH } = await start((W) => { W.win(1, 'normal', true); W.tab({ windowId: 1, active: true }); a = W.tab({ windowId: 1 }).id; W.tab({ windowId: 1 }); });
  const r = await CH.act({ action: 'sleepOthers' });
  assert.equal((await CH.act({ action: 'undo', token: 'not-this-one' })).said, Words.UNDO_EXPIRED);
  await W.advance(61000);
  assert.equal((await undo(CH, r)).said, Words.UNDO_EXPIRED, 'past a minute');
  const r2 = await CH.act({ action: 'sleepOthers' });
  assert.ok(r2.said, 'nothing left to sleep, said');
  W.byId(a).discarded = false;
  const r3 = await CH.act({ action: 'sleepOthers' });
  await chrome.tabs.remove((await CH.store.load()).undo.tabIds);
  assert.equal((await undo(CH, r3)).said, Words.UNDO_GONE);
  assert.equal(W.calls.windowsCreated.length, 0);
});
