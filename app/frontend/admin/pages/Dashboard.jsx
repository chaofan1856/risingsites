import React from 'react';
import { Alert, Button, Card, Col, List, Popconfirm, Progress, Row, Skeleton, Space, Statistic, Tag, Typography } from 'antd';
import { CheckCircleFilled, ClearOutlined, ExclamationCircleFilled, InfoCircleFilled } from '@ant-design/icons';
import { api } from '../api';
import { fmtNum, useAction, useApi, useMeta, useRouter } from '../shared';

export default function Dashboard() {
  const [d, loading, reload] = useApi('/dashboard');
  const { navigate } = useRouter();
  const { categories } = useMeta();
  const act = useAction();
  if (loading && !d) return <Card><Skeleton active /></Card>;
  if (!d) return null;
  const s = d.sites;
  const go = (path) => () => navigate(path);

  // What still needs doing, most important first.
  const todo = [
    d.claims.feedback_open > 0 && { level: 'warn', text: `${d.claims.feedback_open} 条站长反馈还没处理`, action: '去处理', to: '/admin/claims' },
    !d.mail.ready && { level: 'warn', text: '邮件还没接通 Resend：订阅确认信和月报现在发不出去', action: '去设置', to: '/admin/settings?tab=mail' },
    d.mail.failed_30d > 0 && { level: 'warn', text: `近 30 天有 ${d.mail.failed_30d} 封邮件发送失败`, action: '查看', to: '/admin/emails' },
    d.subscribers.active > d.subscribers.sent_this_month && { level: 'info', text: `${d.data_month} 月报还有 ${d.subscribers.active - d.subscribers.sent_this_month} 位订阅用户没收到`, action: '去发送', to: '/admin/subscribers' },
    !d.seo.indexing && { level: 'info', text: '搜索引擎收录已关闭（所有页面 noindex）。正式上线时打开', action: 'SEO 设置', to: '/admin/settings?tab=seo' },
    !d.analytics.tag && { level: 'info', text: '还没有填写 Google Analytics 衡量 ID，前台不统计访问', action: '去设置', to: '/admin/settings?tab=analytics' },
    d.analytics.tag && !d.analytics.report && { level: 'info', text: '已在统计访问，但后台还看不到报表：需要 GA4 媒体资源 ID 和服务账号密钥', action: '去设置', to: '/admin/settings?tab=analytics' },
  ].filter(Boolean);

  const stats = [
    ['前台可见网站', s.visible, '/admin/sites?filter=visible'],
    ['收录网站总数', s.total, '/admin/sites'],
    ['本月有排名', s.ranked, '/admin/sites'],
    ['用户查询新增（7 天）', d.new_lookups_7d, '/admin/sites?filter=lookup&sort=new'],
    ['站长认领', d.claims.verified, '/admin/claims'],
    ['月报订阅', d.subscribers.active, '/admin/subscribers'],
    ['在投广告', `${d.ads.live} / ${d.ads.slots} 个位置`, '/admin/ads'],
    ['近 30 天发出邮件', d.mail.sent_30d, '/admin/emails'],
  ];
  const hiddenRows = [
    ['手动隐藏', s.hidden, 'hidden'], ['成人内容', s.adult, 'adult'], ['垃圾 / 博彩', s.spam, 'spam'],
    ['待核对（暂不上榜）', d.review, 'review'], ['人工核对过', s.reviewed, 'reviewed'], ['站长认领', s.claimed, 'claimed'],
  ];
  const catTotal = Object.values(d.categories).reduce((a, b) => a + b, 0) || 1;
  const catLabel = Object.fromEntries(categories.map((c) => [c.value, c.label]));
  const icon = { warn: <ExclamationCircleFilled style={{ color: '#fa8c16' }} />, info: <InfoCircleFilled style={{ color: '#1677ff' }} /> };

  return (
    <Space direction="vertical" size={16} style={{ width: '100%' }}>
      <Row gutter={[16, 16]}>
        {stats.map(([title, value, to]) => (
          <Col key={title} xs={12} md={6}>
            <Card size="small" hoverable onClick={go(to)}><Statistic title={title} value={value} formatter={(v) => (typeof v === 'number' ? fmtNum(v) : v)} /></Card>
          </Col>
        ))}
      </Row>
      <Row gutter={[16, 16]}>
        <Col xs={24} lg={14}>
          <Card size="small" title="待办">
            {todo.length === 0
              ? <Space><CheckCircleFilled style={{ color: '#00a870' }} /><Typography.Text>一切正常，没有要处理的事。</Typography.Text></Space>
              : <List size="small" dataSource={todo} renderItem={(t) => (
                  <List.Item actions={[<Button key="go" size="small" type="link" onClick={go(t.to)}>{t.action}</Button>]}>
                    <Space align="start">{icon[t.level]}<span>{t.text}</span></Space>
                  </List.Item>
                )} />}
          </Card>
          <Card size="small" title="前台可见网站的分类" style={{ marginTop: 16 }}>
            {Object.entries(d.categories).sort((a, b) => b[1] - a[1]).map(([c, n]) => (
              <div key={c} style={{ display: 'grid', gridTemplateColumns: '96px 1fr 72px', gap: 12, alignItems: 'center', cursor: 'pointer' }} onClick={go(`/admin/sites?filter=visible&category=${c}`)}>
                <Typography.Text>{catLabel[c] || c}</Typography.Text>
                <Progress percent={Math.round((n / catTotal) * 1000) / 10} showInfo={false} size="small" />
                <Typography.Text type="secondary" style={{ textAlign: 'right' }}>{fmtNum(n)}</Typography.Text>
              </div>
            ))}
          </Card>
        </Col>
        <Col xs={24} lg={10}>
          <Card size="small" title="数据">
            <List size="small" split={false} dataSource={[
              ['当前数据月份', <Tag color="blue" key="m">{d.data_month}</Tag>],
              ['已有月份', `${d.months} 个月`],
              ['已抓取首页', fmtNum(s.crawled)],
              ['用户查询加入（未进排名）', fmtNum(s.looked_up)],
            ]} renderItem={([k, v]) => <List.Item style={{ display: 'flex', justifyContent: 'space-between' }}><Typography.Text type="secondary">{k}</Typography.Text><span>{v}</span></List.Item>} />
          </Card>
          <Card size="small" title="不在前台显示的网站" style={{ marginTop: 16 }}>
            <List size="small" split={false} dataSource={hiddenRows} renderItem={([k, n, f]) => (
              <List.Item style={{ display: 'flex', justifyContent: 'space-between' }}>
                <Typography.Text type="secondary">{k}</Typography.Text><Button type="link" size="small" onClick={go(`/admin/sites?filter=${f}`)}>{fmtNum(n)}</Button>
              </List.Item>
            )} />
          </Card>
          <Card size="small" title="前台缓存" style={{ marginTop: 16 }}>
            <Typography.Paragraph type="secondary" style={{ marginTop: 0 }}>在后台改动的内容会立即生效，数量统计和榜单名次一两分钟后自动更新。用脚本改了数据库后，点这里让前台更新。</Typography.Paragraph>
            <Popconfirm title="更新前台？统计数字一两分钟后刷新" onConfirm={async () => { if (await act(() => api('/cache/clear', { method: 'POST' }), '已开始更新，一两分钟后完成')) reload(); }}>
              <Button icon={<ClearOutlined />}>更新前台</Button>
            </Popconfirm>
          </Card>
        </Col>
      </Row>
    </Space>
  );
}
