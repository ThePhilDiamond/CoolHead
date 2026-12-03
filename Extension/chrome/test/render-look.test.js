// Draws Settings with the real render.js through the same stand-in for the page as render-cues.test.js: the Appearance
// card shows each choice in the Effort bar's pill, the stored one checked and the one tab stop, and choosing one asks for it.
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
// the toolbar icon drawings in Settings draw on a canvas; here every drawing call does nothing
const ctx = new Proxy({}, { get: (_, k) => (k === 'canvas' ? {} : () => ({ addColorStop() {} })), set: () => true });
El.prototype.getContext = () => ctx;

const { render } = await import('../popup/render.js');
const { buildView } = await import('../src/logic/view.js');
const { LOCAL_DEFAULTS, SESSION_DEFAULTS } = await import('../src/store.js');
const { NOW } = await import('./helpers.js');

function settings(look) {
  const s = { ...structuredClone(LOCAL_DEFAULTS), ...structuredClone(SESSION_DEFAULTS), ...(look === undefined ? {} : { look }) };
  const v = buildView({ tabs: [], s, now: NOW, focusedWindowId: 1, isMac: true, memInfo: null, version: '1.0.0' });
  const asked = [];
  const on = new Proxy({}, { get: (_, k) => (...a) => asked.push([k, ...a]) });
  const root = new El('div');
  render(root, v, { screen: 'settings', ticked: new Set() }, on);
  const radios = [...root.walk()].filter((e) => e.attrs.role === 'radio' && e.attrs['data-key']?.startsWith('look-'));
  const group = [...root.walk()].find((e) => e.attrs.role === 'radiogroup' && e.attrs['aria-labelledby'] === 'look-h');
  return {
    radios, group, asked,
    values: radios.map((e) => e.dataset.choice),
    checked: radios.filter((e) => e.attrs['aria-checked'] === 'true').map((e) => e.dataset.choice),
    stops: radios.filter((e) => e.attrs.tabindex === '0').map((e) => e.dataset.choice),
  };
}

test('Appearance in Settings: three choices, the stored one checked, System when none is stored', () => {
  for (const [look, want] of [[undefined, 'system'], ['light', 'light'], ['dark', 'dark'], ['sepia', 'system']]) {
    const r = settings(look);
    assert.deepEqual(r.values, ['system', 'light', 'dark'], String(look));
    assert.deepEqual(r.checked, [want], String(look));
    assert.deepEqual(r.stops, [want], `${look}: one tab stop, the chosen one`);
    assert.ok(r.group.className.split(/\s+/).includes('choices'), 'the same pill as Effort');
  }
});

test('choosing one asks for it by name', () => {
  const r = settings('system');
  r.radios.find((e) => e.dataset.choice === 'dark').listeners.click();
  assert.deepEqual(r.asked.filter((a) => a[0] === 'look'), [['look', 'dark']]);
});

test('arrow keys move along the Appearance pill without choosing', () => {
  const r = settings('light');
  const focused = [];
  for (const e of r.radios) e.focus = () => focused.push(e.dataset.choice);
  const light = r.radios.find((e) => e.dataset.choice === 'light');
  light.parentElement = r.group;
  // the stand-in page finds only data-key; here the group finds a choice by data-choice, as the real page does
  r.group.querySelector = (sel) => r.radios.find((e) => sel === `[data-choice="${e.dataset.choice}"]`) || null;
  for (const [key, want] of [['ArrowRight', 'dark'], ['ArrowLeft', 'system'], ['Home', 'system'], ['End', 'dark']]) {
    light.listeners.keydown({ key, currentTarget: light, preventDefault() {} });
    assert.equal(focused.at(-1), want, key);
  }
  assert.deepEqual(r.asked.filter((a) => a[0] === 'look'), [], 'moving chooses nothing');
});

// The toolbar icon card in the same Settings: a row for each style, the stored one checked, and a click asks for it.
function iconPicker(iconStyle) {
  const s = { ...structuredClone(LOCAL_DEFAULTS), ...structuredClone(SESSION_DEFAULTS), ...(iconStyle === undefined ? {} : { iconStyle }) };
  const v = buildView({ tabs: [], s, now: NOW, focusedWindowId: 1, isMac: true, memInfo: null, version: '1.0.0' });
  const asked = [];
  const on = new Proxy({}, { get: (_, k) => (...a) => asked.push([k, ...a]) });
  const root = new El('div');
  render(root, v, { screen: 'settings', ticked: new Set() }, on);
  const rows = [...root.walk()].filter((e) => e.attrs['data-key']?.startsWith('icon-'));
  return { rows, asked, checked: rows.filter((e) => e.attrs['aria-checked'] === 'true').map((e) => e.attrs['data-key']) };
}

test('Toolbar icon in Settings: three styles, the blue tile third, the stored one checked, the badge when none or unknown', () => {
  for (const [stored, want] of [[undefined, 'icon-badge'], ['melting', 'icon-melting'], ['tile', 'icon-tile'], ['sparkly', 'icon-badge']]) {
    const r = iconPicker(stored);
    assert.deepEqual(r.rows.map((e) => e.attrs['data-key']), ['icon-badge', 'icon-melting', 'icon-tile'], String(stored));
    assert.deepEqual(r.checked, [want], String(stored));
  }
  const tile = iconPicker('badge').rows[2];
  assert.ok(tile.attrs['aria-label'].startsWith('Blue tile. Higher contrast. '));
  assert.equal([...tile.walk()].filter((e) => e.tagName === 'CANVAS').length, 3);
});

test('choosing the blue tile asks for it by name', () => {
  const r = iconPicker('badge');
  r.rows[2].listeners.click();
  assert.deepEqual(r.asked.filter((a) => a[0] === 'iconStyle'), [['iconStyle', 'tile']]);
});

// The drawings are hidden from screen readers, so each row's name says what the style draws at each level, in the
// columns' order; the badge and the melting snowflake say what Cool Head's own Settings say of them.
test('each toolbar icon row tells a screen reader what it draws at each level', async () => {
  const { readFile } = await import('node:fs/promises');
  const W = await import('../src/logic/words.js');
  const { rows } = iconPicker('badge');
  assert.deepEqual(rows.map((r) => r.attrs['aria-label']), [
    'Status badge. Shapes and colors. A dripping snowflake with a mark at its top right. Memory fine: a green circle. Tight: a yellow triangle. Very tight: a red octagon.',
    'Melting snowflake. Color-blind friendly. Memory fine: a whole snowflake. Tight: a melting snowflake. Very tight: a snowflake in flames.',
    'Blue tile. Higher contrast. A white snowflake on a blue tile, with a mark at its top right. Memory fine: a green circle. Tight: a yellow triangle. Very tight: a red octagon.',
  ]);
  for (const r of rows) assert.equal(r.attrs['aria-describedby'], undefined, 'said in the name, not a description VoiceOver may skip');
  for (const [style] of W.ICON_STYLES) assert.equal(new Set(W.ICON_LOOKS[style][1]).size, W.ICON_LEVELS.length, `${style}: a drawing per level`);
  // the app's words for the same two styles (Sources/CoolHeadCore/IconPickerWords.swift), comments set aside
  const swift = (await readFile(new URL('../../../Sources/CoolHeadCore/IconPickerWords.swift', import.meta.url), 'utf8'))
    .split('\n').map((l) => l.replace(/\/\/.*$/, '')).join('\n');
  const strings = (s) => [...s.matchAll(/"((?:[^"\\]|\\.)*)"/g)].map((x) => x[1]);
  for (const [style, name, how] of W.ICON_STYLES.filter(([k]) => k !== 'tile')) {
    const m = swift.match(new RegExp(`Style\\(key: "${style}",([\\s\\S]*?)\\]\\)`));
    assert.ok(m, `the app has no style ${style}`);
    const fields = m[1];
    assert.equal(strings(fields.match(/name: ("[^"]*")/)[1])[0], name, `${style}'s name`);
    assert.equal(strings(fields.match(/how: ("[^"]*")/)[1])[0], how, `${style}'s reason`);
    assert.equal(strings(fields.match(/lead: ("[^"]*")/)[1])[0], W.ICON_LOOKS[style][0], `${style}'s lead`);
    assert.deepEqual(strings(fields.match(/looks: \[([^\]]*)/)[1]), W.ICON_LOOKS[style][1], `${style}'s drawings`);
  }
});
