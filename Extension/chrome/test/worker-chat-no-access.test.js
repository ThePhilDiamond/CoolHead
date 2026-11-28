// Gmail's Chat without access to all sites: every Gmail tab counts (Chat is on unless someone turned it off), until
// Gmail's settings are opened from the card; from then on only Gmail knows, so the card and Cool Head's count go.
// With access, Chat's own frame decides again. From the popup, a Gmail tab not counted is used before a new tab, and
// Gmail's own Chat page is never one.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { boot, pager } from './worker-days-link.mjs';

test('without site access, opening Gmail settings from the card hides it after; with access, the Chat frame decides', async () => {
  const b = await boot({ sites: false });
  const W = b.W;
  W.tab({ windowId: 1, active: true, url: 'https://news.example/' });
  const chatPage = W.tab({ windowId: 1, url: 'https://mail.google.com/chat/u/1/#chat/home', title: 'Chat' });
  const a0 = W.tab({ windowId: 1, url: 'https://mail.google.com/mail/u/0/#inbox', title: 'Inbox one' });
  const a1 = W.tab({ windowId: 1, url: 'https://mail.google.com/mail/u/1/#inbox', title: 'Inbox two' });
  const ch = await b.load();

  // Chat's own page is not a Gmail tab: two counted, not three
  assert.equal((await b.report()).chatTabs, 2);
  assert.match((await ch.viewFor()).gmailChat.line, /each of your 2 Gmail tabs/);

  const before = b.sent.length;
  await ch.act({ action: 'chatOpen' });
  assert.equal(W.byId(a0.id).url, 'https://mail.google.com/mail/u/0/#settings/chat');
  // Cool Head hears at once, without waiting for the next tick
  await W.advance(11000);
  assert.equal(b.sent.slice(before).filter((m) => m.type === 'report').at(-1)?.chatTabs, 0);
  assert.equal(W.byId(chatPage.id).url, 'https://mail.google.com/chat/u/1/#chat/home');
  assert.equal(W.local.chatOpened, true);
  assert.equal((await ch.viewFor()).gmailChat, null);
  assert.equal((await b.report()).chatTabs, 0);
  // and Cool Head's request opens nothing now
  W.byId(a0.id).url = 'https://mail.google.com/mail/u/0/#inbox';
  const ans = await ch.answerLinkRequest({ action: 'openChatSettings' });
  assert.deepEqual([ans.ok, W.byId(a0.id).url, W.byId(a1.id).url], [false, 'https://mail.google.com/mail/u/0/#inbox', 'https://mail.google.com/mail/u/1/#inbox']);

  // access given: the second account's Chat frame says it is there, and the card is back for it alone
  b.setSites(true);
  const page = pager(W);
  page(a1, { type: 'chat' }, 4, 'https://chat.google.com/u/1/frame');
  await W.settle(200);
  assert.match((await ch.viewFor()).gmailChat.line, /^Gmail loads Chat even if you never open it/);
  assert.equal((await b.report()).chatTabs, 1);
  await ch.act({ action: 'chatOpen' });
  assert.equal(W.byId(a1.id).url, 'https://mail.google.com/mail/u/1/#settings/chat');
});
