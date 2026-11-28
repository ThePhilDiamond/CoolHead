// Tabs open for days, and Gmail's Chat (src/logic/days.js): which tabs the reload card offers, when the Chat card
// shows, where its button goes, and how both change the home screen's recommendation.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { reloadable, chatTabs, chatSettingsUrl, DAY } from '../src/logic/days.js';
import { buildView, contextFrom, recommend } from '../src/logic/view.js';
import { LOCAL_DEFAULTS, SESSION_DEFAULTS } from '../src/store.js';
import * as W from '../src/logic/words.js';

const NOW = Date.UTC(2026, 10, 28, 12);
let id = 0;
const T = (over = {}) => ({ id: ++id, windowId: 1, index: id, title: `Page ${id}`, url: `https://site${id}.example/`, active: false, pinned: false,
  audible: false, discarded: false, status: 'complete', groupId: -1, autoDiscardable: true, lastAccessed: NOW - 3600e3, ...over });
const state = (over = {}) => ({ ...structuredClone(LOCAL_DEFAULTS), ...structuredClone(SESSION_DEFAULTS), ...over });

test('the reload card offers awake tabs loaded 2 days ago or more, oldest first, never one that would lose something', () => {
  const front = T({ active: true });
  const six = T({ title: 'Inbox' });
  const three = T({ title: 'Calendar', pinned: true });     // pinned: a reload costs nothing, so it counts
  const justUnder = T();
  const exactly = T();
  const asleep = T({ discarded: true });
  const unloaded = T({ status: 'unloaded' });
  const typing = T(); const call = T(); const sound = T({ audible: true }); const screen = T(); const session = T();
  const unknown = T();                                       // no start time known: never offered
  const tabs = [front, six, three, justUnder, exactly, asleep, unloaded, typing, call, sound, screen, session, unknown];
  const old = NOW - 9 * DAY;
  const loadedAt = Object.fromEntries(tabs.map((t) => [t.id, old]));
  Object.assign(loadedAt, { [six.id]: NOW - 6 * DAY - 5, [three.id]: NOW - 3.5 * DAY, [justUnder.id]: NOW - 2 * DAY + 1, [exactly.id]: NOW - 2 * DAY });
  delete loadedAt[unknown.id];
  const s = state({
    loadedAt, typing: { [typing.id]: { 0: true } },
    media: { [call.id]: { 0: { call: true, screen: false } }, [screen.id]: { 2: { call: false, screen: true } } },
    session: { active: true, tabIds: [session.id, front.id] },
  });
  const ctx = contextFrom(s, tabs, 1, NOW);
  const rows = reloadable(tabs, s, ctx, true);
  assert.deepEqual(rows.map((r) => [r.id, r.days]), [[six.id, 6], [three.id, 3], [exactly.id, 2]]);
  // without site access nothing is known about typing or when a page started, so nothing is offered
  assert.deepEqual(reloadable(tabs, s, ctx, false), []);
  // a sound that stopped a moment ago still holds the tab, as for sleeping
  const quiet = T();
  const s2 = state({ loadedAt: { [quiet.id]: old }, audibleAt: { [quiet.id]: NOW - 30e3 } });
  assert.deepEqual(reloadable([quiet], s2, contextFrom(s2, [quiet], 1, NOW), true), []);
});

test('the Chat card counts Gmail tabs with Chat, all Gmail tabs without site access, and none once you use Chat', () => {
  const g1 = T({ url: 'https://mail.google.com/mail/u/0/#inbox' });
  const g2 = T({ url: 'https://mail.google.com/mail/u/1/#inbox' });
  const gAsleep = T({ url: 'https://mail.google.com/mail/u/2/#inbox', discarded: true });
  const notGmail = T({ url: 'https://mail.example.com/mail/u/0/' });
  const lookalike = T({ url: 'https://mail.google.com.example.net/' });
  const tabs = [g1, g2, gAsleep, notGmail, lookalike];
  const seen = state({ chatTabs: { [g2.id]: true, [notGmail.id]: true } });
  assert.deepEqual(chatTabs(tabs, seen, true).map((t) => t.id), [g2.id]);
  assert.deepEqual(chatTabs(tabs, state(), false).map((t) => t.id), [g1.id, g2.id]);
  assert.deepEqual(chatTabs(tabs, state({ chatKept: true }), false), []);
  assert.deepEqual(chatTabs(tabs, { ...seen, chatKept: true }, true), []);
  assert.deepEqual(chatTabs(tabs, state(), true), []);         // with access and no Chat frame seen: Chat is off
});

test("the Chat card's button opens Gmail's Chat and Meet settings for the same account", () => {
  assert.equal(chatSettingsUrl('https://mail.google.com/mail/u/1/#inbox/FMfcg'), 'https://mail.google.com/mail/u/1/#settings/chat');
  assert.equal(chatSettingsUrl('https://mail.google.com/mail/#inbox'), 'https://mail.google.com/mail/#settings/chat');
  assert.equal(chatSettingsUrl(''), 'https://mail.google.com/mail/#settings/chat');
  assert.equal(chatSettingsUrl('https://evil.example/mail/u/3/'), 'https://mail.google.com/mail/#settings/chat');
});

test('the home screen shows both cards, recommends the reload, and says "the only option that helps" only when it is', () => {
  const front = T({ active: true });
  const gmail = T({ url: 'https://mail.google.com/mail/u/0/#inbox', title: 'Inbox' });
  const s = state({ loadedAt: { [gmail.id]: NOW - 5 * DAY } });
  const v = buildView({ tabs: [front, gmail], s, now: NOW, focusedWindowId: 1, isMac: true, memInfo: null, version: '1.4.0',
    sitesGranted: false, managementGranted: false, shortcuts: {}, online: true });
  // without site access: the Chat card (Gmail is open), and no reload card
  assert.equal(v.reload, null);
  assert.equal(v.gmailChat.title, 'Chat in Gmail uses about 300 MB');
  const granted = buildView({ tabs: [front, gmail], s: { ...s, chatTabs: { [gmail.id]: true } }, now: NOW, focusedWindowId: 1, isMac: true, memInfo: null,
    version: '1.4.0', sitesGranted: true, managementGranted: false, shortcuts: {}, online: true });
  assert.equal(granted.reload.title, 'A tab loaded days ago');
  assert.deepEqual(granted.reload.items.map((x) => [x.title, x.why]), [['Inbox', '5 days']]);
  assert.equal(granted.reload.button, 'Reload 1 tab');
  assert.equal(granted.recommended.id, 'reload');
  // the reason: only when nothing else helps now
  assert.equal(recommend({ reload: true, chat: false, extRec: true }).why, W.recommendsLine(W.REC_REASON.onlyHelps));
  assert.equal(recommend({ reload: true, chat: true, extRec: true }).why, W.recommendsLine(null));
  assert.equal(recommend({ duplicates: { frees: 1 }, reload: true, extRec: true }).why, W.recommendsLine(null));
  assert.equal(recommend({ duplicates: { frees: 1 }, chat: true, extRec: true }).why, W.recommendsLine(null));
  assert.equal(recommend({ duplicates: { frees: 1 }, extRec: true }).why, W.recommendsLine(W.REC_REASON.onlyHelps));
  // Gmail's Chat is a step in Gmail, never the blue button
  assert.equal(recommend({ chat: true, extRec: false }).id, 'start');
});
