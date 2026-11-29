// content/typing.js, run as Chrome runs it in a frame (here in a Node sandbox with only what it reads): the top frame
// says when its page started, and nothing else does; a frame of Gmail's Chat says it is there, and the top frame
// never does, even on chat.google.com. Only a time and a yes leave the page.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';

const SOURCE = fs.readFileSync(new URL('../content/typing.js', import.meta.url), 'utf8');

function runIn({ top, hostname }) {
  const sent = [];
  const sandbox = {
    chrome: { runtime: { id: 'fakeextid', sendMessage: (m) => { sent.push(m); return Promise.resolve(); } } },
    document: { addEventListener: () => {}, querySelectorAll: () => [] },
    performance: { timeOrigin: 1764331200000.5 },
    location: { hostname },
    HTMLTextAreaElement: class {}, HTMLInputElement: class {},
    setInterval: () => 0, clearInterval: () => {}, setTimeout: () => 0,
  };
  sandbox.window = sandbox;
  sandbox.top = top ? sandbox : { other: true };
  vm.runInNewContext(SOURCE, sandbox);
  // as Chrome passes a message: copied out of the page's world
  return JSON.parse(JSON.stringify(sent.filter((m) => m.type === 'loaded' || m.type === 'chat')));
}

test('only the top frame says when its page started, and only a Chat frame says Chat is there', () => {
  assert.deepEqual(runIn({ top: true, hostname: 'mail.google.com' }), [{ type: 'loaded', at: 1764331200000.5 }]);
  assert.deepEqual(runIn({ top: false, hostname: 'chat.google.com' }), [{ type: 'chat' }]);
  assert.deepEqual(runIn({ top: false, hostname: 'ads.example' }), []);
  assert.deepEqual(runIn({ top: true, hostname: 'chat.google.com' }), [{ type: 'loaded', at: 1764331200000.5 }]);
});
