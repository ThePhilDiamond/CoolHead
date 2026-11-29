// Shared set-up for the worker's tests of tabs open for days and Gmail's Chat: the real worker on the fake Chrome,
// linked to a pretend Cool Head that records what the extension sends, and a way for a page to send a message as
// Chrome would name its sender (written for the independent review's findings, 28 November 2026).
import { install, loadWorker } from './fake-chrome.mjs';

export const DAY = 24 * 3600e3;

export async function boot({ sites = true } = {}) {
  const W = install({ inPlace: true });
  W.win(1, 'normal', true);
  let granted = sites;
  chrome.permissions.contains = async () => granted;
  const sent = []; const listeners = [];
  chrome.runtime.connectNative = () => ({
    onMessage: { addListener: (f) => listeners.push(f) }, onDisconnect: { addListener: () => {} },
    postMessage: (m) => sent.push(m), disconnect: () => {},
  });
  const focused = [];
  chrome.windows.update = async (id, p) => { if (p?.focused) focused.push(id); };
  return {
    W, sent, focused,
    setSites(on) { granted = on; },
    async load() {
      const ch = await loadWorker(W);
      for (const f of listeners) f({ type: 'link', app: 'running' });
      await W.settle(200);
      return ch;
    },
    // the report Cool Head would have now, sent on the next tick
    async report() {
      W.fire('alarms.onAlarm', { name: 'tick' }); await W.settle(200);
      await W.advance(11000);
      return sent.filter((m) => m.type === 'report').at(-1);
    },
  };
}

// A message from a page in a tab, with Chrome's own sender: the tab as it is now, the frame, and the frame's address.
export const pager = (W) => (tab, m, frameId = 0, url) => W.fire('runtime.onMessage', m,
  { id: 'fakeextid', tab: { ...W.byId(tab.id) }, frameId, url: url ?? W.byId(tab.id).url }, () => {});
