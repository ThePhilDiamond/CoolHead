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
// What moving Gmail to its settings could cost, though the page does not reload: a call or screen share in Chat, or a
// reply being written in the view it leaves.
const CHAT_LOSES = ['call', 'screen', 'typing'];
export const GMAIL = 'mail.google.com';
export const CHAT = 'chat.google.com';
export const CHAT_SETTINGS_URL = `https://${GMAIL}/mail/#settings/chat`;

export function hostOf(url) {
  try { return new URL(url).hostname; } catch { return ''; }
}

// A page's origin ("https://docs.example"), or '' for one with none of its own (file:, data:, about:), whose pages a
// start time can't be tied to.
export function originOf(url) {
  try { const o = new URL(url).origin; return o && o !== 'null' ? o : ''; } catch { return ''; }
}

// Gmail itself: its mail, under /mail/, not Chat's own page in Gmail (mail.google.com/chat/), whose Chat is the point.
export function isGmail(url) {
  try {
    const u = new URL(url);
    return u.protocol === 'https:' && u.hostname === GMAIL && (u.pathname === '/mail' || u.pathname.startsWith('/mail/'));
  } catch { return false; }
}

// A page the person can see: not asleep, and loaded (a tab Chrome restored but never loaded has no page yet).
const awake = (t) => !t.discarded && t.status !== 'unloaded';

// When a tab's page started, as its page said, with the origin it said it from: { at, origin }. A start time is a fact
// about one page, kept by tab, so it counts only while the tab is still on that origin; a tab gone on to a page that
// sends nothing (a PDF, Chrome's own pages, the Web Store) keeps the old entry, which then no longer matches.
export function startOf(s, t) {
  const e = s.loadedAt?.[t.id];
  if (!e || typeof e.at !== 'number' || !e.origin) return null;
  return e.origin === originOf(t.url) ? e : null;
}

// Tabs whose page loaded at least RELOAD_DAYS ago, oldest first, with how many whole days. Not the tab in front of any
// window (one beside the window in use may be in view, and a minimized one's page is the one its window shows when it
// is back), not a session's, and none a reload would cost something (a call, screen sharing, typing not sent,
// sound). Known only with site access: when a page started comes from the page itself (content/typing.js,
// `loadedAt`), and so does whether it has typing not sent, so without access nothing is offered, rather than risking
// someone's typing.
export function reloadable(tabs, s, ctx, sitesGranted) {
  if (!sitesGranted) return [];
  return tabs
    .map((t) => ({ t, e: startOf(s, t) }))
    .filter(({ t, e }) => e && awake(t) && !t.active && !ctx.sessionIds?.has(t.id)
      && e.at <= ctx.now - RELOAD_DAYS * DAY
      && !heldReasons(t, ctx).some((r) => LOSES.includes(r)))
    .map(({ t, e }) => ({ id: t.id, title: t.title, at: e.at, origin: e.origin, days: Math.floor((ctx.now - e.at) / DAY) }))
    .sort((a, b) => a.at - b.at);
}

// Gmail tabs with Chat loaded, for the Chat card. With site access, the Gmail tabs whose Chat frame said it is there
// (`chatTabs`, when it said so); without it, every Gmail tab awake, since Chat is on unless someone turned it off,
// until the person opens Gmail's settings from the card (`chatOpened`): from then on only Gmail knows, so the card
// goes. None once the person said they use Chat.
export function chatTabs(tabs, s, sitesGranted) {
  if (s.chatKept) return [];
  if (!sitesGranted && s.chatOpened) return [];
  const gmail = tabs.filter((t) => awake(t) && isGmail(t.url));
  return sitesGranted ? gmail.filter((t) => s.chatTabs?.[t.id]) : gmail;
}

// Whether moving this Gmail tab to its settings could lose something: a call or screen sharing, or typing not sent.
export function chatHeld(t, ctx) {
  return heldReasons(t, ctx).some((r) => CHAT_LOSES.includes(r));
}

// Gmail's settings, at Chat and Meet, in the account a Gmail tab is open in: only the part after "#" changes, so the
// path and query that name the account ("/mail/u/1/", "/mail/b/…/", "?authuser=1") stay as they are, and Gmail does
// not reload. Anything else, a new tab's address.
export function chatSettingsUrl(url) {
  return isGmail(url) ? `${String(url).split('#')[0]}#settings/chat` : CHAT_SETTINGS_URL;
}
