// The toolbar icon, drawn like Cool Head's menu bar icon (Sources/CoolHeadApp/CoolHeadApp.swift, MenuIcon.drawBadge):
// the melting snowflake in the toolbar's icon color, with ice-blue drops and a puddle, and a status badge at its top
// right whose shape and color both carry the level, for people who can't tell the colors apart: green circle, memory
// is fine; yellow triangle, memory is tight or slowing the Mac; red octagon, memory is very tight. No badge when
// there's no reading from Cool Head, since Chrome's own memory figure on a Mac doesn't say whether memory is short.
// Two more styles from Settings: the melting snowflake, as Cool Head's; and the blue tile, Chrome's own, for contrast.
// Drawn in the menu bar icon's 20 by 18 point box, y up, and scaled, so it's sharp at 16 and 32 pixels.

const ICE = '#59B8FF';
export const BADGE = { good: '#34C759', warning: '#FFBD00', issue: '#FF3B30' };
// On a light toolbar the colors alone fall under the 3:1 an icon needs (the yellow badge 1.5:1 on white, the green 2.2:1,
// the drops 2.2:1, the flame's top 1.4:1), so, as Cool Head's menu bar icon does in its light look (IconInk), each badge
// keeps its color and gets a firm edge in a dark shade of it, the flame a dark red edge, and the drops a deeper blue.
// Each edge is drawn inside its shape, so nothing reaches past the icon or into the gap around the badge, and at 16
// pixels it covers a whole pixel. A dark toolbar is unchanged.
export const EDGE_ON_LIGHT = { good: '#1B6E2A', warning: '#7A5200', issue: '#8E1B14' };
export const ICE_ON_LIGHT = '#1F6FD0';
export const FLAME_EDGE_ON_LIGHT = '#8E1B14';
export const EDGE_WIDTH = 1.25;
// At 16 pixels an edge seldom lines up with the pixels: it spreads over two, each at part strength, and the yellow's fell
// to 2.8:1. So at 16 pixels each edge is a much deeper shade of the same color, the same width, so the badge keeps as
// much of its color; Cool Head's menu bar icon does the same on a 1x display (IconInk.edgeOnLightAt1x).
export const EDGE_ON_LIGHT_16 = { good: '#0B3D18', warning: '#3D2900', issue: '#5C0F0A' };
export const FLAME_EDGE_ON_LIGHT_16 = '#5C0F0A';
// At 32 pixels a clear gap this wide is cut around the drops and puddle, so the blue stands apart from the flake's arms,
// as the badge has a clear ring (IconInk.dropGap). At 16 it would be under a pixel and only blur the arms' tips.
export const DROP_GAP = 0.6;

// Draws the current path's edge inside the shape only, `width` wide, with round corners.
function strokeInside(ctx, color, width = EDGE_WIDTH) {
  ctx.save();
  ctx.clip();
  ctx.strokeStyle = color;
  ctx.lineWidth = width * 2;
  ctx.lineJoin = 'round';
  ctx.stroke();
  ctx.restore();
}

// The level for the badge from Cool Head's memory reading (logic/auto.js currentMemory), or null for none.
export function toolbarLevel(memory) {
  if (memory === 'fine') return 'good';
  if (memory === 'tight' || memory === 'slowed') return 'warning';
  if (memory === 'veryTight') return 'issue';
  return null;
}

// The flake's arms, sagging, the lower ones shorter; returns the lower arms' tips, where the drops fall.
function droopingFlake(ctx, cx, cy, r, width) {
  const tips = [];
  for (let i = 0; i < 6; i++) {
    const a = (i * Math.PI) / 3 + Math.PI / 2;
    const lower = Math.sin(a) < -0.1;
    const len = r * (lower ? 0.78 : 0.95);
    const sag = lower ? 1.9 : 0.9;
    const end = [cx + Math.cos(a) * len, cy + Math.sin(a) * len - sag];
    const ctrl = [cx + Math.cos(a) * len * 0.55, cy + Math.sin(a) * len * 0.55];
    ctx.beginPath();
    ctx.moveTo(cx, cy);
    ctx.bezierCurveTo(ctrl[0], ctrl[1], ctrl[0], ctrl[1], end[0], end[1]);
    const mid = [cx + Math.cos(a) * len * 0.58, cy + Math.sin(a) * len * 0.58 - sag * 0.45];
    for (const side of [-1, 1]) {
      const b = a + (side * Math.PI) / 4;
      ctx.moveTo(mid[0], mid[1]);
      ctx.lineTo(mid[0] + Math.cos(b) * len * 0.34, mid[1] + Math.sin(b) * len * 0.34 - sag * 0.5);
    }
    ctx.lineWidth = width;
    ctx.lineCap = 'round';
    ctx.stroke();
    if (lower) tips.push(end);
  }
  return tips;
}

// Six straight arms with side branches: the whole snowflake, for all well in the melting style.
function flake(ctx, cx, cy, r, width) {
  for (let i = 0; i < 6; i++) {
    const a = (i * Math.PI) / 3 + Math.PI / 2;
    ctx.beginPath();
    ctx.moveTo(cx, cy);
    ctx.lineTo(cx + Math.cos(a) * r, cy + Math.sin(a) * r);
    const m = [cx + Math.cos(a) * r * 0.58, cy + Math.sin(a) * r * 0.58];
    for (const side of [-1, 1]) {
      const b = a + (side * Math.PI) / 4;
      ctx.moveTo(m[0], m[1]);
      ctx.lineTo(m[0] + Math.cos(b) * r * 0.36, m[1] + Math.sin(b) * r * 0.36);
    }
    ctx.lineWidth = width;
    ctx.lineCap = 'round';
    ctx.stroke();
  }
}

// Very tight in the melting style: the snowflake has burst into flames, the white flake it was still inside.
function onFire(ctx, dark, size) {
  ctx.beginPath();
  ctx.moveTo(10, 0.6);
  ctx.bezierCurveTo(5.4, 0.6, 3.2, 3.2, 3.3, 6.6);
  ctx.bezierCurveTo(3.3, 9.4, 4.3, 11.6, 5.0, 13.2);
  ctx.bezierCurveTo(5.9, 12.0, 6.7, 11.2, 7.4, 11.0);
  ctx.bezierCurveTo(7.8, 13.8, 9.6, 15.8, 10.9, 17.8);
  ctx.bezierCurveTo(12.4, 16.2, 13.4, 14.4, 13.3, 12.4);
  ctx.bezierCurveTo(14.1, 12.7, 14.8, 13.3, 15.2, 14.0);
  ctx.bezierCurveTo(16.4, 11.6, 16.9, 9.2, 16.7, 6.6);
  ctx.bezierCurveTo(16.8, 3.2, 14.6, 0.6, 10, 0.6);
  ctx.closePath();
  const g = ctx.createLinearGradient(0, 0.6, 0, 17.8);
  g.addColorStop(0, '#FF3B30'); g.addColorStop(0.5, '#FF9500'); g.addColorStop(1, '#FFC733');
  ctx.fillStyle = g;
  ctx.fill();
  if (!dark) strokeInside(ctx, size <= 16 ? FLAME_EDGE_ON_LIGHT_16 : FLAME_EDGE_ON_LIGHT, 1.0);
  ctx.strokeStyle = '#FFFFFF';
  flake(ctx, 10, 6.6, 4.3, 1.1);
}

function dropPath(ctx, x, y, d) {
  ctx.beginPath();
  ctx.moveTo(x, y + d * 1.4);
  ctx.bezierCurveTo(x - d * 0.9, y, x - d * 0.6, y - d * 0.5, x, y - d * 0.5);
  ctx.bezierCurveTo(x + d * 0.6, y - d * 0.5, x + d * 0.9, y, x, y + d * 1.4);
}
function drop(ctx, x, y, d) {
  dropPath(ctx, x, y, d);
  ctx.fill();
}

// The drops falling from the arms' tips (each [x, y, size]) and the puddle under them ([x, y, radius x, radius y]), in
// `color`; above 16 pixels a clear gap is cut around each first, clearing the arms already drawn there (DROP_GAP).
function drips(ctx, drops, puddle, size, color) {
  const puddlePath = () => { ctx.beginPath(); ctx.ellipse(...puddle, 0, 0, Math.PI * 2); };
  if (size > 16) {
    ctx.save();
    ctx.globalCompositeOperation = 'destination-out';
    ctx.fillStyle = '#000';  // opaque, so the gap is fully clear (erasing takes the fill's opacity)
    ctx.strokeStyle = '#000';
    ctx.lineWidth = DROP_GAP * 2;
    ctx.lineJoin = 'round';
    for (const [x, y, d] of drops) { dropPath(ctx, x, y, d); ctx.fill(); ctx.stroke(); }
    puddlePath(); ctx.fill(); ctx.stroke();
    ctx.restore();
  }
  ctx.fillStyle = color;
  for (const [x, y, d] of drops) drop(ctx, x, y, d);
  puddlePath();
  ctx.fill();
}

function badgePath(ctx, level, x, y, w) {
  const cx = x + w / 2, cy = y + w / 2;
  ctx.beginPath();
  if (level === 'good') {
    ctx.arc(cx, cy, w / 2 - 0.5, 0, Math.PI * 2);
  } else if (level === 'warning') {
    const side = w * 1.22, h = (side * Math.sqrt(3)) / 2, my = cy + w * 0.04;
    const top = [cx, my + h / 2], right = [cx + side / 2, my - h / 2], left = [cx - side / 2, my - h / 2];
    const rad = side * 0.16;
    ctx.moveTo(cx, left[1]);
    ctx.arcTo(right[0], right[1], top[0], top[1], rad);
    ctx.arcTo(top[0], top[1], left[0], left[1], rad);
    ctx.arcTo(left[0], left[1], right[0], right[1], rad);
    ctx.closePath();
  } else {
    for (let i = 0; i < 8; i++) {
      const a = (i * Math.PI) / 4 + Math.PI / 8;
      const px = cx + (Math.cos(a) * w) / 2, py = cy + (Math.sin(a) * w) / 2;
      if (i === 0) ctx.moveTo(px, py); else ctx.lineTo(px, py);
    }
    ctx.closePath();
  }
}

// The styles: the first two as Cool Head's Settings offer them (SettingsView.swift, IconStylePicker), the badge showing
// the level by its shape and color and the melting snowflake by its drawing alone, with no color needed; then the blue
// tile, which Cool Head's menu bar doesn't have, the badge's shapes and colors on the extension's own icon.
export const ICON_STYLES = ['badge', 'melting', 'tile'];

// The stored style, or the badge for anything else (nothing stored yet, or a value from another version).
export function iconStyleOf(v) {
  return ICON_STYLES.includes(v) ? v : 'badge';
}

// The melting style (MenuIcon.melting): a whole snowflake when all is well or there's no reading; tight, it droops and
// drips into a puddle; very tight, it bursts into flames.
function melting(ctx, level, stroke, dark, size) {
  ctx.strokeStyle = stroke;
  if (level === 'issue') { onFire(ctx, dark, size); return; }
  if (level === 'warning') {
    const tips = droopingFlake(ctx, 10, 10.5, 6.8, 1.4);
    drips(ctx, tips.map((t, k) => [t[0], t[1] - 2.4 - (k % 2) * 0.8, 1.1]), [10, 1.4, 5.5, 1.0], size, dark ? ICE : ICE_ON_LIGHT);
    return;
  }
  flake(ctx, 10, 9, 7.5, 1.4);
}

// The blue tile style, for people who want more contrast: the extension's own icon (scripts/make-icon.swift,
// drawMelting), a white snowflake on a Cool Head blue tile, with the badge style's shapes and colors at its top right.
// Contrast, against Chrome's light toolbars (#FFFFFF, #F1F3F4) and dark ones (#35363A, #3C3C3C, #202124): the flake on
// the tile 5.28:1; the tile on a light toolbar 4.74:1 or more. On a dark toolbar the tile alone is 2.09:1 to 3.05:1, so
// it has a rim of the lighter blue, 4.00:1 or more. Each badge has a near-black outline, 4.53:1 or more against its
// color and 14.46:1 or more against a light toolbar; on a dark toolbar the outline fades into it, and the colors there
// are 3.11:1 or more. The drops and puddle stay pale, as on the extension's icon, so the flake leads; they say nothing
// about the level.
const TILE = '#1769D1', TILE_RIM = '#4A9EFF', OUTLINE = '#202124';
function tile(ctx, size, level, dark) {
  const small = size <= 16;
  ctx.beginPath();
  ctx.roundRect(0.6, 0.4, 16.4, 16.4, 3.6);
  ctx.fillStyle = TILE;
  ctx.fill();
  if (dark) {
    ctx.strokeStyle = TILE_RIM;
    ctx.lineWidth = small ? 1.1 : 0.8;
    ctx.stroke();
  }
  ctx.strokeStyle = '#FFFFFF';
  const tips = droopingFlake(ctx, 8.6, 9.4, 6.0, small ? 1.7 : 1.5);
  ctx.fillStyle = 'rgba(255,255,255,0.45)';
  tips.forEach((t, k) => drop(ctx, t[0], t[1] - 1.9 - (k % 2) * 0.6, 0.85));
  ctx.beginPath();
  ctx.ellipse(8.6, 2.0, 4.2, 0.75, 0, 0, Math.PI * 2);
  ctx.fill();
  if (!level) return;
  // a clear gap cut from the tile around the badge, as in the badge style, so the badge stands apart from it; erasing
  // takes the fill's opacity, so an opaque fill, not the drops' pale one, or the gap would be only partly clear
  const x = 11.6, y = 10.4, w = 8;
  ctx.save();
  ctx.globalCompositeOperation = 'destination-out';
  ctx.fillStyle = '#000';
  ctx.beginPath();
  ctx.arc(x + w / 2, y + w / 2, w / 2 + (level === 'warning' ? 1.7 : 1.1), 0, Math.PI * 2);
  ctx.fill();
  ctx.restore();
  badgePath(ctx, level, x, y, w);
  ctx.fillStyle = BADGE[level];
  ctx.fill();
  ctx.strokeStyle = OUTLINE;
  ctx.lineWidth = small ? 1.0 : 0.8;
  ctx.lineJoin = 'round';
  ctx.stroke();
}

// Draws the icon into a 2D context of `size` pixels. `dark` is whether Chrome's toolbar is dark, for the flake's color,
// or the blue tile's rim; `style` is 'badge' (the default, and for any other value), 'melting', or 'tile'.
export function drawToolbarIcon(ctx, size, level, dark, style = 'badge') {
  const s = size / 20;
  ctx.save();
  ctx.clearRect(0, 0, size, size);
  // the menu bar box is 20 by 18, y up: flip it, and center it in the square
  ctx.translate(0, size - (size - 18 * s) / 2);
  ctx.scale(s, -s);
  if (style === 'melting') { melting(ctx, level, dark ? '#E8EAED' : '#3C4043', dark, size); ctx.restore(); return; }
  if (style === 'tile') { tile(ctx, size, level, dark); ctx.restore(); return; }
  ctx.strokeStyle = dark ? '#E8EAED' : '#3C4043';
  const tips = droopingFlake(ctx, 8.5, 10.2, 6.4, size <= 16 ? 1.6 : 1.4);
  drips(ctx, tips.map((t, k) => [t[0], t[1] - 2.2 - (k % 2) * 0.7, 1.0]), [8.5, 1.3, 5, 0.9], size, dark ? ICE : ICE_ON_LIGHT);
  if (level) {
    // a clear ring around the badge so it stands apart from the flake
    const x = 12, y = 10.5, w = 7.5;
    ctx.save();
    ctx.globalCompositeOperation = 'destination-out';
    ctx.fillStyle = '#000';  // opaque, so the ring is fully clear (erasing takes the fill's opacity)
    ctx.beginPath();
    ctx.arc(x + w / 2, y + w / 2, w / 2 + (level === 'warning' ? 1.6 : 1), 0, Math.PI * 2);
    ctx.fill();
    ctx.restore();
    badgePath(ctx, level, x, y, w);
    ctx.fillStyle = BADGE[level];
    ctx.fill();
    if (!dark) {
      strokeInside(ctx, (size <= 16 ? EDGE_ON_LIGHT_16 : EDGE_ON_LIGHT)[level]);
    } else {
      // a fine dark edge, as before, on a dark toolbar, where the colors already stand out
      ctx.strokeStyle = 'rgba(0,0,0,0.45)';
      ctx.lineWidth = 0.6;
      ctx.stroke();
    }
  }
  ctx.restore();
}
