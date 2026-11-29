// Gmail's Chat asked for by Cool Head (which asks every linked profile): only a profile whose own report counts a
// Gmail tab with Chat acts; a Gmail tab with a call, screen sharing, or typing not sent is left as it is; only the
// part of the address after "#" changes, so the account and query stay and Gmail does not reload; Chrome's window
// comes forward; and "I use Chat" holds for Cool Head's request too.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { boot, pager } from './worker-days-link.mjs';
import * as WORDS from '../src/logic/words.js';

test("Cool Head's Chat request acts only where this profile counts Chat, and never on a tab it could cost", async () => {
  const b = await boot({ sites: true });
  const W = b.W;
  const front = W.tab({ windowId: 1, active: true, url: 'https://news.example/' });
  const inbox = 'https://mail.google.com/mail/u/0/?tab=rm&ogbl#inbox';
  const gmail = W.tab({ windowId: 1, url: inbox, title: 'Inbox' });
  const ch = await b.load();
  const page = pager(W);
  page(gmail, { type: 'loaded', at: W.clock() - 3600e3 });
  await W.settle(200);

  // with access and no Chat frame (Chat is off): this profile counts 0, and does nothing
  assert.equal((await b.report()).chatTabs, 0);
  let ans = await ch.answerLinkRequest({ action: 'openChatSettings' });
  assert.deepEqual([ans.ok, ans.done], [false, '']);
  assert.deepEqual([W.byId(gmail.id).url, W.byId(gmail.id).active, W.byId(front.id).active], [inbox, false, true]);

  // Chat's frame says it is there; then a call in Chat: left as it is, with a sentence saying why
  page(gmail, { type: 'chat' }, 5, 'https://chat.google.com/u/0/frame');
  await W.settle(200);
  assert.equal((await b.report()).chatTabs, 1);
  page(gmail, { type: 'media', call: true, screen: false }, 5, 'https://chat.google.com/u/0/frame');
  await W.settle(200);
  ans = await ch.answerLinkRequest({ action: 'openChatSettings' });
  assert.deepEqual([ans.ok, ans.done, W.byId(gmail.id).url], [false, WORDS.DONE.chatHeld, inbox]);
  page(gmail, { type: 'media', call: false, screen: false }, 5, 'https://chat.google.com/u/0/frame');
  // screen sharing, and typing not sent, too
  page(gmail, { type: 'media', call: false, screen: true }, 0);
  await W.settle(200);
  ans = await ch.answerLinkRequest({ action: 'openChatSettings' });
  assert.deepEqual([ans.ok, W.byId(gmail.id).url], [false, inbox]);
  page(gmail, { type: 'media', call: false, screen: false }, 0);
  page(gmail, { type: 'typing', dirty: true });
  await W.settle(200);
  ans = await ch.answerLinkRequest({ action: 'openChatSettings' });
  assert.deepEqual([ans.ok, W.byId(gmail.id).url], [false, inbox]);
  page(gmail, { type: 'typing', dirty: false });
  await W.settle(200);

  // nothing to lose: only the part after "#" changes, the tab comes to the front, and Chrome's window forward
  ans = await ch.answerLinkRequest({ action: 'openChatSettings' });
  assert.equal(ans.ok, true);
  assert.equal(W.byId(gmail.id).url, 'https://mail.google.com/mail/u/0/?tab=rm&ogbl#settings/chat');
  assert.equal(W.byId(gmail.id).active, true);
  assert.deepEqual(b.focused, [1]);

  // "I use Chat": Cool Head's request opens nothing either
  W.byId(gmail.id).url = inbox;
  await ch.act({ action: 'chatKeep' });
  assert.equal((await b.report()).chatTabs, 0);
  ans = await ch.answerLinkRequest({ action: 'openChatSettings' });
  assert.deepEqual([ans.ok, ans.done, W.byId(gmail.id).url], [false, '', inbox]);
});
