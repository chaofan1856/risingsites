import React from 'react';
import { theme as antdTheme } from 'antd';

// RisingSites look for the console, from the public site's tokens (app/assets/stylesheets/application.css):
// Ant Design blue, light grey page, white cards, 12px cards; dark mode follows the site's theme switch.
export const BRAND = { name: 'RisingSites', zh: '飞网', tagline: '每月发现正在起飞的网站', brand: '#1677ff', up: '#f53f3f', down: '#00a870' };

const FONT = '-apple-system, BlinkMacSystemFont, "PingFang SC", "Hiragino Sans GB", "Microsoft YaHei", "Noto Sans SC", "Segoe UI", Roboto, sans-serif';

export const adminTheme = (dark) => ({
  algorithm: dark ? antdTheme.darkAlgorithm : antdTheme.defaultAlgorithm,
  token: dark
    ? { colorPrimary: '#4c8dff', colorBgLayout: '#111317', colorBgContainer: '#1a1d23', colorBorder: '#2b2f37', colorBorderSecondary: '#23272e', borderRadius: 8, borderRadiusLG: 12, fontFamily: FONT }
    : { colorPrimary: BRAND.brand, colorBgLayout: '#f5f6f8', colorBgContainer: '#ffffff', colorBorder: '#e5e6eb', colorBorderSecondary: '#f0f1f5', colorText: '#1d2129', borderRadius: 8, borderRadiusLG: 12, fontFamily: FONT },
  components: {
    Layout: dark ? { siderBg: '#15181d', headerBg: '#1a1d23', bodyBg: '#111317' } : { siderBg: '#ffffff', headerBg: '#ffffff', bodyBg: '#f5f6f8' },
    Menu: { itemBorderRadius: 8, activeBarBorderWidth: 0 },
    Card: { headerFontSize: 15 },
  },
});

export function BrandMark({ size = 28 }) {
  return <img src="/icon.svg" alt="" width={size} height={size} style={{ display: 'block', flexShrink: 0 }} />;
}

export function Wordmark({ size = 17 }) {
  return (
    <span style={{ fontWeight: 700, fontSize: size, letterSpacing: '-0.01em', lineHeight: 1, whiteSpace: 'nowrap' }}>
      {BRAND.name} <span style={{ color: BRAND.brand }}>{BRAND.zh}</span>
    </span>
  );
}

export function Splash({ label = '正在加载' }) {
  return (
    <div style={{ minHeight: '100vh', display: 'grid', placeItems: 'center' }} role="status" aria-live="polite">
      <div style={{ textAlign: 'center' }}>
        <div style={{ display: 'inline-block' }}><BrandMark size={48} /></div>
        <div style={{ marginTop: 14 }}><Wordmark size={20} /></div>
        <div style={{ marginTop: 12, fontSize: 12, color: '#86909c' }}>{label}…</div>
      </div>
    </div>
  );
}
