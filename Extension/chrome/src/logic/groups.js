// Tab groups not used today, for "Fold tab groups not used today" (the worker's hideUnusedGroups) and its count in the
// report to Cool Head (groupsToFold), so the two always agree.
import { lastUsed } from './usage.js';

/** Midnight before `now`, in the computer's time zone. */
export function midnightOf(now) {
  const d = new Date(now);
  d.setHours(0, 0, 0, 0);
  return d.getTime();
}

/** The groups none of whose tabs is in front or was used since midnight; a group with no tabs isn't one. */
export function unusedToday(groups, tabs, use, midnight) {
  return groups.filter((g) => {
    const inGroup = tabs.filter((t) => t.groupId === g.id);
    return inGroup.length > 0 && !inGroup.some((t) => t.active || (lastUsed(t, use) ?? 0) >= midnight);
  });
}

/** Of those, the ones folding would change: still open, or with a tab still loaded. One already folded with every tab
 *  asleep is left out, so Cool Head never offers a press that does nothing. */
export function toFold(groups, tabs, use, midnight) {
  return unusedToday(groups, tabs, use, midnight)
    .filter((g) => !g.collapsed || tabs.some((t) => t.groupId === g.id && !t.discarded));
}
