// The Chat card's button from the popup: a Gmail tab already open is used, even one not counted, and a new tab opens
// at Gmail's settings only when no Gmail tab is; Gmail's own Chat page (mail.google.com/chat/) is never one.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { boot } from './worker-days-link.mjs';

test("from the popup: an open Gmail tab before a new one, and Gmail's Chat page is not a Gmail tab", async () => {
  const b = await boot({ sites: true });
  const W = b.W;
  W.tab({ windowId: 1, active: true, url: 'https://news.example/' });
  const chatPage = W.tab({ windowId: 1, url: 'https://mail.google.com/chat/u/1/#chat/home', title: 'Chat' });
  const created = [];
  chrome.tabs.create = async (p) => { created.push(p.url); return { id: 9999, windowId: 1 }; };
  const ch = await b.load();

  await ch.act({ action: 'chatOpen' });
  assert.deepEqual(created, ['https://mail.google.com/mail/#settings/chat']);
  assert.equal(W.byId(chatPage.id).url, 'https://mail.google.com/chat/u/1/#chat/home');

  // Gmail tabs open, though no Chat frame was seen in them: one of them, for its account, and no new tab; an awake one
  // before one asleep, which would have to load
  const asleep = W.tab({ windowId: 1, url: 'https://mail.google.com/mail/u/2/#inbox', title: 'Inbox two', discarded: true, status: 'unloaded' });
  const gmail = W.tab({ windowId: 1, url: 'https://mail.google.com/mail/u/3/?ogbl#inbox', title: 'Inbox' });
  await ch.act({ action: 'chatOpen' });
  assert.equal(W.byId(gmail.id).url, 'https://mail.google.com/mail/u/3/?ogbl#settings/chat');
  assert.equal(W.byId(asleep.id).url, 'https://mail.google.com/mail/u/2/#inbox');
  assert.equal(created.length, 1);
});
