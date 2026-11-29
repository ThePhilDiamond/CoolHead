// The wiring the other Appearance tests can't reach, since a page's own script isn't loaded in tests: every page that
// takes its colors from popup.css or log.css follows the choice (the popup by applyLook before it draws, the others by
// followLook), and every action the popup's drawing asks for (on.look, on.iconStyle, and the rest) has a handler.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';

import { fileURLToPath } from 'node:url';
const here = fileURLToPath(new URL('..', import.meta.url));
const read = (f) => fs.readFileSync(path.join(here, f), 'utf8');

// the extension's pages (not dev/), with the style sheet and module script each loads
const pages = ['popup', 'setup', 'log', 'parked'].flatMap((d) => fs.readdirSync(path.join(here, d))
  .filter((f) => f.endsWith('.html')).map((f) => `${d}/${f}`));

test('every page styled by popup.css or log.css follows Appearance', () => {
  const styled = pages.filter((p) => /href="[^"]*(popup|log)\.css"/.test(read(p)));
  assert.deepEqual(styled.sort(), ['log/log.html', 'parked/parked.html', 'popup/popup.html', 'setup/setup.html']);
  for (const p of styled) {
    const src = read(p).match(/<script[^>]*type="module"[^>]*src="([^"]+)"/)?.[1];
    assert.ok(src, `${p} has a module script`);
    const js = read(path.join(path.dirname(p), src));
    if (p === 'popup/popup.html') {
      // in draw, before render, so the toolbar icon drawings in Settings read the chosen colors
      const draw = js.match(/function draw\(\) \{([\s\S]*?)\n\}/)?.[1] || '';
      assert.ok(draw.includes('applyLook(') && draw.indexOf('applyLook(') < draw.indexOf('render('), 'popup applies the look before render');
    } else {
      assert.match(js, /^followLook\(\);$/m, `${src} calls followLook at the top level`);
    }
  }
});

test('every action the popup\'s drawing asks for has a handler', () => {
  const popup = read('popup/popup.js');
  const body = popup.slice(popup.indexOf('const on = {'), popup.indexOf('\n};', popup.indexOf('const on = {')));
  const handlers = new Set([...body.matchAll(/^ {2}(?:async )?(\w+)\s*(?:\(|:)/gm)].map((m) => m[1]));
  const asked = new Set([...read('popup/render.js').matchAll(/\bon\.(\w+)/g)].map((m) => m[1]));
  assert.ok(asked.has('look') && asked.size > 10, 'found what render.js asks for');
  const missing = [...asked].filter((a) => !handlers.has(a));
  assert.deepEqual(missing, []);
});
