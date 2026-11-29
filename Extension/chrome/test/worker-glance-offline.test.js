// A quick glance at a sleeping tab, through the real worker: offline with the hold on, the tab is not put straight back
// to sleep, since it could not reload until Chrome is back online; online, it is. In a file of its own, because the
// worker listens only to the first fake Chrome it meets in a file.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { install, loadWorker } from './fake-chrome.mjs';

async function glance(W, ch, A, B) {
  W.byId(B.id).discarded = true;
  await ch.store.save({ asleep: [B.id] });
  await chrome.tabs.update(B.id, { active: true }); W.byId(B.id).discarded = false;
  W.fire('tabs.onActivated', { tabId: B.id, windowId: 1 }); await W.settle(200);
  await W.advance(2000);
  await chrome.tabs.update(A.id, { active: true });
  W.fire('tabs.onActivated', { tabId: A.id, windowId: 1 }); await W.settle(300);
  return W.byId(B.id).discarded;
}

test('a glance does not put a tab back to sleep while Chrome is offline with the hold on', async () => {
  const W = install({ inPlace: true });
  W.win(1, 'normal', true);
  const A = W.tab({ windowId: 1, active: true });
  const B = W.tab({ windowId: 1, lastAccessed: W.clock() - 3600e3 });
  const ch = await loadWorker(W);
  W.session.activeByWindow = { 1: A.id };
  Object.defineProperty(globalThis, 'navigator', { value: { onLine: false }, configurable: true });
  const offline = await glance(W, ch, A, B);
  Object.defineProperty(globalThis, 'navigator', { value: { onLine: true }, configurable: true });
  const online = await glance(W, ch, A, B);
  assert.deepEqual([offline, online], [false, true]);
});
