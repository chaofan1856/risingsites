import React, { useState } from 'react';
import { Alert, App as AntApp, Button, Card, Col, Progress, Result, Row, Segmented, Skeleton, Space, Statistic, Table, Typography } from 'antd';
import { ReloadOutlined } from '@ant-design/icons';
import { api } from '../api';
import LineChart from '../components/LineChart';
import { fmtDate, fmtNum, useRouter } from '../shared';

const fmtDuration = (s) => `${Math.floor(s / 60)} 分 ${Math.round(s % 60)} 秒`;

export default function Analytics() {
  const { navigate } = useRouter();
  const { message } = AntApp.useApp();
  const [days, setDays] = useState('28');
  const [data, setData] = useState(null);
  const [error, setError] = useState(null);
  const [loading, setLoading] = useState(true);

  const load = (refresh) => {
    setLoading(true);
    setError(null);
    api('/analytics', { query: { days, refresh: refresh ? 1 : undefined } })
      .then(setData)
      .catch((e) => { setError(e.message); if (e.status !== 422) message.error(e.message); })
      .finally(() => setLoading(false));
  };
  React.useEffect(() => { load(false); }, [days]);

  if (loading && !data) return <Card><Skeleton active /></Card>;
  if (data && !data.configured) {
    return (
      <Card>
        <Result status="info" title="还没有连接 Google Analytics 数据"
          subTitle={data.tag ? `前台已在用 ${data.tag} 收集数据（访客同意 Cookie 后才记录）；在后台查看报表还需要 GA4 媒体资源 ID 和服务账号密钥。` : '先在“系统设置 → 访问统计”填写 GA4 衡量 ID 开始收集数据，再填写媒体资源 ID 和服务账号密钥，就能在这里看报表。'}
          extra={<Button type="primary" onClick={() => navigate('/admin/settings?tab=analytics')}>去设置</Button>} />
      </Card>
    );
  }

  const t = data?.totals || {};
  const totalCountry = (data?.countries || []).reduce((s, r) => s + r.activeUsers, 0) || 1;
  const totalChannel = (data?.channels || []).reduce((s, r) => s + r.sessions, 0) || 1;

  return (
    <Space direction="vertical" size={16} style={{ width: '100%' }}>
      <Space style={{ width: '100%', justifyContent: 'space-between' }} wrap>
        <Segmented value={days} onChange={setDays} options={[{ value: '7', label: '近 7 天' }, { value: '28', label: '近 28 天' }, { value: '90', label: '近 90 天' }]} />
        <Space>
          {data?.fetched_at && <Typography.Text type="secondary">数据来自 Google Analytics 4 · 更新于 {fmtDate(data.fetched_at)}</Typography.Text>}
          <Button icon={<ReloadOutlined />} loading={loading} onClick={() => load(true)}>刷新</Button>
        </Space>
      </Space>
      {error && <Alert type="error" showIcon message="读取 Google Analytics 失败" description={<Linkified text={error} />}
        action={<Button size="small" onClick={() => navigate('/admin/settings?tab=analytics')}>检查设置</Button>} />}
      {data?.totals && (
        <>
          <Row gutter={[16, 16]}>
            {[
              ['实时在线（30 分钟）', data.realtime, fmtNum],
              ['活跃用户', t.activeUsers, fmtNum], ['新用户', t.newUsers, fmtNum], ['会话数', t.sessions, fmtNum],
              ['页面浏览量', t.screenPageViews, fmtNum], ['平均会话时长', t.averageSessionDuration, (v) => (v == null ? '—' : fmtDuration(v))],
              ['跳出率', t.bounceRate, (v) => (v == null ? '—' : `${(v * 100).toFixed(1)}%`)],
            ].map(([title, value, f]) => (
              <Col key={title} flex="1 1 160px">
                <Card size="small"><Statistic title={title} value={value ?? '—'} formatter={() => f(value)} /></Card>
              </Col>
            ))}
          </Row>
          <Row gutter={[16, 16]}>
            <Col xs={24} xl={12}><Card size="small"><LineChart data={data.daily} field="activeUsers" label="每日活跃用户" /></Card></Col>
            <Col xs={24} xl={12}><Card size="small"><LineChart data={data.daily} field="screenPageViews" label="每日页面浏览量" /></Card></Col>
          </Row>
          <Row gutter={[16, 16]}>
            <Col xs={24} xl={12}>
              <Card size="small" title="热门页面">
                <Table size="small" rowKey="pagePath" pagination={false} dataSource={data.pages}
                  columns={[
                    { title: '页面', dataIndex: 'pagePath', ellipsis: true, render: (p) => <a href={p} target="_blank" rel="noreferrer">{p}</a> },
                    { title: '浏览量', dataIndex: 'screenPageViews', align: 'right', width: 100, render: fmtNum },
                    { title: '用户', dataIndex: 'activeUsers', align: 'right', width: 90, render: fmtNum },
                  ]} />
              </Card>
            </Col>
            <Col xs={24} xl={12}>
              <Card size="small" title="访客国家 / 地区">
                <Table size="small" rowKey="country" pagination={false} dataSource={data.countries}
                  columns={[
                    { title: '国家 / 地区', dataIndex: 'country' },
                    { title: '用户', dataIndex: 'activeUsers', align: 'right', width: 90, render: fmtNum },
                    { title: '占比', width: 160, render: (_, r) => <Progress percent={Math.round((r.activeUsers / totalCountry) * 100)} size="small" /> },
                  ]} />
              </Card>
              <Card size="small" title="流量来源" style={{ marginTop: 16 }}>
                <Table size="small" rowKey="sessionDefaultChannelGroup" pagination={false} dataSource={data.channels}
                  columns={[
                    { title: '渠道', dataIndex: 'sessionDefaultChannelGroup' },
                    { title: '会话', dataIndex: 'sessions', align: 'right', width: 90, render: fmtNum },
                    { title: '占比', width: 160, render: (_, r) => <Progress percent={Math.round((r.sessions / totalChannel) * 100)} size="small" /> },
                  ]} />
              </Card>
            </Col>
          </Row>
        </>
      )}
    </Space>
  );
}

// Turns https:// URLs in an error message into links (Google's errors name the console page to fix them).
function Linkified({ text }) {
  return String(text).split(/(https:\/\/[^\s]+[^\s.,)])/).map((part, i) => (part.startsWith('https://')
    ? <a key={i} href={part} target="_blank" rel="noopener noreferrer" style={{ wordBreak: 'break-all' }}>{part}</a>
    : part));
}
