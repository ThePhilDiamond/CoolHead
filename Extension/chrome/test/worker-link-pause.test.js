// A request over the link to pause extensions, through the real worker: with Pause extensions off (the person's own
// setting), nothing is turned off, even with Chrome's permission given; with it on, extensions not kept on pause.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { install, loadWorker } from './fake-chrome.mjs';

test('a pause request over the link turns nothing off unless Pause extensions is on', async () => {
  const W = install({ inPlace: true });
  W.win(1, 'normal', true);
  W.tab({ windowId: 1, active: true });
  const turnedOff = [];
  chrome.permissions.contains = async () => true;
  chrome.management.getAll = async () => [{ id: 'abcdefghijklmnopabcdefghijklmnop', name: 'Coupon finder', type: 'extension', enabled: true, mayDisable: true, installType: 'normal', permissions: [] }];
  chrome.management.setEnabled = async (id, on) => { if (!on) turnedOff.push(id); };
  const ch = await loadWorker(W);

  const off = await ch.answerLinkRequest({ action: 'restExtensions' });
  assert.deepEqual([off.ok, off.count, turnedOff.length], [false, 0, 0]);
  assert.match(off.done, /^Pausing extensions is off/);

  await ch.store.save({ restEnabled: true });
  const on = await ch.answerLinkRequest({ action: 'restExtensions' });
  assert.deepEqual([on.ok, on.count, turnedOff], [true, 1, ['abcdefghijklmnopabcdefghijklmnop']]);
});
