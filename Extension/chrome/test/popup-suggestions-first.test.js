// The suggestions row on Tools (popup/render.js, home): above the tools list when there are suggestions, however many;
// with none, no row and the tools list first; and above the tools with a session card showing (which stays below the
// tools) and with Merge open. The row's size and margins, closed and open, are measured in merge-layout.test.js.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { H, root, key, click, flush, timers } from './popup-harness.mjs';

const { buildView } = await import('../src/logic/view.js');
const { LOCAL_DEFAULTS, SESSION_DEFAULTS } = await import('../src/store.js');
const { tab, NOW, MIN } = await import('./helpers.js');
const W = await import('../src/logic/words.js');

let k = 0;
const dupPair = () => { const u = `https://x.example/${k++}`; return [tab({ url: u, title: 'A', lastAccessed: NOW - MIN }), tab({ url: u, title: 'A' })]; };
// 1 suggestion: duplicates (extensions card dismissed); 2: with the extensions card too; none: a calm window
function view({ suggestions = 1, session = false } = {}) {
  const s = { ...structuredClone(LOCAL_DEFAULTS), ...structuredClone(SESSION_DEFAULTS), level: 'light', levelChosen: true, link: { status: 'notLinked' }, extRecDismissed: suggestions < 2 };
  if (session) s.session = { active: true, tabIds: [], startedAt: NOW - MIN };
  const tabs = suggestions ? dupPair() : [tab({ active: true })];
  const v = buildView({ tabs, s, now: NOW, focusedWindowId: 1, isMac: true, memInfo: null, version: '1.0.0' });
  return Object.assign(v, { windows: { saved: [], others: [], granted: true, risky: [], tabsHere: 3, defaultWords: 'x', day: '1 December 2026' }, migrate: { count: 0 }, merge: { others: [{ id: 2, title: 'Other', n: 3 }] } });
}
H.view = view();
await import('../popup/popup.js');
await flush();
const show = async (v) => { H.view = v; H.storageChanged(); await flush(); await new Promise((r) => setTimeout(r, 300)); };
// what the middle holds, in order, by what each is (the first is the note about getting Cool Head, shown while not linked)
const order = () => root.querySelector('main').children.map((c) => (c.attrs['data-key'] === 'suggestions' ? 'suggestions' : c.className.split(/\s+/).includes('lcard') ? 'tools' : c.className.split(/\s+/).includes('session') ? 'session' : c.className.split(/\s+/)[0] || 'notice'));

test('with a suggestion, its row is above the tools list, and says how many', async () => {
  await show(view({ suggestions: 1 }));
  assert.equal(view({ suggestions: 1 }).suggestions.count, 1);
  assert.deepEqual(order(), ['notice', 'suggestions', 'tools']);
  assert.match(key('suggestions').textContent, new RegExp(W.suggestions(1)));
});

test('with several, still one row, above the tools', async () => {
  const v = view({ suggestions: 2 });
  assert.ok(v.suggestions.count > 1, 'several suggestions');
  await show(v);
  assert.deepEqual(order(), ['notice', 'suggestions', 'tools']);
  assert.match(key('suggestions').textContent, new RegExp(W.suggestions(v.suggestions.count)));
});

test('with none there is no row, and the tools list is first, as before', async () => {
  const v = view({ suggestions: 0 });
  assert.equal(v.suggestions.count, 0);
  await show(v);
  assert.deepEqual(order(), ['notice', 'tools']);
  assert.equal(key('suggestions'), null);
});

test('with a session on, the row is still first and the session\'s card stays under the tools', async () => {
  await show(view({ suggestions: 1, session: true }));
  assert.deepEqual(order(), ['suggestions', 'tools', 'session']);
});

test('with Merge open, the row is above the tools, and the choice is still directly under the Merge row', async () => {
  await show(view({ suggestions: 1 }));
  await click('merge');
  assert.deepEqual(order(), ['notice', 'suggestions', 'tools']);
  const lcard = root.querySelector('.lcard');
  const keys = lcard.children.map((c) => c.attrs['data-key'] || c.attrs.id);
  assert.deepEqual(keys.slice(0, 4), ['sleep-tab', 'sleep-others', 'merge', 'merge-card']);
  await click('merge');
});

test('the row still opens the suggestions page', async () => {
  await show(view({ suggestions: 1 }));
  await click('suggestions');
  assert.equal(root.dataset.screen, 'suggestions');
});

test('a result\'s Undo that goes when its time is up passes focus to the first tool, not to the suggestions row above', async () => {
  await click('tools');
  await show(view({ suggestions: 1 }));
  await click('sleep-others');
  assert.ok(key('undo'), 'the result shows with Undo');
  document.activeElement = key('undo');
  const t = timers.filter((x) => x.live && x.ms >= 30000).at(-1);
  assert.ok(t, 'the result has a timer');
  t.live = false; t.fn(); await flush();
  assert.equal(key('undo'), null);
  assert.equal(document.activeElement?.attrs?.['data-key'], 'sleep-tab');
});
