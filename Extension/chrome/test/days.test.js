// Tabs open for days, and Gmail's Chat (src/logic/days.js): which tabs the reload card offers, when the Chat card
// shows, where its button goes, and how both change the home screen's recommendation.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { reloadable, chatTabs, chatSettingsUrl, isGmail, originOf, DAY } from '../src/logic/days.js';
import { buildView, contextFrom, recommend } from '../src/logic/view.js';
import { LOCAL_DEFAULTS, SESSION_DEFAULTS } from '../src/store.js';
import * as W from '../src/logic/words.js';

const NOW = Date.UTC(2026, 10, 28, 12);
let id = 0;
const T = (over = {}) => ({ id: ++id, windowId: 1, index: id, title: `Page ${id}`, url: `https://site${id}.example/`, active: false, pinned: false,
  audible: false, discarded: false, status: 'complete', groupId: -1, autoDiscardable: true, lastAccessed: NOW - 3600e3, ...over });
const state = (over = {}) => ({ ...structuredClone(LOCAL_DEFAULTS), ...structuredClone(SESSION_DEFAULTS), ...over });
// when a tab's page started, as the worker keeps it: the time, and the origin the page said it from
const started = (t, at) => ({ at, origin: originOf(t.url) });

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
  const loadedAt = Object.fromEntries(tabs.map((t) => [t.id, started(t, old)]));
  Object.assign(loadedAt, { [six.id]: started(six, NOW - 6 * DAY - 5), [three.id]: started(three, NOW - 3.5 * DAY),
    [justUnder.id]: started(justUnder, NOW - 2 * DAY + 1), [exactly.id]: started(exactly, NOW - 2 * DAY) });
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
  const s2 = state({ loadedAt: { [quiet.id]: started(quiet, old) }, audibleAt: { [quiet.id]: NOW - 30e3 } });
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
  // only the part after "#" changes, so Gmail does not reload and the account stays however the address names it
  for (const [from, to] of [
    ['https://mail.google.com/mail/u/0/?tab=rm&ogbl#inbox', 'https://mail.google.com/mail/u/0/?tab=rm&ogbl#settings/chat'],
    ['https://mail.google.com/mail/?authuser=1#inbox', 'https://mail.google.com/mail/?authuser=1#settings/chat'],
    ['https://mail.google.com/mail/b/123456789/u/0/#inbox', 'https://mail.google.com/mail/b/123456789/u/0/#settings/chat'],
    ['https://mail.google.com/mail/u/2/', 'https://mail.google.com/mail/u/2/#settings/chat'],
  ]) assert.equal(chatSettingsUrl(from), to);
  // Gmail's own Chat page is not a Gmail tab: a new tab's address
  assert.equal(chatSettingsUrl('https://mail.google.com/chat/u/1/#chat/home'), 'https://mail.google.com/mail/#settings/chat');
});

test("a Gmail tab is Gmail's mail, never Chat's own page in Gmail or a lookalike", () => {
  for (const u of ['https://mail.google.com/mail/u/0/#inbox', 'https://mail.google.com/mail/', 'https://mail.google.com/mail', 'https://mail.google.com/mail/b/1/u/0/']) {
    assert.equal(isGmail(u), true, u);
  }
  for (const u of ['https://mail.google.com/chat/u/1/#chat/home', 'https://mail.google.com/', 'http://mail.google.com/mail/', 'https://mail.google.com.example.net/mail/',
    'https://mail.google.com/mailbox', 'https://chat.google.com/', '', 'not a url']) {
    assert.equal(isGmail(u), false, u);
  }
  // without site access the Chat page is not counted as a Gmail tab with Chat to turn off
  const chatPage = T({ url: 'https://mail.google.com/chat/u/1/#chat/home' });
  const inbox = T({ url: 'https://mail.google.com/mail/u/0/#inbox' });
  assert.deepEqual(chatTabs([chatPage, inbox], state(), false).map((t) => t.id), [inbox.id]);
});

test("without site access the Chat card goes once Gmail's settings were opened; with access, Chat's frame decides", () => {
  const g1 = T({ url: 'https://mail.google.com/mail/u/0/#inbox' });
  const g2 = T({ url: 'https://mail.google.com/mail/u/1/#inbox' });
  assert.deepEqual(chatTabs([g1, g2], state({ chatOpened: true }), false), []);
  assert.deepEqual(chatTabs([g1, g2], state({ chatOpened: false }), false).map((t) => t.id), [g1.id, g2.id]);
  // with access the flag is not read: the second account's Chat frame still counts
  assert.deepEqual(chatTabs([g1, g2], state({ chatOpened: true, chatTabs: { [g2.id]: NOW } }), true).map((t) => t.id), [g2.id]);
});

test("a tab's start counts only while it is on the origin its page said it from, and older ones come first", () => {
  const old = NOW - 3 * DAY;
  const moved = T({ url: 'https://forms.example/tax-form.pdf' });        // was on docs.example when it said
  const samePlace = T({ url: 'https://docs.example/plan?tab=2#notes' });  // same origin, another address
  const numberOnly = T({ url: 'https://news.example/' });                 // a start with no origin (as before 1.4.0's fix)
  const fileTab = T({ url: 'file:///Users/me/notes.html' });              // no origin of its own
  const s = state({ loadedAt: {
    [moved.id]: { at: old, origin: 'https://docs.example' },
    [samePlace.id]: { at: old, origin: 'https://docs.example' },
    [numberOnly.id]: old,
    [fileTab.id]: { at: old, origin: '' },
  } });
  const ctx = contextFrom(s, [moved, samePlace, numberOnly, fileTab], 1, NOW);
  assert.deepEqual(reloadable([moved, samePlace, numberOnly, fileTab], s, ctx, true).map((r) => r.id), [samePlace.id]);
  assert.equal(originOf('file:///Users/me/notes.html'), '');
  assert.equal(originOf('https://docs.example/plan#x'), 'https://docs.example');
  // oldest first, whatever order Chrome lists the tabs in
  const newer = T(); const older = T(); const oldest = T();
  const s2 = state({ loadedAt: { [newer.id]: started(newer, NOW - 2 * DAY), [older.id]: started(older, NOW - 4 * DAY), [oldest.id]: started(oldest, NOW - 8 * DAY) } });
  const tabs2 = [newer, older, oldest];
  assert.deepEqual(reloadable(tabs2, s2, contextFrom(s2, tabs2, 1, NOW), true).map((r) => [r.id, r.days]), [[oldest.id, 8], [older.id, 4], [newer.id, 2]]);
});

test('the tab in front of every window is never offered, a minimized one included, not only the window in use', () => {
  const inUse = T({ windowId: 1, active: true });
  const beside = T({ windowId: 2, active: true });
  const minimizedFront = T({ windowId: 3, active: true });
  const behind = T({ windowId: 2 });
  const tabs = [inUse, beside, minimizedFront, behind];
  const s = state({ loadedAt: Object.fromEntries(tabs.map((t) => [t.id, started(t, NOW - 5 * DAY)])) });
  const ctx = contextFrom(s, tabs, 1, NOW, [3]);
  assert.deepEqual(reloadable(tabs, s, ctx, true).map((r) => r.id), [behind.id]);
});

test('the home screen shows both cards, recommends the reload, and says "the only option that helps" only when it is', () => {
  const front = T({ active: true });
  const gmail = T({ url: 'https://mail.google.com/mail/u/0/#inbox', title: 'Inbox' });
  const s = state({ loadedAt: { [gmail.id]: started(gmail, NOW - 5 * DAY) } });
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
