// A stand-in page for popup/popup.js in Node (from the review of this change): the El stand-in of render-cues.test.js,
// with focus, and a chrome.runtime.sendMessage the test answers, so a tool's reply can be held back and let go later.
export class El {
  constructor(tag) { this.tagName = tag.toUpperCase(); this.children = []; this.attrs = {}; this.dataset = {}; this.style = {}; this._text = ''; this.className = ''; this.listeners = {}; this.parentElement = null; }
  setAttribute(k, v) { if (k === 'class') this.className = String(v); else this.attrs[k] = String(v); if (k.startsWith('data-')) this.dataset[k.slice(5).replace(/-./g, (m) => m[1].toUpperCase())] = String(v); }
  getAttribute(k) { return k === 'class' ? this.className : this.attrs[k] ?? null; }
  addEventListener(n, f) { (this.listeners[n] ||= []).push(f); }
  append(...k) { for (const c of k) { const e = typeof c === 'string' ? Object.assign(new El('#text'), { _text: c }) : c; e.parentElement = this; this.children.push(e); } }
  appendChild(c) { this.append(c); return c; }
  replaceChildren(...k) { this.children = []; this.append(...k); }
  set textContent(v) { this._text = String(v); this.children = []; }
  get textContent() { return this._text + this.children.map((c) => c.textContent).join(''); }
  get id() { return this.attrs.id; }
  get tabIndex() { return this.attrs.tabindex; }
  get classList() { const el = this; return { toggle(c, on) { const s = new Set(el.className.split(/\s+/).filter(Boolean)); if (on ?? !s.has(c)) s.add(c); else s.delete(c); el.className = [...s].join(' '); }, contains: (c) => el.className.split(/\s+/).includes(c) }; }
  get childNodes() { return this.children; }
  focus() { document.activeElement = this; }
  scrollIntoView() {}
  *walk() { yield this; for (const c of this.children) yield* c.walk(); }
  querySelectorAll(sel) {
    const m = sel.match(/^\[data-(key|level)="(.*)"\]$/);
    if (m) return [...this.walk()].filter((e) => e !== this && e.attrs[`data-${m[1]}`] === m[2]);
    if (sel === 'main button, main input') { const main = this.querySelector('main'); return main ? [...main.walk()].filter((e) => e.tagName === 'BUTTON' || e.tagName === 'INPUT') : []; }
    return [...this.walk()].filter((e) => e !== this && sel.split(/[ ,]/).some((s) => s === e.tagName.toLowerCase() || (s.startsWith('.') && e.className.split(/\s+/).includes(s.slice(1)))));
  }
  querySelector(sel) { return this.querySelectorAll(sel)[0] || null; }
  get scrollTop() { return 0; } set scrollTop(v) {}
  get clientHeight() { return 0; } get scrollHeight() { return 0; }
  fire(n, extra = {}) { for (const f of this.listeners[n] || []) f({ currentTarget: this, target: this, stopPropagation() {}, preventDefault() { this.prevented = true; }, ...extra }); }
}
const deep = () => new Proxy(function () {}, { get: () => deep(), apply: () => deep(), set: () => true });
El.prototype.getContext = () => deep();
const root = new El('div'); const say = new El('div');
globalThis.document = { createElement: (t) => new El(t), createElementNS: (_, t) => new El(t), importNode: (n) => n, activeElement: null, body: {},
  documentElement: new El('html'), getElementById: (id) => (id === 'app' ? root : id === 'say' ? say : null), addEventListener() {} };
globalThis.DOMParser = class { parseFromString() { return { documentElement: { childNodes: [] } }; } };
globalThis.getComputedStyle = () => ({ color: 'rgb(0,0,0)' });
globalThis.CSS = { escape: (s) => s };
globalThis.window = { matchMedia: () => ({ matches: false, addEventListener() {} }), close() {} };
const ev = () => ({ addListener() {} });
export const timers = [];
const realSetTimeout = setTimeout;
globalThis.setTimeout = (fn, ms) => { if (ms >= 1000) { const t = { fn, ms, live: true }; timers.push(t); return t; } return realSetTimeout(fn, ms); };
globalThis.clearTimeout = (t) => { if (t && typeof t === 'object') t.live = false; };
export const H = { view: null, hold: null, sent: [] };
globalThis.chrome = {
  runtime: { onMessage: { addListener: (f) => { H.onMessage = f; } }, sendMessage: (m) => { H.sent.push(m); if (m.type === 'view') return Promise.resolve(H.view); if (m.type === 'start') return Promise.resolve(H.start); if (m.type === 'act' && m.action === 'theme') return Promise.resolve(null);
    if (m.type === 'act') { if (H.hold) return new Promise((res) => { H.hold.push(() => res(H.reply(m))); }); return Promise.resolve(H.reply(m)); } return Promise.resolve(null); } },
  storage: { onChanged: { addListener: (f) => { H.storageChanged = f; } } }, tabs: { onUpdated: ev(), onRemoved: ev(), onCreated: ev(), onActivated: ev(), update: async () => null, create: async () => null },
  windows: { update: async () => null }, permissions: { request: async () => false },
};
H.reply = (m) => ({ said: `did ${m.action}`, undo: ['sleepOthers', 'merge'].includes(m.action) ? `token-${m.action}` : undefined, view: H.view });
H.start = { suggested: [], rows: [], windowId: 1, windowTabs: 0, others: [], resting: false };
export { root, say };
export const flush = () => new Promise((r) => realSetTimeout(r, 120));
export const key = (k) => root.querySelector(`[data-key="${k}"]`);
export const click = async (k) => { const e = key(k); if (!e) throw new Error(`no ${k}`); e.focus(); e.fire('click'); await flush(); };
export const text = () => root.textContent;
