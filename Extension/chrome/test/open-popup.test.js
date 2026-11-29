// Opening the popup, from Cool Head or the Save this window shortcut, when Chrome has no normal window in front: it
// brings the last one used forward and opens the popup there, and never reports an error.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { install, loadWorker } from './fake-chrome.mjs';

test('the popup opens in the last normal window when none is in front, and no window is not an error', async () => {
  const W = install({ inPlace: true });
  const ch = await loadWorker(W);
  const opened = [];
  const focused = [];
  let front = false;
  chrome.action.openPopup = async (o) => {
    if (!front && !o?.windowId) throw new Error('Could not find an active browser window.');
    if (!front) throw new Error('Could not find an active browser window.');
    opened.push(o?.windowId ?? 'front');
  };
  chrome.windows.update = async (id, p) => { if (p.focused) { focused.push(id); front = true; } };
  chrome.windows.getLastFocused = async () => ({ id: 7, type: 'normal' });
  const errors = [];
  const error = console.error;
  console.error = (e) => errors.push(String(e?.message || e));
  try {
    const said = await ch.answerLinkRequest({ action: 'openPopup' });
    assert.equal(said.ok, true);
    assert.deepEqual(focused, [7]);
    assert.deepEqual(opened, [7]);
    // no normal window at all: the person is told where to click, and nothing is reported as an error
    front = false;
    chrome.windows.getLastFocused = async () => { throw new Error('No window'); };
    const none = await ch.answerLinkRequest({ action: 'openPopup' });
    assert.equal(none.ok, false);
    assert.match(none.done, /toolbar/);
    // the shortcut, with no window able to show it
    W.fire('commands.onCommand', 'save-window', undefined);
    await W.settle(50);
    assert.deepEqual(errors, []);
  } finally {
    console.error = error;
  }
});
