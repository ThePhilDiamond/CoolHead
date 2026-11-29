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

test('a burst is one or two writes, a Clear sticks, and entries past 30 days go when the worker starts', async () => {
  install();
  const { log, trimLog, kept, LOG_KEY, LOG_CLEARED } = await import('../src/log.js');
  const day = 24 * 3600e3;
  const get = async () => (await chrome.storage.local.get(LOG_KEY))[LOG_KEY] || [];
  // 40 tabs slept at once: every entry kept, in no more than two writes of the whole log
  const set = chrome.storage.local.set;
  let writes = 0;
  chrome.storage.local.set = (items) => { if (LOG_KEY in items) writes++; return set.call(chrome.storage.local, items); };
  await chrome.storage.local.remove(LOG_KEY);
  const burst = Array.from({ length: 40 }, (_, i) => log('slept', `Slept site${i}.example.com: out of sight 30 minutes`));
  await Promise.all(burst);
  chrome.storage.local.set = set;
  assert.equal((await get()).length, 40);
  assert.ok(writes <= 2, `${writes} writes for 40 entries`);
  // Clear on the Log page, then a write already under way puts the old entries back: they're dropped, there and on
  // the page, and what comes after the Clear stays
  const before = Date.now() - 10;
  await chrome.storage.local.set({ [LOG_KEY]: [{ at: before - 5, kind: 'slept', text: 'old' }] });
  await chrome.storage.local.set({ [LOG_CLEARED]: before });
  assert.deepEqual(kept(await get(), Date.now(), before), []);
  await log('woke', 'after the Clear');
  assert.deepEqual((await get()).map((e) => e.text), ['after the Clear']);
  // an entry 45 days old goes when the worker starts, with nothing new written
  await chrome.storage.local.remove(LOG_CLEARED);
  await chrome.storage.local.set({ [LOG_KEY]: [{ at: Date.now() - 45 * day, kind: 'slept', text: 'too old' }, { at: Date.now() - day, kind: 'slept', text: 'yesterday' }] });
  await trimLog();
  assert.deepEqual((await get()).map((e) => e.text), ['yesterday']);
});
