import React, { useState } from 'react';
import { Alert, Avatar, Button, Card, Col, Input, Popconfirm, Row, Segmented, Space, Statistic, Table, Tag, Typography } from 'antd';
import { GoogleOutlined, MailOutlined, UserOutlined } from '@ant-design/icons';
import { api } from '../api';
import { LOCALE_NAMES, fmtDate, fmtNum, useAction, useApi } from '../shared';

// Visitors who logged in to see full boards, all history and CSV downloads.
export default function Users() {
  const [query, setQuery] = useState({ via: '', q: '', page: 1, per: 50 });
  const [data, loading, reload] = useApi('/users', query);
  const act = useAction();
  const c = data?.counts || {};
  const remove = async (u) => { if (await act(() => api(`/users/${u.id}`, { method: 'DELETE' }), '已删除')) reload(); };

  return (
    <Space direction="vertical" size={16} style={{ width: '100%' }}>
      {data && !data.google_ready && (
        <Alert type="info" showIcon message="Google 登录还没开启"
          description={<>在 Google Cloud 控制台创建 OAuth 客户端，回调地址填 <Typography.Text code copyable>{`${window.location.origin}/auth/google/callback`}</Typography.Text>，再把客户端 ID 和密钥填到“系统设置 → 用户登录”。在那之前访客只能用邮箱登录。</>} />
      )}
      <Card size="small">
        <Row gutter={[16, 16]}>
          <Col xs={12} md={6}><Statistic title="注册用户" value={c.all} formatter={fmtNum} /></Col>
          <Col xs={12} md={6}><Statistic title="最近 7 天新增" value={c.week} formatter={fmtNum} /></Col>
          <Col xs={12} md={6}><Statistic title="30 天内登录过" value={c.active} formatter={fmtNum} /></Col>
          <Col xs={12} md={6}><Statistic title="用 Google 登录" value={c.google} formatter={fmtNum} /></Col>
        </Row>
      </Card>
      <Card>
        <Space style={{ marginBottom: 16 }} wrap>
          <Segmented value={query.via} onChange={(via) => setQuery({ ...query, via, page: 1 })} options={[
            { value: '', label: '全部' }, { value: 'google', label: 'Google 登录' }, { value: 'email', label: '邮箱登录' },
          ]} />
          <Input.Search placeholder="搜索邮箱" allowClear onSearch={(q) => setQuery({ ...query, q, page: 1 })} style={{ width: 220 }} />
        </Space>
        <Table rowKey="id" loading={loading} dataSource={data?.items || []} scroll={{ x: 820 }}
          locale={{ emptyText: '还没有用户。访客在网站右上角点“登录”就能注册。' }}
          pagination={{ current: query.page, pageSize: query.per, total: data?.total, showTotal: (t) => `共 ${fmtNum(t)} 个`, onChange: (page) => setQuery({ ...query, page }) }}
          columns={[
            { title: '用户', render: (_, u) => (
              <Space>
                <Avatar src={u.avatar_url} icon={<UserOutlined />} size={32} />
                <div><div>{u.name || u.email.split('@')[0]}</div><Typography.Text type="secondary" style={{ fontSize: 12 }}>{u.email}</Typography.Text></div>
              </Space>
            ) },
            { title: '方式', dataIndex: 'via', width: 110, render: (v) => (v === 'google' ? <Tag icon={<GoogleOutlined />} color="blue">Google</Tag> : <Tag icon={<MailOutlined />}>邮箱</Tag>) },
            { title: '会员', dataIndex: 'member', width: 90, render: (m, u) => (m ? <Tag color={u.member_cancels ? 'orange' : 'gold'} title={u.member_until ? `到 ${fmtDate(u.member_until)}` : ''}>{u.member_cancels ? '不再续费' : '会员'}</Tag> : null) },
            { title: '语言', dataIndex: 'locale', width: 90, render: (l) => LOCALE_NAMES[l] || l },
            { title: '登录次数', dataIndex: 'sign_in_count', width: 90, align: 'right' },
            { title: '最近登录', dataIndex: 'last_sign_in_at', width: 170, render: (v) => (v ? fmtDate(v) : <Typography.Text type="secondary">还没登录</Typography.Text>) },
            { title: '注册时间', dataIndex: 'created_at', width: 170, render: fmtDate },
            { title: '', width: 70, render: (_, u) => (
              <Popconfirm title="删除这个用户？" description="账号会被删除，对方会被退出登录；如果是会员，会马上取消订阅。" onConfirm={() => remove(u)}>
                <Button type="text" danger size="small">删除</Button>
              </Popconfirm>
            ) },
          ]} />
      </Card>
    </Space>
  );
}
