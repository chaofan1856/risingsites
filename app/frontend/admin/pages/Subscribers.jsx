import React, { useState } from 'react';
import { Alert, Button, Card, Col, Input, Popconfirm, Row, Segmented, Space, Statistic, Table, Tag, Typography } from 'antd';
import { EyeOutlined, SendOutlined } from '@ant-design/icons';
import { api } from '../api';
import { LOCALE_NAMES, fmtDate, fmtNum, useAction, useApi } from '../shared';

const STATUS = { active: <Tag color="green">已订阅</Tag>, pending: <Tag color="orange">待确认</Tag>, unsubscribed: <Tag>已退订</Tag> };

export default function Subscribers() {
  const [query, setQuery] = useState({ status: 'active', q: '', page: 1, per: 50 });
  const [data, loading, reload] = useApi('/subscribers', query);
  const [testTo, setTestTo] = useState('');
  const act = useAction();
  const m = data?.monthly || {};
  const c = data?.counts || {};

  const sendAll = async () => { if (await act(() => api('/subscribers/send_monthly', { method: 'POST' }), '已开始发送，完成后刷新查看')) setTimeout(reload, 1500); };
  const sendTest = () => act(() => api('/subscribers/send_test', { method: 'POST', body: { email: testTo } }), `已发送到 ${testTo}`);
  const remove = async (r) => { if (await act(() => api(`/subscribers/${r.id}`, { method: 'DELETE' }), '已删除')) reload(); };

  return (
    <Space direction="vertical" size={16} style={{ width: '100%' }}>
      <Card title={`${m.month || ''} 月报`} size="small" extra={<Button icon={<EyeOutlined />} href={m.month ? `/monthly/${m.month}` : '/monthly'} target="_blank">查看月报页面</Button>}>
        {m.error && <Alert type="warning" showIcon message={`还没有本月月报：${m.error}`} style={{ marginBottom: 12 }} />}
        <Row gutter={[16, 16]}>
          <Col xs={12} md={6}><Statistic title="已订阅" value={c.active} formatter={fmtNum} /></Col>
          <Col xs={12} md={6}><Statistic title="本月已发送" value={m.sent} formatter={fmtNum} /></Col>
          <Col xs={12} md={6}><Statistic title="本月待发送" value={m.pending} formatter={fmtNum} /></Col>
          <Col xs={12} md={6}><Statistic title="待确认邮箱" value={c.pending} formatter={fmtNum} /></Col>
        </Row>
        <Space wrap style={{ marginTop: 16 }}>
          <Popconfirm title={`把 ${m.month} 月报发给 ${m.pending} 位订阅用户？`} description="已经收到的人不会重复发送。" onConfirm={sendAll} disabled={!m.pending}>
            <Button type="primary" icon={<SendOutlined />} disabled={!m.pending || m.running} loading={m.running}>{m.running ? '正在发送' : '发送本月月报'}</Button>
          </Popconfirm>
          <Space.Compact>
            <Input placeholder="先发一封给自己看看（需已订阅）" value={testTo} onChange={(e) => setTestTo(e.target.value)} style={{ width: 280 }} />
            <Button onClick={sendTest} disabled={!testTo}>发送测试</Button>
          </Space.Compact>
        </Space>
        {m.last && <Typography.Paragraph type="secondary" style={{ margin: '12px 0 0', fontSize: 12 }}>上次发送：{m.last.month} 月报，{fmtDate(m.last.at)}，成功 {m.last.sent} 封{m.last.failed ? `，失败 ${m.last.failed} 封（见邮件记录）` : ''}</Typography.Paragraph>}
      </Card>
      <Card>
        <Space style={{ marginBottom: 16 }} wrap>
          <Segmented value={query.status} onChange={(status) => setQuery({ ...query, status, page: 1 })} options={[
            { value: 'active', label: `已订阅 ${fmtNum(c.active)}` }, { value: 'pending', label: `待确认 ${fmtNum(c.pending)}` },
            { value: 'unsubscribed', label: `已退订 ${fmtNum(c.unsubscribed)}` }, { value: '', label: '全部' },
          ]} />
          <Input.Search placeholder="搜索邮箱" allowClear onSearch={(q) => setQuery({ ...query, q, page: 1 })} style={{ width: 220 }} />
        </Space>
        <Table rowKey="id" loading={loading} dataSource={data?.items || []} scroll={{ x: 760 }}
          pagination={{ current: query.page, pageSize: query.per, total: data?.total, showTotal: (t) => `共 ${fmtNum(t)} 个`, onChange: (page) => setQuery({ ...query, page }) }}
          columns={[
            { title: '邮箱', dataIndex: 'email' },
            { title: '语言', dataIndex: 'locale', width: 100, render: (l) => LOCALE_NAMES[l] || l },
            { title: '状态', dataIndex: 'status', width: 90, render: (s) => STATUS[s] },
            { title: '订阅时间', dataIndex: 'created_at', width: 170, render: fmtDate },
            { title: '最近收到', dataIndex: 'last_sent_month', width: 100, render: (v) => v || '—' },
            { title: '', width: 70, render: (_, r) => (
              <Popconfirm title="删除这个订阅？" description="删除后这个邮箱不会再收到月报。" onConfirm={() => remove(r)}>
                <Button type="text" danger size="small">删除</Button>
              </Popconfirm>
            ) },
          ]} />
      </Card>
    </Space>
  );
}
