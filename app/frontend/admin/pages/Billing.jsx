import React, { useEffect, useState } from 'react';
import { Alert, Button, Card, Col, Form, Input, InputNumber, Popconfirm, Row, Skeleton, Space, Statistic, Switch, Table, Tag, Typography } from 'antd';
import { LinkOutlined } from '@ant-design/icons';
import { api } from '../api';
import { fmtNum, useAction, useApi } from '../shared';

const PAY_STATUS = { confirming: '区块链确认中', confirmed: '已确认，处理中', sending: '处理中', partially_paid: '付少了', finished: '已到账', failed: '失败', refunded: '已退款', expired: '已过期', waiting: '等待付款', new: '未付款' };

// 会员收费: the switch, prices, the Stripe account (cards) and NOWPayments (cryptocurrency). Paying happens on their own pages.
export default function Billing() {
  const [data, loading, reload] = useApi('/billing');
  const [form] = Form.useForm();
  const [busy, setBusy] = useState(false);
  const act = useAction();
  const [cryptoForm] = Form.useForm();
  const [check, setCheck] = useState(null);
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
  const api2 = s['billing.crypto_api_key'];
  const ipn = s['billing.crypto_ipn_secret'];
  const saveCrypto = async (v) => { if (await patch({ 'billing.crypto_api_key': v.crypto_api_key || '', 'billing.crypto_ipn_secret': v.crypto_ipn_secret || '' })) { cryptoForm.resetFields(); setCheck(null); reload(); } };
  const tryCrypto = async () => { setBusy(true); const r = await act(() => api('/billing/crypto-check', { method: 'POST' }), '密钥有效'); if (r) setCheck(r); setBusy(false); };
  const settle = async (o, open) => { if (await act(() => api(`/billing/crypto-orders/${o.id}/settle`, { method: 'POST', body: { open } }), open ? '已开通' : '已处理')) reload(); };
  const steps = [
    [data.connected || data.crypto_ready, '设置至少一种收款方式：Stripe（银行卡）或 NOWPayments（加密货币）'], [data.mail_ready, '设置发信服务（系统设置 → 邮件），提醒靠邮件发出'], [s['billing.on'], '打开收费开关'],
  ];

  return (
    <Space direction="vertical" size={16} style={{ width: '100%' }}>
      {data.ready
        ? <Alert type={data.test_mode ? 'warning' : 'success'} showIcon message={data.test_mode ? '正在用测试密钥：付款是假的，任何人用测试卡都能开通。正式收费前请换成 sk_live_ 开头的密钥。' : '会员正在销售'} />
        : <Alert type="info" showIcon message={data.shown ? '会员页已公开，按钮显示“即将开放”，还不能付款。完成下面几步就能开卖' : '还没有开始收费，访客看不到会员页面'} description={<ol style={{ margin: 0, paddingLeft: 18 }}>{steps.map(([ok, t]) => <li key={t}>{t} {ok ? <Tag color="green">完成</Tag> : <Tag>未完成</Tag>}</li>)}</ol>} />}
      <Card size="small">
        <Row gutter={[16, 16]}>
          {[['会员', c.members], ['银行卡年付', c.yearly], ['加密货币会员', c.crypto], ['不再续费', c.cancelling], ['扣款失败', c.past_due], ['关注中的网站', c.watched], ['已扫描收费方式', c.radar], ['30 天内新收费', c.paid_starts]].map(([t, v]) => <Col xs={12} md={6} key={t}><Statistic title={t} value={v} formatter={fmtNum} /></Col>)}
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
              <Form.Item name="stripe_secret_key" label={<Space>Stripe 密钥（银行卡） {key.set ? <Tag color="green">已设置</Tag> : <Tag>未设置</Tag>}</Space>} extra="加密保存，保存后不再显示；留空表示不修改。换密钥后要重新点“连接 Stripe”。"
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
          <Card title="加密货币（NOWPayments）" style={{ marginTop: 16 }} extra={<Space>{data.crypto_ready ? <Tag color="green">已设置</Tag> : <Tag>未设置</Tag>}测试环境<Switch checked={s['billing.crypto_sandbox']} onChange={async (on) => { if (await patch({ 'billing.crypto_sandbox': on })) { setCheck(null); reload(); } }} /></Space>}>
            {s['billing.crypto_sandbox'] && <Alert style={{ marginBottom: 16 }} type="warning" showIcon message="正在用测试环境：付款是假的，任何人都能开通。测试环境的账号和密钥跟正式的不同，正式收费前请关掉，并换成正式密钥。" />}
            <Form form={cryptoForm} layout="vertical" onFinish={saveCrypto}>
              <Form.Item name="crypto_api_key" label={<Space>API 密钥 {api2.set ? <Tag color="green">已设置</Tag> : <Tag>未设置</Tag>}</Space>}><Input.Password placeholder={api2.set ? '已设置（留空保持不变）' : 'API key'} autoComplete="new-password" /></Form.Item>
              <Form.Item name="crypto_ipn_secret" label={<Space>IPN 密钥 {ipn.set ? <Tag color="green">已设置</Tag> : <Tag>未设置</Tag>}</Space>} extra="用来确认到账通知真的来自 NOWPayments。两项都加密保存，保存后不再显示。"><Input.Password placeholder={ipn.set ? '已设置（留空保持不变）' : 'IPN secret'} autoComplete="new-password" /></Form.Item>
              <Space wrap>
                <Button type="primary" htmlType="submit">保存</Button>
                <Button loading={busy} disabled={!api2.set} onClick={tryCrypto}>检查密钥</Button>
                {(api2.set || ipn.set) && !api2.from_env && <Popconfirm title="停用加密货币付款？" description="会删除两个密钥。已开通的会员不受影响。" onConfirm={async () => { if (await patch({}, ['billing.crypto_api_key', 'billing.crypto_ipn_secret'])) { setCheck(null); reload(); } }}><Button danger>停用</Button></Popconfirm>}
              </Space>
              {check && <Alert style={{ marginTop: 16 }} type={check.too_low || !check.coins ? 'warning' : 'success'} showIcon message={!check.coins ? '密钥有效，但还没有选择收哪些币，请到 NOWPayments 后台勾选' : `可收 ${check.coins} 种币${check.minimum ? `，USDT（TRC20）最低付款约 $${check.minimum}` : ''}${check.too_low ? '，高于你的月费，按月付款会失败' : ''}`} />}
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
          <Alert style={{ marginTop: 16 }} type="info" showIcon message="第一次设置加密货币" description={<ol style={{ margin: 0, paddingLeft: 18 }}>
            <li>在 nowpayments.io 注册，填写你自己的收款钱包地址，勾选要收的币（建议先只收 USDT）</li>
            <li>在它的后台生成 API 密钥和 IPN 密钥，填到这里保存，点“检查密钥”</li>
            <li>到账通知地址会自动带上，不用填：<Typography.Text code copyable>{data.crypto_webhook}</Typography.Text></li>
            <li>想先试付：在 account-sandbox.nowpayments.io 另外注册测试账号，打开“测试环境”再填测试密钥</li>
            <li>加密货币不能自动续费：每次付 1 个月或 1 年，到期前 3 天自动发邮件提醒</li>
          </ol>} />
          <Alert style={{ marginTop: 16 }} type="warning" showIcon message="会员卖的是什么" description="变动提醒、价格监控、网站体检和新收费网站名单，只用我们自己抓取的内容。现在的排名数据里有禁止商用的来源，不要把榜单放进会员。" />
        </Col>
      </Row>
      {data.orders.length > 0 && (
        <Card size="small" title="加密货币订单（最近 50 笔）">
          <Table rowKey="id" size="small" scroll={{ x: 900 }} pagination={false} dataSource={data.orders} columns={[
            { title: '时间', dataIndex: 'created_at', render: (t) => new Date(t).toLocaleString('zh-CN') },
            { title: '用户', dataIndex: 'email', render: (e) => e || '账号已删除' },
            { title: '买了', render: (_, o) => `${o.interval === 'year' ? '1 年' : '1 个月'} $${o.price}` },
            { title: '付了', render: (_, o) => (o.paid ? `${o.paid} ${(o.coin || '').toUpperCase()}` : '—') },
            { title: '状态', render: (_, o) => <Space size={4} wrap><Tag color={o.credited_at ? 'green' : o.short || o.review ? 'orange' : undefined}>{o.credited_at ? '已开通' : PAY_STATUS[o.status] || o.status}</Tag>{o.review && <Tag color="red">需要处理</Tag>}{o.sandbox && <Tag>测试</Tag>}</Space> },
            { title: '订单号', dataIndex: 'token', render: (t) => <Typography.Text copyable>{t}</Typography.Text> },
            { title: '', render: (_, o) => <Space>
              {!o.credited_at && o.email && <Popconfirm title="手动开通？" description="请先在 NOWPayments 后台确认钱已收到。" onConfirm={() => settle(o, true)}><Button size="small">手动开通</Button></Popconfirm>}
              {o.review && <Button size="small" onClick={() => settle(o, false)}>标为已处理</Button>}
            </Space> },
          ]} />
          <Typography.Paragraph type="secondary" style={{ margin: '12px 0 0' }}>“需要处理”：用户重复付款、补付或金额对不上。先到 NOWPayments 后台核对，再决定开通还是退款。</Typography.Paragraph>
        </Card>
      )}
    </Space>
  );
}
