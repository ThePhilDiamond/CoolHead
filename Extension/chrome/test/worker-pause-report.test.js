// The report to Cool Head after a pause, a wake, or a move to Always on, through the real worker and link: each sends
// one with the new count of paused extensions; it goes after the turn and is not waited for, so a read the report needs
// (here Chrome's tab groups) that never answers holds neither the wake, the next pause, nor the popup's answer.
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
  const sent = [];
  chrome.permissions.contains = async () => true;
  chrome.management.getAll = async () => [ext(A), ext(B)];
  chrome.management.setEnabled = async (id, v) => { on[id] = v; };
  chrome.management.get = async (id) => ({ ...ext(id), enabled: on[id] });
  const listeners = [];
  chrome.runtime.connectNative = () => ({
    onMessage: { addListener: (f) => listeners.push(f) }, onDisconnect: { addListener: () => {} },
    postMessage: (m) => sent.push(m), disconnect: () => {},
  });
  const ch = await loadWorker(W);
  for (const f of listeners) f({ type: 'link', app: 'running' });
  await W.settle(200);
  const resting = () => sent.filter((m) => m.type === 'report').at(-1)?.extensionsResting;

  // each sends a report with the new count: Cool Head's pause request, a move to Always on, and Pause extensions off
  await ch.store.save({ restEnabled: true, auto: { mode: 'veryTight', fineSince: null } });
  await W.advance(11000);
  await ch.answerLinkRequest({ action: 'restExtensions' });
  await W.settle(200);
  assert.equal(resting(), 2);
  await W.advance(11000);
  await ch.act({ action: 'safeMove', id: B, toAlwaysOn: true });
  await W.settle(200);
  assert.equal(resting(), 1);
  await W.advance(11000);
  await ch.act({ action: 'restEnabled', on: false });
  await W.settle(200);
  assert.equal(resting(), 0);
  await ch.act({ action: 'safeMove', id: B, toAlwaysOn: false });
  await ch.store.save({ restEnabled: true, auto: { mode: 'off', fineSince: null } });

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

  // and the popup's move to Always on answers, without waiting for its report
  let answered = false;
  ch.act({ action: 'safeMove', id: A, toAlwaysOn: true }).then(() => { answered = true; });
  await W.settle(200);
  assert.deepEqual([answered, on[A]], [true, true]);

  // and Pause extensions off (a wake) and Cool Head's pause request answer, without waiting for their reports
  let off = false;
  ch.act({ action: 'restEnabled', on: false }).then(() => { off = true; });
  await W.settle(200);
  assert.deepEqual([off, on[B]], [true, true]);
  await ch.store.save({ restEnabled: true, auto: { mode: 'veryTight', fineSince: null } });
  let asked = null;
  ch.answerLinkRequest({ action: 'restExtensions' }).then((r) => { asked = r; });
  await W.settle(200);
  assert.equal(asked?.ok, true);
});
