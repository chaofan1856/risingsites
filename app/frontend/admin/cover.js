// Draws an article cover (1200×630, the size share previews use) on a canvas in the
// console's browser, so every language's fonts are available. Returns a JPEG data URL.
const W = 1200;
const H = 630;
const FONT = '-apple-system, BlinkMacSystemFont, "PingFang SC", "Hiragino Sans", "Apple SD Gothic Neo", "Noto Sans CJK SC", "Microsoft YaHei", "Segoe UI", sans-serif';
const WIDE = /[　-鿿가-힯぀-ヿ＀-￯]/;

// Lines that fit maxWidth: CJK may break between any two characters, other scripts at spaces.
function wrap(ctx, text, maxWidth, maxLines) {
  const tokens = text.match(/[　-鿿가-힯぀-ヿ＀-￯]|[^\s　-鿿가-힯぀-ヿ＀-￯]+|\s+/g) || [];
  const lines = [];
  let line = '';
  for (const t of tokens) {
    const next = line + t;
    if (ctx.measureText(next).width > maxWidth && line.trim()) {
      lines.push(line.trim());
      line = /^\s+$/.test(t) ? '' : t;
    } else {
      line = next;
    }
  }
  if (line.trim()) lines.push(line.trim());
  if (lines.length > maxLines) {
    let last = lines[maxLines - 1];
    while (last && ctx.measureText(`${last}…`).width > maxWidth) last = last.slice(0, -1);
    return [...lines.slice(0, maxLines - 1), `${last.trim()}…`];
  }
  return lines;
}

function roundRect(ctx, x, y, w, h, r) {
  ctx.beginPath();
  ctx.moveTo(x + r, y);
  ctx.arcTo(x + w, y, x + w, y + h, r);
  ctx.arcTo(x + w, y + h, x, y + h, r);
  ctx.arcTo(x, y + h, x, y, r);
  ctx.arcTo(x, y, x + w, y, r);
  ctx.closePath();
}

export function drawCover({ title, subtitle, brand, kicker, sites = [], growth_label: growthLabel }) {
  const canvas = document.createElement('canvas');
  canvas.width = W;
  canvas.height = H;
  const ctx = canvas.getContext('2d');

  const bg = ctx.createLinearGradient(0, 0, W, H);
  bg.addColorStop(0, '#0b1f4d');
  bg.addColorStop(1, '#1668e3');
  ctx.fillStyle = bg;
  ctx.fillRect(0, 0, W, H);

  // A faint rising line across the back.
  ctx.strokeStyle = 'rgba(255,255,255,0.10)';
  ctx.lineWidth = 10;
  ctx.lineJoin = 'round';
  ctx.beginPath();
  [[560, 560], [700, 500], [800, 520], [920, 380], [1010, 410], [1130, 220], [1230, 160]].forEach(([x, y], i) => (i ? ctx.lineTo(x, y) : ctx.moveTo(x, y)));
  ctx.stroke();

  const pad = 64;
  ctx.textBaseline = 'alphabetic';
  ctx.fillStyle = '#ffffff';
  ctx.font = `700 30px ${FONT}`;
  ctx.fillText(brand, pad, pad + 26);
  const brandW = ctx.measureText(brand).width;
  ctx.fillStyle = 'rgba(255,255,255,0.55)';
  ctx.font = `500 26px ${FONT}`;
  ctx.fillText(`·  ${kicker}`, pad + brandW + 16, pad + 26);

  const size = WIDE.test(title) ? 64 : 60;
  ctx.font = `800 ${size}px ${FONT}`;
  ctx.fillStyle = '#ffffff';
  const lines = wrap(ctx, title, W - pad * 2, sites.length ? 3 : 4);
  const lh = Math.round(size * 1.28);
  lines.forEach((l, i) => ctx.fillText(l, pad, 200 + i * lh));
  if (subtitle) {
    ctx.fillStyle = 'rgba(255,255,255,0.72)';
    ctx.font = `500 32px ${FONT}`;
    ctx.fillText(subtitle, pad, 200 + (lines.length - 1) * lh + 64, W - pad * 2);
  }

  // Up to three sites as chips along the bottom: smaller type before dropping one, never squeezed text.
  const y = H - pad - 64;
  const room = W - pad * 2;
  const gap = 16;
  const chipsAt = (n, size) => sites.slice(0, n).map((s) => {
    ctx.font = `700 ${size}px ${FONT}`;
    const dw = ctx.measureText(s.domain).width;
    ctx.font = `700 ${size - 4}px ${FONT}`;
    const gw = s.growth ? ctx.measureText(s.growth).width + 20 : 0;
    return { ...s, dw, gw, w: dw + gw + 48 };
  });
  let chips = [];
  let chipSize = 28;
  for (let n = Math.min(sites.length, 3); n > 0 && !chips.length; n -= 1) {
    for (chipSize = 28; chipSize >= 20; chipSize -= 2) {
      const list = chipsAt(n, chipSize);
      if (list.reduce((t, c) => t + c.w, 0) + gap * (n - 1) <= room) { chips = list; break; }
    }
  }
  let x = pad;
  chips.forEach((c) => {
    ctx.fillStyle = 'rgba(255,255,255,0.95)';
    roundRect(ctx, x, y, c.w, 64, 16);
    ctx.fill();
    ctx.fillStyle = '#0b1f4d';
    ctx.font = `700 ${chipSize}px ${FONT}`;
    ctx.fillText(c.domain, x + 24, y + 32 + chipSize * 0.36);
    if (c.growth) {
      ctx.fillStyle = c.up ? '#16a34a' : '#dc2626';
      ctx.font = `700 ${chipSize - 4}px ${FONT}`;
      ctx.fillText(c.growth, x + c.w - c.gw - 4, y + 32 + (chipSize - 4) * 0.36);
    }
    x += c.w + gap;
  });
  if (chips.some((c) => c.growth) && growthLabel) {
    ctx.fillStyle = 'rgba(255,255,255,0.55)';
    ctx.font = `500 20px ${FONT}`;
    ctx.fillText(growthLabel, pad, y - 16);
  }
  return canvas.toDataURL('image/jpeg', 0.88);
}
