// The undo record is written through the store's one queue (worker.js, offerUndo), so a change from a replaced tab
// that read the state before the record was saved cannot write its old value back over it. The race is made wide here
// by holding the replacement's write back; the order of events is one Chrome can produce. In a file of its own: the
// worker's listeners belong to the file's first stand-in for Chrome.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { install, loadWorker } from './fake-chrome.mjs';

test('a tab replaced while Sleep others saves its undo record does not wipe it', async () => {
  const W = install({ inPlace: true });
  W.local.level = 'focus'; W.local.levelChosen = true;
  W.win(1, 'normal', true); W.win(2, 'normal');
  W.tab({ windowId: 1, active: true });
  W.tab({ windowId: 1 });
  const elsewhere = W.tab({ windowId: 2, active: true }).id;
  const CH = await loadWorker(W);
  const set = chrome.storage.session.set;
  const setLocal = chrome.storage.local.set;
  let fired = false;
  // the replacement's write (it alone carries frontAsleep and undo together) waits a while
  chrome.storage.session.set = async (patch) => {
    if ('frontAsleep' in patch && 'undo' in patch) for (let i = 0; i < 400; i++) await new Promise((r) => setImmediate(r));
    await set(patch);
  };
  // as the sleep is noted (asleep is kept in local storage), an unrelated tab in another window is replaced
  chrome.storage.local.set = async (patch) => {
    await setLocal(patch);
    if ('asleep' in patch && !fired) { fired = true; W.byId(elsewhere).id = 6000; W.fire('tabs.onReplaced', 6000, elsewhere); }
  };
  const r = await CH.act({ action: 'sleepOthers' });
  await W.settle(500);
  chrome.storage.session.set = set;
  chrome.storage.local.set = setLocal;
  assert.ok(fired, 'the replacement happened in between');
  assert.equal((await CH.store.load()).undo?.token, r.undo, 'the record is still there');
  assert.equal((await CH.act({ action: 'undo', token: r.undo })).said, '1 tab is awake again. Effort leaves it awake for 10 minutes.');
});
