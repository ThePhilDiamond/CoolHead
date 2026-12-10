// The focus ring of the tools card's rows, measured in a real Chrome (headless, on its own throwaway profile; none of
// your own). The card has rounded corners and clips what is drawn outside them, which cut the ring to slivers. For
// every control in the card (the rows, and Merge's own buttons when it is open), and the suggestions row, light and
// dark, this checks the ring is drawn and none of it is outside any ancestor that clips. dev/focus-probe.js does the
// drawing and measuring; this reads it. Skipped where there is no Chrome (set CHROME).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { execFile } from 'node:child_process';
import { promisify } from 'node:util';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const run = promisify(execFile);
const HERE = path.dirname(fileURLToPath(import.meta.url));
const CHROME = [process.env.CHROME, '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', '/Applications/Chromium.app/Contents/MacOS/Chromium', '/usr/bin/google-chrome', '/usr/bin/google-chrome-stable', '/usr/bin/chromium', '/usr/bin/chromium-browser']
  .find((p) => p && fs.existsSync(p));

async function probe() {
  const data = fs.mkdtempSync(path.join(os.tmpdir(), 'coolhead-test-focus-'));
  try {
    // Chrome can exit with an error while shutting down after it has written the page, so the page decides
    const { stdout } = await run(CHROME, ['--headless=new', `--user-data-dir=${data}`, '--no-first-run', '--no-default-browser-check',
      '--allow-file-access-from-files', '--window-size=360,600', '--virtual-time-budget=5000', '--dump-dom', `file://${path.join(HERE, '..', 'dev', 'focus-probe.html')}`],
    { timeout: 60000, maxBuffer: 16 * 1024 * 1024 }).catch((e) => (e.stdout ? e : Promise.reject(e)));
    const m = stdout.match(/<pre id="out">([\s\S]*?)<\/pre>/);
    assert.ok(m && m[1].trim(), 'the probe wrote nothing');
    return JSON.parse(Buffer.from(m[1].trim(), 'base64').toString('utf8'));
  } finally {
    fs.rmSync(data, { recursive: true, force: true });
  }
}

const opts = { skip: CHROME ? false : 'no Chrome found (set CHROME)' };
let rows;
const get = async () => (rows ||= await probe());
const where = (r) => `${r.key}, ${r.theme}, ${r.label}`;
function luminance(hex) {
  const [r, g, b] = [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16) / 255).map((c) => (c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4));
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}
const ratio = (a, b) => { const [hi, lo] = [luminance(a), luminance(b)].sort((x, y) => y - x); return (hi + 0.05) / (lo + 0.05); };
const rgb = (c) => '#' + c.match(/\d+(\.\d+)?/g).slice(0, 3).map((n) => Math.round(Number(n)).toString(16).padStart(2, '0')).join('');

test('the probe measured every control, light and dark, Merge closed and open', opts, async () => {
  const r = await get();
  for (const theme of ['light', 'dark']) {
    const closed = r.filter((x) => x.theme === theme && x.label === 'merge closed').map((x) => x.key);
    // in any order: the suggestions row is above the tools when there are suggestions
    assert.deepEqual([...closed].sort(), ['save-window', 'merge', 'sleep-others', 'sleep-tab', 'start', 'suggestions'], theme);
    const open = r.filter((x) => x.theme === theme && x.label === 'merge open').map((x) => x.key);
    assert.ok(open.includes('merge-cancel') && open.some((k) => /^merge-\d+$/.test(k)), `Merge's own buttons, ${theme}: ${open}`);
  }
  assert.ok(r.every((x) => x.clips.length), 'every control sits inside something that clips, so the check means something');
});

test('every control shows a ring when the keyboard focuses it', opts, async () => {
  for (const x of await get()) {
    assert.ok(x.focusVisible, `not :focus-visible (${where(x)})`);
    assert.equal(x.style, 'solid', `no ring (${where(x)})`);
    assert.ok(x.width >= 2, `ring ${x.width}px wide (${where(x)})`);
  }
});

test('no part of any ring is cut off by the card, the middle, or the popup', opts, async () => {
  for (const x of await get()) {
    for (const c of x.clips) {
      for (const [side, px] of Object.entries(c.overhang)) assert.ok(px < 0.5, `${px}px of the ring's ${side} is outside ${c.clip} (${where(x)})`);
      assert.equal(c.cornersOutside, 0, `a curve of the ring is outside ${c.clip}'s rounded corner (${where(x)})`);
    }
  }
});

test('the ring is at least 3:1 against what is behind it, in light and dark', opts, async () => {
  for (const x of await get()) assert.ok(ratio(rgb(x.color), rgb(x.behind)) >= 3, `${rgb(x.color)} on ${rgb(x.behind)} (${where(x)})`);
});

test('with forced colors the ring is still drawn inside the row, in the system highlight', () => {
  const css = fs.readFileSync(path.join(HERE, '..', 'popup', 'popup.css'), 'utf8');
  const m = css.match(/@media \(forced-colors: active\) \{ \.lcard > \.lrow:focus-visible \{([^}]*)\} \}/);
  assert.ok(m, 'no forced-colors rule for the rows');
  assert.match(m[1], /outline:\s*2px solid Highlight/);
  assert.match(m[1], /outline-offset:\s*-2px/);
});
