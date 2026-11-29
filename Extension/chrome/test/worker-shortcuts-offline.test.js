// The keyboard shortcuts, through the real worker, while Chrome is offline with the hold on: neither sleeps a tab.
// In a file of its own, because the worker loads once per file and listens only to the first fake Chrome it meets,
// so a second test in a file that fires Chrome's events reaches no listener and passes whatever the worker does.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { install, loadWorker } from './fake-chrome.mjs';

test('the keyboard shortcuts sleep nothing while Chrome is offline with the hold on', async () => {
  const W = install({ inPlace: true });
  W.win(1, 'normal', true);
  const front = W.tab({ windowId: 1, active: true });
  const other = W.tab({ windowId: 1, lastAccessed: W.clock() - 3600e3 });
  await loadWorker(W);
  Object.defineProperty(globalThis, 'navigator', { value: { onLine: false }, configurable: true });
  await W.fire('commands.onCommand', 'sleep-others', W.byId(front.id));
  await W.fire('commands.onCommand', 'sleep-tab', W.byId(front.id));
  await W.settle(200);
  assert.deepEqual([W.byId(front.id).discarded, W.byId(other.id).discarded], [false, false]);
  Object.defineProperty(globalThis, 'navigator', { value: { onLine: true }, configurable: true });
});
