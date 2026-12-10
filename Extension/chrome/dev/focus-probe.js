// Runs in a real Chrome (test/focus-ring.test.js starts it): draws the popup's real home, light and dark, with Merge
// closed and open, focuses each control of the tools card (and the suggestions row) one at a time, and measures where
// its focus ring is drawn against every ancestor that clips: how much of the ring's outline is cut off. It decides
// nothing; the test reads the JSON (in base64) it writes into #out.
const P = window.__preview;
const { root, ui } = P;
const out = [];
const num = (v) => parseFloat(v) || 0;

// the part of a ring's outer edge that lies outside a box (a clipping ancestor's padding box), in px, per side
function overhang(ring, box) {
  return { top: Math.max(0, box.top - ring.top), left: Math.max(0, box.left - ring.left), right: Math.max(0, ring.right - box.right), bottom: Math.max(0, ring.bottom - box.bottom) };
}
// is a point inside a rounded box (corner radius r on all four corners)? Used for the ring's own rounded corners.
function insideRounded(x, y, b, r) {
  const cx = Math.min(Math.max(x, b.left + r), b.right - r), cy = Math.min(Math.max(y, b.top + r), b.bottom - r);
  return (x - cx) ** 2 + (y - cy) ** 2 <= r * r + 0.01;
}

function measure(label, theme, el) {
  el.focus();
  const cs = getComputedStyle(el), r = el.getBoundingClientRect();
  const width = num(cs.outlineWidth), offset = num(cs.outlineOffset);
  const grow = offset + width;              // how far the ring's outer edge is from the row's edge (negative: inside)
  const ring = { top: r.top - grow, left: r.left - grow, right: r.right + grow, bottom: r.bottom + grow };
  const clips = [];
  for (let a = el.parentElement; a && a !== document.documentElement; a = a.parentElement) {
    const ac = getComputedStyle(a);
    if (ac.overflowX === 'visible' && ac.overflowY === 'visible') continue;
    const ar = a.getBoundingClientRect();
    const bt = num(ac.borderTopWidth), bl = num(ac.borderLeftWidth), br = num(ac.borderRightWidth), bb = num(ac.borderBottomWidth);
    const box = { top: ar.top + bt, left: ar.left + bl, right: ar.right - br, bottom: ar.bottom - bb };
    if (a.matches('main') && a.scrollTop + a.clientHeight < a.scrollHeight - 2) box.bottom -= 28;   // the middle fades over its bottom 28px while more is below (render.js, popup.css): not a place for a ring
    const radius = Math.max(0, num(ac.borderTopLeftRadius) - bl);   // the inside curve of the clip
    // the four points of the ring's own rounded corners (the row's radius), 45 degrees round each curve
    const rr = { tl: num(cs.borderTopLeftRadius), tr: num(cs.borderTopRightRadius), br: num(cs.borderBottomRightRadius), bl: num(cs.borderBottomLeftRadius) };
    const k = 1 - Math.SQRT1_2;
    const pts = [[ring.left + rr.tl * k, ring.top + rr.tl * k], [ring.right - rr.tr * k, ring.top + rr.tr * k], [ring.right - rr.br * k, ring.bottom - rr.br * k], [ring.left + rr.bl * k, ring.bottom - rr.bl * k]];
    clips.push({ clip: a.className || a.tagName, overhang: overhang(ring, box), radius,
      cornersOutside: radius ? pts.filter(([x, y]) => !insideRounded(x, y, box, radius)).length : 0 });
  }
  // the ring's colour against what is behind the row: the row's own fill if it has one, else the card's
  const fill = (e) => { for (let n = e; n && n !== document.documentElement; n = n.parentElement) { const c = getComputedStyle(n).backgroundColor; if (c !== 'rgba(0, 0, 0, 0)' && c !== 'transparent') return c; } return 'rgb(255, 255, 255)'; };
  out.push({ label, theme, key: el.dataset.key, focusVisible: el.matches(':focus-visible'), style: cs.outlineStyle, width, offset, color: cs.outlineColor,
    behind: fill(el), radii: [cs.borderTopLeftRadius, cs.borderTopRightRadius, cs.borderBottomRightRadius, cs.borderBottomLeftRadius], clips });
}

for (const theme of ['light', 'dark']) {
  document.documentElement.className = theme;
  for (const merge of [false, true]) {
    ui.merge = merge; P.render(); if (merge) P.showMerge();
    const keys = [...root.querySelectorAll('.lcard button, [data-key="suggestions"]')];
    for (const el of keys) measure(merge ? 'merge open' : 'merge closed', theme, el);
  }
}
ui.merge = false; P.render();
document.getElementById('out').textContent = btoa(JSON.stringify(out));
document.body.dataset.done = 'yes';
