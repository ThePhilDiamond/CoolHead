// Draws Settings with the real render.js through the same stand-in for the page as render-cues.test.js: the Appearance
// card shows each choice, the stored one checked, and choosing one asks for it.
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
  const radios = [...root.walk()].filter((e) => e.tagName === 'INPUT' && e.attrs.name === 'look');
  return { radios, asked, checked: radios.filter((e) => e.checked).map((e) => e.value) };
}

test('Appearance in Settings: three choices, the stored one checked, System when none is stored', () => {
  for (const [look, want] of [[undefined, 'system'], ['light', 'light'], ['dark', 'dark'], ['sepia', 'system']]) {
    const r = settings(look);
    assert.deepEqual(r.radios.map((e) => e.value), ['system', 'light', 'dark'], String(look));
    assert.deepEqual(r.checked, [want], String(look));
  }
});

test('choosing one asks for it by name', () => {
  const r = settings('system');
  r.radios.find((e) => e.value === 'dark').listeners.change();
  assert.deepEqual(r.asked.filter((a) => a[0] === 'look'), [['look', 'dark']]);
});
