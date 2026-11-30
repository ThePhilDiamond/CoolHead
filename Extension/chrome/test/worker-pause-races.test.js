// A setting changed while Chrome answers, through the real worker: Pause extensions turned off while Chrome lists the
// extensions records no pause and turns nothing off; an extension moved to Always on while another is being turned
// off is never turned off.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { install, loadWorker } from './fake-chrome.mjs';

const A = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const B = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
const ext = (id, name) => ({ id, name, type: 'extension', enabled: true, mayDisable: true, installType: 'normal', permissions: [] });
const hold = () => { let release; const p = new Promise((r) => { release = r; }); return { p, release }; };

test('a setting changed while Chrome answers is followed before any extension turns off', async () => {
  const W = install({ inPlace: true });
  W.win(1, 'normal', true);
  W.tab({ windowId: 1, active: true });
  const calls = [];
  let listing = null;
  let turningOff = null;
  chrome.permissions.contains = async () => true;
  chrome.management.getAll = async () => { if (listing) await listing.p; return [ext(A, 'Coupon finder'), ext(B, 'Price tracker')]; };
  chrome.management.setEnabled = async (id, on) => { calls.push([id, on]); if (!on && id === A && turningOff) await turningOff.p; };
  const ch = await loadWorker(W);
  await ch.store.save({ restEnabled: true });

  // Pause extensions turned off while Chrome lists the extensions for a session
  listing = hold();
  const started = ch.act({ action: 'startSession', tabIds: [] });
  await W.settle(100);
  await ch.act({ action: 'restEnabled', on: false });
  listing.release(); listing = null;
  await started;
  assert.deepEqual(calls, []);
  assert.deepEqual((await ch.store.load()).rest, { ids: [], session: false, memory: false });
  await ch.act({ action: 'endSession' });

  // B moved to Always on while A is being turned off: B is never turned off
  await ch.store.save({ restEnabled: true });
  turningOff = hold();
  const again = ch.act({ action: 'startSession', tabIds: [] });
  await W.settle(100);
  assert.deepEqual(calls, [[A, false]]);
  await ch.act({ action: 'safeMove', id: B, toAlwaysOn: true });
  turningOff.release(); turningOff = null;
  await again;
  assert.equal(calls.some(([id, on]) => id === B && !on), false);
  assert.deepEqual((await ch.store.load()).rest.ids, [A]);
});
