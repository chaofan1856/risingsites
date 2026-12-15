import React, { useState } from 'react';
import { Alert, App as AntApp, Button, Card, Col, DatePicker, Drawer, Form, Input, Popconfirm, Row, Segmented, Select, Space, Table, Tabs, Tag, Tooltip, Typography } from 'antd';
import { EyeOutlined, PictureOutlined, PlusOutlined, TranslationOutlined } from '@ant-design/icons';
import dayjs from 'dayjs';
import { api } from '../api';
import { drawCover } from '../cover';
import { LOCALE_NAMES, LOCALES, fmtDate, useAction, useApi } from '../shared';

const STATUS = { published: <Tag color="green">已发布</Tag>, scheduled: <Tag color="blue">定时发布</Tag>, draft: <Tag>草稿</Tag> };
const publicPath = (a) => `${a.locale === 'zh' ? '' : `/${a.locale}`}/articles/${a.slug}`;

const HELP = [
  ['## 小标题', '分段的标题；有 3 个以上时文章顶部自动出现目录'],
  ['**加粗**　*斜体*　`代码`', '行内样式'],
  ['[文字](https://…)', '链接；站内页面可以写 /sites/github.com'],
  ['- 列表项　1. 编号项　> 引用', '每行一项'],
  ['![图片说明](https://…/图.png)', '单独一行，插入图片'],
  ['{{site github.com}}', '单独一行，插入该网站的实时数据卡片（访问量、增长、走势），每月自动更新'],
];

// Turns "My Title 2026" into "my-title-2026"; Chinese titles need a slug typed by hand.
const slugify = (s) => (s || '').toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '').slice(0, 80);

function Editor({ open, initial, onClose, onSaved }) {
  const [form] = Form.useForm();
  const [saving, setSaving] = useState(false);
  const [tab, setTab] = useState('write');
  const [preview, setPreview] = useState(null);
  const act = useAction();

  React.useEffect(() => {
    if (!open) return;
    form.resetFields();
    form.setFieldsValue({ ...initial, published_at: initial?.published_at ? dayjs(initial.published_at) : null });
    setTab('write');
    setPreview(null);
  }, [open, initial]);

  const showPreview = async () => {
    setTab('preview');
    const r = await act(() => api('/articles/preview', { method: 'POST', body: { body: form.getFieldValue('body') || '' } }), null);
    if (r) setPreview(r);
  };

  const save = async (publishNow) => {
    const v = await form.validateFields();
    let published_at = v.published_at ? v.published_at.toISOString() : null;
    if (publishNow === true && !published_at) published_at = new Date().toISOString();
    if (publishNow === false) published_at = null;
    const body = { article: { ...v, published_at } };
    setSaving(true);
    const ok = await act(() => (initial?.id ? api(`/articles/${initial.id}`, { method: 'PATCH', body }) : api('/articles', { method: 'POST', body })));
    setSaving(false);
    if (ok) onSaved();
  };

  const published = initial?.status === 'published';
  return (
    <Drawer title={initial?.id ? '编辑文章' : '写文章'} width={860} open={open} onClose={onClose} destroyOnHidden
      extra={(
        <Space>
          <Button onClick={onClose}>取消</Button>
          {published ? <Button onClick={() => save(false)} loading={saving}>撤回为草稿</Button> : <Button onClick={() => save()} loading={saving}>存为草稿</Button>}
          <Button type="primary" onClick={() => save(true)} loading={saving}>{published ? '保存' : '发布'}</Button>
        </Space>
      )}>
      <Form form={form} layout="vertical" requiredMark="optional">
        <Row gutter={16}>
          <Col xs={24} md={8}>
            <Form.Item name="locale" label="语言" rules={[{ required: true, message: '请选择语言' }]}>
              <Select options={LOCALES.map((l) => ({ value: l, label: LOCALE_NAMES[l] }))} />
            </Form.Item>
          </Col>
          <Col xs={24} md={16}>
            <Form.Item name="slug" label="网址名" extra="出现在网址里：/articles/网址名。同一篇文章的各语言版本用同一个网址名，语言切换才能对上"
              rules={[{ required: true, message: '请填写网址名' }, { pattern: /^[a-z0-9]+(-[a-z0-9]+)*$/, message: '只用小写字母、数字和连字符' }]}>
              <Input placeholder="fastest-growing-ai-tools-2026" maxLength={80} />
            </Form.Item>
          </Col>
        </Row>
        <Form.Item name="title" label="标题" rules={[{ required: true, message: '请填写标题' }]}>
          <Input maxLength={120} showCount onBlur={(e) => { if (!form.getFieldValue('slug')) form.setFieldValue('slug', slugify(e.target.value)); }} />
        </Form.Item>
        <Form.Item name="summary" label="摘要" extra="显示在文章列表和搜索结果里；留空则取正文开头">
          <Input.TextArea autoSize={{ minRows: 2, maxRows: 4 }} maxLength={300} showCount />
        </Form.Item>
        <Row gutter={16}>
          <Col xs={24} md={14}>
            <Form.Item name="cover_url" label="封面图" extra="https:// 开头的图片网址，建议 1200×630；也用作分享图。留空用网站默认分享图"
              rules={[{ pattern: /^$|^https:\/\/\S+$|^\/\S*$/, message: '需要是 https:// 开头的完整网址' }]}>
              <Input placeholder="https://…" />
            </Form.Item>
          </Col>
          <Col xs={24} md={10}>
            <Form.Item name="published_at" label="发布时间" extra="选将来的时间就是定时发布；点“发布”且留空则立即发布">
              <DatePicker showTime style={{ width: '100%' }} />
            </Form.Item>
          </Col>
        </Row>
        <Tabs activeKey={tab} onChange={(k) => (k === 'preview' ? showPreview() : setTab(k))} items={[
          { key: 'write', label: '正文', forceRender: true, children: (
            <>
              <Form.Item name="body" rules={[{ required: true, message: '请填写正文' }]} style={{ marginBottom: 12 }}>
                <Input.TextArea autoSize={{ minRows: 16, maxRows: 40 }} style={{ fontFamily: 'ui-monospace, SFMono-Regular, Menlo, monospace', fontSize: 13 }} />
              </Form.Item>
              <Card size="small" title="写法" styles={{ body: { padding: 0 } }}>
                <Table size="small" pagination={false} showHeader={false} rowKey={(r) => r[0]} dataSource={HELP}
                  columns={[{ render: (_, r) => <Typography.Text code>{r[0]}</Typography.Text>, width: 280 }, { render: (_, r) => r[1] }]} />
              </Card>
            </>
          ) },
          { key: 'preview', label: <span><EyeOutlined /> 预览</span>, children: (
            <>
              {preview?.missing_sites?.length > 0 && <Alert type="warning" showIcon style={{ marginBottom: 12 }} message={`这些网站不在榜单里，卡片会显示为普通链接：${preview.missing_sites.join('、')}`} />}
              <Typography.Paragraph type="secondary" style={{ fontSize: 12 }}>网站卡片在这里显示为链接，发布后在网站上显示实时数据。</Typography.Paragraph>
              {/* The server escapes everything before adding its own tags, so this HTML is safe to show. */}
              <div className="article-preview" style={{ lineHeight: 1.8 }} dangerouslySetInnerHTML={{ __html: preview?.html || '' }} />
            </>
          ) },
        ]} />
      </Form>
    </Drawer>
  );
}

export default function Articles() {
  const [locale, setLocale] = useState('');
  const [rows, loading, reload] = useApi('/articles', locale ? { locale } : {});
  const [edit, setEdit] = useState(null);
  const act = useAction();

  const open = async (row) => {
    if (!row) return setEdit({ locale: 'zh' });
    const full = await act(() => api(`/articles/${row.id}`), null);
    if (full) setEdit(full);
  };
  // A new article in another language, starting from this one's text.
  const translate = async (row) => {
    const full = await act(() => api(`/articles/${row.id}`), null);
    if (!full) return;
    const next = LOCALES.find((l) => l !== full.locale && !row.translations.includes(l));
    setEdit({ locale: next, slug: full.slug, title: full.title, summary: full.summary, body: full.body, cover_url: full.cover_url });
  };
  const remove = async (row) => { if (await act(() => api(`/articles/${row.id}`, { method: 'DELETE' }), '已删除')) reload(); };
  const [drafting, setDrafting] = useState(false);
  const [covering, setCovering] = useState(null);
  // Draw the cover here and upload it.
  const makeCover = async (id) => {
    const data = await api(`/articles/${id}/cover`);
    await document.fonts?.ready;
    return api(`/articles/${id}/cover`, { method: 'POST', body: { image: drawCover(data) } });
  };
  // Share pictures of a monthly report page, one per language.
  const reportCovers = async (month = 'latest') => {
    const data = await api(`/reports/${month}/cover`);
    await document.fonts?.ready;
    for (const d of data.locales) await api(`/reports/${month}/cover`, { method: 'POST', body: { locale: d.locale, image: drawCover(d) } });
    return data.month;
  };
  const [reporting, setReporting] = useState(false);
  const makeReportCovers = async () => {
    setReporting(true);
    const m = await act(() => reportCovers(), null);
    setReporting(false);
    if (m) message.success(`${m} 月报的 6 张分享图已生成`);
  };
  const cover = async (a) => {
    setCovering(a.id);
    const r = await act(() => makeCover(a.id), a.cover_url ? '封面已重新生成' : '封面已生成');
    setCovering(null);
    if (r) reload();
  };
  const { message } = AntApp.useApp();
  const monthly = async () => {
    setDrafting(true);
    const r = await act(() => api('/articles/monthly_draft', { method: 'POST' }), null);
    setDrafting(false);
    if (!r) return;
    // Covers for the new drafts, drawn here.
    const all = await api('/articles');
    for (const a of all.filter((x) => x.slug === r.slug && r.created.includes(x.locale))) await makeCover(a.id).catch(() => {});
    await reportCovers().catch(() => {});
    message[r.created.length ? 'success' : 'info'](r.created.length ? `已生成 ${r.created.length} 种语言的草稿，看过后再发布` : '本月的数据文章已经生成过了');
    reload();
  };

  return (
    <Card title="文章" extra={(
      <Space>
        <Tooltip title="用本月数据写一篇“涨得最快的网站”文章，6 种语言各一份草稿。每月数据更新后也会自动生成"><Button loading={drafting} onClick={monthly}>生成本月数据文章</Button></Tooltip>
        <Tooltip title="给本月的月报页画 6 种语言的分享图（标题加本月涨得最快的 3 个网站），发到社交平台时显示。生成本月数据文章时也会一起画"><Button icon={<PictureOutlined />} loading={reporting} onClick={makeReportCovers}>月报分享图</Button></Tooltip>
        <Button type="primary" icon={<PlusOutlined />} onClick={() => open(null)}>写文章</Button>
      </Space>
    )}>
      <Space style={{ marginBottom: 16 }} wrap>
        <Segmented value={locale} onChange={setLocale} options={[{ value: '', label: '全部语言' }, ...LOCALES.map((l) => ({ value: l, label: LOCALE_NAMES[l] }))]} />
      </Space>
      <Table rowKey="id" loading={loading} dataSource={rows || []} pagination={{ pageSize: 30, hideOnSinglePage: true }} scroll={{ x: 980 }}
        locale={{ emptyText: '还没有文章。可以用每月数据写一篇，比如“本月增长最快的 AI 工具”，用 {{site 域名}} 插入网站卡片。' }}
        columns={[
          { title: '标题', render: (_, a) => (
            <div style={{ display: 'flex', gap: 12, alignItems: 'center' }}>
              {a.cover_url ? <img src={a.cover_url} alt="" style={{ width: 96, height: 50, objectFit: 'cover', borderRadius: 6, flex: 'none' }} />
                : <div style={{ width: 96, height: 50, borderRadius: 6, background: '#f2f3f5', flex: 'none', display: 'grid', placeItems: 'center', color: '#86909c', fontSize: 12 }}>无封面</div>}
            <div>
              <a onClick={() => open(a)}><Typography.Text strong>{a.title}</Typography.Text></a>
              <div><Typography.Text type="secondary" style={{ fontSize: 12 }}>/articles/{a.slug}</Typography.Text></div>
            </div>
            </div>
          ) },
          { title: '语言', dataIndex: 'locale', width: 100, render: (l) => LOCALE_NAMES[l] },
          { title: '其他语言', width: 160, render: (_, a) => (a.translations.length ? a.translations.map((l) => <Tag key={l}>{LOCALE_NAMES[l]}</Tag>) : <Typography.Text type="secondary">—</Typography.Text>) },
          { title: '状态', dataIndex: 'status', width: 100, render: (s) => STATUS[s] },
          { title: '发布时间', dataIndex: 'published_at', width: 170, render: fmtDate },
          { title: '', width: 220, render: (_, a) => (
            <Space size={0}>
              <Button type="link" size="small" onClick={() => open(a)}>编辑</Button>
              <Tooltip title={a.cover_url ? '用最新的标题和网站重新生成封面图' : '生成封面图：标题加文中前三个网站，也用作分享图'}>
                <Button type="link" size="small" icon={<PictureOutlined />} loading={covering === a.id} onClick={() => cover(a)} />
              </Tooltip>
              {a.translations.length < LOCALES.length - 1 && <Tooltip title="用这篇的内容新建另一种语言的版本"><Button type="link" size="small" icon={<TranslationOutlined />} onClick={() => translate(a)} /></Tooltip>}
              {a.status === 'published' && <Button type="link" size="small" icon={<EyeOutlined />} href={publicPath(a)} target="_blank" />}
              <Popconfirm title="删除这篇文章？" description="删除后无法恢复。" onConfirm={() => remove(a)}><Button type="link" size="small" danger>删除</Button></Popconfirm>
            </Space>
          ) },
        ]} />
      <Editor open={!!edit} initial={edit} onClose={() => setEdit(null)} onSaved={() => { setEdit(null); reload(); }} />
    </Card>
  );
}
