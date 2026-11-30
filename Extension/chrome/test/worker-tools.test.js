// The popup's tools (render.js, toolsList), as the worker carries them out: Sleep tab, Sleep others, Merge, and Undo
// after each. Each answers with what it did, and how to undo it where it can be undone.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { install, loadWorker } from './fake-chrome.mjs';
import * as Words from '../src/logic/words.js';

async function start(setup) {
  const W = install({ inPlace: true });
  W.local.level = 'focus'; W.local.levelChosen = true;
  setup(W);
  const CH = await loadWorker(W);
  return { W, CH };
}
const awake = (W, id) => !W.byId(id).discarded;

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
  assert.equal(r.said, Words.sleptOthers(2));
  assert.deepEqual(r.undo, { kind: 'wake', tabIds: [ids.a, ids.b] });
  assert.ok(awake(W, ids.front) && awake(W, ids.pinned), 'the tab in front and a pinned tab stay awake');
  assert.ok(awake(W, ids.otherBehind), 'another window is left alone');
  assert.ok(!awake(W, ids.a) && !awake(W, ids.b));
  const before = W.clock();
  const u = await CH.act({ action: 'undo', undo: r.undo });
  assert.equal(u.said, Words.woke(2));
  assert.deepEqual(W.calls.reload.map((x) => x.id).sort(), [ids.a, ids.b].sort());
  const s = await CH.store.load();
  assert.ok(!s.asleep.includes(ids.a) && !s.asleep.includes(ids.b), 'off the list of tabs asleep');
  assert.ok(s.use[ids.a].last >= before && s.use[ids.b].last >= before, 'counted as just used, so the level waits');
});

test('Sleep others that finds nothing to sleep says why, counted, and offers no Undo', async () => {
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
  assert.deepEqual(r.undo, { kind: 'wake', tabIds: [ids.front], front: ids.front });
  await CH.act({ action: 'undo', undo: r.undo });
  assert.ok(W.byId(ids.front).active, 'Undo brings it back to the front, which reloads it');
});

test('Sleep tab on the only tab in its window says so, and changes nothing', async () => {
  let id;
  const { W, CH } = await start((W) => { W.win(1, 'normal', true); id = W.tab({ windowId: 1, active: true }).id; });
  const r = await CH.act({ action: 'sleepTab' });
  assert.equal(r.said, Words.SLEEP_TAB_ALONE);
  assert.equal(r.undo, undefined);
  assert.ok(awake(W, id) && W.byId(id).active);
});

test('Merge brings another window\'s tabs here, pinned with pinned and groups whole, and Undo moves them back', async () => {
  let ids;
  const { W, CH } = await start((W) => {
    W.win(1, 'normal', true); W.win(2, 'normal');
    ids = {
      herePin: W.tab({ windowId: 1, pinned: true }).id,
      here: W.tab({ windowId: 1, active: true }).id,
      pin: W.tab({ windowId: 2, pinned: true }).id,
      g1: W.tab({ windowId: 2, groupId: 7 }).id,
      g2: W.tab({ windowId: 2, groupId: 7, active: true, title: 'Team wiki' }).id,
      loose: W.tab({ windowId: 2, discarded: true }).id,
    };
    W.setWin(2, { left: 40, top: 50, width: 900, height: 700 });
  });
  const view = await CH.viewFor();
  assert.deepEqual(view.merge.others, [{ id: 2, title: 'Team wiki', n: 4 }]);
  const r = await CH.act({ action: 'merge', from: 2 });
  assert.equal(r.said, Words.merged(4, 'Team wiki'));
  const order = W.tabs().filter((t) => t.windowId === 1).sort((a, b) => a.index - b.index).map((t) => t.id);
  assert.deepEqual(order, [ids.herePin, ids.pin, ids.here, ids.g1, ids.g2, ids.loose], 'pinned with pinned, then in their own order');
  assert.ok(W.byId(ids.pin).pinned, 'a pinned tab stays pinned');
  assert.equal(W.byId(ids.g1).groupId, 7, 'a group stays a group');
  assert.equal(W.byId(ids.g2).groupId, 7);
  assert.ok(W.byId(ids.loose).discarded, 'a tab asleep stays asleep');
  const u = await CH.act({ action: 'undo', undo: r.undo });
  assert.equal(u.said, Words.unmerged(4));
  const back = W.tabs().filter((t) => t.windowId !== 1);
  assert.deepEqual(back.sort((a, b) => a.index - b.index).map((t) => t.id), [ids.pin, ids.g1, ids.g2, ids.loose], 'back in their order, with no new tab left over');
  assert.deepEqual(W.calls.windowsCreated.at(-1), { focused: false, left: 40, top: 50, width: 900, height: 700 }, 'where the window was');
  assert.deepEqual(W.tabs().filter((t) => t.windowId === 1).map((t) => t.id).sort(), [ids.herePin, ids.here].sort());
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

test('Undo after the tabs closed says so and changes nothing', async () => {
  const { W, CH } = await start((W) => { W.win(1, 'normal', true); W.tab({ windowId: 1, active: true }); });
  assert.equal((await CH.act({ action: 'undo', undo: { kind: 'wake', tabIds: [404] } })).said, Words.UNDO_GONE);
  assert.equal((await CH.act({ action: 'undo', undo: { kind: 'unmerge', steps: { pinned: [], units: [{ group: null, ids: [405] }], all: [405] } } })).said, Words.UNDO_GONE);
  assert.equal(W.calls.windowsCreated.length, 0);
});
