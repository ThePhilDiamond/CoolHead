// What Cool Head's card asks, answered through the real worker: sleeping waits while Chrome is offline with the hold
// on, opening the extensions list says what it opened, "I use Chat" is kept as the popup keeps it, and folding with no
// groups says there are none.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { install, loadWorker } from './fake-chrome.mjs';

test('the requests from Cool Head that sleep, open, keep, and fold say what happened', async () => {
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
  // with the hold off, it sleeps offline too, as the person chose
  await ch.store.save({ offlineHold: false });
  const anyway = await ch.answerLinkRequest({ action: 'sleepHidden' });
  assert.deepEqual([anyway.ok, anyway.count], [true, 1]);
  Object.defineProperty(globalThis, 'navigator', { value: { onLine: true }, configurable: true });

  // the extensions list: a sentence, never an empty note on Cool Head's card
  const list = await ch.answerLinkRequest({ action: 'openExtensionsList' });
  assert.equal(list.ok, true);
  assert.equal(list.done, 'Opened the list of extensions in Cool Head for Chrome, where you choose which pause when memory is very tight.');

  // I use Chat, from Cool Head: the same setting as the popup's button
  const kept = await ch.answerLinkRequest({ action: 'keepChat' });
  assert.deepEqual([kept.ok, kept.done], [true, 'Cool Head for Chrome will not suggest turning off Chat in Gmail again.']);
  assert.equal((await ch.store.load()).chatKept, true);

  // fold with no groups at all: says there are none, not that each was used today
  const none = await ch.answerLinkRequest({ action: 'hideUnusedGroups' });
  assert.deepEqual([none.ok, none.count, none.done], [true, 0, 'No tab groups are open, so there was nothing to fold.']);
  // one group, used today: the sentence for that
  W.tab({ windowId: 1, groupId: 7, lastAccessed: W.clock() - 60e3 });
  chrome.tabGroups.query = async () => [{ id: 7, collapsed: false }];
  const used = await ch.answerLinkRequest({ action: 'hideUnusedGroups' });
  assert.equal(used.done, "No tab groups to fold: you've used each one today.");
});
