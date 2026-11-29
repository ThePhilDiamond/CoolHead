// What Cool Head's card asks, answered through the real worker: sleeping, folding, and reloading wait while Chrome is
// offline with the hold on, opening the extensions list says what it opened, and folding with no groups says there
// are none.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { install, loadWorker } from './fake-chrome.mjs';

test('the requests from Cool Head that sleep, fold, reload, and open say what happened', async () => {
  const W = install({ inPlace: true });
  W.win(1, 'normal', true);
  W.tab({ windowId: 1, active: true });
  const hidden = W.tab({ windowId: 1, lastAccessed: W.clock() - 3600e3 });
  const ch = await loadWorker(W);

  // offline, with the hold on (the default): nothing sleeps, and the answer says why and where to change it
  Object.defineProperty(globalThis, 'navigator', { value: { onLine: false }, configurable: true });
  const off = await ch.answerLinkRequest({ action: 'sleepHidden' });
  assert.deepEqual([off.ok, off.count], [false, 0]);
  assert.match(off.done, /^Chrome is offline, so no tabs were put to sleep/);
  assert.equal(W.byId(hidden.id).discarded, false);
  // folding and reloading wait too: folding sleeps tabs, and a reloaded tab could not load
  const fold = await ch.answerLinkRequest({ action: 'hideUnusedGroups' });
  assert.deepEqual([fold.ok, fold.count], [false, 0]);
  assert.match(fold.done, /^Chrome is offline, so no tabs were put to sleep/);
  const reload = await ch.answerLinkRequest({ action: 'reloadOld' });
  assert.deepEqual([reload.ok, reload.count], [false, 0]);
  assert.match(reload.done, /^Chrome is offline, so no tabs were reloaded/);
  // with the hold off, it sleeps offline too, as the person chose
  await ch.store.save({ offlineHold: false });
  const anyway = await ch.answerLinkRequest({ action: 'sleepHidden' });
  assert.deepEqual([anyway.ok, anyway.count], [true, 1]);
  Object.defineProperty(globalThis, 'navigator', { value: { onLine: true }, configurable: true });

  // the extensions list: a sentence, never an empty note on Cool Head's card
  const list = await ch.answerLinkRequest({ action: 'openExtensionsList' });
  assert.equal(list.ok, true);
  assert.equal(list.done, 'Opened the list of extensions in Cool Head for Chrome, where you choose which pause when memory is very tight.');


  // fold with no groups at all: says there are none, not that each was used today
  const none = await ch.answerLinkRequest({ action: 'hideUnusedGroups' });
  assert.deepEqual([none.ok, none.count, none.done], [true, 0, 'No tab groups are open, so there was nothing to fold.']);
  // one group, used today: the sentence for that
  W.tab({ windowId: 1, groupId: 7, lastAccessed: W.clock() - 60e3 });
  chrome.tabGroups.query = async () => [{ id: 7, collapsed: false }];
  const used = await ch.answerLinkRequest({ action: 'hideUnusedGroups' });
  assert.equal(used.done, "No tab groups to fold: you've used each one today.");
});

test('the keyboard shortcuts sleep nothing while Chrome is offline with the hold on', async () => {
  const W = install({ inPlace: true });
  W.win(1, 'normal', true);
  const front = W.tab({ windowId: 1, active: true });
  const other = W.tab({ windowId: 1, lastAccessed: W.clock() - 3600e3 });
  await loadWorker(W);
  Object.defineProperty(globalThis, 'navigator', { value: { onLine: false }, configurable: true });
  await W.fire('commands.onCommand', 'sleep-others', W.byId(front.id));
  await W.fire('commands.onCommand', 'sleep-tab', W.byId(front.id));
  await W.settle(200);
  assert.deepEqual([W.byId(front.id).discarded, W.byId(other.id).discarded], [false, false]);
  Object.defineProperty(globalThis, 'navigator', { value: { onLine: true }, configurable: true });
});
