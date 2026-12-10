// Draws home with the real render.js through a small stand-in for the page, and counts the blue buttons: one at a
// time, whatever shows (option cues), with the recommendation's line tied to its button.
import { test } from 'node:test';
import assert from 'node:assert/strict';

class El {
  constructor(tag) { this.tagName = tag.toUpperCase(); this.children = []; this.attrs = {}; this.dataset = {}; this.style = {}; this._text = ''; this.className = ''; this.listeners = {}; }
  setAttribute(k, v) { if (k === 'class') this.className = String(v); else this.attrs[k] = String(v); if (k.startsWith('data-')) this.dataset[k.slice(5).replace(/-./g, (m) => m[1].toUpperCase())] = String(v); }
  getAttribute(k) { return k === 'class' ? this.className : this.attrs[k] ?? null; }
  addEventListener(n, f) { this.listeners[n] = f; }
  append(...k) { for (const c of k) this.children.push(typeof c === 'string' ? Object.assign(new El('#text'), { _text: c }) : c); }
  appendChild(c) { this.append(c); return c; }
  replaceChildren(...k) { this.children = []; this.append(...k); }
  set textContent(v) { this._text = String(v); this.children = []; }
  get textContent() { return this._text + this.children.map((c) => c.textContent).join(''); }
  get id() { return this.attrs.id; }
  get classList() { const el = this; return { toggle() {}, contains: (c) => el.className.split(/\s+/).includes(c) }; }
  get childNodes() { return this.children; }
  focus() {}
  *walk() { yield this; for (const c of this.children) yield* c.walk(); }
  querySelectorAll(sel) {
    const m = sel.match(/^\[data-key="(.*)"\]$/);
    return [...this.walk()].filter((e) => e !== this && (m ? e.attrs['data-key'] === m[1] : sel.split(/[ ,]/).some((s) => s === e.tagName.toLowerCase() || (s.startsWith('.') && e.className.split(/\s+/).includes(s.slice(1))))));
  }
  querySelector(sel) { return this.querySelectorAll(sel)[0] || null; }
  get scrollTop() { return 0; } set scrollTop(v) {}
}
globalThis.document = { createElement: (t) => new El(t), createElementNS: (_, t) => new El(t), importNode: (n) => n, activeElement: null, body: {} };
globalThis.DOMParser = class { parseFromString() { return { documentElement: { childNodes: [] } }; } };
globalThis.getComputedStyle = () => ({ color: 'rgb(0,0,0)' });
globalThis.CSS = { escape: (s) => s };

const { render } = await import('../popup/render.js');
const { buildView } = await import('../src/logic/view.js');
const { LOCAL_DEFAULTS, SESSION_DEFAULTS } = await import('../src/store.js');
const { tab, NOW, MIN } = await import('./helpers.js');
function state(over = {}) { return { ...structuredClone(LOCAL_DEFAULTS), ...structuredClone(SESSION_DEFAULTS), ...over }; }
let k = 0;
const pair = (o = {}) => { const u = `https://x.example/${k++}`; return [tab({ url: u, title: 'A', lastAccessed: NOW - MIN }), tab({ url: u, title: 'A', ...o })]; };
const on = new Proxy({}, { get: () => () => {} });

function draw(tabs, s, ui = {}) {
  const v = buildView({ tabs, s, now: NOW, focusedWindowId: 1, isMac: true, memInfo: null, version: '1.0.0' });
  const root = new El('div');
  render(root, v, { screen: 'home', ticked: new Set(), ...ui }, on);
  const all = [...root.walk()];
  return {
    blue: all.filter((e) => e.tagName === 'BUTTON' && e.className.split(/\s+/).includes('primary')).map((e) => e.attrs['data-key']),
    tonal: all.filter((e) => e.tagName === 'BUTTON' && e.className.split(/\s+/).includes('tonal')).map((e) => e.attrs['data-key']),
    described: all.filter((e) => e.attrs['aria-describedby']).every((e) => all.some((x) => x.attrs.id === e.attrs['aria-describedby'])),
    lines: all.filter((e) => e.className === 'recline').length,
    live: all.filter((e) => ['alert', 'status'].includes(e.attrs.role)).length,
    sessionBlue: all.some((e) => e.attrs['data-key'] === 'start' && e.className.split(/\s+/).includes('rec')),
  };
}
const session = { active: true, tabIds: [], startedAt: NOW - MIN };

// The cards are on the Suggestions page; home names the recommended one in its suggestions row, and Session's name is
// blue there only when no card is recommended, as Start a session's button was.
test('one blue button among the suggestions, whatever shows, and its line tied to it', () => {
  const cases = [
    ['duplicates awake, extensions card', pair(), state(), ['dups'], false],
    ['duplicates asleep, extensions card', pair({ discarded: true }), state(), ['extrec-allow'], false],
    ['extensions card alone', [tab({ active: true })], state(), ['extrec-allow'], false],
    ['nothing', [tab({ active: true })], state({ extRecDismissed: true }), [], true],
    ['a session running, nothing', [tab({ active: true })], state({ extRecDismissed: true, session }), [], false],
  ];
  for (const [name, tabs, s, blue, sessionBlue] of cases) {
    const d = draw(tabs, s, { screen: 'suggestions' });
    assert.deepEqual(d.blue, blue, name);
    assert.ok(d.described, name);
    assert.ok(d.lines <= 1, name);
    const home = draw(tabs, s);
    assert.deepEqual(home.blue, [], `${name}: no blue button on home`);
    assert.equal(home.sessionBlue, sessionBlue, `${name}: Session blue on home`);
  }
});

test('the Save form of a session is the one blue button: no card is blue then', () => {
  const d = draw(pair(), state({ session }), { ending: true });
  assert.deepEqual(d.blue, ['save']);
  assert.equal(d.lines, 0);
});

test('a duplicates result or failure is not a live region rebuilt on each redraw', () => {
  assert.equal(draw([tab({ active: true })], state({ closedDups: { at: NOW - 1000, groups: [{ title: 'A', n: 1 }] } })).live, 0);
  assert.equal(draw(pair(), state({ closedDups: { at: NOW - 1000, failed: true } })).live, 0);
});

// Tonal: a card's main button that isn't the recommended one is tinted, the same size, never the plain gray that reads
// as switched off; every main button on home is one or the other.
test('every main button among the suggestions that is not blue is tonal', () => {
  const main = ['dups', 'extrec-allow'];
  const cases = [
    ['duplicates awake, extensions card', pair(), state()],
    ['duplicates asleep, extensions card', pair({ discarded: true }), state()],
    ['extensions card alone', [tab({ active: true })], state()],
  ];
  for (const [name, tabs, s] of cases) {
    const d = draw(tabs, s, { screen: 'suggestions' });
    const shown = [...d.blue, ...d.tonal];
    assert.equal(d.blue.length, 1, name);
    assert.ok(d.tonal.every((k) => main.includes(k)), name);
    assert.ok(!d.tonal.some((k) => d.blue.includes(k)), name);
    assert.ok(shown.includes('extrec-allow'), name);
    if (name.startsWith('duplicates')) assert.ok(shown.includes('dups'), name);
  }
});

// The pale blue button is the same size as the blue one wherever both can show: alone and in a row of buttons, where
// the recommended one is smaller (a tonal button bigger than the recommendation would undo the point of it).
test('a tonal button is the same size as a blue one, alone and in a row', async () => {
  const fs = await import('node:fs');
  const css = fs.readFileSync(new URL('../popup/popup.css', import.meta.url), 'utf8').replace(/\/\*[\s\S]*?\*\//g, '');
  const rules = [...css.matchAll(/([^{}]+)\{([^}]*)\}/g)].map((m) => ({ sel: m[1].split(',').map((x) => x.trim()), body: m[2] }));
  const value = (selector, prop) => {
    let v = null;
    for (const r of rules) if (r.sel.includes(selector)) { const m = r.body.match(new RegExp(`(?:^|;)\\s*${prop}\\s*:\\s*([^;]+)`)); if (m) v = m[1].trim(); }
    return v;
  };
  for (const prop of ['min-height', 'font-size', 'border-radius']) {
    assert.equal(value('.btn.tonal', prop), value('.btn.primary', prop), `alone: ${prop}`);
    assert.equal(value('.row .btn.tonal', prop), value('.row .btn.primary', prop), `in a row: ${prop}`);
    assert.ok(value('.row .btn.primary', prop), `in a row: ${prop} set`);
  }
});

// ---------- the new home: the tools, the suggestions row, Effort, and the bottom bar ----------

const Words = await import('../src/logic/words.js');
// Settings draws the toolbar icon's styles on canvases; here a drawing context that draws nothing
El.prototype.getContext = function getContext() {
  const ctx = new Proxy({}, { get: (o, k) => (k in o ? o[k] : () => ({ addColorStop() {} })), set: (o, k, v) => { o[k] = v; return true; } });
  return ctx;
};
function tree(tabs, s, ui = {}, i = {}) {
  const v = buildView({ tabs, s, now: NOW, focusedWindowId: 1, isMac: true, memInfo: null, version: '1.0.0', ...i });
  Object.assign(v, { merge: { others: [] }, windows: { saved: [{ id: 'f' }, { id: 'g' }] } }, i.extra || {});
  const root = new El('div');
  render(root, v, { screen: 'home', ticked: new Set(), ...ui }, on);
  const all = [...root.walk()];
  const key = (k) => all.find((e) => e.attrs['data-key'] === k);
  const has = (e, c) => e && e.className.split(/\s+/).includes(c);
  return { v, root, all, key, has, text: (e) => (e ? e.textContent : null) };
}

test('home: the five tools with a line each, a chevron on the three that open more, and no cards', () => {
  const t = tree(pair(), state());
  const rows = t.all.filter((e) => t.has(e, 'lrow')).map((e) => e.attrs['data-key']);
  assert.deepEqual(rows, ['sleep-tab', 'sleep-others', 'merge', 'start', 'save-window']);
  for (const [k, w] of [['sleep-tab', Words.TOOL.sleepTab], ['sleep-others', Words.TOOL.sleepOthers], ['merge', Words.TOOL.merge], ['start', Words.TOOL.session], ['save-window', Words.TOOL.saveWindow]]) {
    assert.equal(t.text(t.key(k)), w.join(''), k);
  }
  const chev = (k) => [...t.key(k).walk()].some((e) => t.has(e, 'lchev'));
  assert.deepEqual(['sleep-tab', 'sleep-others', 'merge', 'start', 'save-window'].map(chev), [false, false, true, true, true]);
  assert.equal(t.key('dups'), undefined, 'the cards are on the Suggestions page');
});

test('the suggestions row counts every card once and names the recommended one; none, no row', () => {
  const t = tree(pair(), state());
  assert.equal(t.v.suggestions.count, 2, 'duplicates and the extensions card');
  assert.equal(t.text(t.key('suggestions')), `2${Words.suggestions(2)}${Words.recommendedIs(t.v.duplicates.button)}`);
  const calm = tree([tab({ active: true })], state({ extRecDismissed: true }));
  assert.equal(calm.v.suggestions.count, 0);
  assert.equal(calm.key('suggestions'), undefined);
  // the band's way back from a tool says the same count, and opens the suggestions
  const away = tree(pair(), state(), { screen: 'settings' });
  assert.equal(away.text(away.key('home')), Words.suggestions(2));
  const there = tree(pair(), state(), { screen: 'suggestions' });
  assert.equal(there.text(there.key('home')), 'Tools', 'on the Suggestions page itself, the way back says Tools');
});

test('during a session the Session row shows it is on, and the session card says how it works above its tabs', () => {
  const t = tree([tab({ active: true })], state({ extRecDismissed: true, session: { active: true, tabIds: [], startedAt: NOW - MIN } }));
  assert.ok(t.has(t.key('start'), 'on'));
  assert.equal(t.text(t.key('start')), `${Words.TOOL.session[0]}${Words.TOOL_SESSION_ON}`);
  const card = t.all.find((e) => t.has(e, 'session'));
  const kids = card.children.map((e) => (e.tagName === 'P' ? 'note' : e.tagName === 'UL' ? 'tabs' : e.tagName));
  assert.ok(kids.indexOf('note') < kids.indexOf('tabs'), 'the line comes before the tabs');
});

test('Effort: Auto apart, then one, two, and three pills; the chosen level says what it does under the bar', () => {
  const t = tree([tab({ active: true })], state({ level: 'balanced' }));
  const opts = t.all.filter((e) => e.attrs.role === 'radio');
  assert.deepEqual(opts.map((e) => e.attrs['data-choice']), ['auto', 'light', 'balanced', 'focus']);
  assert.deepEqual(opts.map((e) => [...e.walk()].filter((x) => x.tagName === 'I').length), [0, 1, 2, 3]);
  assert.deepEqual(opts.map((e) => e.attrs['aria-checked']), ['false', 'false', 'true', 'false']);
  assert.ok(t.has(opts[0], 'auto') && opts.slice(1).every((e) => t.has(e, 'step')));
  assert.equal(opts[0].attrs['aria-disabled'], 'true', 'Auto waits for Cool Head, which is not linked here');
  assert.equal(opts[0].attrs.title, Words.AUTO_NEEDS);
  const line = t.all.find((e) => e.attrs.id === 'eff-line');
  assert.equal(line.textContent, `Balanced: ${Words.LEVEL_BAR.balanced}`);
  assert.equal(opts[2].attrs.title, Words.LEVEL_SHORT.balanced, 'the full line on hover');
  // with no Cool Head to work with (not a Mac), three levels and no Auto
  const alone = tree([tab({ active: true })], state({ level: 'light' }), {}, { isMac: false });
  const three = alone.all.filter((e) => e.attrs.role === 'radio');
  assert.deepEqual(three.map((e) => e.attrs['data-choice']), ['light', 'balanced', 'focus']);
  assert.ok(alone.all.some((e) => alone.has(e, 'choices') && alone.has(e, 'three')));
  // during a session, the line says the level is paused
  const ses = tree([tab({ active: true })], state({ level: 'light', session: { active: true, tabIds: [], startedAt: NOW - MIN } }));
  assert.equal(ses.all.find((e) => e.attrs.id === 'eff-line').textContent, ses.v.levels.status);
});

test('the bottom bar: Tools, Saved, Always on, and Settings, with counts read out on Saved and Always on', () => {
  const t = tree([tab({ active: true }), tab({ audible: true })], state());
  const tools = t.all.filter((e) => t.has(e, 'tool'));
  assert.deepEqual(tools.map((e) => e.attrs['data-key']), ['tools', 'windows', 'protected', 'settings']);
  assert.deepEqual(tools.map((e) => [...e.walk()].find((x) => t.has(x, 'toolname')).textContent), ['Tools', 'Saved', 'Always on', 'Settings']);
  assert.equal(tools[0].attrs['aria-current'], 'page', 'Tools is home');
  assert.equal(tools[1].attrs['aria-label'], `${Words.WINDOWS}, 2`);
  assert.equal(tools[2].attrs['aria-label'], `${Words.PROTECTED}, ${t.v.held.countText}`);
});

test('the band has no title row; the link to Cool Head is an icon in the corner, said in full in Settings', () => {
  const linked = { status: 'linked', state: { auto: true }, at: NOW, memory: 'fine' };
  const t = tree([tab({ active: true })], state({ link: { status: 'notLinked' } }));
  assert.equal(t.key('link').attrs['aria-label'], Words.LINK_TEXT.notLinked);
  assert.ok(!t.all.some((e) => t.has(e, 'brand')), 'no title row');
  const set = tree([tab({ active: true })], state({ link: { status: 'notLinked' } }), { screen: 'settings' });
  const card = set.all.find((e) => e.attrs.id === 'coolhead-card');
  assert.ok(card, 'Settings opens with the Cool Head card');
  assert.ok(card.textContent.includes(Words.LINK_TEXT.notLinked) && card.textContent.includes(Words.NOTICE_HAVE_IT));
  const alone = tree([tab({ active: true })], state(), {}, { isMac: false });
  assert.equal(alone.key('link'), undefined, 'no corner icon where there is no Cool Head');
  void linked;
});

test('Merge opens its choice of windows under the tools; Cancel and the row close it; none open, it says so', () => {
  const choice = tree([tab({ active: true })], state(), { merge: true }, { extra: { merge: { others: [{ id: 2, title: 'Team wiki', n: 8 }] } } });
  assert.equal(choice.key('merge').attrs['aria-expanded'], 'true');
  assert.equal(choice.key('merge-2').attrs['aria-label'], `${Words.MERGE_HERE}: Team wiki`);
  assert.ok(choice.key('merge-cancel'));
  const none = tree([tab({ active: true })], state(), { merge: true });
  assert.ok(none.all.some((e) => e.tagName === 'P' && e.textContent === Words.MERGE_NONE));
  assert.equal(tree([tab({ active: true })], state()).key('merge').attrs['aria-expanded'], 'false');
});

test('what a tool just did shows under the tools, with Undo only where it can be undone', () => {
  const withUndo = tree([tab({ active: true })], state(), { done: { text: 'Done.', undo: { kind: 'wake', tabIds: [1] } } });
  assert.ok(withUndo.key('undo'));
  assert.ok(withUndo.all.some((e) => withUndo.has(e, 'toolsaid') && e.textContent.startsWith('Done.')));
  const without = tree([tab({ active: true })], state(), { done: { text: 'Nothing to sleep.', undo: null } });
  assert.equal(without.key('undo'), undefined);
});

test('the review\'s small points: one tab stop in Effort, Auto waiting says what it needs, Merge names its card, and a result is not "nothing to suggest"', () => {
  // Auto chosen but waiting for Cool Head: the one tab stop is Auto, the chosen one
  const t = tree([tab({ active: true })], state({ level: 'auto' }));
  const radios = t.all.filter((e) => e.attrs.role === 'radio');
  assert.deepEqual(radios.map((e) => e.attrs.tabindex), ['0', '-1', '-1', '-1']);
  // a level stored that is not offered here (Auto, off a Mac): the first level is the tab stop
  const alone = tree([tab({ active: true })], state({ level: 'auto' }), {}, { isMac: false });
  assert.deepEqual(alone.all.filter((e) => e.attrs.role === 'radio').map((e) => e.attrs.tabindex), ['0', '-1', '-1']);
  // hovering Auto while it waits says only what it needs, not "Auto: Auto needs"
  const l = tree([tab({ active: true })], state({ level: 'light' }));
  const auto = l.all.find((e) => e.attrs['data-choice'] === 'auto');
  auto.listeners.mouseenter();
  assert.equal(l.all.find((e) => e.attrs.id === 'eff-line').textContent, Words.AUTO_NEEDS);
  // Merge's row points at the card it opens, only while it is open
  const m = tree([tab({ active: true })], state(), { merge: true });
  assert.equal(m.key('merge').attrs['aria-controls'], 'merge-card');
  assert.ok(m.all.some((e) => e.attrs.id === 'merge-card'));
  assert.equal(tree([tab({ active: true })], state()).key('merge').attrs['aria-controls'], undefined);
  // just after Close duplicates, the result card is on the page, and the page does not say there is nothing
  const done = tree([tab({ active: true })], state({ extRecDismissed: true, closedDups: { at: NOW - 1000, groups: [{ title: 'A', n: 1 }] } }), { screen: 'suggestions' });
  assert.ok(done.all.some((e) => e.attrs.id === 'dup-h'));
  assert.ok(!done.all.some((e) => e.textContent === Words.SUGGESTIONS_NONE && e.tagName === 'P'));
  const none = tree([tab({ active: true })], state({ extRecDismissed: true }), { screen: 'suggestions' });
  assert.ok(none.all.some((e) => e.tagName === 'P' && e.textContent === Words.SUGGESTIONS_NONE));
});

// Moving the pointer along the Effort bar, as a browser reports it: leaving one level fires on that level before
// the next fires, and the gap and divider after Auto, and the pills' rounded ends, belong to no level. The line must
// not fall back to the chosen level's between two others; it does when the pointer leaves the whole bar.
test('Effort: the line keeps the last level the pointer was over until the pointer leaves the bar', () => {
  const t = tree([tab({ active: true })], state({ level: 'focus' }), {}, { extra: {} });
  const line = () => t.all.find((e) => e.attrs.id === 'eff-line').textContent;
  const level = (id) => t.all.find((e) => e.attrs['data-choice'] === id);
  const bar = t.all.find((e) => e.attrs.role === 'radiogroup' && e.attrs['aria-labelledby'] === 'eff-label');
  const own = line();
  assert.ok(own.startsWith('Focus'));
  // Auto, then the gap after it (Auto's leave fires, no level's enter), then Light
  level('auto').listeners.mouseenter();
  const overAuto = line();
  assert.notEqual(overAuto, own);
  level('auto').listeners.mouseleave?.();
  assert.equal(line(), overAuto, 'in the gap after Auto, the line still says Auto, not the chosen Focus');
  level('light').listeners.mouseenter();
  assert.ok(line().startsWith('Light'));
  level('light').listeners.mouseleave?.();
  assert.ok(line().startsWith('Light'), 'between Light and Balanced, still Light');
  // out of the bar: the chosen level's line again
  bar.listeners.mouseleave();
  assert.equal(line(), own);
});

// The space under the bar is the tallest line it can show, so a line of two rows doesn't push the bar up under a still
// pointer: every line, hidden, in the same place as the one shown; the one shown is the only one read out.
test('Effort: room under the bar for every line it can show, hidden and not read out', () => {
  const check = (s, i = {}) => {
    const t = tree([tab({ active: true })], s, {}, i);
    const box = t.all.find((e) => t.has(e, 'efflines'));
    const [shown, ...room] = box.children;
    assert.equal(shown.attrs.id, 'eff-line');
    assert.ok(room.every((e) => t.has(e, 'room') && t.has(e, 'effline') && e.attrs['aria-hidden'] === 'true'));
    // what the line can say: its own line, and each other level's; previews in italics, as the line shows them
    const radios = t.all.filter((e) => e.attrs.role === 'radio');
    const chosen = radios.find((e) => e.attrs['aria-checked'] === 'true')?.attrs['data-choice'];
    const said = [shown.textContent];
    for (const r of radios.filter((e) => e.attrs['data-choice'] !== chosen)) { r.listeners.mouseenter(); said.push(shown.textContent); }
    assert.deepEqual(room.map((e) => e.textContent), said);
    assert.deepEqual(room.map((e) => t.has(e, 'preview')), said.map((_, n) => n > 0));
  };
  check(state({ level: 'light' }));
  check(state({ level: 'auto' }));
  check(state({ level: 'balanced' }), { isMac: false });
  check(state({ level: 'light', session: { active: true, tabIds: [], startedAt: NOW - MIN } }));
});

test('Effort: the hidden lines share the shown line\'s place and take no space of their own', async () => {
  const fs = await import('node:fs');
  const css = fs.readFileSync(new URL('../popup/popup.css', import.meta.url), 'utf8');
  assert.match(css, /\.efflines \{[^}]*display: grid;/);
  assert.match(css, /\.efflines > \.effline \{[^}]*grid-area: 1 \/ 1;[^}]*margin: 0;/);
  assert.match(css, /\.effline\.room \{[^}]*visibility: hidden;/);
});

// Pointer and keyboard each leave the line to the other: leaving the bar shows the level with focus, and focus
// leaving shows the level under the pointer; only when neither is on a level does the chosen level's line return.
test('Effort: the pointer leaving falls back to the level with focus, and focus leaving to the level under the pointer', () => {
  const t = tree([tab({ active: true })], state({ level: 'focus' }));
  const line = () => t.all.find((e) => e.attrs.id === 'eff-line').textContent;
  const level = (id) => t.all.find((e) => e.attrs['data-choice'] === id);
  const bar = t.all.find((e) => e.attrs.role === 'radiogroup' && e.attrs['aria-labelledby'] === 'eff-label');
  const own = line();
  level('light').listeners.focus();
  level('balanced').listeners.mouseenter();
  assert.ok(line().startsWith('Balanced'));
  bar.listeners.mouseleave();
  assert.ok(line().startsWith('Light'), 'focus is still on Light');
  level('balanced').listeners.mouseenter();
  level('light').listeners.blur();
  assert.ok(line().startsWith('Balanced'), 'the pointer is still on Balanced');
  bar.listeners.mouseleave();
  assert.equal(line(), own);
});
