import React, { useRef, useState } from 'react';
import { Typography, theme } from 'antd';

// Single-series SVG line chart with a hover crosshair and tooltip.
// One measure per chart (never two y-scales): show users and page views as two charts.
const W = 640, H = 200, PAD = { l: 44, r: 12, t: 12, b: 26 };

const fmtDay = (d) => `${d.slice(4, 6)}/${d.slice(6, 8)}`;
const nice = (max) => {
  if (max <= 0) return 1;
  const p = 10 ** Math.floor(Math.log10(max));
  return [1, 2, 2.5, 5, 10].map((m) => m * p).find((v) => v >= max);
};

export default function LineChart({ data, field, label, color }) {
  const { token } = theme.useToken();
  color = color || token.colorPrimary;
  const grid = token.colorBorderSecondary, muted = token.colorTextTertiary;
  const [hover, setHover] = useState(null);
  const ref = useRef(null);
  if (!data?.length) return <Typography.Text type="secondary">暂无数据</Typography.Text>;

  const max = nice(Math.max(...data.map((d) => d[field] || 0)));
  const iw = W - PAD.l - PAD.r, ih = H - PAD.t - PAD.b;
  const x = (i) => PAD.l + (data.length === 1 ? iw / 2 : (i / (data.length - 1)) * iw);
  const y = (v) => PAD.t + ih - (v / max) * ih;
  const points = data.map((d, i) => `${x(i)},${y(d[field] || 0)}`).join(' ');
  const ticks = [0, 0.5, 1].map((f) => f * max);
  const step = Math.max(1, Math.ceil(data.length / 7));

  const onMove = (e) => {
    const box = ref.current.getBoundingClientRect();
    const px = ((e.clientX - box.left) / box.width) * W;
    const i = Math.round(((px - PAD.l) / iw) * (data.length - 1));
    setHover(Math.min(data.length - 1, Math.max(0, i)));
  };
  const h = hover != null ? data[hover] : null;

  return (
    <div style={{ position: 'relative' }}>
      <Typography.Text strong>{label}</Typography.Text>
      <svg ref={ref} viewBox={`0 0 ${W} ${H}`} width="100%" role="img" aria-label={label}
        onMouseMove={onMove} onMouseLeave={() => setHover(null)} style={{ display: 'block', overflow: 'visible' }}>
        {ticks.map((t) => (
          <g key={t}>
            <line x1={PAD.l} x2={W - PAD.r} y1={y(t)} y2={y(t)} stroke={grid} />
            <text x={PAD.l - 8} y={y(t) + 4} textAnchor="end" fontSize="11" fill={muted}>{Math.round(t).toLocaleString('zh-CN')}</text>
          </g>
        ))}
        {data.map((d, i) => (i % step === 0 || i === data.length - 1) && (
          <text key={d.date} x={x(i)} y={H - 6} textAnchor="middle" fontSize="11" fill={muted}>{fmtDay(d.date)}</text>
        ))}
        <polyline points={points} fill="none" stroke={color} strokeWidth="2" strokeLinejoin="round" strokeLinecap="round" />
        {h && (
          <g>
            <line x1={x(hover)} x2={x(hover)} y1={PAD.t} y2={PAD.t + ih} stroke={muted} strokeDasharray="3 3" />
            <circle cx={x(hover)} cy={y(h[field] || 0)} r="4.5" fill={color} stroke={token.colorBgContainer} strokeWidth="2" />
          </g>
        )}
        <rect x={PAD.l} y={PAD.t} width={iw} height={ih} fill="transparent" />
      </svg>
      {h && (
        <div style={{ position: 'absolute', top: 24, left: `${(x(hover) / W) * 100}%`, transform: `translateX(${x(hover) > W / 2 ? 'calc(-100% - 12px)' : '12px'})`,
          background: token.colorBgElevated, border: `1px solid ${token.colorBorder}`, color: token.colorText, boxShadow: token.boxShadowSecondary, borderRadius: 6, padding: '6px 10px', fontSize: 12, pointerEvents: 'none', whiteSpace: 'nowrap' }}>
          <div style={{ color: muted }}>{`${h.date.slice(0, 4)}-${h.date.slice(4, 6)}-${h.date.slice(6, 8)}`}</div>
          <div><span style={{ display: 'inline-block', width: 8, height: 8, borderRadius: 2, background: color, marginRight: 6 }} />{label}：<b>{(h[field] || 0).toLocaleString('zh-CN')}</b></div>
        </div>
      )}
    </div>
  );
}
