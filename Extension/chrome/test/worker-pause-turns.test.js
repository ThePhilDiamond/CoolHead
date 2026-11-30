// Pausing and waking take turns, through the real worker, with a Chrome whose record of each extension changes only
// when its call returns: a turn-off that answers late still lands before the wake that follows, so the extension ends
// on; an extension Chrome refuses to turn back on stays on the list to be tried again, one uninstalled meanwhile leaves
// it, and when Chrome cannot list its extensions every paused one is still tried.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { install, loadWorker } from './fake-chrome.mjs';

const A = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const B = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
const C = 'cccccccccccccccccccccccccccccccc';
const ext = (id) => ({ id, name: id.slice(0, 4), type: 'extension', enabled: true, mayDisable: true, installType: 'normal', permissions: [] });

test('a late turn-off lands before the wake; refused turn-ons are tried again; a failed listing still tries every one', { timeout: 20000 }, async () => {
  const W = install({ inPlace: true });
  W.win(1, 'normal', true);
  W.tab({ windowId: 1, active: true });
  let installed = [A, B];
  const on = { [A]: true, [B]: true, [C]: true };
  const calls = [];
  let lateA = false;
  let refuseB = false;
  let listFails = false;
  chrome.permissions.contains = async () => true;
  chrome.management.getAll = async () => { if (listFails) throw new Error('no list'); return installed.map(ext); };
  chrome.management.setEnabled = async (id, v) => {
    calls.push([id, v]);
    if (id === A && !v && lateA) await new Promise((r) => setTimeout(r, 15000));
    if (id === B && v && refuseB) throw new Error('needs your approval');
    on[id] = v;
  };
  const ch = await loadWorker(W);
  await ch.store.save({ restEnabled: true });
  const restLog = async () => ((await chrome.storage.local.get('testLog')).testLog || []).filter((e) => e.kind === 'rest').map((e) => e.text);

  // A's turn-off answers after 15 seconds, and the session ends at 12: the wake waits for it, so A ends on
  lateA = true;
  const started = ch.act({ action: 'startSession', tabIds: [] });
  await W.settle(100);
  await W.advance(12000);
  const ended = ch.act({ action: 'endSession' });
  await W.settle(50);
  await W.advance(5000);
  await started; await ended;
  assert.deepEqual([on[A], on[B]], [true, true]);
  assert.deepEqual((await ch.store.load()).rest.ids, []);
  lateA = false;

  // Chrome refuses to turn B back on: B stays on the list and the next wake tries it; C, uninstalled meanwhile, leaves
  calls.length = 0;
  refuseB = true;
  installed = [A, B, C];
  await ch.act({ action: 'startSession', tabIds: [] });
  installed = [A, B];
  await ch.act({ action: 'endSession' });
  assert.deepEqual((await ch.store.load()).rest.ids, [B]);
  assert.deepEqual((await restLog()).slice(-2), ['Turned 1 extension back on', 'Chrome kept 1 extension off, to try again at the next wake']);
  refuseB = false;
  await ch.act({ action: 'restEnabled', on: false });
  assert.deepEqual((await ch.store.load()).rest.ids, []);
  assert.deepEqual(calls.filter(([, v]) => v), [[A, true], [B, true], [B, true]]);

  // Chrome cannot list its extensions at the wake: every paused one is still tried, and leaves once turned on
  calls.length = 0;
  await ch.store.save({ restEnabled: true });
  await ch.act({ action: 'startSession', tabIds: [] });
  listFails = true;
  await ch.act({ action: 'endSession' });
  listFails = false;
  assert.deepEqual(calls.filter(([, v]) => v), [[A, true], [B, true]]);
  assert.deepEqual([on[A], on[B], (await ch.store.load()).rest.ids], [true, true, []]);

  // B moved to Always on while paused, and Chrome refuses to turn it on: it goes back on the list, to be tried again
  chrome.management.get = async (id) => ({ ...ext(id), enabled: on[id] });
  await ch.act({ action: 'startSession', tabIds: [] });
  refuseB = true;
  await ch.act({ action: 'safeMove', id: B, toAlwaysOn: true });
  assert.deepEqual((await ch.store.load()).rest.ids.sort(), [A, B]);
  assert.equal((await restLog()).at(-1), 'Chrome kept 1 extension off after you moved it to Always on, to try again later');
  refuseB = false;
  await ch.act({ action: 'endSession' });
  assert.deepEqual((await ch.store.load()).rest.ids, []);

  // Chrome refuses to turn B on after the move, and cannot list its extensions either: B stays on the list, and the
  // session's end turns it on
  await ch.act({ action: 'safeMove', id: B, toAlwaysOn: false });
  await ch.act({ action: 'startSession', tabIds: [] });
  refuseB = true;
  listFails = true;
  await ch.act({ action: 'safeMove', id: B, toAlwaysOn: true });
  listFails = false;
  refuseB = false;
  assert.deepEqual((await ch.store.load()).rest.ids.sort(), [A, B]);
  assert.equal((await restLog()).at(-1), 'Chrome kept 1 extension off after you moved it to Always on, to try again later');
  await ch.act({ action: 'endSession' });
  assert.deepEqual([on[A], on[B], (await ch.store.load()).rest.ids], [true, true, []]);

  // B uninstalled while paused, then moved to Always on: Chrome cannot turn it on, and it leaves the list without a line
  await ch.act({ action: 'safeMove', id: B, toAlwaysOn: false });
  await ch.act({ action: 'startSession', tabIds: [] });
  assert.deepEqual((await ch.store.load()).rest.ids.sort(), [A, B]);
  installed = [A];
  refuseB = true;
  const before = (await restLog()).length;
  await ch.act({ action: 'safeMove', id: B, toAlwaysOn: true });
  assert.deepEqual([(await ch.store.load()).rest.ids, (await restLog()).length], [[A], before]);
  refuseB = false;
  installed = [A, B];
  await ch.act({ action: 'endSession' });
});
