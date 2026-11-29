// The store listing's fields have length limits the dashboard enforces only at paste time, so a block that grows with
// each version passes every other check and fails in the dashboard. The test instructions field takes 500 characters.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';

const listing = fs.readFileSync(new URL('../store/listing.md', import.meta.url), 'utf8');

// The fenced block under "## Test instructions tab", as pasted.
function testInstructions(md) {
  const part = md.split('## Test instructions tab')[1];
  assert.ok(part, 'listing.md has a Test instructions tab section');
  const block = part.split('```')[1];
  assert.ok(block !== undefined, 'the Test instructions tab section has a fenced block');
  return block.replace(/^\n/, '').replace(/\n$/, '');
}

test('the test instructions fit the store field, 500 characters, counting each line break as two', () => {
  const t = testInstructions(listing);
  const counted = t.length + (t.match(/\n/g) || []).length;
  assert.ok(counted <= 500, `test instructions are ${counted} characters, over the store's 500`);
});
