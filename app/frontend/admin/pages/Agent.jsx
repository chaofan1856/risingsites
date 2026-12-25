import React, { useState } from 'react';
import { Alert, App as AntApp, Button, Card, Col, Empty, Form, Input, Modal, Popconfirm, Row, Skeleton, Space, Switch, Table, Tag, Typography } from 'antd';
import { api } from '../api';
import { LOCALE_NAMES, fmtDate, siteUrl, useAction, useApi, useMeta, useRouter } from '../shared';

const KIND = { article: '文章', site: '网站资料', seo_page: '页面 SEO', settings: '系统设置', update: '更新数据' };
const FIELD = { locale: '语言', slug: '网址名', title: '标题', summary: '摘要', body: '正文', publish: '发布', name: '名称', description: '介绍', category: '分类', country: '国家', hidden: '隐藏网站', noindex: '不让搜索引擎收录', run: '更新数据' };
const STATUS = { applied: <Tag color="green">已上线</Tag>, rejected: <Tag>没采用</Tag>, withdrawn: <Tag>Grok 已撤回</Tag>, undone: <Tag color="orange">已改回</Tag> };
const STATE = { on: <Tag color="green">可用</Tag>, expired: <Tag color="orange">已过期</Tag>, revoked: <Tag>已断开</Tag> };
const OUTWARD = ['updates.monthly_email', 'updates.monthly_social', 'updates.weekly_social', 'updates.monthly_publish'];

const box = { whiteSpace: 'pre-wrap', overflowWrap: 'anywhere', maxHeight: 260, overflow: 'auto', padding: '8px 12px', borderRadius: 6, border: '1px solid var(--rs-line)' };

function Value({ field, value }) {
  const { categories } = useMeta();
  if (value === null || value === undefined || value === '') return <Typography.Text type="secondary">（空）</Typography.Text>;
  if (typeof value === 'boolean') return field.key === 'publish' ? (value ? '公开' : '草稿') : (value ? '是' : '否');
  if (typeof value === 'object') return Object.entries(value).filter(([, v]) => v).map(([l, v]) => <div key={l}><Tag>{LOCALE_NAMES[l] || l}</Tag>{v}</div>);
  if (field.key === 'locale') return LOCALE_NAMES[value] || value;
  if (field.key === 'category') return categories.find((c) => c.value === value)?.label || value;
  return String(value);
}

function Change({ c, onDone }) {
  const act = useAction();
  const { modal, message } = AntApp.useApp();
  const [busy, setBusy] = useState(false);
  const [html, setHtml] = useState(null);
  const body = c.fields.find((f) => f.key === 'body')?.after;
  const publishes = c.fields.some((f) => f.key === 'publish' && f.after);
  const update = c.kind === 'update';
  const sends = [...c.fields.filter((f) => OUTWARD.includes(f.key) && f.after).map((f) => f.label), ...(c.sends || [])];

  const approve = async (force) => {
    setBusy(true);
    try {
      await api(`/agent/changes/${c.id}/approve`, { method: 'POST', body: { force } });
      message.success(update ? '已提交，马上开始' : c.new_article && !publishes ? '已存成草稿' : '已生效');
      onDone();
    } catch (e) {
      if (e.data?.outdated) modal.confirm({ title: update ? '提交之后，已经更新过或到了新的一期' : '提交之后，这里又改过', content: update ? '继续会按现在这一期再更新一次。' : '继续会用 Grok 的内容盖掉后来的修改。', okText: update ? '仍然更新' : '仍然使用', cancelText: '先不用', onOk: () => approve(true) });
      else message.error(e.message);
    } finally { setBusy(false); }
  };
  const reject = async () => { if (await act(() => api(`/agent/changes/${c.id}/reject`, { method: 'POST' }), '没有采用')) onDone(); };
  const preview = async () => { const r = await act(() => api('/articles/preview', { method: 'POST', body: { body } }), null); if (r) setHtml(r); };

  return (
    <Card size="small" title={<Space wrap><Tag color="blue">{c.new_article ? '新文章' : KIND[c.kind]}</Tag>{c.kind === 'site' ? <a href={siteUrl(c.target)} target="_blank" rel="noreferrer">{c.target}</a> : c.title}</Space>}
      extra={<Typography.Text type="secondary" style={{ fontSize: 12 }}>{c.by} · {fmtDate(c.created_at)}</Typography.Text>}>
      <Space direction="vertical" size={12} style={{ width: '100%' }}>
        {c.reason && <Typography.Text>说明：{c.reason}</Typography.Text>}
        {c.gone && <Alert type="warning" showIcon message="要修改的内容已经找不到了，可能已被删除" />}
        {c.outdated && <Alert type="warning" showIcon message={update ? '提交之后，已经更新过或到了新的一期，可能不用再更新。' : '提交之后，这里又改过。确认会盖掉后来的修改。'} />}
        {sends.length > 0 && <Alert type="warning" showIcon message={`${update ? '更新完' : '打开后'}会自动对外发送或公开：${sends.join('、')}`} />}
        {update && <Typography.Text type="secondary">{c.target === 'monthly' ? '会重新导入排名、扫描网站首页并生成月报，可能要几个小时，网站照常访问。' : '会重新下载榜单并生成这一期周报，一般几分钟。'}进度在“自动更新”里看。</Typography.Text>}
        {!update && c.fields.map((f) => (
          <div key={f.key}>
            <Typography.Text strong>{f.label || FIELD[f.key] || f.key}</Typography.Text>
            <Row gutter={[12, 8]} style={{ marginTop: 4 }}>
              {!c.new_article && <Col xs={24} md={12}><Typography.Text type="secondary" style={{ fontSize: 12 }}>原来</Typography.Text><div style={{ ...box, opacity: 0.75 }}><Value field={f} value={f.before} /></div></Col>}
              <Col xs={24} md={c.new_article ? 24 : 12}>{!c.new_article && <Typography.Text type="secondary" style={{ fontSize: 12 }}>改成</Typography.Text>}<div style={{ ...box, borderColor: '#91caff' }}><Value field={f} value={f.after} /></div></Col>
            </Row>
          </div>
        ))}
        <Space wrap>
          <Button type="primary" loading={busy} disabled={c.gone} onClick={() => approve(false)}>{update ? '开始更新' : c.new_article && !publishes ? '存成草稿' : '确认上线'}</Button>
          <Button onClick={reject}>不采用</Button>
          {body && <Button type="link" onClick={preview}>看文章效果</Button>}
        </Space>
      </Space>
      <Modal open={!!html} onCancel={() => setHtml(null)} footer={null} width={760} title={c.title}>
        {html?.missing_sites?.length > 0 && <Alert type="warning" showIcon style={{ marginBottom: 12 }} message={`这些网站没有收录，卡片不会显示数据：${html.missing_sites.join('、')}`} />}
        <div style={{ lineHeight: 1.8, overflowWrap: 'anywhere' }} dangerouslySetInnerHTML={{ __html: html?.html || '' }} />
      </Modal>
    </Card>
  );
}

export default function Agent() {
  const [data, loading, reload] = useApi('/agent');
  const { reloadBadges } = useRouter();
  const [made, setMade] = useState(null);
  const [form] = Form.useForm();
  const act = useAction();
  const { modal, message } = AntApp.useApp();
  if (loading && !data) return <Skeleton active />;
  if (!data) return null;
  const done = () => { reload(); reloadBadges?.(); };
  const make = async ({ name }) => { const r = await act(() => api('/agent/keys', { method: 'POST', body: { name } }), null); if (r) { setMade(r); form.resetFields(); reload(); } };
  const setDirect = async (on) => { if (await act(() => api('/settings/agent', { method: 'PATCH', body: { settings: { 'agent.direct': on } } }), on ? 'Grok 的修改会直接生效' : 'Grok 的修改要等你确认')) reload(); };
  const undo = async (c, force = false) => {
    try {
      await api(`/agent/changes/${c.id}/undo`, { method: 'POST', body: { force } });
      message.success(c.new_article ? '文章已下线，改回草稿' : '已改回');
      reload();
    } catch (e) {
      if (e.data?.outdated) modal.confirm({ title: '生效之后，这里又改过', content: '继续会连后来的修改一起盖掉，恢复成 Grok 修改之前的样子。', okText: '仍然改回', cancelText: '先不用', onOk: () => undo(c, true) });
      else message.error(e.message);
    }
  };
  const revoke = async (k) => { if (await act(() => api(`/agent/keys/${k.id}`, { method: 'DELETE' }), '已断开')) reload(); };

  return (
    <Space direction="vertical" size={16} style={{ width: '100%' }}>
      <Card size="small">
        <Space align="start"><Switch checked={data.direct} onChange={setDirect} aria-label="直接生效" />
          <div><Typography.Text strong>Grok 的修改直接生效</Typography.Text>
            <div><Typography.Text type="secondary">{data.direct ? '不用你确认，马上在网站上生效，可以在下面的记录里改回。只有隐藏网站、打开自动发邮件或发帖、改搜索引擎收录这几项仍会先问你。' : '现在每条修改都要你确认才生效。'}</Typography.Text></div></div>
        </Space>
      </Card>
      {(data.waiting.length > 0 || !data.direct) && <Card title={`等你确认（${data.waiting.length}）`}>
        {data.waiting.length === 0 ? <Empty image={Empty.PRESENTED_IMAGE_SIMPLE} description="Grok 提交的修改会出现在这里，你确认后才上线" />
          : <Space direction="vertical" size={12} style={{ width: '100%' }}>{data.waiting.map((c) => <Change key={c.id} c={c} onDone={done} />)}</Space>}
      </Card>}
      <Row gutter={[16, 16]}>
        <Col xs={24} lg={14}>
          <Card title="已连接" size="small">
            <Table rowKey="id" size="small" pagination={false} scroll={{ x: 560 }} dataSource={data.keys} locale={{ emptyText: '还没有连接' }} columns={[
              { title: '名称', render: (_, k) => <div>{k.name}<div><Typography.Text type="secondary" style={{ fontSize: 12 }}>{k.kind === 'key' ? '钥匙' : k.host}</Typography.Text></div></div> },
              { title: '最近使用', render: (_, k) => fmtDate(k.last_used_at) },
              { title: '状态', render: (_, k) => STATE[k.state] },
              { title: '', render: (_, k) => k.state === 'on' && <Popconfirm title="断开这个连接？" description="它马上不能再查看或修改。已经改过的内容不变。" onConfirm={() => revoke(k)}><Button size="small" danger>断开</Button></Popconfirm> },
            ]} />
            <Form form={form} layout="inline" onFinish={make} style={{ marginTop: 16, rowGap: 8 }}>
              <Form.Item name="name" rules={[{ required: true, message: '请填写名称' }]}><Input placeholder="钥匙名称，例如 Grok Bot" maxLength={60} /></Form.Item>
              <Button htmlType="submit">生成钥匙</Button>
            </Form>
            <Typography.Paragraph type="secondary" style={{ margin: '8px 0 0', fontSize: 12 }}>grok.com 网页版不用钥匙。只有要求填 Authorization 的工具才需要，一年后过期。</Typography.Paragraph>
          </Card>
        </Col>
        <Col xs={24} lg={10}>
          <Alert type="info" showIcon message="在 Grok 里连接" description={<ol style={{ margin: 0, paddingLeft: 18 }}>
            <li>打开 grok.com/connectors，点 New Connector，再选 Custom</li>
            <li>粘贴这个地址：<Typography.Text code copyable>{data.url}</Typography.Text></li>
            <li>浏览器会跳到这里，登录后台后点“允许”</li>
            <li>回到 Grok 直接说，例如“把英文首页标题改成……”</li>
            <li>新文章的封面图不用管：打开后台时会自动画好</li>
          </ol>} />
          <Alert style={{ marginTop: 16 }} type="warning" showIcon message="Grok 碰不到的内容" description="密钥、会员收费和订单、用户、邮件、登录设置和统计代码，它看不到也改不了。" />
        </Col>
      </Row>
      {data.done.length > 0 && (
        <Card size="small" title="修改记录（最近 50 条）">
          <Table rowKey="id" size="small" scroll={{ x: 700 }} pagination={{ pageSize: 10, hideOnSinglePage: true }} dataSource={data.done}
            expandable={{ rowExpandable: (c) => c.kind !== 'update', expandedRowRender: (c) => c.fields.map((f) => <div key={f.key} style={{ marginBottom: 8 }}><Typography.Text strong>{f.label || FIELD[f.key] || f.key}</Typography.Text>{!c.new_article && <div style={{ ...box, opacity: 0.75, margin: '4px 0' }}><Value field={f} value={f.before} /></div>}<div style={{ ...box, borderColor: '#91caff' }}><Value field={f} value={f.after} /></div></div>) }}
            columns={[
              { title: '内容', render: (_, c) => <Space><Tag>{c.new_article ? '新文章' : KIND[c.kind]}</Tag>{c.title}</Space> },
              { title: '改了', render: (_, c) => c.fields.map((f) => f.label || FIELD[f.key] || f.key).join('、') },
              { title: '来自', dataIndex: 'by' },
              { title: '结果', render: (_, c) => (c.kind === 'update' && c.status === 'applied' ? <Tag color="green">已开始</Tag> : STATUS[c.status]) },
              { title: '时间', render: (_, c) => fmtDate(c.decided_at) },
              { title: '', render: (_, c) => c.undoable && <Popconfirm title={c.new_article ? '把这篇文章改回草稿？' : '改回原来的内容？'} onConfirm={() => undo(c)}><Button size="small">改回</Button></Popconfirm> },
            ]} />
        </Card>
      )}
      <Modal open={!!made} onCancel={() => setMade(null)} onOk={() => setMade(null)} okText="我已保存" cancelButtonProps={{ style: { display: 'none' } }} title="钥匙只显示这一次">
        <Typography.Paragraph>地址：<Typography.Text code copyable>{data.url}</Typography.Text></Typography.Paragraph>
        <Typography.Paragraph>Authorization：<Typography.Text code copyable>{made ? `Bearer ${made.token}` : ''}</Typography.Text></Typography.Paragraph>
        <Alert type="warning" showIcon message="不要贴到聊天内容里。弄丢或泄露了，就断开它再生成一把。" />
      </Modal>
    </Space>
  );
}
