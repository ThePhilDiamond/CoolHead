// Runs in a real Chrome (test/merge-layout.test.js starts it): draws the popup's real home with Merge's choice open,
// closed, and open again, for several counts of windows and popup heights, and writes what it measured into #out as
// JSON in base64. It decides nothing; the test reads it.
const P = window.__preview;
const { root, ui, view } = P;
const COUNTS = [0, 1, 2, 10];
// the popup is as tall as its content up to Chrome's cap of 600; closed, home is about 535, so 480 is already shorter than real
const HEIGHTS = [600, 540, 480];
const rect = (e) => e.getBoundingClientRect();
const out = [];

function measure(label, count, height, sug) {
  const main = root.querySelector('main');
  const lcard = root.querySelector('.lcard');
  const m = rect(main);
  const l = rect(lcard);
  const row = root.querySelector('[data-key="merge"]');
  const session = root.querySelector('[data-key="start"]');
  const card = root.querySelector('#merge-card');
  const first = root.querySelector('[data-key="merge-2"]');
  const cancel = root.querySelector('[data-key="merge-cancel"]');
  const sbw = main.offsetWidth - main.clientWidth;
  const sugRow = root.querySelector('[data-key="suggestions"]');
  const r = { label, count, height, sug, open: !!card,
    sugRow: !!sugRow, sugAbove: sugRow ? rect(sugRow).bottom <= l.top + 0.5 : null, sugLeft: sugRow ? rect(sugRow).left - m.left : null, sugRight: sugRow ? m.right - rect(sugRow).right : null, sugWidth: sugRow ? rect(sugRow).width : null,
    listWidth: l.width, left: l.left - m.left, rightMargin: m.right - l.right, sbw, cssSbw: getComputedStyle(document.documentElement).getPropertyValue('--sbw').trim(),
    scrolls: main.scrollHeight > main.clientHeight, mainHeight: main.clientHeight };
  if (card) {
    const c = rect(card), rr = rect(row), s = rect(session);
    Object.assign(r, { gapAboveCard: c.top - rr.bottom, gapBelowCard: s.top - c.bottom,
      inList: card.parentElement === lcard, afterRow: card.previousElementSibling === row, beforeSession: card.nextElementSibling === session,
      cardTopInView: c.top >= m.top - 1, cardBottomInView: c.bottom <= m.bottom + 1, rowTopInView: rr.top >= m.top - 1,
      rowTopOffset: rr.top - m.top, panelFits: c.bottom - rr.top <= main.clientHeight - 16,
      firstInView: first ? rect(first).top >= m.top - 1 && rect(first).bottom <= m.bottom + 1 : null,
      cancelInView: cancel ? rect(cancel).bottom <= m.bottom + 1 && rect(cancel).top >= m.top - 1 : null });
  }
  out.push(r);
}

function setup(count, height) {
  view.merge = { others: Array.from({ length: count }, (_, n) => ({ id: n + 2, title: `Window ${n + 1}`, n: 4 + n })) };
  document.getElementById('app').style.maxHeight = `${height}px`;
}
const open = (v) => { ui.merge = v; P.render(); if (v) P.showMerge(); };

// with the suggestions row (above the tools) and without it
const SUGGESTIONS = [view.suggestions, { count: 0, recommended: null }];
for (const sug of SUGGESTIONS) {
  view.suggestions = sug;
  for (const height of HEIGHTS) {
    for (const count of COUNTS) {
      setup(count, height);
      open(false); measure('closed', count, height, sug.count);
      open(true); measure('open', count, height, sug.count);
      open(false); measure('closed again', count, height, sug.count);
      open(true); measure('open again', count, height, sug.count);
      // opened from a scrolled-down place, as when the person had scrolled to Session first
      open(false); root.querySelector('main').scrollTop = 99999; open(true); measure('open from far down', count, height, sug.count);
      open(false);
    }
  }
}
// base64, so the page's HTML never has anything in it to escape
document.getElementById('out').textContent = btoa(JSON.stringify(out));
document.body.dataset.done = 'yes';
