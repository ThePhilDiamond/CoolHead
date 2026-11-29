// The report's duplicatesAwake: the copies Close duplicates would close whose page is loaded, so Cool Head offers it
// only when it frees memory, as the popup tags it Helps only then. duplicates still counts every copy.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { boot } from './worker-days-link.mjs';

test('a sleeping copy counts in duplicates, not in duplicatesAwake; an awake one in both', async () => {
  const b = await boot({ sites: true });
  const W = b.W;
  W.tab({ windowId: 1, active: true, url: 'https://news.example/' });
  W.tab({ windowId: 1, url: 'https://docs.example/a', title: 'A', lastAccessed: W.clock() - 60e3 });
  const copy = W.tab({ windowId: 1, url: 'https://docs.example/a', title: 'A', discarded: true, status: 'unloaded' });
  const ch = await b.load();
  let r = await b.report();
  assert.deepEqual([r.duplicates, r.duplicatesAwake, (await ch.viewFor()).dupsFrees], [1, 0, false]);
  W.byId(copy.id).discarded = false; W.byId(copy.id).status = 'complete';
  W.fire('tabs.onUpdated', copy.id, { discarded: false }, { ...W.byId(copy.id) });
  await W.settle(200);
  r = await b.report();
  assert.deepEqual([r.duplicates, r.duplicatesAwake, (await ch.viewFor()).dupsFrees], [1, 1, true]);
});
