// A Chat frame's report is about the page it is in: a later "loaded" from the same page (frames report in any order
// when typing.js is injected again after an update) leaves it, and only a page that started after the report clears
// it. A new page whose Chat frame reports before its top frame keeps its Chat too. Sleeping forgets it.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { boot, pager } from './worker-days-link.mjs';

test("Chat stays through its own page's late start report, and goes with a newer page", async () => {
  const b = await boot({ sites: true });
  const W = b.W;
  W.tab({ windowId: 1, active: true, url: 'https://news.example/' });
  const gmail = W.tab({ windowId: 1, url: 'https://mail.google.com/mail/u/0/#inbox', title: 'Inbox' });
  const ch = await b.load();
  const page = pager(W);
  const card = async () => Boolean((await ch.viewFor()).gmailChat);

  // injected again: the Chat frame answers first, then the top frame says the page started an hour ago
  page(gmail, { type: 'chat' }, 5, 'https://chat.google.com/u/0/frame');
  await W.settle(100);
  page(gmail, { type: 'loaded', at: W.clock() - 3600e3 });
  await W.settle(200);
  assert.equal(await card(), true);

  // Gmail reloads: the new page's Chat frame reports before its top frame does, so the report on record is the new
  // page's, not the old one's, and the new page's start keeps it
  await W.advance(60e3);
  const startedAt = W.clock();
  await W.advance(2e3);
  page(gmail, { type: 'chat' }, 6, 'https://chat.google.com/u/0/frame');
  await W.settle(100);
  page(gmail, { type: 'loaded', at: startedAt });
  await W.settle(200);
  assert.equal(await card(), true);

  // Gmail reloads with Chat off: a page that started after the report, with no Chat frame
  await W.advance(60e3);
  page(gmail, { type: 'loaded', at: W.clock() });
  await W.settle(200);
  assert.equal(await card(), false);

  // a tab that sleeps forgets its Chat
  page(gmail, { type: 'chat' }, 7, 'https://chat.google.com/u/0/frame');
  await W.settle(100);
  assert.equal(await card(), true);
  W.byId(gmail.id).discarded = true; W.byId(gmail.id).status = 'unloaded';
  W.fire('tabs.onUpdated', gmail.id, { discarded: true }, { ...W.byId(gmail.id) });
  await W.settle(200);
  const s = await ch.store.load();
  assert.equal(gmail.id in s.chatTabs, false);
});
