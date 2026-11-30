// Pausing and waking take turns, through the real worker: a call to Chrome that never answers counts as refused after
// 10 seconds, so it cannot hold the presses behind it; an extension Chrome refuses to turn back on stays on the list
// to be tried again, and one uninstalled meanwhile leaves it.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { install, loadWorker } from './fake-chrome.mjs';

const A = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const B = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
const C = 'cccccccccccccccccccccccccccccccc';
const ext = (id) => ({ id, name: id.slice(0, 4), type: 'extension', enabled: true, mayDisable: true, installType: 'normal', permissions: [] });

test('a call that never answers does not hold the presses behind it; a refused turn-on is tried again', { timeout: 20000 }, async () => {
  const W = install({ inPlace: true });
  W.win(1, 'normal', true);
  W.tab({ windowId: 1, active: true });
  let installed = [A, B];
  const calls = [];
  let hangA = true;
  let refuseB = false;
  chrome.permissions.contains = async () => true;
  chrome.management.getAll = async () => installed.map(ext);
  chrome.management.setEnabled = (id, v) => {
    calls.push([id, v]);
    if (id === A && !v && hangA) return new Promise(() => {});
    if (id === B && v && refuseB) return Promise.reject(new Error('needs your approval'));
    return Promise.resolve();
  };
  const ch = await loadWorker(W);
  await ch.store.save({ restEnabled: true });

  // A's turn-off never answers: End session still finishes, and the wake tries A and B
  const started = ch.act({ action: 'startSession', tabIds: [] });
  await W.settle(100);
  const ended = ch.act({ action: 'endSession' });
  await W.settle(50);
  await W.advance(11000);
  await started; await ended;
  assert.deepEqual(calls, [[A, false], [A, true], [B, true]]);
  hangA = false;

  // Chrome refuses to turn B back on: B stays on the list and the next wake tries it; C, uninstalled meanwhile, leaves
  calls.length = 0;
  refuseB = true;
  installed = [A, B, C];
  await ch.act({ action: 'startSession', tabIds: [] });
  installed = [A, B];
  await ch.act({ action: 'endSession' });
  assert.deepEqual((await ch.store.load()).rest.ids, [B]);
  refuseB = false;
  await ch.act({ action: 'restEnabled', on: false });
  assert.deepEqual((await ch.store.load()).rest.ids, []);
  assert.deepEqual(calls.filter(([, v]) => v), [[A, true], [B, true], [B, true]]);

  // B moved to Always on while paused, and Chrome refuses to turn it on: it goes back on the list, to be tried again
  await ch.store.save({ restEnabled: true });
  chrome.management.get = async (id) => ({ ...ext(id), enabled: false });
  await ch.act({ action: 'startSession', tabIds: [] });
  refuseB = true;
  await ch.act({ action: 'safeMove', id: B, toAlwaysOn: true });
  assert.deepEqual((await ch.store.load()).rest.ids.sort(), [A, B]);
  refuseB = false;
  await ch.act({ action: 'endSession' });
  assert.deepEqual((await ch.store.load()).rest.ids, []);
});
