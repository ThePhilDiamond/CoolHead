// The report to Cool Head is sent after a pause or wake, not inside it, through the real worker and link: a read the
// report needs (here Chrome's tab groups) that never answers cannot hold the wake, so ending the session still turns
// the paused extensions back on, and the next pause still runs.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { install, loadWorker } from './fake-chrome.mjs';

const A = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const B = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
const ext = (id) => ({ id, name: id.slice(0, 4), type: 'extension', enabled: true, mayDisable: true, installType: 'normal', permissions: [] });

test('a report read that never answers does not hold the wake', { timeout: 20000 }, async () => {
  const W = install({ inPlace: true });
  W.win(1, 'normal', true);
  W.tab({ windowId: 1, active: true });
  const on = { [A]: true, [B]: true };
  chrome.permissions.contains = async () => true;
  chrome.management.getAll = async () => [ext(A), ext(B)];
  chrome.management.setEnabled = async (id, v) => { on[id] = v; };
  const listeners = [];
  chrome.runtime.connectNative = () => ({
    onMessage: { addListener: (f) => listeners.push(f) }, onDisconnect: { addListener: () => {} },
    postMessage: () => {}, disconnect: () => {},
  });
  const ch = await loadWorker(W);
  for (const f of listeners) f({ type: 'link', app: 'running' });
  await W.settle(200);
  await ch.store.save({ restEnabled: true });

  // from here, Chrome never answers a question about tab groups
  chrome.tabGroups.query = () => new Promise(() => {});
  ch.act({ action: 'startSession', tabIds: [] });
  await W.settle(200);
  assert.deepEqual([on[A], on[B]], [false, false]);
  ch.act({ action: 'endSession' });
  await W.settle(200);
  await W.advance(60000);
  assert.deepEqual([on[A], on[B]], [true, true]);
  assert.deepEqual((await ch.store.load()).rest.ids, []);

  // and the next session's pause still runs: the wake's turn ended without waiting for its report
  ch.act({ action: 'startSession', tabIds: [] });
  await W.settle(200);
  assert.deepEqual([on[A], on[B]], [false, false]);
});
