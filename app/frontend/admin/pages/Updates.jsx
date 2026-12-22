import React, { useEffect } from 'react';
import { Alert, Button, Card, Col, Form, Popconfirm, Row, Select, Skeleton, Space, Switch, Table, Tag, Typography } from 'antd';
import { EyeOutlined, SyncOutlined } from '@ant-design/icons';
import { api } from '../api';
import { fmtDate, useAction, useApi } from '../shared';
import { useSettings } from './Settings';

const KIND = { monthly: '月报', weekly: '周报', lists: '免费榜单' };
const STATUS = { requested: <Tag color="orange">排队中</Tag>, running: <Tag color="blue">运行中</Tag>, done: <Tag color="green">完成</Tag>, failed: <Tag color="red">失败</Tag> };
const WEEKDAYS = ['一', '二', '三', '四', '五', '六', '日'].map((d, i) => ({ value: String(i + 1), label: `每周${d}` }));
const DAYS = Array.from({ length: 28 }, (_, i) => ({ value: String(i + 1), label: `每月 ${i + 1} 号` }));
const issue = (kind, period) => (kind === 'monthly' ? period?.slice(0, 7) : period);

const Toggle = ({ name, label, extra }) => <Form.Item name={name} label={label} valuePropName="checked" extra={extra}><Switch /></Form.Item>;

export default function Updates() {
  const { form, data: settings, loading, saving, save } = useSettings('updates');
  const [data, , reload] = useApi('/updates');
  const act = useAction();
  const busy = data?.monthly?.open || data?.weekly?.open || data?.lists?.open;

  useEffect(() => {
    if (!busy) return undefined;
    const timer = setInterval(reload, 15000);
    return () => clearInterval(timer);
  }, [busy, reload]);

  if ((loading && !settings) || !data) return <Skeleton active />;

  const submit = async () => { await save(); reload(); };
  const setLists = async (on) => { if (await act(() => api('/settings/updates', { method: 'PATCH', body: { settings: { 'updates.lists_on': on } } }))) reload(); };
  const run = async (kind) => { if (await act(() => api('/updates/run', { method: 'POST', body: { kind } }), '已提交，马上开始')) reload(); };
  const noSocial = data.social_ready.length === 0 && ' 目前两个渠道都还没设置，请先到“社交推送”里填写。';
  const noMail = !data.mail_ready && ' 目前还没设置发信服务，请先到“系统设置 → 邮件”里填写。';

  const card = (kind, page, note, children) => {
    const s = data[kind];
    return (
      <Card size="small" title={<Space>{KIND[kind]}{s.open ? STATUS[s.open] : s.on ? <Tag color="green">自动</Tag> : <Tag>已关闭</Tag>}</Space>}
        extra={<Button size="small" icon={<EyeOutlined />} href={page} target="_blank">查看页面</Button>}>
        <Typography.Paragraph type="secondary">
          最新一期：{s.latest || '还没有'}　下次更新：{s.open ? '正在进行' : s.next_on || '不会自动更新'}
        </Typography.Paragraph>
        {children}
        <Popconfirm title={`现在更新${KIND[kind]}（${issue(kind, s.period)}）？`} description={<div style={{ maxWidth: 300 }}>{note}</div>} onConfirm={() => run(kind)} disabled={!!s.open}>
          <Button icon={<SyncOutlined />} disabled={!!s.open}>立即更新一次</Button>
        </Popconfirm>
      </Card>
    );
  };

  return (
    <Space direction="vertical" size={16} style={{ width: '100%' }}>
      <Form form={form} layout="vertical">
        <Row gutter={[16, 16]}>
          <Col xs={24} lg={12}>
            {card('monthly', '/monthly', '会重新导入数据并扫描网站首页，可能要几个小时，网站照常访问。下面打开的发邮件、发帖也会执行；已经发过的不会重复发。', <>
              <Toggle name="monthly_on" label="每月自动更新" extra="更新全站排名、榜单和上个月的月报" />
              <Form.Item name="monthly_day" label="更新日期" extra="从这一天北京时间早上 8 点起开始"><Select options={DAYS} style={{ maxWidth: 200 }} /></Form.Item>
              <Toggle name="monthly_publish" label="自动发布月报文章" extra="关闭时只写好 6 种语言的草稿，由你在“文章”里检查后发布" />
              <Toggle name="monthly_email" label="自动给订阅用户发月报邮件" extra={<>现有 {data.subscribers} 位订阅用户。关闭时在“月报订阅”里手动发送。{noMail}</>} />
              <Toggle name="monthly_social" label="自动发到 Telegram 和 X" extra={<>发出后公开可见。{noSocial}</>} />
            </>)}
          </Col>
          <Col xs={24} lg={12}>
            {card('weekly', '/weekly', '重新下载两份榜单并生成这一期，一般几分钟。同一期会覆盖旧内容，不会多出一期。', <>
              <Toggle name="weekly_on" label="每周自动更新" extra="对比前一天和 7 天前的榜单，自动生成并公开一期周报，不影响月度榜单" />
              <Form.Item name="weekly_day" label="更新日期" extra="从这一天北京时间早上 8 点起开始"><Select options={WEEKDAYS} style={{ maxWidth: 200 }} /></Form.Item>
              <Toggle name="weekly_social" label="自动发到 Telegram 和 X" extra={<>发出后公开可见。{noSocial}</>} />
              <Alert type="info" style={{ marginBottom: 24 }} message="周报不发邮件：现在的订阅用户同意接收的是月报。" />
            </>)}
          </Col>
        </Row>
        <Button type="primary" loading={saving} onClick={submit} style={{ marginTop: 16 }}>保存设置</Button>
      </Form>
      <Card size="small" title={<Space>保存免费榜单{data.lists.open ? STATUS[data.lists.open] : data.lists.on ? <Tag color="green">自动</Tag> : <Tag>已关闭</Tag>}</Space>}>
        <Typography.Paragraph type="secondary">
          每周一起保存 Chrome、Majestic 和 Umbrella 的公开排名，为以后换成自己的排名积累历史。现在网站还没有用到这些数据。
          已保存 {data.lists.files} 个文件，共 {(data.lists.bytes / 1024 / 1024).toFixed(0)} MB。下次保存：{data.lists.open ? '正在进行' : data.lists.next_on || '不会自动保存'}
        </Typography.Paragraph>
        <Space>
          <Switch checked={data.lists.on} onChange={setLists} />
          <Button icon={<SyncOutlined />} disabled={!!data.lists.open} onClick={() => run('lists')}>立即保存</Button>
        </Space>
      </Card>
      <Card title="运行记录" size="small" extra={<Button size="small" onClick={reload}>刷新</Button>}>
        <Table rowKey="id" size="small" dataSource={data.runs} pagination={false} scroll={{ x: 760 }} locale={{ emptyText: '还没有运行过' }}
          columns={[
            { title: '类型', dataIndex: 'kind', width: 70, render: (k) => KIND[k] },
            { title: '期数', dataIndex: 'period', width: 110, render: (p, r) => issue(r.kind, p) },
            { title: '方式', dataIndex: 'manual', width: 70, render: (m) => (m ? '手动' : '自动') },
            { title: '状态', dataIndex: 'status', width: 90, render: (s) => STATUS[s] },
            { title: '开始', dataIndex: 'started_at', width: 170, render: fmtDate },
            { title: '结束', dataIndex: 'finished_at', width: 170, render: fmtDate },
            { title: '说明', dataIndex: 'message', render: (m) => m || '—' },
          ]} />
        <Typography.Paragraph type="secondary" style={{ margin: '12px 0 0', fontSize: 12 }}>失败后 6 小时自动重试，并给通知邮箱发提醒。</Typography.Paragraph>
      </Card>
    </Space>
  );
}
