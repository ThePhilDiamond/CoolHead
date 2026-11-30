// Undo's record is kept by the worker, so its tab IDs follow Chrome's replacements (tabs.onReplaced), as the list of
// tabs asleep does. In a file of its own: the worker loads once per file, and its listeners belong to that file's
// first stand-in for Chrome.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { install, loadWorker } from './fake-chrome.mjs';

test('Undo follows a tab whose ID Chrome replaced meanwhile', async () => {
  const W = install({ inPlace: true });
  W.local.level = 'focus'; W.local.levelChosen = true;
  W.win(1, 'normal', true);
  W.tab({ windowId: 1, active: true });
  const a = W.tab({ windowId: 1 }).id;
  const CH = await loadWorker(W);
  const r = await CH.act({ action: 'sleepOthers' });
  // Chrome replaces the tab's ID (older Chrome does when a tab is discarded again)
  const newer = 5000;
  W.byId(a).id = newer;
  W.fire('tabs.onReplaced', newer, a);
  await W.settle(50);
  const s = await CH.store.load();
  assert.deepEqual(s.undo.tabIds, [newer], 'the record follows');
  const u = await CH.act({ action: 'undo', token: r.undo });
  assert.equal(u.said, '1 tab is awake again. Effort leaves it awake for 10 minutes.');
  assert.deepEqual(W.calls.reload.map((x) => x.id), [newer]);
  // the woken tab's hold follows the next replacement, and goes when the tab closes
  const newest = 5001;
  W.byId(newer).id = newest;
  W.fire('tabs.onReplaced', newest, newer);
  await W.settle(50);
  assert.deepEqual(Object.keys((await CH.store.load()).wokenUntil), [String(newest)]);
  W.fire('tabs.onRemoved', newest, { windowId: 1, isWindowClosing: false });
  await W.settle(50);
  assert.deepEqual((await CH.store.load()).wokenUntil, {});
});
