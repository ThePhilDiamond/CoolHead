// Merge's choice of windows, laid out in a real Chrome (headless, on its own throwaway profile; none of your own).
// Three things the person sees (and a fourth, the suggestions row above the tools, at the foot of this file), each checked, with and without suggestions, for 0, 1, 2 and 10 windows, at three popup heights (600, Chrome's cap; 540, home's own height; 480, shorter than a real one), closed, open, closed
// and open again, and opened from far down the list:
//   1. the popup does not change width when its scroll bar comes and goes (and the margins stay as they are);
//   2. the choice is directly under the Merge row, with Session pushed below it;
//   3. the choice is in view when it opens, without scrolling: all of it where it fits, and where it does not
//      (a long list), the Merge row at the top with the first window showing.
// dev/layout-probe.js does the drawing and measuring; this reads it. Skipped where there is no Chrome (set CHROME).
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
  const data = fs.mkdtempSync(path.join(os.tmpdir(), 'coolhead-test-layout-'));
  try {
    // Headless Chrome sometimes exits with a code after writing the whole page ("Teardown watchdog expired"); the page
    // it wrote is what is read, so a failed exit that still wrote it is not a failed probe.
    const { stdout } = await run(CHROME, ['--headless=new', `--user-data-dir=${data}`, '--no-first-run', '--no-default-browser-check',
      '--allow-file-access-from-files', '--window-size=360,600', '--virtual-time-budget=5000', '--dump-dom', `file://${path.join(HERE, '..', 'dev', 'layout-probe.html')}`],
    { timeout: 60000, maxBuffer: 16 * 1024 * 1024 }).catch((e) => (/<pre id="out">[\s\S]*?<\/pre>/.test(e.stdout || '') ? e : Promise.reject(e)));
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
const where = (r) => `${r.label}, ${r.count} windows, ${r.height}px, ${r.sug} suggestions`;

test('the probe measured every case, and the scroll bar takes room here (so the width checks mean something)', opts, async () => {
  const r = await get();
  assert.equal(r.length, 2 * 3 * 4 * 5, 'with and without suggestions');
  assert.ok(r.some((x) => x.sug > 0) && r.some((x) => x.sug === 0));
  assert.ok(r.some((x) => x.scrolls), 'some case scrolls');
  assert.ok(r.some((x) => !x.scrolls), 'some case does not scroll');
  assert.ok(r.every((x) => x.sbw > 0), 'headless Chrome draws classic scroll bars; without them this test proves nothing');
});

test('the list is the same width, closed or open, scrolling or not, and its margins match the header', opts, async () => {
  const r = await get();
  for (const height of [600, 540, 480]) {
    const w = r.filter((x) => x.height === height).map((x) => x.listWidth);
    assert.ok(Math.max(...w) - Math.min(...w) < 0.5, `width changed at ${height}px: ${[...new Set(w)]}`);
  }
  for (const x of r) {
    assert.ok(Math.abs(x.left - 16) < 0.5, `left margin ${x.left} (${where(x)})`);
    assert.ok(Math.abs(x.rightMargin - 16) < 0.5, `right margin ${x.rightMargin} (${where(x)})`);
    // the middle's own width less its inside is the bar's room on each side (both edges reserve it, scrolling or not)
    assert.equal(2 * parseFloat(x.cssSbw), x.sbw, `the measured bar width is not the real one (${where(x)})`);
  }
});

test('the choice opens directly under the Merge row, in the tools list, with Session pushed below it', opts, async () => {
  for (const x of (await get()).filter((y) => y.open)) {
    assert.ok(x.inList && x.afterRow && x.beforeSession, `not between Merge and Session (${where(x)})`);
    assert.ok(Math.abs(x.gapAboveCard) < 1.5, `gap above ${x.gapAboveCard} (${where(x)})`);
    assert.ok(Math.abs(x.gapBelowCard) < 1.5, `gap below ${x.gapBelowCard} (${where(x)})`);
  }
});

test('the choice is in view when it opens, without scrolling', opts, async () => {
  const opened = (await get()).filter((y) => y.open);
  assert.ok(opened.some((x) => x.panelFits) && opened.some((x) => !x.panelFits), 'both the fitting and the long case are covered');
  for (const x of opened) {
    assert.ok(x.rowTopInView, `Merge row cut off at the top (${where(x)})`);
    if (x.panelFits) {
      assert.ok(x.cardTopInView && x.cardBottomInView, `the choice is not all in view (${where(x)})`);
      assert.ok(x.cancelInView, `Cancel is not in view (${where(x)})`);
    } else {
      assert.ok(Math.abs(x.rowTopOffset) < 1.5, `Merge row not at the top, ${x.rowTopOffset} (${where(x)})`);
    }
    if (x.count) assert.ok(x.firstInView, `the first window is not in view (${where(x)})`);
  }
});

test('with suggestions, their row is above the tools, the same width and margins; with none, there is no row', opts, async () => {
  const r = await get();
  for (const x of r) {
    if (x.sug > 0) {
      assert.ok(x.sugRow && x.sugAbove, `the suggestions row is not above the tools (${where(x)})`);
      assert.ok(Math.abs(x.sugLeft - 16) < 0.5 && Math.abs(x.sugRight - 16) < 0.5, `its margins ${x.sugLeft}, ${x.sugRight} (${where(x)})`);
      assert.ok(Math.abs(x.sugWidth - x.listWidth) < 0.5, `it is not as wide as the tools (${where(x)})`);
    } else {
      assert.equal(x.sugRow, false, `a row with no suggestions (${where(x)})`);
    }
  }
});
