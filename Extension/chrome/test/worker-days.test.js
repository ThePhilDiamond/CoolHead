// Tabs open for days, and Gmail's Chat, through the real worker: pages say when they started and whether Chat is
// there (checked against Chrome's own sender), closing or sleeping a tab forgets both, the reload and Chat buttons
// do what they say from the popup and from Cool Head's card, and the report counts both for Cool Head.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { install, loadWorker } from './fake-chrome.mjs';

const DAY = 24 * 3600e3;

test('pages report their start and Chat; the reload and Chat buttons work from the popup and from Cool Head', async () => {
  const W = install({ inPlace: true });
  W.win(1, 'normal', true);
  const front = W.tab({ windowId: 1, active: true });
  const gmail = W.tab({ windowId: 1, url: 'https://mail.google.com/mail/u/1/#inbox', title: 'Inbox' });
  const old = W.tab({ windowId: 1, url: 'https://docs.example/plan', title: 'Plan' });
  const typing = W.tab({ windowId: 1, url: 'https://docs.example/form', title: 'Form' });
  chrome.permissions.contains = async () => true;
  // a link to Cool Head, recording what the extension sends
  const sent = [];
  const listeners = { message: [] };
  chrome.runtime.connectNative = () => ({
    onMessage: { addListener: (f) => listeners.message.push(f) }, onDisconnect: { addListener: () => {} },
    postMessage: (m) => sent.push(m), disconnect: () => {},
  });
  const ch = await loadWorker(W);
  for (const f of listeners.message) f({ type: 'link', app: 'running' });
  await W.settle(200);
  const page = (tab, m, frameId = 0, url = tab.url) => W.fire('runtime.onMessage', m, { id: 'fakeextid', tab: { ...tab }, frameId, url }, () => {});

  // each page says when it started; a typing page also has typing not sent
  const start = W.clock() - 3 * DAY;
  for (const t of [gmail, old, typing]) page(t, { type: 'loaded', at: start });
  page(typing, { type: 'typing', dirty: true });
  page(front, { type: 'loaded', at: start });
  await W.settle(200);
  // Chat: only from a frame of chat.google.com inside a Gmail tab, as Chrome names the sender
  page(old, { type: 'chat' }, 3, 'https://chat.google.com/frame');             // not a Gmail tab
  page(gmail, { type: 'chat' }, 0, 'https://chat.google.com/frame');           // the top frame is Gmail itself
  page(gmail, { type: 'chat' }, 3, 'https://evil.example/');                   // not Chat's address
  await W.settle(200);
  assert.equal((await ch.viewFor()).gmailChat, null);
  page(gmail, { type: 'chat' }, 3, 'https://chat.google.com/u/1/frame');
  // a start time from the future is not kept, nor one from a frame below the top
  page(old, { type: 'loaded', at: W.clock() + 3 * DAY });
  page(old, { type: 'loaded', at: W.clock() }, 2);
  await W.settle(200);

  const v = await ch.viewFor();
  assert.deepEqual(v.reload.items.map((x) => x.title), ['Inbox', 'Plan']);   // not the tab in front, not the typing one
  assert.equal(v.gmailChat.title, 'Chat in Gmail uses about 300 MB');
  assert.equal(v.recommended.id, 'reload');

  // the report counts both, for Cool Head's card
  W.fire('alarms.onAlarm', { name: 'tick' }); await W.settle(200);
  await W.advance(11000);
  const r = sent.filter((m) => m.type === 'report').at(-1);
  assert.deepEqual([r.toReload, r.chatTabs], [2, 1]);

  // Open Gmail's settings: the Gmail tab with Chat goes to Chat and Meet for its own account, and comes forward
  assert.equal(await ch.act({ action: 'chatOpen' }), "Opened Gmail's settings at Chat and Meet. Turn Chat off there if you do not use it.");
  assert.equal(W.byId(gmail.id).url, 'https://mail.google.com/mail/u/1/#settings/chat');
  assert.equal(W.byId(gmail.id).active, true);

  // Reload: Gmail is the tab in front now, so it stays; the tab that was in front before, open 3 days, and Plan
  // reload, and the card goes at once rather than waiting for the new pages to report
  W.calls.reload.length = 0;
  const said = await ch.act({ action: 'reloadOld' });
  assert.equal(said, 'Reloaded 2 tabs open for days.');
  assert.deepEqual(W.calls.reload.map((c) => c.id).sort(), [front.id, old.id].sort());
  assert.equal((await ch.viewFor()).reload, null);
  // asked again from Cool Head's card with nothing left: an answer saying so
  const again = await ch.answerLinkRequest({ action: 'reloadOld' });
  assert.deepEqual([again.ok, again.count], [true, 0]);
  assert.match(again.done, /^No tabs to reload/);

  // the new Gmail page has no Chat frame yet: the card goes until its Chat frame says it is there
  page(gmail, { type: 'loaded', at: W.clock() });
  await W.settle(200);
  assert.equal((await ch.viewFor()).gmailChat, null);
  page(gmail, { type: 'chat' }, 4, 'https://chat.google.com/u/1/frame');
  await W.settle(200);
  assert.ok((await ch.viewFor()).gmailChat);
  // asked from Cool Head's card
  const opened = await ch.answerLinkRequest({ action: 'openChatSettings' });
  assert.equal(opened.ok, true);

  // a profile without Gmail, asked by Cool Head (which asks every profile), opens nothing
  const created = [];
  chrome.tabs.create = async (p) => { created.push(p); return { id: 9999, windowId: 1 }; };
  W.fire('tabs.onRemoved', gmail.id, { windowId: 1, isWindowClosing: false });
  const gone = W.tabs().filter((t) => t.id !== gmail.id);
  W.tabs().length = 0; W.tabs().push(...gone);
  await W.settle(200);
  const none = await ch.answerLinkRequest({ action: 'openChatSettings' });
  assert.deepEqual([none.ok, created.length], [false, 0]);
  // from the popup, with no Gmail tab, it opens one
  await ch.act({ action: 'chatOpen' });
  assert.deepEqual(created.map((p) => p.url), ['https://mail.google.com/mail/#settings/chat']);
  // Gmail back, its page and Chat reporting again: the card is there
  W.tabs().push(gmail);
  page(gmail, { type: 'loaded', at: W.clock() });
  page(gmail, { type: 'chat' }, 4, 'https://chat.google.com/u/1/frame');
  await W.settle(200);
  assert.ok((await ch.viewFor()).gmailChat);

  // I use Chat: the card goes for good
  await ch.act({ action: 'chatKeep' });
  assert.equal((await ch.viewFor()).gmailChat, null);
  assert.equal(W.local.chatKept, true);

  // a tab that sleeps, or closes, forgets when its page started and its Chat
  await ch.store.save({ chatKept: false });
  page(old, { type: 'loaded', at: W.clock() - 5 * DAY });
  await W.settle(200);
  W.byId(old.id).discarded = true;
  W.fire('tabs.onUpdated', old.id, { discarded: true }, { ...W.byId(old.id) });
  W.fire('tabs.onRemoved', gmail.id, { windowId: 1, isWindowClosing: false });
  await W.settle(200);
  const s = await ch.store.load();
  assert.equal(old.id in s.loadedAt, false);
  assert.equal(gmail.id in s.loadedAt, false);
  assert.equal(gmail.id in s.chatTabs, false);
});
