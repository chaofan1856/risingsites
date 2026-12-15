import React, { createContext, useCallback, useContext, useEffect, useState } from 'react';
import { App as AntApp, Form, Input, Tabs, Tag } from 'antd';
import { api } from './api';

// The site's six languages, Chinese first (the default, no URL prefix).
export const LOCALE_NAMES = { zh: '中文', en: 'English', ja: '日本語', ko: '한국어', ru: 'Русский', es: 'Español' };
export const LOCALES = Object.keys(LOCALE_NAMES);

export const MetaContext = createContext({ categories: [], slots: [], locales: LOCALES });
export const useMeta = () => useContext(MetaContext);

export const RouterContext = createContext({ path: '/admin', navigate: () => {} });
export const useRouter = () => useContext(RouterContext);

// Loads data from the API; returns [data, loading, reload].
export function useApi(path, query, deps = []) {
  const { message } = AntApp.useApp();
  const [data, setData] = useState(null);
  const [loading, setLoading] = useState(true);
  const key = JSON.stringify(query || {});
  const load = useCallback(() => {
    if (!path) return Promise.resolve();
    setLoading(true);
    return api(path, { query })
      .then(setData)
      .catch((e) => { if (e.status !== 401) message.error(e.message); })
      .finally(() => setLoading(false));
  }, [path, key, ...deps]);
  useEffect(() => { load(); }, [load]);
  return [data, loading, load];
}

// Wraps a save/delete call with success/error messages.
export function useAction() {
  const { message } = AntApp.useApp();
  return async (fn, ok = '已保存') => {
    try {
      const r = await fn();
      if (ok) message.success(ok);
      return r ?? true;
    } catch (e) {
      message.error(e.message);
      return false;
    }
  };
}

// One input per language, as tabs. `name` is the form field (e.g. "titles").
export function LocaleFields({ name, label, textarea = false, rows = 2, extra, maxLength }) {
  const Comp = textarea ? Input.TextArea : Input;
  return (
    <Form.Item label={label} extra={extra} style={{ marginBottom: 16 }}>
      <Tabs size="small" items={LOCALES.map((l) => ({
        key: l, label: LOCALE_NAMES[l], forceRender: true,
        children: (
          <Form.Item name={[name, l]} noStyle>
            <Comp {...(textarea ? { autoSize: { minRows: rows, maxRows: 8 } } : {})} showCount={!!maxLength} maxLength={maxLength} placeholder={`${label}（${LOCALE_NAMES[l]}）`} />
          </Form.Item>
        ),
      }))} />
    </Form.Item>
  );
}

// Link to a page of the public site (Chinese, no prefix).
export const siteUrl = (domain) => `/sites/${encodeURIComponent(domain)}`;

export const fmtDate = (v) => (v ? new Date(v).toLocaleString('zh-CN', { hour12: false }) : '—');
export const fmtDay = (v) => (v ? new Date(v).toLocaleDateString('zh-CN') : '—');
export const fmtNum = (n) => (n == null ? '—' : Number(n).toLocaleString('zh-CN'));
export const fmtPct = (n) => (n == null ? '—' : `${n > 0 ? '+' : ''}${(n * 100).toFixed(1)}%`);

export function SecretStatus({ info }) {
  if (!info) return null;
  if (info.from_env) return <Tag color="blue">使用环境变量 {info.from_env}</Tag>;
  return info.set ? <Tag color="green">已设置</Tag> : <Tag>未设置</Tag>;
}
