// The store listing's fields have length limits the dashboard enforces only at paste time, so a block that grows with
// each version passes every other check and fails in the dashboard. Single purpose takes 1,000 characters and the test
// instructions 500. The dashboard publishes no limit for a permission justification; each is held to 1,000 as well,
// so one that grows past a short paragraph is caught here rather than at paste time.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';

const listing = fs.readFileSync(new URL('../store/listing.md', import.meta.url), 'utf8');

// The first fenced block after a heading or label, as pasted.
function block(md, label) {
  const part = md.split(label)[1];
  assert.ok(part, `listing.md has "${label}"`);
  const text = part.split('```')[1];
  assert.ok(text !== undefined, `"${label}" has a fenced block`);
  return text.replace(/^\n/, '').replace(/\n$/, '');
}

// Each row of the permission justifications table: [permission, text].
function justifications(md) {
  const part = md.split('**Permission justifications:**')[1];
  assert.ok(part, 'listing.md has the permission justifications');
  const rows = part.split('\n\n')[1].split('\n').filter((l) => l.startsWith('| ') && !/^\| (Permission|---)/.test(l));
  return rows.map((l) => l.split(' | ').map((c) => c.replace(/^\| /, '').replace(/ \|$/, '')));
}

const counted = (t) => t.length + (t.match(/\n/g) || []).length;

test('the test instructions fit the store field, 500 characters, counting each line break as two', () => {
  const n = counted(block(listing, '## Test instructions tab'));
  assert.ok(n <= 500, `test instructions are ${n} characters, over the store's 500`);
});

test('the single purpose fits the store field, 1,000 characters', () => {
  const n = counted(block(listing, '**Single purpose:**'));
  assert.ok(n <= 1000, `single purpose is ${n} characters, over the store's 1,000`);
});

test('every permission justification is 1,000 characters or fewer', () => {
  const rows = justifications(listing);
  assert.ok(rows.length >= 9, `found ${rows.length} justifications`);
  for (const [permission, text] of rows) {
    assert.ok(text.length <= 1000, `the ${permission} justification is ${text.length} characters, over 1,000`);
  }
});
