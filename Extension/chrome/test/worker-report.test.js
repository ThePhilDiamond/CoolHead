// The report the worker sends Cool Head, through the real worker: the groups it would fold and whether it can see
// unsent typing are in it, by the same rules as the press and the Settings switch.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { install, loadWorker } from './fake-chrome.mjs';

test('the report carries the groups to fold and whether typing is checked', async () => {
  const W = install({ inPlace: true });
  W.win(1, 'normal', true);
  W.tab({ windowId: 1, active: true });
  // a group whose one tab was last used two days ago, open and loaded: one to fold
  W.tab({ windowId: 1, groupId: 9, lastAccessed: W.clock() - 2 * 86400e3 });
  chrome.tabGroups.query = async () => [{ id: 9, collapsed: false }];
  const ch = await loadWorker(W);
  const sent = [];
  ch.link.status = 'linked';
  ch.link.post = (m) => { sent.push(m); return true; };

  await ch.sweep();
  const r = sent.filter((m) => m.type === 'report').at(-1);
  assert.ok(r, 'a report was sent');
  assert.equal(r.groupsToFold, 1);
  // no access to all sites in this Chrome, so typing can't be seen, and the report says so
  assert.equal(r.checksTyping, false);

  // with access, it says it can see typing
  chrome.permissions.contains = async () => true;
  await ch.store.save({ lastReport: null, lastReportAt: 0 });
  await ch.sweep();
  assert.equal(sent.filter((m) => m.type === 'report').at(-1).checksTyping, true);
});
