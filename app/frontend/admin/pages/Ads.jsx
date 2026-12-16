import React, { useState } from 'react';
import { Button, Card, Col, DatePicker, Form, Input, InputNumber, Popconfirm, Row, Select, Skeleton, Space, Switch, Table, Tag, Typography } from 'antd';
import { EyeOutlined, PlusOutlined } from '@ant-design/icons';
import dayjs from 'dayjs';
import { api } from '../api';
import FormDrawer from '../components/FormDrawer';
import { LocaleFields, fmtDay, useAction, useApi, useMeta } from '../shared';
import { useSettings } from './Settings';

const STATUS = { live: <Tag color="green">投放中</Tag>, scheduled: <Tag color="blue">未开始</Tag>, ended: <Tag>已结束</Tag>, off: <Tag color="default">已停用</Tag> };

// Monthly prices shown on the public advertise page (settings group "ads").
const CURRENCIES = [{ value: 'USD', label: '美元 USD（$）' }, { value: 'CNY', label: '人民币 CNY（¥）' }, { value: 'EUR', label: '欧元 EUR（€）' }];

function Prices({ slots }) {
  const { form, data, loading, saving, save } = useSettings('ads');
  if (loading && !data) return <Card size="small" title="公开价格"><Skeleton active /></Card>;
  return (
    <Card size="small" title="公开价格" extra={<Button type="primary" size="small" loading={saving} onClick={() => save()}>保存价格</Button>}>
      <Typography.Paragraph type="secondary" style={{ marginTop: 0 }}>
        每个广告位每月的价格，会显示在前台“广告投放”页上。留空的位置显示“价格面议”。广告主看到价格后通过联系页找你，付款后在下面“新增广告”上架。
      </Typography.Paragraph>
      <Form form={form} layout="vertical">
        <Row gutter={[12, 0]}>
          <Col xs={24} sm={12} lg={6}><Form.Item name="currency" label="币种"><Select options={CURRENCIES} /></Form.Item></Col>
          {slots.map((s) => (
            <Col key={s.value} xs={24} sm={12} lg={6}>
              <Form.Item name={`price_${s.value}`} label={`${s.label} · 每月`}
                getValueProps={(v) => ({ value: v === '' || v == null ? null : Number(v) })} normalize={(v) => (v == null ? '' : String(v))}>
                <InputNumber min={1} max={1000000} precision={0} style={{ width: '100%' }} placeholder="留空 = 价格面议" />
              </Form.Item>
            </Col>
          ))}
        </Row>
      </Form>
    </Card>
  );
}

export default function Ads() {
  const [ads, loading, reload] = useApi('/ads');
  const { slots } = useMeta();
  const [edit, setEdit] = useState(null);
  const act = useAction();
  const slotLabel = Object.fromEntries(slots.map((s) => [s.value, s.label]));
  const liveBySlot = (ads || []).reduce((m, a) => { if (a.status === 'live') m[a.slot] = (m[a.slot] || 0) + 1; return m; }, {});

  const open = (a) => setEdit(a ? { ...a, dates: [a.starts_on && dayjs(a.starts_on), a.ends_on && dayjs(a.ends_on)] } : { enabled: true, slot: slots[0]?.value, title: {}, body: {} });
  const submit = async ({ dates, ...v }) => {
    const body = { ad: { ...v, starts_on: dates?.[0]?.format('YYYY-MM-DD') || null, ends_on: dates?.[1]?.format('YYYY-MM-DD') || null } };
    const ok = await act(() => (edit.id ? api(`/ads/${edit.id}`, { method: 'PATCH', body }) : api('/ads', { method: 'POST', body })));
    if (ok) { setEdit(null); reload(); }
  };
  const remove = async (a) => { if (await act(() => api(`/ads/${a.id}`, { method: 'DELETE' }), '已删除')) reload(); };
  const toggle = async (a, enabled) => { if (await act(() => api(`/ads/${a.id}`, { method: 'PATCH', body: { ad: { enabled } } }), enabled ? '已启用' : '已停用')) reload(); };

  return (
    <Space direction="vertical" size={16} style={{ width: '100%' }}>
      {slots.length > 0 && <Prices slots={slots} />}
      <Card size="small" title="广告位置" extra={<Button icon={<EyeOutlined />} href="/advertise" target="_blank">查看投放说明页</Button>}>
        <Row gutter={[12, 12]}>
          {slots.map((s) => (
            <Col key={s.value} xs={24} sm={12} lg={6}>
              <div style={{ border: '1px solid var(--rs-line)', borderRadius: 8, padding: '10px 12px', height: '100%' }}>
                <Space style={{ justifyContent: 'space-between', width: '100%' }}>
                  <Typography.Text strong>{s.label}</Typography.Text>
                  {liveBySlot[s.value] ? <Tag color="green">{liveBySlot[s.value]} 个在投</Tag> : <Tag>空位</Tag>}
                </Space>
                <Typography.Paragraph type="secondary" style={{ fontSize: 12, margin: '4px 0 0' }}>{s.format === 'card' ? '卡片' : '横幅'} · {s.hint}</Typography.Paragraph>
              </div>
            </Col>
          ))}
        </Row>
        <Typography.Paragraph type="secondary" style={{ fontSize: 12, margin: '12px 0 0' }}>同一位置有多个在投广告时随机轮换；空位显示“这里可以投放广告”，链接到投放说明页。</Typography.Paragraph>
      </Card>
      <Card title="广告" extra={<Button type="primary" icon={<PlusOutlined />} onClick={() => open(null)}>新建广告</Button>}>
        <Table rowKey="id" loading={loading} dataSource={ads || []} pagination={false} scroll={{ x: 900 }} locale={{ emptyText: '还没有广告' }}
          columns={[
            { title: '位置', dataIndex: 'slot', width: 130, render: (s) => slotLabel[s] || s },
            { title: '广告', render: (_, a) => (
              <div>
                <Typography.Text strong>{a.title.zh || Object.values(a.title)[0]}</Typography.Text>
                <div><Typography.Text type="secondary" style={{ fontSize: 12 }}>{a.advertiser} · <a href={a.url} target="_blank" rel="noreferrer noopener">{a.url}</a></Typography.Text></div>
              </div>
            ) },
            { title: '档期', width: 200, render: (_, a) => `${fmtDay(a.starts_on)} – ${a.ends_on ? fmtDay(a.ends_on) : '不限'}` },
            { title: '状态', dataIndex: 'status', width: 90, render: (s) => STATUS[s] },
            { title: '启用', width: 70, render: (_, a) => <Switch size="small" checked={a.enabled} onChange={(v) => toggle(a, v)} /> },
            { title: '', width: 120, render: (_, a) => (
              <Space size={0}>
                <Button type="link" size="small" onClick={() => open(a)}>编辑</Button>
                <Popconfirm title="删除这条广告？" onConfirm={() => remove(a)}><Button type="link" size="small" danger>删除</Button></Popconfirm>
              </Space>
            ) },
          ]} />
      </Card>
      <FormDrawer title={edit?.id ? '编辑广告' : '新建广告'} open={!!edit} initial={edit} onClose={() => setEdit(null)} onSubmit={submit} width={600}>
        <Form.Item name="slot" label="位置" rules={[{ required: true }]}>
          <Select options={slots.map((s) => ({ value: s.value, label: `${s.label}（${s.format === 'card' ? '卡片' : '横幅'}）` }))} />
        </Form.Item>
        <Row gutter={16}>
          <Col span={10}><Form.Item name="advertiser" label="广告主" rules={[{ required: true, message: '请填写广告主' }]}><Input maxLength={60} placeholder="品牌名称" /></Form.Item></Col>
          <Col span={14}><Form.Item name="url" label="落地页" rules={[{ required: true, pattern: /^https:\/\/\S+$/, message: '必须是 https:// 开头的链接' }]}><Input placeholder="https://example.com/?ref=risingsites" /></Form.Item></Col>
        </Row>
        <LocaleFields name="title" label="标题" maxLength={40} extra="建议 20 个字以内。没有填的语言显示英文，再没有就显示中文。" />
        <LocaleFields name="body" label="一句话介绍" textarea maxLength={80} extra="建议 40 个字以内" />
        <Form.Item name="dates" label="档期" extra="不填开始日期表示立即开始，不填结束日期表示一直投放">
          <DatePicker.RangePicker allowEmpty={[true, true]} style={{ width: '100%' }} />
        </Form.Item>
        <Row gutter={16}>
          <Col span={6}><Form.Item name="enabled" label="启用" valuePropName="checked"><Switch /></Form.Item></Col>
          <Col span={18}><Form.Item name="note" label="备注（只在后台显示）"><Input placeholder="订单号、价格、联系人…" maxLength={200} /></Form.Item></Col>
        </Row>
      </FormDrawer>
    </Space>
  );
}
