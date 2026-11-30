// The toolbar icon style through the real worker: choosing the blue tile in Settings stores it and redraws Chrome's
// toolbar icon as the tile at both sizes; a stored blue tile is drawn on the next redraw; a dark toolbar adds the rim;
// anything else asked for is stored and drawn as the badge style. In a file of its own, because the worker listens only
// to the first fake Chrome it meets in a file.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { install, loadWorker } from './fake-chrome.mjs';

// Each canvas records the colors it filled and stroked; getImageData hands that record to setIcon.
class FakeCanvas {
  constructor(w, h) { this.size = [w, h]; this.ops = []; }
  getContext() {
    const ops = this.ops, size = this.size;
    const t = { fillStyle: '', strokeStyle: '', globalCompositeOperation: 'source-over', lineWidth: 1 };
    const stack = [];
    return new Proxy(t, {
      get(o, k) {
        if (k in o) return o[k];
        if (k === 'save') return () => stack.push({ ...o });
        if (k === 'restore') return () => Object.assign(o, stack.pop());
        if (k === 'fill') return () => { if (o.globalCompositeOperation !== 'destination-out') ops.push(`fill ${o.fillStyle}`); };
        if (k === 'stroke') return () => ops.push(`stroke ${o.strokeStyle}`);
        if (k === 'getImageData') return () => ({ size, ops: [...ops] });
        if (k === 'createLinearGradient') return () => ({ addColorStop() {} });
        return () => {};
      },
      set(o, k, v) { o[k] = v; return true; },
    });
  }
}

test('the blue tile, chosen, stored, and drawn; anything else, the badge', async () => {
  const W = install({ inPlace: true });
  W.win(1, 'normal', true);
  W.tab({ windowId: 1, active: true });
  globalThis.OffscreenCanvas = FakeCanvas;
  const icons = [];
  chrome.action.setIcon = async ({ imageData }) => { icons.push(imageData); };
  const ch = await loadWorker(W);
  const popup = { id: 'fakeextid', url: 'chrome-extension://fakeextid/popup/popup.html' };
  const act = async (m) => { W.fire('runtime.onMessage', { type: 'act', ...m }, popup, () => {}); await W.settle(200); };
  const last = () => icons.at(-1);
  const has = (size, op) => last()[size].ops.includes(op);

  // chosen in Settings: stored, and the icon redrawn as the tile at 16 and 32 pixels, no rim on a light toolbar
  await act({ action: 'iconStyle', style: 'tile' });
  assert.equal((await ch.store.load()).iconStyle, 'tile');
  for (const size of [16, 32]) {
    assert.deepEqual(last()[size].size, [size, size]);
    assert.ok(has(size, 'fill #1769D1'), `tile at ${size}`);
    assert.ok(has(size, 'stroke #FFFFFF'), `white flake at ${size}`);
    assert.ok(!has(size, 'stroke #4A9EFF'), `no rim at ${size}`);
  }

  // a dark toolbar: the stored tile is read again and drawn with its rim
  await act({ action: 'theme', dark: true });
  assert.ok(has(16, 'fill #1769D1') && has(16, 'stroke #4A9EFF'));

  // a style this version doesn't know is stored and drawn as the badge
  await act({ action: 'iconStyle', style: 'sparkly' });
  assert.equal((await ch.store.load()).iconStyle, 'badge');
  assert.ok(!has(16, 'fill #1769D1'));
  assert.ok(has(16, 'stroke #E8EAED'), 'the badge style\'s flake on a dark toolbar');

  // a tile stored some other way (a later version, or synced) is drawn on the next redraw
  await ch.store.save({ iconStyle: 'tile' });
  await act({ action: 'theme', dark: false });
  assert.ok(has(32, 'fill #1769D1') && !has(32, 'stroke #4A9EFF'));

  // and an unknown stored value is drawn as the badge, as before the blue tile
  await ch.store.save({ iconStyle: 'sparkly' });
  await act({ action: 'theme', dark: true });
  assert.ok(!has(32, 'fill #1769D1') && has(32, 'stroke #E8EAED'));
});
