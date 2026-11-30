// The popup's tools as the person uses them (popup/popup.js), through a stand-in page: what a tool did shows under the
// tools only while home shows and only the newest one; Undo goes by the worker's token; a tool runs once at a time;
// focus goes where the person can carry on. The worker's side is in worker-tools.test.js.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { H, root, say, key, click, flush, timers } from './popup-harness.mjs';

const { buildView } = await import('../src/logic/view.js');
const { LOCAL_DEFAULTS, SESSION_DEFAULTS } = await import('../src/store.js');
const { tab, NOW } = await import('./helpers.js');

function view() {
  const s = { ...structuredClone(LOCAL_DEFAULTS), ...structuredClone(SESSION_DEFAULTS), level: 'light', levelChosen: true, link: { status: 'notLinked' } };
  const v = buildView({ tabs: [tab({ active: true })], s, now: NOW, focusedWindowId: 1, isMac: true, memInfo: null, version: '1.0.0' });
  return Object.assign(v, { windows: { saved: [], others: [], granted: true, risky: [] }, migrate: { count: 0 }, merge: { others: [{ id: 2, title: 'Other', n: 3 }] } });
}
H.view = view();
await import('../popup/popup.js');
await flush();
const said = () => root.querySelector('.toolsaid')?.textContent ?? null;
const acts = (action) => H.sent.filter((m) => m.type === 'act' && m.action === action);
const focused = () => document.activeElement?.attrs?.['data-key'];
const byId = (id) => [...root.walk()].find((e) => e.attrs?.id === id) || null;
async function home() { if (!key('sleep-tab')) await click('tools'); }

test('a result shows under the tools with Undo, focus on Undo; Undo sends the token and goes back to the tool', async () => {
  await click('sleep-others');
  assert.equal(said(), `did sleepOthers${'Undo'}`);
  assert.equal(focused(), 'undo');
  await click('undo');
  assert.deepEqual(acts('undo').at(-1), { type: 'act', action: 'undo', token: 'token-sleepOthers' });
  assert.equal(said(), 'did undo', 'the undo said, with no Undo of its own');
  assert.equal(key('undo'), null);
  assert.equal(focused(), 'sleep-others', 'back on the tool that was undone');
});

test('a result that arrives after the person left home is said, not shown on the way back', async () => {
  await home();
  H.hold = [];
  await click('sleep-others');
  await click('protected');
  H.hold.shift()(); H.hold = null; await flush();
  await click('tools');
  assert.equal(said(), null);
  assert.equal(key('undo'), null);
});

test('a press while a tool is at work waits for it and is said, and a newer result replaces the older, with one timer', async () => {
  await home();
  H.hold = [];
  await click('sleep-others');
  const before = H.sent.length;
  await click('merge'); await click('merge-2');
  // the second press waited for the first: nothing new was sent while Sleep others was at work
  assert.equal(H.sent.length, before, 'Merge here waits for the tool at work');
  await flush();
  assert.equal(say.textContent, 'Still working on the last one.', 'and says so');
  H.hold.shift()(); H.hold = null; await flush();
  assert.equal(said(), `did sleepOthers${'Undo'}`);
  assert.ok(key('merge-2'), 'Merge, opened meanwhile, stays open');
  await click('merge-2');
  assert.equal(said(), `did merge${'Undo'}`, 'the newer result replaces the older');
  assert.equal(timers.filter((t) => t.live && t.ms === 60000).length, 1, 'one timer for the line');
});

test('a double press runs a tool once', async () => {
  await home();
  const n = acts('sleepOthers').length;
  H.hold = [];
  await click('sleep-others');
  await click('sleep-others');
  assert.equal(H.hold.length, 1);
  H.hold.shift()(); H.hold = null; await flush();
  assert.equal(acts('sleepOthers').length, n + 1);
});

test('the line goes after a minute; Start a session and back leaves neither the line nor Merge open', async () => {
  await home();
  await click('sleep-others');
  timers.filter((t) => t.live && t.ms === 60000).forEach((t) => { t.live = false; t.fn(); });
  assert.equal(said(), null, 'gone after a minute');
  await click('sleep-others');
  await click('merge');
  assert.ok(key('merge-cancel'));
  await click('start');
  await click('close-start');
  assert.equal(said(), null);
  assert.equal(key('merge-cancel'), null, 'Merge closed');
});

test('the corner icon opens Settings, and pressed in Settings stays there', async () => {
  await home();
  await click('link');
  assert.ok(byId('coolhead-card'));
  await click('link');
  assert.ok(byId('coolhead-card'), 'still in Settings');
  await click('tools');
});

test('during a session, the Session row brings its card into view, at the group\'s name while the save form shows', async () => {
  await home();
  const { buildView: bv } = await import('../src/logic/view.js');
  const s = { ...structuredClone(LOCAL_DEFAULTS), ...structuredClone(SESSION_DEFAULTS), level: 'light', levelChosen: true, session: { active: true, tabIds: [], startedAt: NOW - 60000 } };
  H.view = Object.assign(bv({ tabs: [tab({ active: true })], s, now: NOW, focusedWindowId: 1, isMac: true, memInfo: null, version: '1.0.0' }),
    { windows: { saved: [], others: [], granted: true, risky: [] }, migrate: { count: 0 }, merge: { others: [] } });
  await click('level-focus'); // any action brings the popup the worker's new view, here with the session on
  await click('start');
  assert.equal(document.activeElement?.attrs?.['data-key'], 'end');
  await click('end');
  await click('start');
  assert.equal(document.activeElement?.attrs?.['data-key'], 'group-name');
});
