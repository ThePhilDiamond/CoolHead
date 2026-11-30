// A pause for memory never outlasts it, through the real worker and link: with extensions paused for memory and
// Auto already off (the reading that turned it off came and went), the next reading turns them back on, and so
// does the tick when no reading has come for 35 seconds.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { install, loadWorker } from './fake-chrome.mjs';

const ID = 'abcdefghijklmnopabcdefghijklmnop';

test('a reading or the tick with Auto off turns back on extensions still paused for memory', async () => {
  const W = install({ inPlace: true });
  W.win(1, 'normal', true);
  W.tab({ windowId: 1, active: true });
  const calls = [];
  chrome.permissions.contains = async () => true;
  chrome.management.getAll = async () => [{ id: ID, name: 'Coupon finder', type: 'extension', enabled: false, mayDisable: true, installType: 'normal', permissions: [] }];
  chrome.management.setEnabled = async (id, on) => { calls.push([id, on]); };
  const listeners = [];
  chrome.runtime.connectNative = () => ({
    onMessage: { addListener: (f) => listeners.push(f) }, onDisconnect: { addListener: () => {} },
    postMessage: () => {}, disconnect: () => {},
  });
  const ch = await loadWorker(W);
  for (const f of listeners) f({ type: 'link', app: 'running' });
  await W.settle(200);

  await ch.store.save({ restEnabled: true, auto: { mode: 'off', fineSince: null }, rest: { ids: [ID], session: false, memory: true } });
  for (const f of listeners) f({ v: 1, type: 'state', memory: 'fine', auto: true });
  await W.settle(200);
  assert.deepEqual(calls, [[ID, true]]);
  assert.deepEqual((await ch.store.load()).rest, { ids: [], session: false, memory: false });

  // no reading for 35 seconds, with Auto already off and one still paused for memory: the tick turns it back on
  calls.length = 0;
  await W.advance(36000);
  await ch.store.save({ rest: { ids: [ID], session: false, memory: true } });
  W.fire('alarms.onAlarm', { name: 'tick' });
  await W.settle(200);
  assert.deepEqual(calls, [[ID, true]]);
  assert.deepEqual((await ch.store.load()).rest, { ids: [], session: false, memory: false });
});
