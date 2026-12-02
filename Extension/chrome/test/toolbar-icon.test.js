// The toolbar icon's styles: the blue tile drawn as its contrast checks say (the Cool Head blue tile, a rim on a dark
// toolbar only, the white flake, each level's badge color with its near-black outline, no badge without a reading), the
// stored style read back, and anything else drawn and read as the badge style, as before the third style.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { drawToolbarIcon, ICON_STYLES, iconStyleOf, BADGE, EDGE_ON_LIGHT, ICE_ON_LIGHT, FLAME_EDGE_ON_LIGHT, EDGE_WIDTH } from '../src/logic/toolbar-icon.js';
import * as W from '../src/logic/words.js';
import { buildView } from '../src/logic/view.js';
import { LOCAL_DEFAULTS, SESSION_DEFAULTS } from '../src/store.js';
import { NOW } from './helpers.js';

// A 2D context that records each fill and stroke with the color, mode, width, and join it used and the path it drew,
// and keeps its drawing state, the transform included, as a canvas does across save and restore.
const FRESH = { fillStyle: '#000', strokeStyle: '#000', lineWidth: 1, lineCap: 'butt', lineJoin: 'miter', globalCompositeOperation: 'source-over', transform: [], clips: 0 };
function recorder() {
  const ops = [];
  const state = structuredClone(FRESH);
  const stack = [];
  let path = [];
  return new Proxy(state, {
    get(t, k) {
      if (k in t) return t[k];
      if (k === 'ops') return ops;
      if (k === 'stack') return stack;
      // a copy, as a canvas keeps a gradient fill across save and restore (structuredClone can't copy one), with each
      // transform step copied too, so a step changed in place still shows as a leak
      if (k === 'save') return () => stack.push({ ...t, transform: t.transform.map((step) => [...step]) });
      // a clip is part of the drawing state: it lasts until the restore that undoes it
      if (k === 'clip') return () => { t.clips += 1; path.push('clip'); };
      if (k === 'restore') return () => { if (stack.length) Object.assign(t, stack.pop()); };
      if (k === 'translate' || k === 'scale' || k === 'rotate') return (...a) => { t.transform = [...t.transform, [k, ...a]]; };
      if (k === 'beginPath') return () => { path = []; };
      if (k === 'fill') return () => ops.push({ op: 'fill', color: t.fillStyle, mode: t.globalCompositeOperation, path: [...path] });
      if (k === 'stroke') return () => ops.push({ op: 'stroke', color: t.strokeStyle, mode: t.globalCompositeOperation, width: t.lineWidth, join: t.lineJoin, clips: t.clips, path: [...path] });
      if (k === 'createLinearGradient') return () => ({ addColorStop() {} });
      return () => { path.push(k); };
    },
    set(t, k, v) { t[k] = v; return true; },
  });
}
const draw = (style, level, dark, size = 32) => { const c = recorder(); drawToolbarIcon(c, size, level, dark, style); return c.ops; };
const fills = (ops) => ops.filter((o) => o.op === 'fill' && o.mode !== 'destination-out').map((o) => o.color);
// each level's badge shape, by the path that drew it: a circle is an arc, the triangle rounded corners, the octagon lines
const SHAPE = { good: (p) => p.includes('arc') && !p.includes('arcTo') && !p.includes('lineTo'), warning: (p) => p.filter((k) => k === 'arcTo').length === 3 && !p.includes('lineTo'), issue: (p) => p.filter((k) => k === 'lineTo').length === 7 && !p.includes('arc') };
const strokes = (ops) => ops.filter((o) => o.op === 'stroke').map((o) => o.color);

test('the blue tile: a Cool Head blue tile with a white flake, and each level\'s badge in its color, outlined in near-black', () => {
  for (const [level, color] of [['good', '#34C759'], ['warning', '#FFBD00'], ['issue', '#FF3B30']]) {
    for (const dark of [false, true]) {
      const ops = draw('tile', level, dark);
      const tileFill = ops.find((o) => o.op === 'fill' && o.color === '#1769D1');
      assert.ok(tileFill && tileFill.path.includes('roundRect'), `${level}: the tile`);
      assert.ok(strokes(ops).includes('#FFFFFF'), `${level}: the white flake`);
      const gap = ops.find((o) => o.op === 'fill' && o.mode === 'destination-out');
      assert.ok(gap, `${level}: the gap around the badge`);
      assert.match(gap.color, /^#[0-9A-F]{3}([0-9A-F]{3})?$/i, `${level}: the gap erased with an opaque fill, so it's fully clear`);
      const i = ops.findIndex((o) => o.op === 'fill' && o.color === color);
      assert.ok(i >= 0, `${level}: the badge's color`);
      assert.equal(ops[i].mode, 'source-over', `${level}: the badge is drawn, not erased`);
      assert.ok(SHAPE[level](ops[i].path), `${level}: the badge's shape, ${ops[i].path.join(' ')}`);
      assert.equal(ops[i + 1].op, 'stroke');
      assert.equal(ops[i + 1].color, '#202124', `${level}: the badge's outline`);
      assert.equal(ops[i + 1].mode, 'source-over', `${level}: the outline is drawn, not erased`);
      assert.equal(ops[i + 1].join, 'round', `${level}: the outline's corners are round`);
    }
  }
});

test('the gap around the badge is fully clear in both styles that have one: erased with an opaque fill', () => {
  for (const style of ['badge', 'tile']) {
    for (const level of ['good', 'warning', 'issue']) {
      for (const dark of [false, true]) {
        const gaps = draw(style, level, dark).filter((o) => o.mode === 'destination-out');
        assert.equal(gaps.length, 1, `${style} ${level}`);
        assert.match(gaps[0].color, /^#[0-9A-F]{3}([0-9A-F]{3})?$/i, `${style} ${level} ${dark}`);
      }
    }
  }
});

test('the blue tile has a rim of the lighter blue on a dark toolbar only', () => {
  for (const level of [null, 'good', 'warning', 'issue']) {
    assert.ok(strokes(draw('tile', level, true)).includes('#4A9EFF'), `${level} dark`);
    assert.ok(!strokes(draw('tile', level, false)).includes('#4A9EFF'), `${level} light`);
  }
});

test('the blue tile is drawn bolder at 16 pixels than at 32, where each pixel is larger', () => {
  const widths = (size) => {
    const ops = draw('tile', 'good', true, size);
    const flake = ops.filter((o) => o.op === 'stroke' && o.color === '#FFFFFF').map((o) => o.width);
    return { rim: ops.find((o) => o.color === '#4A9EFF').width, flake: [...new Set(flake)], outline: ops.find((o) => o.op === 'stroke' && o.color === '#202124').width };
  };
  assert.deepEqual(widths(16), { rim: 1.1, flake: [1.7], outline: 1.0 });
  assert.deepEqual(widths(32), { rim: 0.8, flake: [1.5], outline: 0.8 });
  assert.deepEqual(widths(44), widths(32));
});

test('every style leaves the context as it found it, so the next drawing starts clean', () => {
  for (const style of ICON_STYLES) {
    for (const level of [null, 'good', 'warning', 'issue']) {
      for (const dark of [false, true]) {
        for (const size of [16, 32]) {
          const c = recorder();
          drawToolbarIcon(c, size, level, dark, style);
          const at = `${style} ${level} ${dark} ${size}`;
          assert.equal(c.stack.length, 0, `${at}: every save restored`);
          for (const [k, v] of Object.entries(FRESH)) assert.deepEqual(c[k], v, `${at}: ${k}`);
        }
      }
    }
  }
});

test('the blue tile shows no badge without a reading from Cool Head', () => {
  const ops = draw('tile', null, false);
  assert.ok(fills(ops).includes('#1769D1'));
  assert.ok(!ops.some((o) => o.mode === 'destination-out'));
  for (const c of ['#34C759', '#FFBD00', '#FF3B30', '#202124']) assert.ok(![...fills(ops), ...strokes(ops)].includes(c), c);
});

test('an unknown style draws as the badge style, the default', () => {
  for (const dark of [false, true]) {
    for (const level of [null, 'good', 'warning', 'issue']) {
      assert.deepEqual(draw('sparkly', level, dark), draw('badge', level, dark));
      assert.deepEqual(draw(undefined, level, dark), draw('badge', level, dark));
    }
  }
  assert.ok(!fills(draw('sparkly', 'good', false)).includes('#1769D1'));
});

test('the three styles draw differently from one another, at both sizes', () => {
  for (const size of [16, 32]) {
    const [a, b, c] = ICON_STYLES.map((s) => JSON.stringify(draw(s, 'warning', false, size)));
    assert.ok(a !== b && b !== c && a !== c, String(size));
  }
});

test('the stored style is kept when it is one of the three, and is the badge for anything else', () => {
  assert.deepEqual(ICON_STYLES, ['badge', 'melting', 'tile']);
  for (const s of ICON_STYLES) assert.equal(iconStyleOf(s), s);
  for (const s of [undefined, null, '', 'Tile', 'blue', 7, {}]) assert.equal(iconStyleOf(s), 'badge');
});

test('Settings offers each style the icon draws, in the same order, the blue tile third', () => {
  assert.deepEqual(W.ICON_STYLES.map(([k]) => k), ICON_STYLES);
  assert.deepEqual(W.ICON_STYLES[2], ['tile', 'Blue tile', 'Higher contrast']);
});

test('the popup reads the stored style: the blue tile as stored, anything else as the badge', () => {
  const read = (iconStyle) => {
    const s = { ...structuredClone(LOCAL_DEFAULTS), ...structuredClone(SESSION_DEFAULTS), ...(iconStyle === undefined ? {} : { iconStyle }) };
    return buildView({ tabs: [], s, now: NOW, focusedWindowId: 1, isMac: true, memInfo: null, version: '1.0.0' }).settings.iconStyle;
  };
  assert.equal(read('tile'), 'tile');
  assert.equal(read('melting'), 'melting');
  assert.equal(read(undefined), 'badge');
  assert.equal(read('sparkly'), 'badge');
});

// On a light toolbar: each badge (badge style) keeps its color and gets an edge inside it in a dark shade of that color,
// the drops are a deeper blue, and the flame (melting style) a dark red edge; a dark toolbar is as before. The colors
// reach 3:1 on Chrome's light toolbars and are each their badge's own hue, darker.
const LIGHT_TOOLBARS = ['#FFFFFF', '#F1F3F4'];
function lum(hex) {
  const v = [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16) / 255).map((c) => (c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4));
  return 0.2126 * v[0] + 0.7152 * v[1] + 0.0722 * v[2];
}
const ratio = (a, b) => { const [hi, lo] = [lum(a), lum(b)].sort((x, y) => y - x); return (hi + 0.05) / (lo + 0.05); };
function hue(hex) {
  const [r, g, b] = [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16) / 255);
  const max = Math.max(r, g, b), d = max - Math.min(r, g, b);
  if (d === 0) return 0;
  const h = max === r ? ((g - b) / d) % 6 : max === g ? (b - r) / d + 2 : (r - g) / d + 4;
  return (h * 60 + 360) % 360;
}

test('on a light toolbar the colors reach 3:1, and each edge is a darker shade of its own badge', () => {
  for (const bg of LIGHT_TOOLBARS) {
    for (const c of [...Object.values(EDGE_ON_LIGHT), ICE_ON_LIGHT, FLAME_EDGE_ON_LIGHT]) {
      assert.ok(ratio(c, bg) >= 3, `${c} on ${bg}: ${ratio(c, bg).toFixed(2)}:1`);
    }
  }
  for (const level of ['good', 'warning', 'issue']) {
    const d = Math.abs(hue(EDGE_ON_LIGHT[level]) - hue(BADGE[level]));
    assert.ok(Math.min(d, 360 - d) <= 15, `${level}: the edge's hue is the badge's`);
    assert.ok(lum(EDGE_ON_LIGHT[level]) < lum(BADGE[level]), `${level}: the edge is darker than the badge`);
  }
});

test('the badge style: on a light toolbar each badge gets its edge inside it; on a dark one the fine edge as before', () => {
  for (const size of [16, 32]) {
    for (const level of ['good', 'warning', 'issue']) {
      const light = draw('badge', level, false, size);
      const i = light.findIndex((o) => o.op === 'fill' && o.color === BADGE[level]);
      assert.ok(i >= 0 && SHAPE[level](light[i].path), `${level} ${size}: the badge`);
      const edge = light[i + 1];
      assert.equal(edge.op, 'stroke');
      assert.equal(edge.color, EDGE_ON_LIGHT[level], `${level} ${size}: its edge's color`);
      assert.equal(edge.width, EDGE_WIDTH * 2, `${level} ${size}: twice the edge, half of it clipped away outside`);
      assert.equal(edge.join, 'round');
      assert.ok(edge.path.includes('clip'), `${level} ${size}: clipped to the badge, so the edge stays inside`);
      assert.ok(SHAPE[level](edge.path.filter((k) => k !== 'clip')), `${level} ${size}: the edge follows the badge's shape`);
      const dark = draw('badge', level, true, size);
      const j = dark.findIndex((o) => o.op === 'fill' && o.color === BADGE[level]);
      assert.equal(dark[j + 1].color, 'rgba(0,0,0,0.45)', `${level} ${size}: a dark toolbar keeps the fine edge`);
      assert.equal(dark[j + 1].width, 0.6);
      assert.ok(!dark.some((o) => Object.values(EDGE_ON_LIGHT).includes(o.color)), `${level} ${size}: no light edge on dark`);
    }
  }
});

test('the drops are deeper on a light toolbar, and the flame gets a dark red edge there', () => {
  for (const [style, level] of [['badge', null], ['badge', 'good'], ['melting', 'warning']]) {
    assert.ok(fills(draw(style, level, false)).includes(ICE_ON_LIGHT), `${style} ${level}: deeper drops on light`);
    assert.ok(!fills(draw(style, level, false)).includes('#59B8FF'), `${style} ${level}: not the pale drops on light`);
    assert.ok(fills(draw(style, level, true)).includes('#59B8FF'), `${style} ${level}: the drops as before on dark`);
  }
  const fire = draw('melting', 'issue', false);
  const i = fire.findIndex((o) => o.op === 'stroke' && o.color === FLAME_EDGE_ON_LIGHT);
  const edge = fire[i];
  assert.ok(edge && edge.path.includes('clip') && edge.join === 'round', 'the flame\'s edge, inside it');
  assert.equal(edge.width, 2, 'the flame\'s edge, 1 unit inside it, drawn 2 wide with half clipped away');
  assert.equal(fire[i - 1].op, 'fill', 'the edge comes straight after the flame\'s fill');
  assert.deepEqual(edge.path.filter((k) => k !== 'clip'), fire[i - 1].path, 'the edge follows the flame\'s own outline');
  // the clip that keeps the edge inside ends with it: the white flake drawn after it is not clipped to the flame
  const flake = fire.slice(i + 1).filter((o) => o.op === 'stroke' && o.color === '#FFFFFF');
  assert.ok(flake.length > 0 && flake.every((o) => o.clips === 0), 'the white flake is drawn unclipped');
  assert.ok(!draw('melting', 'issue', true).some((o) => o.color === FLAME_EDGE_ON_LIGHT), 'no flame edge on dark');
});
