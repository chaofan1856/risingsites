import React, { useEffect, useState } from 'react';
import { Alert, Button, Card, Col, Form, Input, InputNumber, Popconfirm, Row, Skeleton, Space, Statistic, Switch, Tag, Typography } from 'antd';
import { LinkOutlined } from '@ant-design/icons';
import { api } from '../api';
import { fmtNum, useAction, useApi } from '../shared';

// 会员收费: the switch, prices and the Stripe account. Paying happens on Stripe's own page.
export default function Billing() {
  const [data, loading, reload] = useApi('/billing');
  const [form] = Form.useForm();
  const [busy, setBusy] = useState(false);
  const act = useAction();
  const s = data?.settings;
  useEffect(() => { if (s) form.setFieldsValue({ price_month: Number(s['billing.price_month']), price_year: Number(s['billing.price_year']), stripe_secret_key: '' }); }, [data]);
  if (loading && !data) return <Skeleton active />;
  if (!data) return null;
  const key = s['billing.stripe_secret_key'];
  const patch = (settings, clear, done) => act(() => api('/settings/billing', { method: 'PATCH', body: { settings, clear } }), done);
  const save = async (v) => { if (await patch({ 'billing.price_month': String(v.price_month), 'billing.price_year': String(v.price_year), 'billing.stripe_secret_key': v.stripe_secret_key || '' })) reload(); };
  const toggle = async (on) => { if (await patch({ 'billing.on': on })) reload(); };
  const connect = async () => { setBusy(true); if (await act(() => api('/billing/connect', { method: 'POST' }), '已连接 Stripe')) reload(); setBusy(false); };
  const c = data.counts;
  const steps = [
    [key.set, '填写 Stripe 密钥'], [data.connected, '连接 Stripe'], [data.mail_ready, '设置发信服务（系统设置 → 邮件），提醒靠邮件发出'], [s['billing.on'], '打开收费开关'],
  ];

  return (
    <Space direction="vertical" size={16} style={{ width: '100%' }}>
      {data.ready
        ? <Alert type={data.test_mode ? 'warning' : 'success'} showIcon message={data.test_mode ? '正在用测试密钥：付款是假的，任何人用测试卡都能开通。正式收费前请换成 sk_live_ 开头的密钥。' : '会员正在销售'} />
        : <Alert type="info" showIcon message={data.shown ? '会员页已公开，按钮显示“即将开放”，还不能付款。完成下面几步就能开卖' : '还没有开始收费，访客看不到会员页面'} description={<ol style={{ margin: 0, paddingLeft: 18 }}>{steps.map(([ok, t]) => <li key={t}>{t} {ok ? <Tag color="green">完成</Tag> : <Tag>未完成</Tag>}</li>)}</ol>} />}
      <Card size="small">
        <Row gutter={[16, 16]}>
          {[['会员', c.members], ['其中年付', c.yearly], ['不再续费', c.cancelling], ['扣款失败', c.past_due], ['关注中的网站', c.watched], ['已扫描收费方式', c.radar], ['30 天内新收费', c.paid_starts]].map(([t, v]) => <Col xs={12} md={6} key={t}><Statistic title={t} value={v} formatter={fmtNum} /></Col>)}
        </Row>
      </Card>
      <Row gutter={16}>
        <Col xs={24} lg={14}>
          <Card title="收费设置" extra={<Space wrap>{!data.ready && <>开卖前展示<Switch checked={s['billing.show']} onChange={async (on) => { if (await patch({ 'billing.show': on })) reload(); }} /></>}对外收费<Switch checked={s['billing.on']} onChange={toggle} /></Space>}>
            <Form form={form} layout="vertical" onFinish={save}>
              <Space size={16} wrap>
                <Form.Item name="price_month" label="每月（美元）" rules={[{ required: true }]}><InputNumber min={1} max={9999} precision={0} prefix="$" style={{ width: 140 }} /></Form.Item>
                <Form.Item name="price_year" label="每年（美元）" rules={[{ required: true }]}><InputNumber min={1} max={9999} precision={0} prefix="$" style={{ width: 140 }} /></Form.Item>
              </Space>
              <Typography.Paragraph type="secondary">改价只影响新开通的会员，老会员继续按原价续费。</Typography.Paragraph>
              <Form.Item name="stripe_secret_key" label={<Space>Stripe 密钥 {key.set ? <Tag color="green">已设置</Tag> : <Tag>未设置</Tag>}</Space>} extra="加密保存，保存后不再显示；留空表示不修改。换密钥后要重新点“连接 Stripe”。"
                rules={[{ pattern: /^$|^(sk|rk)_(test|live)_\w+$/, message: '应以 sk_test_ 或 sk_live_ 开头' }]}>
                <Input.Password placeholder={key.set ? '已设置（留空保持不变）' : 'sk_test_…'} autoComplete="new-password" />
              </Form.Item>
              <Space wrap>
                <Button type="primary" htmlType="submit">保存</Button>
                <Button icon={<LinkOutlined />} loading={busy} disabled={!key.set} onClick={connect}>{data.connected ? '重新连接 Stripe' : '连接 Stripe'}</Button>
                {key.set && !key.from_env && <Popconfirm title="删除密钥？" description="会停止销售；已有订阅仍在 Stripe 里继续扣款。" onConfirm={async () => { if (await patch({}, ['billing.stripe_secret_key'])) reload(); }}><Button danger>删除密钥</Button></Popconfirm>}
              </Space>
            </Form>
          </Card>
        </Col>
        <Col xs={24} lg={10}>
          <Alert type="info" showIcon message="第一次设置" description={<ol style={{ margin: 0, paddingLeft: 18 }}>
            <li>在 stripe.com 注册，按要求填写公司和收款银行资料</li>
            <li>开发者 → API 密钥，先复制测试密钥（sk_test_ 开头）填到这里，保存</li>
            <li>点“连接 Stripe”：自动建好付款通知和“管理订阅”页面</li>
            <li>打开开关，用 Stripe 的测试卡走一遍开通和取消</li>
            <li>换成正式密钥（sk_live_ 开头），再点一次“连接 Stripe”</li>
          </ol>} />
          <Alert style={{ marginTop: 16 }} type="warning" showIcon message="会员卖的是什么" description="变动提醒、价格监控、网站体检和新收费网站名单，只用我们自己抓取的内容。现在的排名数据里有禁止商用的来源，不要把榜单放进会员。" />
        </Col>
      </Row>
    </Space>
  );
}
