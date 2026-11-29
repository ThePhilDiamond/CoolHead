// Fold tab groups not used today: which groups count, for the press and for the count Cool Head offers it by.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { unusedToday, toFold, midnightOf } from '../src/logic/groups.js';

const now = new Date(2026, 10, 29, 15, 0).getTime();
const midnight = midnightOf(now);
const tab = (id, groupId, p = {}) => ({ id, groupId, active: false, discarded: false, lastAccessed: midnight - 3600e3, ...p });

test('a group counts when none of its tabs is in front or was used since midnight', () => {
  const groups = [{ id: 1 }, { id: 2 }, { id: 3 }, { id: 4 }];
  const tabs = [tab(10, 1), tab(11, 1), tab(20, 2, { lastAccessed: midnight + 60e3 }), tab(30, 3, { active: true })];
  // group 4 has no tabs, so it isn't one to fold
  assert.deepEqual(unusedToday(groups, tabs, {}, midnight).map((g) => g.id), [1]);
  assert.equal(midnightOf(now), new Date(2026, 10, 29).getTime());
});

test('the count leaves out a group already folded with every tab asleep, since folding it changes nothing', () => {
  const groups = [{ id: 1, collapsed: true }, { id: 2, collapsed: true }, { id: 3, collapsed: false }];
  const tabs = [tab(10, 1, { discarded: true }), tab(20, 2, { discarded: false }), tab(30, 3, { discarded: true })];
  assert.deepEqual(toFold(groups, tabs, {}, midnight).map((g) => g.id), [2, 3]);
  assert.deepEqual(toFold([], tabs, {}, midnight), []);
  // a folded group whose loaded tab is protected (a call, say): folding changes nothing, so it is not counted
  const kept = [tab(40, 4, { discarded: false, audible: true })];
  assert.deepEqual(toFold([{ id: 4, collapsed: true }], kept, {}, midnight, (t) => !t.discarded && !t.audible), []);
});
