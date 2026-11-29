// Reload tabs open for days, through the real worker: a start time counts only while the tab is on the origin its
// page said it from; the tab in front of every window stays; reloadOld checks site access itself and says it did not
// work when Chrome reloaded none; the report's count is 0 without access; and a page that reloads quickly keeps the
// start it said, so it is offered again days later.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { boot, pager, DAY } from './worker-days-link.mjs';

test('reload: origin, every window front, site access, failure, and the new page kept', async () => {
  const b = await boot({ sites: true });
  const W = b.W;
  b.W.win(2, 'normal', false);
  W.tab({ windowId: 1, active: true, url: 'https://news.example/' });
  const moved = W.tab({ windowId: 1, url: 'https://docs.example/plan', title: 'Plan' });
  const beside = W.tab({ windowId: 2, active: true, url: 'https://dashboard.example/', title: 'Dashboard' });
  const fast = W.tab({ windowId: 1, url: 'https://fast.example/', title: 'Fast' });
  const slow = W.tab({ windowId: 1, url: 'https://slow.example/a', title: 'Slow' });
  const ch = await b.load();
  const page = pager(W);
  const listed = async () => (await ch.viewFor()).reload?.items.map((x) => x.title) ?? [];
  for (const t of [moved, beside, fast, slow]) page(t, { type: 'loaded', at: W.clock() - 3 * DAY });
  await W.settle(200);
  // the start is kept with the origin the page said it from
  assert.deepEqual((await ch.store.load()).loadedAt[moved.id], { at: W.clock() - 3 * DAY, origin: 'https://docs.example' });
  // the tab in front of window 2 is never listed; the others are, oldest first
  assert.deepEqual(await listed(), ['Plan', 'Fast', 'Slow']);

  // the plan's tab goes on to a PDF on another site, which sends nothing: no longer offered, and never reloaded
  const m = W.byId(moved.id); m.url = 'https://forms.example/tax-form.pdf'; m.title = 'tax-form.pdf';
  W.fire('tabs.onUpdated', moved.id, { url: m.url }, { ...m });
  // the slow one moves within its own site: still the same page's origin
  W.byId(slow.id).url = 'https://slow.example/b#x';
  await W.settle(200);
  assert.deepEqual(await listed(), ['Fast', 'Slow']);

  // without site access: none in the report, and reloadOld reloads none, though the start times are still kept
  b.setSites(false);
  assert.equal((await b.report()).toReload, 0);
  W.calls.reload.length = 0;
  let ans = await ch.answerLinkRequest({ action: 'reloadOld' });
  assert.deepEqual([ans.ok, ans.count, W.calls.reload.length], [true, 0, 0]);
  b.setSites(true);
  assert.equal((await b.report()).toReload, 2);

  // Chrome refuses every reload: not done, and the card stays
  const reload = chrome.tabs.reload;
  chrome.tabs.reload = async () => { throw new Error('refused'); };
  ans = await ch.answerLinkRequest({ action: 'reloadOld' });
  assert.deepEqual([ans.ok, ans.count, ans.done], [false, 0, 'Chrome did not reload the tabs, so nothing changed.']);
  assert.deepEqual(await listed(), ['Fast', 'Slow']);

  // the fast tab's new page says when it started before the slow tab's reload answers: that start stays
  chrome.tabs.reload = async (id) => {
    await reload(id);
    if (id === fast.id) { page(fast, { type: 'loaded', at: Date.now() }); return; }
    for (let i = 0; i < 5; i++) await new Promise((r) => setImmediate(r));
  };
  ans = await ch.answerLinkRequest({ action: 'reloadOld' });
  assert.deepEqual([ans.ok, ans.count], [true, 2]);
  await W.settle(200);
  const s = await ch.store.load();
  assert.equal(s.loadedAt[fast.id]?.at, W.clock());
  assert.equal(slow.id in s.loadedAt, false);
  await W.advance(3 * DAY);
  assert.deepEqual(await listed(), ['Fast']);
});
