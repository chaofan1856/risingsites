import '@ant-design/v5-patch-for-react-19';
import React, { useCallback, useEffect, useMemo, useState } from 'react';
import { createRoot } from 'react-dom/client';
import { App as AntApp, Badge, Button, ConfigProvider, Layout, Menu, Result, Space, Tooltip, Typography } from 'antd';
import zhCN from 'antd/locale/zh_CN';
import dayjs from 'dayjs';
import 'dayjs/locale/zh-cn';
import {
  AppstoreOutlined, BarChartOutlined, DashboardOutlined, ExportOutlined, LogoutOutlined, MailOutlined, MoonOutlined, NotificationOutlined, SafetyCertificateOutlined, SettingOutlined, SunOutlined, SyncOutlined, CreditCardOutlined, TeamOutlined, SendOutlined, ReadOutlined, RobotOutlined, UserOutlined,
} from '@ant-design/icons';
import { api, setCsrf, setUnauthorizedHandler } from './api';
import { drawMissing } from './covers';
import { MetaContext, RouterContext } from './shared';
import { BrandMark, Splash, Wordmark, adminTheme } from './brand';
import Login from './pages/Login';
import Dashboard from './pages/Dashboard';
import Analytics from './pages/Analytics';
import Sites from './pages/Sites';
import Claims from './pages/Claims';
import Subscribers from './pages/Subscribers';
import Users from './pages/Users';
import Ads from './pages/Ads';
import Emails from './pages/Emails';
import Social from './pages/Social';
import Articles from './pages/Articles';
import Settings from './pages/Settings';
import Updates from './pages/Updates';
import Billing from './pages/Billing';
import Agent from './pages/Agent';
import AgentAuthorize from './pages/AgentAuthorize';

dayjs.locale('zh-cn');

// One entry per thing the site has: its data, owners, subscribers, ads, emails, and settings.
const ROUTES = [
  { key: '/admin', label: '概览', icon: <DashboardOutlined />, page: Dashboard },
  { key: '/admin/analytics', label: '访问统计', icon: <BarChartOutlined />, page: Analytics },
  { key: '/admin/sites', label: '网站数据', icon: <AppstoreOutlined />, page: Sites },
  { key: '/admin/claims', label: '站长认领', icon: <SafetyCertificateOutlined />, page: Claims, badge: 'feedback_open' },
  { key: '/admin/users', label: '注册用户', icon: <UserOutlined />, page: Users },
  { key: '/admin/subscribers', label: '月报订阅', icon: <TeamOutlined />, page: Subscribers },
  { key: '/admin/ads', label: '广告位', icon: <NotificationOutlined />, page: Ads },
  { key: '/admin/articles', label: '文章', icon: <ReadOutlined />, page: Articles },
  { key: '/admin/billing', label: '会员收费', icon: <CreditCardOutlined />, page: Billing },
  { key: '/admin/updates', label: '自动更新', icon: <SyncOutlined />, page: Updates },
  { key: '/admin/social', label: '社交推送', icon: <SendOutlined />, page: Social },
  { key: '/admin/agent', label: 'Grok 连接', icon: <RobotOutlined />, page: Agent, badge: 'agent_pending' },
  { key: '/admin/emails', label: '邮件记录', icon: <MailOutlined />, page: Emails },
  { key: '/admin/settings', label: '系统设置', icon: <SettingOutlined />, page: Settings },
];
// Opened from Grok when it asks for access; not in the menu.
const AUTHORIZE = { key: '/admin/oauth/authorize', label: '允许连接', page: AgentAuthorize };

const currentPath = () => window.location.pathname.replace(/\/+$/, '') || '/admin';
const readDark = () => { try { const t = localStorage.getItem('theme'); return t ? t === 'dark' : window.matchMedia('(prefers-color-scheme: dark)').matches; } catch { return false; } };

function Shell({ dark, setDark }) {
  const { message } = AntApp.useApp();
  const [session, setSession] = useState(null);
  const [meta, setMeta] = useState(null);
  const [path, setPath] = useState(currentPath());
  const [collapsed, setCollapsed] = useState(window.innerWidth < 900);
  const [badges, setBadges] = useState({});

  const navigate = useCallback((to) => {
    window.history.pushState({}, '', to);
    setPath(to.split('?')[0]);
    window.scrollTo(0, 0);
  }, []);

  useEffect(() => {
    const onPop = () => setPath(currentPath());
    window.addEventListener('popstate', onPop);
    setUnauthorizedHandler(() => setSession({ signed_in: false, configured: true }));
    api('/session').then(setSession).catch(() => setSession({ signed_in: false, configured: true }));
    return () => window.removeEventListener('popstate', onPop);
  }, []);

  const loadMeta = useCallback(() => api('/meta').then(setMeta), []);
  const loadBadges = useCallback(() => {
    const add = (b) => setBadges((old) => ({ ...old, ...b }));
    api('/dashboard').then((d) => add({ feedback_open: d.claims.feedback_open })).catch(() => {});
    api('/agent/pending').then((d) => add({ agent_pending: d.count })).catch(() => {});
  }, []);
  useEffect(() => { if (session?.signed_in) { loadMeta(); loadBadges(); } }, [session, loadMeta, loadBadges]);

  // Covers for articles written elsewhere (Grok, the monthly update) are drawn while the console is open.
  useEffect(() => {
    if (!session?.signed_in) return undefined;
    const draw = () => drawMissing().then((n) => { if (n > 0) message.success(`已自动生成 ${n} 张封面图`); });
    draw();
    const timer = setInterval(draw, 5 * 60 * 1000);
    return () => clearInterval(timer);
  }, [session, message]);

  const router = useMemo(() => ({ path, navigate, reloadBadges: loadBadges }), [path, navigate, loadBadges]);

  if (!session) return <Splash />;
  if (!session.signed_in) {
    return <Login configured={session.configured} onDone={(r) => { setCsrf(r.csrf); setSession({ signed_in: true }); }} />;
  }
  if (!meta) return <Splash label="正在载入后台" />;

  const route = (path === AUTHORIZE.key && AUTHORIZE) || ROUTES.find((r) => r.key === path) || ROUTES.find((r) => r.key !== '/admin' && path.startsWith(r.key));
  const Page = route?.page;

  const logout = async () => {
    const r = await api('/session', { method: 'DELETE' });
    setCsrf(r.csrf);
    setSession({ signed_in: false, configured: true });
  };
  const toggleTheme = () => { const d = !dark; setDark(d); try { localStorage.setItem('theme', d ? 'dark' : 'light'); } catch {} };

  return (
    <MetaContext.Provider value={meta}>
      <RouterContext.Provider value={router}>
        <Layout style={{ minHeight: '100vh' }}>
          <Layout.Sider collapsible collapsed={collapsed} onCollapse={setCollapsed} width={208} theme={dark ? 'dark' : 'light'}
            style={{ borderRight: '1px solid var(--rs-line)', position: 'sticky', top: 0, height: '100vh', overflow: 'auto' }}>
            <a href="/admin" onClick={(e) => { e.preventDefault(); navigate('/admin'); }} aria-label="RisingSites 管理后台"
              style={{ height: 60, display: 'flex', alignItems: 'center', gap: 10, padding: collapsed ? '0 24px' : '0 18px', color: 'inherit' }}>
              <BrandMark size={28} />
              {!collapsed && <span style={{ display: 'flex', flexDirection: 'column', gap: 4 }}><Wordmark size={15} /><span style={{ fontSize: 11, color: '#86909c' }}>管理后台</span></span>}
            </a>
            <Menu theme={dark ? 'dark' : 'light'} mode="inline" style={{ borderInlineEnd: 0, padding: '4px 8px' }} selectedKeys={[route?.key || '/admin']}
              items={ROUTES.map(({ key, label, icon, badge }) => ({ key, icon, label: <Space size={6}>{label}{badge && badges[badge] > 0 && <Badge count={badges[badge]} size="small" />}</Space> }))}
              onClick={({ key }) => navigate(key)} />
          </Layout.Sider>
          <Layout>
            <Layout.Header style={{ borderBottom: '1px solid var(--rs-line)', padding: '0 24px', height: 60, lineHeight: '60px', display: 'flex', alignItems: 'center', justifyContent: 'space-between', position: 'sticky', top: 0, zIndex: 10 }}>
              <Typography.Title level={5} style={{ margin: 0 }}>{route?.label || '页面不存在'}</Typography.Title>
              <Space size={4}>
                <Typography.Text type="secondary" style={{ fontSize: 12, marginRight: 8 }}>数据月份 {meta.data_month}</Typography.Text>
                <Tooltip title={dark ? '浅色' : '深色'}><Button type="text" icon={dark ? <SunOutlined /> : <MoonOutlined />} onClick={toggleTheme} aria-label="切换深浅色" /></Tooltip>
                <Button type="text" icon={<ExportOutlined />} href="/" target="_blank">查看网站</Button>
                <Button type="text" icon={<LogoutOutlined />} onClick={logout}>退出</Button>
              </Space>
            </Layout.Header>
            <Layout.Content style={{ padding: 24, maxWidth: 1400, width: '100%' }}>
              {Page ? <Page key={route.key} /> : <Result status="404" title="页面不存在" extra={<Button type="primary" onClick={() => navigate('/admin')}>返回概览</Button>} />}
            </Layout.Content>
          </Layout>
        </Layout>
      </RouterContext.Provider>
    </MetaContext.Provider>
  );
}

function Root() {
  const [dark, setDark] = useState(readDark());
  useEffect(() => {
    document.documentElement.style.setProperty('--rs-line', dark ? '#2b2f37' : '#e5e6eb');
    document.body.style.background = dark ? '#111317' : '#f5f6f8';
  }, [dark]);
  return (
    <ConfigProvider locale={zhCN} theme={adminTheme(dark)}>
      <AntApp><Shell dark={dark} setDark={setDark} /></AntApp>
    </ConfigProvider>
  );
}

createRoot(document.getElementById('root')).render(<Root />);
