// What the popup shows, built from the tabs and the stored state. Pure, so the worker builds it from Chrome and
// the preview page (dev/preview.html) builds the same thing from made-up data.
import { lookOf } from './look.js';
import * as W from './words.js';
import { heldReasons, primaryReason, risk, isWebPage, REASON_ORDER, siteOf, siteRuleFor } from './reasons.js';
import { currentMemory } from './auto.js';
import { findDuplicates, awakeCopies } from './duplicates.js';
import { canSleepOnItsOwn } from './plan.js';
import { inFront } from './minimized.js';
import { suggest } from './session.js';
import { lastUsed } from './usage.js';
import { reloadable, chatTabs } from './days.js';
import { iconStyleOf } from './toolbar-icon.js';

const TONE = { fine: 'good', tight: 'warn', slowed: 'warn', veryTight: 'bad' };

// The worker's stored state, turned into the context the rules read.
export function contextFrom(s, tabs, focusedWindowId, now, minimizedIds = []) {
  // the tab in use: in front of a window on screen, never a minimized window's (Chrome can report a minimized window as
  // the one last focused, and the tab in use always keeps its place among the most used)
  const min = new Set(minimizedIds);
  const shown = (t) => t.active && !min.has(t.windowId);
  const front = tabs.find((t) => shown(t) && t.windowId === focusedWindowId) ?? tabs.find(shown);
  const anyFrame = (byTab) => Object.fromEntries(
    Object.entries(byTab || {}).map(([id, frames]) => [id, Object.values(frames || {}).reduce(
      (acc, f) => (typeof f === 'object' ? { call: acc.call || !!f.call, screen: acc.screen || !!f.screen } : true),
      {},
    )]).filter(([, v]) => v === true || v.call || v.screen),
  );
  return {
    now,
    level: s.level,
    leaveDelayMs: s.leaveDelayMs,
    use: s.use || {},
    kept: new Set((s.kept || []).map((r) => r.tabId)),
    keepSites: s.keepSites || [],
    sessionIds: s.session?.active ? new Set(s.session.tabIds) : null,
    audibleAt: s.audibleAt || {},
    media: anyFrame(s.media),
    typing: anyFrame(s.typing),
    frontTabId: front?.id ?? null,
    focusedWindowId: front?.windowId ?? focusedWindowId ?? null,
    minimized: new Set(minimizedIds),         // windows minimized now: their front tabs may sleep (minimized.js)
    wokenUntil: s.wokenUntil || {},           // tabs Undo woke, left awake by the level until then (plan.js)
  };
}

export function asleepCount(tabs, asleepIds) {
  const ours = new Set(asleepIds || []);
  return tabs.filter((t) => t.discarded && ours.has(t.id)).length;
}

function letterOf(tab) {
  try {
    const host = new URL(tab.url).hostname.replace(/^www\./, '');
    if (host) return host[0].toUpperCase();
  } catch { /* not a URL: fall back to the title */ }
  return (tab.title || '?').trim().charAt(0).toUpperCase() || '?';
}

const TILE_COLORS = ['#7A4FB5', '#2F7D5B', '#3E6FB0', '#B0563E', '#5B6470', '#B23A48', '#2E7D32', '#A0620B', '#6A5ACD', '#1F6F8B'];
function tileColor(tab) {
  let h = 0;
  for (const c of String(tab.url || tab.title || '')) h = (h * 31 + c.charCodeAt(0)) >>> 0;
  return TILE_COLORS[h % TILE_COLORS.length];
}

function face(tab, favicon) {
  return {
    id: tab.id,
    title: tab.title || tab.url || 'Untitled tab',
    favicon: favicon && isWebPage(tab.url) ? favicon(tab.url) : null,
    letter: letterOf(tab),
    color: tileColor(tab),
  };
}

// i: { tabs, s, now, focusedWindowId, isMac, memInfo: {capacity, availableCapacity} | null, version,
//      sitesGranted, managementGranted, favicon: (url) => string }
export function buildView(i) {
  const { tabs, s, now, isMac } = i;
  const ctx = contextFrom(s, tabs, i.focusedWindowId, now);
  const status = s.link?.status || 'connecting';
  const linked = status === 'linked';
  const asleep = asleepCount(tabs, s.asleep);
  const memory = currentMemory(s.link, now);
  const inSession = Boolean(ctx.sessionIds);

  // ---- the top band ----
  let band;
  if (linked) {
    band = {
      tone: memory ? TONE[memory] : 'none',
      melting: Boolean(memory && memory !== 'fine'),
      title: memory ? W.MEMORY_TITLE[memory] : W.LINKED_WAITING_TITLE,
      line: W.asleepLine(asleep),
      link: { state: 'linked', text: W.LINK_TEXT.linked },
    };
  } else if (isMac) {
    const linkState = status === 'notRunning' ? 'notRunning' : status === 'connecting' ? null : 'notLinked';
    band = {
      tone: 'none',
      melting: false,
      title: W.ALONE_TITLE,
      line: asleep > 0 ? `${W.ALONE_LINE_MAC} ${W.asleepLine(asleep)}` : W.ALONE_LINE_MAC,
      link: linkState ? { state: linkState, text: W.LINK_TEXT[linkState] } : null,
    };
  } else {
    // Windows, Linux, and ChromeOS: no Cool Head there (the app is Mac only), so working alone is the whole product.
    // Chrome's own memory reading stands in.
    band = {
      tone: 'none',
      melting: false,
      title: asleep > 0 ? `${W.plural(asleep, 'tab')} asleep` : 'No tabs asleep',
      line: [asleep > 0 ? 'Each wakes when you click it.' : '', i.memInfo ? W.freeLine(i.memInfo.availableCapacity, i.memInfo.capacity) : '']
        .filter(Boolean).join(' '),
      link: null,
    };
  }

  // ---- offline with memory low: say why nothing is sleeping, and where to change it ----
  const low = memory ? memory !== 'fine' : Boolean(i.memInfo && i.memInfo.availableCapacity / i.memInfo.capacity < 0.15);
  const offline = i.online === false && s.offlineHold !== false && low
    ? { title: W.OFFLINE_CARD_TITLE, line: W.OFFLINE_CARD_LINE, button: W.OFFLINE_CARD_BUTTON } : null;

  let notice = null;
  if (isMac && !linked && status !== 'connecting' && !inSession) {
    notice = status === 'notRunning'
      ? { text: W.NOTICE_NOT_RUNNING, link: null }
      : { text: `${W.NOTICE_NOT_LINKED} ${W.NOTICE_HAVE_IT}`, link: { label: W.GET_COOL_HEAD, aria: W.GET_COOL_HEAD_LABEL, url: W.COOL_HEAD_URL } };
  }

  // ---- kept tabs to find again after a restart ----
  const byId = new Map(tabs.map((t) => [t.id, t]));
  const ordinals = new Map([...new Set(tabs.map((t) => t.windowId))].sort((a, b) => a - b).map((id, n) => [id, n]));
  const questions = (s.keepQuestions || []).map((q, n) => {
    const words = W.keepQuestion(q.record.title || q.record.url, q.candidates.length);
    return {
      key: n,
      title: words.title,
      line: words.line,
      options: q.candidates.filter((id) => byId.has(id)).map((id) => {
        const t = byId.get(id);
        return { tabId: id, label: W.whereIs((ordinals.get(t.windowId) ?? 0) + 1, t.index + 1) };
      }),
    };
  }).filter((q) => q.options.length > 0);

  // ---- the session ----
  let session = null;
  if (inSession) {
    const inIt = tabs.filter((t) => ctx.sessionIds.has(t.id));
    const others = tabs.filter((t) => !ctx.sessionIds.has(t.id) && t.discarded).length;
    session = {
      count: inIt.length,
      asleep: others,
      title: W.sessionTitle(inIt.length, others),
      tabs: inIt.map((t) => face(t, i.favicon)),
      note: W.SESSION_NOTE,
      saveQuestion: W.saveQuestion(inIt.filter((t) => !t.pinned).length),
      defaultName: W.defaultGroupName(new Date(s.session.startedAt || now)),
      endNote: W.endNote(others),
    };
  }

  // ---- held in memory ----
  // During a session, its tabs show only in the session card, not here.
  const heldCtx = { ...ctx, sessionIds: null };
  const held = [];
  for (const t of tabs) {
    if (t.discarded || ctx.sessionIds?.has(t.id)) continue;
    const reasons = heldReasons(t, heldCtx);
    const reason = primaryReason(reasons);
    if (!reason) continue;
    held.push({
      ...face(t, i.favicon),
      reason,
      reasons,
      reasonText: reason === 'sound' && !t.audible ? W.REASON_TEXT.soundRecent : W.REASON_TEXT[reason],
      kept: reasons.includes('kept'),
      pinned: Boolean(t.pinned),
      active: Boolean(t.active),
      risk: risk(reasons),
    });
  }
  held.sort((a, b) => REASON_ORDER.indexOf(a.reason) - REASON_ORDER.indexOf(b.reason) || a.title.localeCompare(b.title));

  // ---- duplicates ----
  const dupGroups = findDuplicates(tabs, ctx);
  const duplicates = dupGroups.length ? W.duplicatesCard(dupGroups) : null;
  const closedDups = dupsResult(s.closedDups, now);
  const extRec = !(i.managementGranted && s.restEnabled) && !s.extRecDismissed;

  // ---- tabs open for days, and Gmail's Chat (logic/days.js) ----
  const old = reloadable(tabs, s, ctx, i.sitesGranted);
  const reload = old.length ? W.reloadCard(old) : null;
  const chat = chatTabs(tabs, s, i.sitesGranted);
  const gmailChat = chat.length ? W.chatCard(chat.length) : null;

  // ---- the recommendation: one blue button on the home screen ----
  const recommended = recommend({
    // a copy that's asleep (discarded, or not loaded) frees nothing when closed
    duplicates: duplicates && { frees: awakeCopies(dupGroups, tabs) },
    extRec,
    reload: Boolean(reload),
    chat: Boolean(gmailChat),
    closedDups,
  });

  // ---- the level ----
  const levels = {
    chosen: s.level,
    label: W.LEVEL_LABEL,
    tone: band.tone,
    options: ['auto', 'light', 'balanced', 'focus']
      .filter((l) => l !== 'auto' || isMac)
      .map((l) => ({ id: l, label: W.LEVEL_NAME[l], what: W.LEVEL_SHORT[l], bar: W.LEVEL_BAR[l], disabled: l === 'auto' && !linked })),
    line: W.levelLine(s.level, {
      delayMs: s.leaveDelayMs,
      autoMode: s.auto?.mode,
      linked: linked && memory !== null,
      coolHeadAuto: s.link?.state?.auto !== false,
      session: inSession,
    }),
    needs: isMac && !linked && s.level !== 'auto' ? W.AUTO_NEEDS : null,
  };
  // Under the Effort choices, what the level is doing now, only when its row's line doesn't already say it: a session
  // pausing it, or Auto at work, waiting for Cool Head, or turned off there.
  const autoUnusual = s.level === 'auto' && (!(linked && memory !== null) || s.link?.state?.auto === false || (s.auto?.mode && s.auto.mode !== 'off'));
  levels.status = inSession || autoUnusual ? levels.line : null;

  // ---- suggestions: every card, counted once, for the row on home, the band's way back, and the page ----
  const suggestionCount = questions.length + (duplicates ? 1 : 0) + (reload ? 1 : 0) + (gmailChat ? 1 : 0) + (extRec ? 1 : 0);
  const recLabel = { dups: duplicates?.button, reload: reload?.button, extrec: W.EXT_REC_ALLOW }[recommended.id] || null;

  return {
    version: i.version,
    band,
    suggestions: { count: suggestionCount, recommended: recLabel },
    notice,
    questions,
    session,
    held: { count: held.length, countText: W.plural(held.length, 'tab'), tabs: held },
    sites: (() => {
      const list = [...(s.keepSites || [])].sort();
      const front = tabs.find((t) => t.id === ctx.frontTabId);
      const host = front && !siteRuleFor(front.url, list) ? siteOf(front.url) : null;
      return { list, add: host };
    })(),
    offline,
    duplicates,
    closedDups,
    // whether Close duplicates frees memory now (a copy awake), for its tag: Helps where it does, none where it doesn't
    dupsFrees: Boolean(duplicates) && awakeCopies(dupGroups, tabs) > 0,
    reload,
    gmailChat,
    // recommend turning off unneeded extensions until allowed or set aside (see popup render.js extRecCard)
    extRec,
    recommended,
    levels,
    settings: {
      leaveDelayMs: s.leaveDelayMs,
      glanceSleep: s.glanceSleep !== false,
      iconStyle: iconStyleOf(s.iconStyle),
      look: lookOf(s.look),
      sitesGranted: Boolean(i.sitesGranted),
      restEnabled: Boolean(s.restEnabled),
      managementGranted: Boolean(i.managementGranted),
      restingText: W.restingNow(s.rest?.ids?.length || 0),
      version: W.versionLine(i.version),
      about: W.ABOUT,
      shortcuts: i.shortcuts || { tab: '', others: '' },
      offlineHold: s.offlineHold !== false,
    },
  };
}

// How long a duplicates result shows before its card goes and the next option becomes the recommendation, as in
// Cool Head: long enough to read the line, short enough that the next step is not kept waiting.
export const RESULT_MS = 4000;

// What Close duplicates did, while it shows: a result that closed some shows for RESULT_MS after it was saved, then
// goes by itself (popup.js redraws at `until`). A failure isn't a card of its own: the duplicates card stays, its button
// still there to try again, with a line saying Chrome didn't close them, until the next close replaces the record (as
// on the Mac, where a failure stays where it is). The record carries when it was saved, so the view knows its age
// rather than guessing it; one from before this (a bare list, with no time), or from a time ahead of the clock, is not
// shown.
export function dupsResult(rec, now) {
  if (!rec || typeof rec.at !== 'number' || rec.at > now) return null;
  if (rec.failed) return { failed: true, groups: [], n: 0, until: null };
  const until = rec.at + RESULT_MS;
  if (now >= until) return null;
  const groups = rec.groups || [];
  return { failed: false, groups, n: groups.reduce((a, x) => a + x.n, 0), until };
}

// Which home card's main button is the recommendation, shown deep blue with a line under it saying so; the others are pale blue (tonal).
// The candidates are the cards whose main button acts on memory: Close duplicates, Reload (tabs open for days), and
// Allow and choose; Gmail's Chat is a step the person takes in Gmail, so it is never the blue one. Not the
// keep-this-tab questions (each answer only says which tab is the kept one), not the offline card (its button undoes a
// hold the person set), and not Start a session, which is not a card: it is blue only when no card is recommended.
// Close duplicates is the recommendation when it frees memory now (a copy is awake; a sleeping one frees nothing);
// then Reload; Allow and choose otherwise, since it helps later (extensions turn off only while memory is very tight or a session
// runs). The reason follows Cool Head's (docs/CARD-TEMPLATE.md, Options): the recommended one is "the only option that
// helps" when only Allow and choose, which only helps later, is beside it; with another card that helps now (Reload,
// Gmail's Chat), or alone, the line says only that it is recommended.
// While a successful result shows, the recommendation stays on that card, so the next one turns blue only when the
// result goes. A popup drawing a session's Save form shows no card blue (render.js): Save is the one blue button there.
// c: { duplicates: { frees } | null, reload: boolean, chat: boolean, extRec: boolean, closedDups: dupsResult(...) | null }
export function recommend(c) {
  if (c.closedDups && !c.closedDups.failed) return { id: 'dups', why: null };
  if (c.duplicates && c.duplicates.frees > 0) return { id: 'dups', why: W.recommendsLine(c.extRec && !c.reload && !c.chat ? W.REC_REASON.onlyHelps : null) };
  if (c.reload) return { id: 'reload', why: W.recommendsLine(c.extRec && !c.chat ? W.REC_REASON.onlyHelps : null) };
  if (c.extRec) return { id: 'extrec', why: W.recommendsLine(null) };
  return { id: 'start', why: null };
}

// The Start a session screen: suggestions ticked, the rest unticked, and what unticking each would do, so the
// popup can count what sleeps as the person ticks, without asking the worker each time.
export function buildStart(i) {
  const { tabs, s, now } = i;
  const ctx = contextFrom(s, tabs, i.focusedWindowId, now, i.minimizedIds);
  const { suggested, others } = suggest(tabs, ctx);
  const byId = new Map(tabs.map((t) => [t.id, t]));
  const noSession = { ...ctx, sessionIds: new Set() };
  const row = (r, ticked) => {
    const t = byId.get(r.id);
    let ifUnticked = 'none';
    if (!t.discarded && isWebPage(t.url)) {
      if (canSleepOnItsOwn(t, noSession)) ifUnticked = 'sleep';
      else ifUnticked = inFront(t, noSession) ? 'active' : primaryReason(heldReasons(t, noSession)) || 'none';
    }
    return { ...face(t, i.favicon), why: r.why, windowId: t.windowId, ticked, ifUnticked, used: lastUsed(t, ctx.use) ?? 0 };
  };
  const rows = [...suggested.map((r) => row(r, true)), ...others.map((r) => row(r, false))];
  return {
    windowId: ctx.focusedWindowId,
    windowTabs: rows.filter((r) => r.windowId === ctx.focusedWindowId).length,
    suggested: suggested.map((r) => r.id),
    others: others.map((r) => r.id),
    rows,
    resting: Boolean(s.restEnabled),
  };
}
