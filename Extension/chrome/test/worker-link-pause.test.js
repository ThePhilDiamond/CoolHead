// A request over the link to pause extensions, through the real worker: with Pause extensions off (the person's own
// setting), nothing is turned off by it or by a session, even with Chrome's permission given and memory short; with it on, nothing is turned off while Auto
// says memory is not short, since nothing would turn them back on; once it is short, extensions not kept on pause.
// One then moved to Always on comes back at once.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { install, loadWorker } from './fake-chrome.mjs';

const ID = 'abcdefghijklmnopabcdefghijklmnop';

test('a pause request or a session turns nothing off unless Pause extensions is on, and a request only while memory is short', async () => {
  const W = install({ inPlace: true });
  W.win(1, 'normal', true);
  W.tab({ windowId: 1, active: true });
  const calls = [];
  chrome.permissions.contains = async () => true;
  chrome.management.getAll = async () => [{ id: ID, name: 'Coupon finder', type: 'extension', enabled: true, mayDisable: true, installType: 'normal', permissions: [] }];
  chrome.management.setEnabled = async (id, on) => { calls.push([id, on]); };
  const ch = await loadWorker(W);

  // Pause extensions off, with memory short: neither Cool Head's request nor a session turns anything off
  await ch.store.save({ auto: { mode: 'veryTight', fineSince: null } });
  const off = await ch.answerLinkRequest({ action: 'restExtensions' });
  assert.deepEqual([off.ok, off.count, calls.length], [false, 0, 0]);
  assert.match(off.done, /^Pausing extensions is off in Cool Head for Chrome/);
  await ch.act({ action: 'startSession', tabIds: [] });
  await ch.act({ action: 'endSession' });
  assert.deepEqual(calls, []);
  await ch.store.save({ auto: { mode: 'off', fineSince: null } });

  // on, but memory is not short (Auto is off): nothing would end the pause, so none starts
  await ch.store.save({ restEnabled: true });
  const fine = await ch.answerLinkRequest({ action: 'restExtensions' });
  assert.deepEqual([fine.ok, fine.count, calls.length], [false, 0, 0]);
  assert.match(fine.done, /^Your Mac's memory is not full now/);
  assert.equal((await ch.store.load()).rest.memory, false);

  await ch.store.save({ auto: { mode: 'veryTight', fineSince: null } });
  const on = await ch.answerLinkRequest({ action: 'restExtensions' });
  assert.deepEqual([on.ok, on.count, calls], [true, 1, [[ID, false]]]);

  // moved to Always on while paused: turned back on now, and no longer on the list to turn on later
  await ch.act({ action: 'safeMove', id: ID, toAlwaysOn: true });
  assert.deepEqual(calls.at(-1), [ID, true]);
  assert.deepEqual((await ch.store.load()).rest.ids, []);
});
