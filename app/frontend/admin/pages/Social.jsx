import React, { useState } from 'react';
import { Alert, App as AntApp, Button, Card, Col, Form, Input, Popconfirm, Row, Select, Skeleton, Space, Table, Tag, Typography } from 'antd';
import { CheckCircleOutlined, SendOutlined } from '@ant-design/icons';
import { api } from '../api';
import { LOCALE_NAMES, LOCALES, SecretStatus, fmtDate, useAction, useApi } from '../shared';
import { useSettings } from './Settings';

const CHANNEL = { telegram: 'Telegram', x: 'X' };
const STATUS = { sent: <Tag color="green">已发布</Tag>, failed: <Tag color="red">失败</Tag>, sending: <Tag color="orange">发送中</Tag> };
const Steps = ({ items }) => <ol style={{ paddingLeft: 18, margin: 0 }}>{items.map((t, i) => <li key={i}>{t}</li>)}</ol>;

// Telegram HTML as plain text for the preview (links keep their text).
const plain = (html) => (html || '').replace(/<[^>]+>/g, '').replace(/&amp;/g, '&').replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&quot;/g, '"').replace(/&#39;/g, "'");

function Keys({ onSaved }) {
  const { form, data, loading, saving, save } = useSettings('social');
  if (loading && !data) return <Skeleton active />;
  const secret = (name, label, extra) => {
    const info = data?.[`social.${name}`];
    return (
      <Form.Item name={name} label={<Space>{label}<SecretStatus info={info} /></Space>} extra={extra}>
        <Input.Password placeholder={info?.set ? '已设置（留空保持不变）' : ''} autoComplete="off" />
      </Form.Item>
    );
  };
  const submit = async (clear) => { await save(clear); onSaved(); };
  const xKeys = ['social.x_api_key', 'social.x_api_secret', 'social.x_access_token', 'social.x_access_secret'];
  return (
    <Form form={form} layout="vertical">
      <Form.Item name="locale" label="发帖语言" extra="帖子里的文字和链接都用这个语言（链接打开对应语言的页面）">
        <Select style={{ maxWidth: 220 }} options={LOCALES.map((l) => ({ value: l, label: LOCALE_NAMES[l] }))} />
      </Form.Item>
      <Typography.Title level={5}>Telegram 频道</Typography.Title>
      {secret('telegram_bot_token', '机器人 Token', '找 @BotFather 发 /newbot 获得，形如 123456:ABC…。加密保存，保存后不再显示')}
      <Form.Item name="telegram_chat" label="发到哪个频道" extra="填 @频道名（公开频道）或 -100 开头的数字 ID。留空则用“系统设置 → 网站信息”里的 Telegram 账号"
        rules={[{ pattern: /^$|^@[A-Za-z0-9_]{4,32}$|^-?\d{5,20}$/, message: '填 @频道名 或数字 ID' }]}>
        <Input placeholder="@risingsites" style={{ maxWidth: 320 }} />
      </Form.Item>
      <Typography.Title level={5}>X（Twitter）账号</Typography.Title>
      <Row gutter={16}>
        <Col xs={24} md={12}>{secret('x_api_key', 'API Key')}</Col>
        <Col xs={24} md={12}>{secret('x_api_secret', 'API Key Secret')}</Col>
        <Col xs={24} md={12}>{secret('x_access_token', 'Access Token')}</Col>
        <Col xs={24} md={12}>{secret('x_access_secret', 'Access Token Secret')}</Col>
      </Row>
      <Space wrap>
        <Button type="primary" loading={saving} onClick={() => submit()}>保存</Button>
        <Popconfirm title="删除已保存的 Telegram Token？" onConfirm={() => submit(['social.telegram_bot_token'])}><Button danger>删除 Telegram Token</Button></Popconfirm>
        <Popconfirm title="删除已保存的 4 个 X 密钥？" onConfirm={() => submit(xKeys)}><Button danger>删除 X 密钥</Button></Popconfirm>
      </Space>
    </Form>
  );
}

export default function Social() {
  const [data, loading, reload] = useApi('/social');
  const [checked, setChecked] = useState({});
  const act = useAction();
  const { modal } = AntApp.useApp();

  const check = async (channel) => {
    const r = await act(() => api('/social/check', { method: 'POST', body: { channel } }), null);
    if (r) setChecked({ ...checked, [channel]: r });
  };
  const publish = async (channel, again = false) => {
    const r = await act(() => api('/social/post', { method: 'POST', body: { channel, again } }), `已发布到 ${CHANNEL[channel]}`);
    reload();
    if (r?.url) modal.success({ title: '已发布', content: <a href={r.url} target="_blank" rel="noreferrer">{r.url}</a> });
  };

  if (loading && !data) return <Skeleton active />;
  const ready = { telegram: data?.telegram?.ready, x: data?.x?.ready };

  const channelCard = (channel) => {
    const posted = data?.posted?.[channel];
    const ok = checked[channel];
    const preview = channel === 'x' ? data?.previews?.x : plain(data?.previews?.telegram);
    return (
      <Card key={channel} size="small" title={<Space>{CHANNEL[channel]}{ready[channel] ? <Tag color="green">已设置</Tag> : <Tag>未设置</Tag>}{posted && <Tag color="blue">本月已发布</Tag>}</Space>}
        extra={<Button size="small" onClick={() => check(channel)} disabled={!ready[channel]}>检查连接</Button>}>
        {ok && channel === 'telegram' && (
          <Alert style={{ marginBottom: 12 }} showIcon type={ok.can_post ? 'success' : 'warning'}
            message={ok.can_post ? `机器人 @${ok.bot} 可以在「${ok.chat}」发帖` : `机器人 @${ok.bot} 还不是「${ok.chat}」的管理员，或没有发帖权限：请在频道设置里把它加为管理员`} />
        )}
        {ok && channel === 'x' && <Alert style={{ marginBottom: 12 }} showIcon type="success" message={`密钥有效，将以 @${ok.username}（${ok.name}）发帖`} />}
        {channel === 'telegram' && data?.telegram?.chat && <Typography.Paragraph type="secondary" style={{ fontSize: 12 }}>发到：{data.telegram.chat}</Typography.Paragraph>}
        <Typography.Paragraph type="secondary" style={{ fontSize: 12, marginBottom: 4 }}>
          预览{channel === 'x' && data?.x_length != null && `（${data.x_length} / ${data.x_limit} 字符，按 X 的算法：链接算 23，中日韩文字算 2）`}
        </Typography.Paragraph>
        <pre style={{ whiteSpace: 'pre-wrap', fontFamily: 'inherit', fontSize: 13, background: 'var(--ant-color-fill-quaternary, #f5f5f5)', padding: 12, borderRadius: 8, margin: '0 0 12px' }}>{preview}</pre>
        {posted ? (
          <Popconfirm title={`${data.month} 已经发过了，确定再发一次？`} onConfirm={() => publish(channel, true)}>
            <Button icon={<SendOutlined />}>再发一次</Button>
          </Popconfirm>
        ) : (
          <Popconfirm title={`把 ${data?.month} 月报发到 ${CHANNEL[channel]}？`} description="发出后会公开显示。" onConfirm={() => publish(channel)} disabled={!ready[channel]}>
            <Button type="primary" icon={<SendOutlined />} disabled={!ready[channel]}>发布到 {CHANNEL[channel]}</Button>
          </Popconfirm>
        )}
      </Card>
    );
  };

  return (
    <Space direction="vertical" size={16} style={{ width: '100%' }}>
      {data?.error && <Alert type="warning" showIcon message={data.error} />}
      {data?.month && (
        <Card title={`${data.month} 月报帖子`} size="small" extra={<Button href={`/monthly/${data.month}`} target="_blank">查看月报页面</Button>}>
          <Row gutter={[16, 16]}>
            <Col xs={24} lg={12}>{channelCard('telegram')}</Col>
            <Col xs={24} lg={12}>{channelCard('x')}</Col>
          </Row>
          <Typography.Paragraph type="secondary" style={{ margin: '12px 0 0', fontSize: 12 }}>
            每月数据更新后在这里检查数据再点发布；想自动发布月报或周报，到“自动更新”里打开开关。同一期每个渠道只发一次。
          </Typography.Paragraph>
        </Card>
      )}
      <Row gutter={16}>
        <Col xs={24} lg={14}><Card title="账号设置" size="small"><Keys onSaved={reload} /></Card></Col>
        <Col xs={24} lg={10}>
          <Space direction="vertical" size={16} style={{ width: '100%' }}>
            <Alert type="info" showIcon message="接通 Telegram 频道" description={<Steps items={[
              '在 Telegram 里找 @BotFather，发 /newbot 创建机器人，复制它给的 Token',
              '打开你的频道 → 管理员 → 添加管理员，搜索机器人并允许“发布消息”',
              '把 Token 和 @频道名 填到左边保存，点“检查连接”确认',
            ]} />} />
            <Alert type="info" showIcon message="接通 X 账号" description={<Steps items={[
              '用网站的 X 账号登录 developer.x.com，创建一个 App（免费档每月可发 500 条）',
              'App 设置 → User authentication settings：权限选 Read and write',
              'Keys and tokens 页：复制 API Key 和 Secret；再生成 Access Token 和 Secret（改权限后要重新生成）',
              '把 4 个值填到左边保存，点“检查连接”确认',
            ]} />} />
          </Space>
        </Col>
      </Row>
      <Card title="发帖记录" size="small">
        <Table rowKey="id" size="small" dataSource={data?.posts || []} pagination={false} scroll={{ x: 720 }}
          expandable={{ expandedRowRender: (r) => <pre style={{ whiteSpace: 'pre-wrap', fontFamily: 'inherit', margin: 0 }}>{r.channel === 'x' ? r.body : plain(r.body)}</pre> }}
          locale={{ emptyText: '还没有发过帖子' }}
          columns={[
            { title: '时间', dataIndex: 'created_at', width: 170, render: fmtDate },
            { title: '渠道', dataIndex: 'channel', width: 90, render: (c) => CHANNEL[c] },
            { title: '期数', dataIndex: 'month', width: 130, render: (m, r) => (r.kind === 'weekly' ? `周报 ${m}` : `月报 ${m?.slice(0, 7)}`) },
            { title: '语言', dataIndex: 'locale', width: 90, render: (l) => LOCALE_NAMES[l] || l },
            { title: '状态', dataIndex: 'status', width: 80, render: (s) => STATUS[s] },
            { title: '结果', render: (_, r) => (r.url ? <a href={r.url} target="_blank" rel="noreferrer"><CheckCircleOutlined /> 查看帖子</a> : <Typography.Text type="danger">{r.error}</Typography.Text>) },
          ]} />
      </Card>
    </Space>
  );
}
