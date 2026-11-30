// A setting changed while Chrome answers, through the real worker. Chrome's own record of each extension changes only
// when its call returns, so a slow call can land after a later one. Pausing and waking take turns, and the pause checks
// again before each extension: whatever ends the pause meanwhile, every extension ends on, and none is turned off
// after the pause ended.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { install, loadWorker } from './fake-chrome.mjs';

const A = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const B = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
const ext = (id, name) => ({ id, name, type: 'extension', enabled: true, mayDisable: true, installType: 'normal', permissions: [] });
const hold = () => { let release; const p = new Promise((r) => { release = r; }); return { p, release }; };

test('a setting changed or a pause ended while Chrome answers leaves every extension on', async () => {
  const W = install({ inPlace: true });
  W.win(1, 'normal', true);
  W.tab({ windowId: 1, active: true });
  const on = { [A]: true, [B]: true };
  let calls = [];
  let listing = null;
  let slow = null; // [id, holdHandle]: that extension's turn-off call is slow
  chrome.permissions.contains = async () => true;
  chrome.management.getAll = async () => { if (listing) await listing.p; return [ext(A, 'Coupon finder'), ext(B, 'Price tracker')]; };
  chrome.management.setEnabled = async (id, v) => {
    calls.push([id, v]);
    if (!v && slow && slow[0] === id) await slow[1].p;
    on[id] = v;
  };
  chrome.management.get = async (id) => ({ ...ext(id, id), enabled: on[id] });
  const ch = await loadWorker(W);
  const fresh = async (patch = {}) => {
    await ch.store.save({ restEnabled: true, session: null, auto: { mode: 'off', fineSince: null }, rest: { ids: [], session: false, memory: false }, safeList: { decided: false, alwaysOn: [], rest: [] }, ...patch });
    calls = []; on[A] = true; on[B] = true;
  };
  const allOn = () => assert.deepEqual([on[A], on[B]], [true, true]);
  const bNeverOff = () => assert.equal(calls.some(([id, v]) => id === B && !v), false);

  // 1. Pause extensions turned off while Chrome lists them: no pause recorded, nothing turned off
  await fresh();
  listing = hold();
  let started = ch.act({ action: 'startSession', tabIds: [] });
  await W.settle(100);
  let changed = ch.act({ action: 'restEnabled', on: false });
  await W.settle(50);
  listing.release(); listing = null;
  await started; await changed;
  assert.deepEqual(calls, []);
  assert.deepEqual((await ch.store.load()).rest, { ids: [], session: false, memory: false });

  // 2. the session ended while Chrome lists them: no pause recorded with no session left to end it
  await fresh();
  listing = hold();
  started = ch.act({ action: 'startSession', tabIds: [] });
  await W.settle(100);
  changed = ch.act({ action: 'endSession' });
  await W.settle(50);
  listing.release(); listing = null;
  await started; await changed;
  allOn();
  assert.deepEqual((await ch.store.load()).rest, { ids: [], session: false, memory: false });

  // 3. B moved to Always on while Chrome lists them: B is never turned off
  await fresh();
  listing = hold();
  started = ch.act({ action: 'startSession', tabIds: [] });
  await W.settle(100);
  await ch.act({ action: 'safeMove', id: B, toAlwaysOn: true });
  listing.release(); listing = null;
  await started;
  bNeverOff();
  assert.deepEqual((await ch.store.load()).rest.ids, [A]);
  await ch.act({ action: 'endSession' });
  allOn();

  // 4. Pause extensions turned off while A is being turned off for Cool Head's request: B is never turned off, A
  // comes back on, and the answer says nothing paused
  await fresh({ auto: { mode: 'veryTight', fineSince: null } });
  slow = [A, hold()];
  let asked = ch.answerLinkRequest({ action: 'restExtensions' });
  await W.settle(100);
  changed = ch.act({ action: 'restEnabled', on: false });
  await W.settle(50);
  slow[1].release(); slow = null;
  const answer = await asked; await changed;
  bNeverOff(); allOn();
  assert.deepEqual([answer.ok, answer.count], [false, 0]);

  // 5. the level moved off Auto while A is being turned off for memory: the pause for memory has ended, so B is
  // never turned off and A comes back on
  await fresh({ level: 'auto', auto: { mode: 'veryTight', fineSince: null } });
  slow = [A, hold()];
  asked = ch.answerLinkRequest({ action: 'restExtensions' });
  await W.settle(100);
  changed = ch.act({ action: 'level', level: 'balanced' });
  await W.settle(50);
  slow[1].release(); slow = null;
  await asked; await changed;
  bNeverOff(); allOn();

  // 6. B moved to Always on while A is being turned off for a session: B is never turned off, and A stays paused
  await fresh();
  slow = [A, hold()];
  started = ch.act({ action: 'startSession', tabIds: [] });
  await W.settle(100);
  changed = ch.act({ action: 'safeMove', id: B, toAlwaysOn: true });
  await W.settle(50);
  slow[1].release(); slow = null;
  await started; await changed;
  bNeverOff();
  assert.deepEqual([on[A], on[B], (await ch.store.load()).rest.ids], [false, true, [A]]);
  await ch.act({ action: 'endSession' });
  allOn();

  // 7. the session ended while B's turn-off call is still with Chrome: the wake waits for it, so B ends on
  await fresh();
  slow = [B, hold()];
  started = ch.act({ action: 'startSession', tabIds: [] });
  await W.settle(100);
  assert.deepEqual(calls, [[A, false], [B, false]]);
  changed = ch.act({ action: 'endSession' });
  await W.settle(50);
  slow[1].release(); slow = null;
  await started; await changed;
  allOn();
  assert.deepEqual((await ch.store.load()).rest.ids, []);

  // 8. B moved to Always on while B's turn-off call is still with Chrome: the move waits its turn, so B ends on
  await fresh();
  slow = [B, hold()];
  started = ch.act({ action: 'startSession', tabIds: [] });
  await W.settle(100);
  changed = ch.act({ action: 'safeMove', id: B, toAlwaysOn: true });
  await W.settle(50);
  slow[1].release(); slow = null;
  await started; await changed;
  assert.deepEqual([on[A], on[B], (await ch.store.load()).rest.ids], [false, true, [A]]);
  await ch.act({ action: 'endSession' });

  // 9. B moved to Always on before the pause reached it: the pause skips it, and the move asks Chrome nothing
  await fresh();
  slow = [A, hold()];
  started = ch.act({ action: 'startSession', tabIds: [] });
  await W.settle(100);
  changed = ch.act({ action: 'safeMove', id: B, toAlwaysOn: true });
  await W.settle(50);
  slow[1].release(); slow = null;
  await started; await changed;
  assert.deepEqual(calls.filter(([id]) => id === B), []);
  await ch.act({ action: 'endSession' });
  allOn();
});
