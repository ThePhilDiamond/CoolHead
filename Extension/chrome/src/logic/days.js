// Tabs open for days, and Gmail's Chat: two ways to give memory back that sleeping does not reach, since the tabs
// they help are often ones a person keeps awake (Gmail, pinned).
//
// A page open for days uses more memory than a fresh one: one Gmail tab open for days used 1.4 GB, and about 0.8 GB
// after a reload (28 November 2026). Gmail also loads Chat in each Gmail tab, even for people who never open it:
// about 300 MB (263 MB and 308 MB, measured with Chat on and off the same day).
import { heldReasons } from './reasons.js';
import { RELOAD_DAYS } from './words.js';

export const DAY = 24 * 60 * 60 * 1000;
// What a reload would cost: a call or screen share ends, typing not sent is lost, sound stops.
const LOSES = ['call', 'screen', 'typing', 'sound'];
export const GMAIL = 'mail.google.com';
export const CHAT = 'chat.google.com';

export function hostOf(url) {
  try { return new URL(url).hostname; } catch { return ''; }
}

// A page the person can see: not asleep, and loaded (a tab Chrome restored but never loaded has no page yet).
const awake = (t) => !t.discarded && t.status !== 'unloaded';

// Tabs whose page loaded at least RELOAD_DAYS ago, oldest first, with how many whole days. Not the tab in use, not a
// session's, and none a reload would cost something (a call, screen sharing, typing not sent, sound). Known only
// with site access: when a page started comes from the page itself (content/typing.js, `loadedAt`), and so does
// whether it has typing not sent, so without access nothing is offered, rather than risking someone's typing.
export function reloadable(tabs, s, ctx, sitesGranted) {
  if (!sitesGranted) return [];
  const at = s.loadedAt || {};
  return tabs
    .filter((t) => awake(t) && t.id !== ctx.frontTabId && !ctx.sessionIds?.has(t.id)
      && typeof at[t.id] === 'number' && at[t.id] <= ctx.now - RELOAD_DAYS * DAY
      && !heldReasons(t, ctx).some((r) => LOSES.includes(r)))
    .map((t) => ({ id: t.id, title: t.title, at: at[t.id], days: Math.floor((ctx.now - at[t.id]) / DAY) }))
    .sort((a, b) => a.at - b.at);
}

// Gmail tabs with Chat loaded, for the Chat card. With site access, the Gmail tabs whose Chat frame said it is there
// (`chatTabs`); without it, every Gmail tab awake, since Chat is on unless someone turned it off. None once the
// person said they use Chat.
export function chatTabs(tabs, s, sitesGranted) {
  if (s.chatKept) return [];
  const gmail = tabs.filter((t) => awake(t) && hostOf(t.url) === GMAIL);
  return sitesGranted ? gmail.filter((t) => s.chatTabs?.[t.id]) : gmail;
}

// Gmail's settings, at Chat and Meet, for the account a Gmail tab is open in ("/mail/u/1/"), so the setting changed
// is that account's.
export function chatSettingsUrl(url) {
  const m = /^https:\/\/mail\.google\.com\/mail\/(u\/\d+\/)?/.exec(url || '');
  return `https://${GMAIL}/mail/${m?.[1] || ''}#settings/chat`;
}
