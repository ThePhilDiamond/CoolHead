// The activity log (src/log.js), in the store build: what the extension did is kept for 30 days, at most 20,000
// entries, read from Settings; the routine checks and readings only the test build keeps are not.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { install } from './fake-chrome.mjs';

test('the store build keeps what it did for 30 days, and not its routine checks', async () => {
  install();
  const { log, kept, LOG_KEY, LOG_MAX, ROUTINE } = await import('../src/log.js');
  const { TEST_BUILD } = await import('../src/build.js');
  assert.equal(TEST_BUILD, false);
  await log('slept', 'Slept mail.example.com: out of sight 30 minutes', { tab: 4 });
  await log('check', 'Balanced: 3 kept, 12 asleep');
  await log('memory', 'Cool Head says tight');
  await log('link', 'Linked to Cool Head');
  await log('page', 'mail.example.com: unsent typing seen');
  await log('chrome', 'docs.example.com was unloaded by Chrome or another extension');
  const all = (await chrome.storage.local.get(LOG_KEY))[LOG_KEY];
  assert.deepEqual(all.map((e) => e.kind), ['slept', 'chrome']);
  assert.ok(['check', 'memory', 'link', 'page'].every((k) => ROUTINE.has(k)));
  // 30 days, and the newest LOG_MAX
  const now = Date.UTC(2026, 10, 28);
  const day = 24 * 3600e3;
  const entries = [{ at: now - 31 * day, kind: 'slept' }, { at: now - 29 * day, kind: 'slept' }, { at: now + day, kind: 'woke' }, { kind: 'broken' }];
  assert.deepEqual(kept(entries, now).map((e) => e.at), [now - 29 * day, now + day]);
  const many = Array.from({ length: LOG_MAX + 5 }, (_, i) => ({ at: now - i, kind: 'slept' })).reverse();
  const k = kept(many, now);
  assert.equal(k.length, LOG_MAX);
  assert.equal(k.at(-1).at, now);
});
