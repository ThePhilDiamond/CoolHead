// Merge's choice as the keyboard and a screen reader meet it (popup/render.js, popup/popup.js): it opens in the
// tools list directly after the Merge row and before Session; the row says it is expanded and names the choice it
// controls; focus moves into the choice when it opens and back to the row when it closes. Its look and place on the
// screen are in merge-layout.test.js.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { H, root, key, click, flush } from './popup-harness.mjs';

const { buildView } = await import('../src/logic/view.js');
const { LOCAL_DEFAULTS, SESSION_DEFAULTS } = await import('../src/store.js');
const { tab, NOW } = await import('./helpers.js');

const s = { ...structuredClone(LOCAL_DEFAULTS), ...structuredClone(SESSION_DEFAULTS), level: 'light', levelChosen: true, link: { status: 'notLinked' } };
const v = buildView({ tabs: [tab({ active: true })], s, now: NOW, focusedWindowId: 1, isMac: true, memInfo: null, version: '1.0.0' });
H.view = Object.assign(v, { windows: { saved: [], others: [], granted: true, risky: [] }, migrate: { count: 0 }, merge: { others: [{ id: 2, title: 'Other', n: 3 }, { id: 3, title: 'Third', n: 5 }] } });
await import('../popup/popup.js');
await flush();
const byId = (id) => [...root.walk()].find((e) => e.attrs?.id === id) || null;
const focused = () => document.activeElement?.attrs?.['data-key'];
const siblings = (e) => e.parentElement.children;

test('the choice is the next thing after the Merge row in the tools list, and Session follows it', async () => {
  await click('merge');
  const card = byId('merge-card');
  assert.ok(card, 'the choice is drawn');
  const list = siblings(card);
  const i = list.indexOf(card);
  assert.equal(card.parentElement, key('merge').parentElement, 'in the same list as the row');
  assert.equal(list[i - 1], key('merge'));
  assert.equal(list[i + 1], key('start'));
  assert.ok(card.parentElement.className.split(/\s+/).includes('lcard'));
});

test('the row says expanded and names what it controls; closed it says collapsed and controls nothing', async () => {
  assert.equal(key('merge').getAttribute('aria-expanded'), 'true');
  assert.equal(key('merge').getAttribute('aria-controls'), 'merge-card');
  assert.ok(byId(key('merge').getAttribute('aria-controls')));
  await click('merge');
  assert.equal(byId('merge-card'), null);
  assert.equal(key('merge').getAttribute('aria-expanded'), 'false');
  assert.equal(key('merge').getAttribute('aria-controls'), null);
});

test('open, closed, open again: the same place each time, focus into the choice and back on the row', async () => {
  for (let n = 0; n < 2; n++) {
    await click('merge');
    assert.equal(focused(), 'merge-cancel', 'focus in the choice');
    const list = siblings(byId('merge-card'));
    assert.equal(list[list.indexOf(byId('merge-card')) - 1], key('merge'));
    assert.equal(list[list.indexOf(byId('merge-card')) + 1], key('start'));
    await click('merge-cancel');
    assert.equal(byId('merge-card'), null);
    assert.equal(focused(), 'merge', 'focus back on the Merge row');
  }
});

test('Session is still its own row after the choice closes, and does not open Merge', async () => {
  assert.equal(key('start').getAttribute('aria-expanded'), null, 'Session goes to its own screen, so it never says expanded');
  assert.equal(byId('merge-card'), null);
});
