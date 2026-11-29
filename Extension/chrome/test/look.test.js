// Appearance in Settings (src/logic/look.js): System, Light, or Dark, kept by the worker, shown checked in Settings,
// and applied to a page's root by the classes popup.css and log.css set color-scheme by; an unknown or missing value
// is System, which sets neither class. The toolbar icon's color is apart from it (the 'theme' action), tested here too.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { LOOKS, lookOf, applyLook } from '../src/logic/look.js';
import { install, loadWorker } from './fake-chrome.mjs';
import * as W from '../src/logic/words.js';

function fakeRoot(start = []) {
  const set = new Set(start);
  return { set, classList: { toggle: (c, on) => (on ? set.add(c) : set.delete(c)) } };
}

test('each choice sets one class or none, and anything else is System', () => {
  assert.deepEqual(LOOKS, ['system', 'light', 'dark']);
  assert.deepEqual(W.LOOK_CHOICES.map((c) => c[0]), LOOKS);
  for (const v of [undefined, null, '', 'Dark', 'auto', 7]) assert.equal(lookOf(v), 'system');
  const root = fakeRoot(['other']);
  applyLook(root, 'dark');
  assert.deepEqual([...root.set].sort(), ['dark', 'other']);
  applyLook(root, 'light');
  assert.deepEqual([...root.set].sort(), ['light', 'other']);
  applyLook(root, 'system');
  assert.deepEqual([...root.set], ['other']);
  applyLook(root, 'dark');
  applyLook(root, 'nonsense');
  assert.deepEqual([...root.set], ['other']);
});

test('both style sheets let each class set the color scheme', () => {
  for (const f of ['../popup/popup.css', '../log/log.css']) {
    const css = fs.readFileSync(new URL(f, import.meta.url), 'utf8');
    assert.match(css, /:root\.light\s*\{\s*color-scheme:\s*light;\s*\}/, f);
    assert.match(css, /:root\.dark\s*\{\s*color-scheme:\s*dark;\s*\}/, f);
  }
});

test('the worker keeps the choice, Settings shows it, and it never changes the toolbar icon', async () => {
  const F = install({ inPlace: true });
  F.win(1, 'normal', true);
  F.tab({ windowId: 1, active: true, url: 'https://news.example/' });
  const ch = await loadWorker(F);
  assert.equal((await ch.viewFor()).settings.look, 'system');
  await ch.act({ action: 'theme', dark: false });
  await ch.act({ action: 'look', look: 'dark' });
  assert.equal(F.local.look, 'dark');
  assert.equal((await ch.viewFor()).settings.look, 'dark');
  assert.equal(F.local.toolbarDark, false);
  // the toolbar's own color, from Chrome, is kept apart and leaves Appearance as chosen
  await ch.act({ action: 'theme', dark: true });
  assert.deepEqual([F.local.look, F.local.toolbarDark], ['dark', true]);
  await ch.act({ action: 'look', look: 'light' });
  assert.equal(F.local.look, 'light');
  await ch.act({ action: 'look', look: 'purple' });
  assert.equal(F.local.look, 'system');
  // a value an older or newer build left behind shows as System
  F.local.look = 'sepia';
  assert.equal((await ch.viewFor()).settings.look, 'system');
});

test('a page other than the popup takes the stored choice, and follows a change while open', async () => {
  const F = install({ inPlace: true });
  const { followLook } = await import('../src/look-page.js');
  const root = fakeRoot();
  F.local.look = 'dark';
  followLook(root);
  await F.settle(10);
  assert.deepEqual([...root.set], ['dark']);
  F.fire('storage.onChanged', { look: { oldValue: 'dark', newValue: 'light' } }, 'local');
  assert.deepEqual([...root.set], ['light']);
  // another area's change, or a change to something else, leaves it as it is
  F.fire('storage.onChanged', { look: { newValue: 'dark' } }, 'session');
  F.fire('storage.onChanged', { level: { newValue: 'focus' } }, 'local');
  assert.deepEqual([...root.set], ['light']);
  // chosen back to System: neither class, so the page follows Chrome
  F.fire('storage.onChanged', { look: { oldValue: 'light', newValue: 'system' } }, 'local');
  assert.deepEqual([...root.set], []);
  // nothing stored yet: System
  const fresh = fakeRoot(['dark']);
  delete F.local.look;
  followLook(fresh);
  await F.settle(10);
  assert.deepEqual([...fresh.set], []);
});
