import React, { useEffect, useState } from 'react';
import {
  Alert, App as AntApp, Button, Card, Checkbox, Col, Descriptions, Divider, Drawer, Form, Input, Modal, Popconfirm, Row, Segmented, Select, Space, Switch, Table, Tag, Tooltip, Typography,
} from 'antd';
import { EditOutlined, ExportOutlined, LockOutlined, PlusOutlined, ReloadOutlined } from '@ant-design/icons';
import { api } from '../api';
import { fmtDate, fmtDay, fmtNum, fmtPct, siteUrl, useAction, useApi, useMeta } from '../shared';

const FILTERS = [
  { value: '', label: '全部' }, { value: 'visible', label: '前台可见' }, { value: 'hidden', label: '手动隐藏' },
  { value: 'adult', label: '成人内容' }, { value: 'spam', label: '垃圾 / 博彩' }, { value: 'unlisted', label: '首页打不开' },
  { value: 'noname', label: '缺名称' }, { value: 'lookup', label: '用户查询加入' }, { value: 'claimed', label: '站长认领' },
  { value: 'reviewed', label: '人工核对过' }, { value: 'review', label: '待核对（暂不上榜）' },
];
const WHY = [
  { value: '', label: '全部' }, { value: 'junk_name', label: '名称不像样' }, { value: 'no_desc', label: '没有简介' }, { value: 'same_name', label: '同名的一批' },
];
const SORTS = [{ value: 'rank', label: '按排名' }, { value: 'growth', label: '按 3 个月增长' }, { value: 'new', label: '最近加入' }, { value: 'updated', label: '最近修改' }];

// Why a site isn't on the public pages.
function StatusTags({ s }) {
  const tags = [];
  if (s.visible) tags.push(<Tag key="v" color="green">可见</Tag>);
  if (s.hidden) tags.push(<Tag key="h">已隐藏</Tag>);
  if (s.adult) tags.push(<Tag key="a" color="magenta">成人</Tag>);
  if (s.spam) tags.push(<Tag key="s" color="red">垃圾</Tag>);
  if (!s.listed) tags.push(<Tag key="l" color="orange">首页打不开</Tag>);
  if (!s.latest_rank) tags.push(<Tag key="r">无排名</Tag>);
  if (s.latest_rank && !s.name && !s.hidden) tags.push(<Tag key="n" color="orange">缺名称</Tag>);
  if (s.visible && !s.board_ready) tags.push(<Tooltip key="b" title="缺少像样的名称或简介，暂不进增长榜、新站榜和变现榜"><Tag color="orange">待核对</Tag></Tooltip>);
  if (s.claimed_at) tags.push(<Tag key="c" color="blue">站长</Tag>);
  if (s.reviewed_at) tags.push(<Tooltip key="k" title={`人工核对于 ${fmtDate(s.reviewed_at)}，自动抓取不会覆盖`}><LockOutlined style={{ color: '#86909c' }} /></Tooltip>);
  return <Space size={[0, 4]} wrap>{tags}</Space>;
}

export default function Sites() {
  const initial = Object.fromEntries(new URLSearchParams(window.location.search));
  const [query, setQuery] = useState({ filter: initial.filter || '', why: initial.why || '', category: initial.category || '', sort: initial.sort || 'rank', q: '', page: 1, per: 50 });
  const [picked, setPicked] = useState([]);
  const [data, loading, reload] = useApi('/sites', query);
  const { categories } = useMeta();
  const [openId, setOpenId] = useState(null);
  const [adding, setAdding] = useState(false);
  const catLabel = Object.fromEntries(categories.map((c) => [c.value, c.label]));
  const set = (patch) => { setPicked([]); setQuery((q) => ({ ...q, page: 1, ...patch })); };
  const reviewing = query.filter === 'review';
  const act = useAction();
  // Quick decisions in the review list: let it onto the boards, or hide it.
  const decide = (r, site, done) => async (e) => {
    e.stopPropagation();
    if (await act(() => api(`/sites/${r.id}`, { method: 'PATCH', body: { site, locked: true } }), done)) reload();
  };
  const batch = async (what, done) => {
    if (await act(() => api('/sites/batch', { method: 'POST', body: { ids: picked, do: what } }), done)) { setPicked([]); reload(); }
  };

  useEffect(() => {
    const p = new URLSearchParams(Object.entries({ filter: query.filter, why: query.filter === 'review' ? query.why : '', category: query.category, sort: query.sort === 'rank' ? '' : query.sort }).filter(([, v]) => v));
    window.history.replaceState({}, '', `/admin/sites${[...p].length ? `?${p}` : ''}`);
  }, [query.filter, query.why, query.category, query.sort]);

  return (
    <Card>
      {query.filter === 'review' && (
        <Alert type="info" showIcon style={{ marginBottom: 16 }}
          message="这些网站排名涨得快、是新站或已经收费，但名称或简介不像样（比如只有“Home”“Redirecting…”，或者没有简介也没有分类），所以暂时不进增长榜、新站榜和变现榜。点开看看：是正常网站就点“可以上榜”（也可以顺手补上名称和简介），是垃圾站就隐藏。" />
      )}
      <Space wrap style={{ marginBottom: 16, width: '100%', justifyContent: 'space-between' }}>
        <Space wrap>
          <Input.Search placeholder="域名或名称" allowClear onSearch={(q) => set({ q })} style={{ width: 220 }} />
          <Select value={query.filter} onChange={(filter) => set({ filter })} options={FILTERS} style={{ width: 140 }} />
          <Select value={query.category} onChange={(category) => set({ category })} style={{ width: 130 }}
            options={[{ value: '', label: '全部分类' }, ...categories]} />
          <Select value={query.sort} onChange={(sort) => set({ sort })} options={SORTS} style={{ width: 140 }} />
        </Space>
        <Button type="primary" icon={<PlusOutlined />} onClick={() => setAdding(true)}>添加网站</Button>
      </Space>
      {reviewing && (
        <Space wrap style={{ marginBottom: 16, width: '100%', justifyContent: 'space-between' }}>
          <Segmented value={query.why} onChange={(why) => set({ why })} options={WHY} />
          <Space>
            <Typography.Text type="secondary">已选 {picked.length} 个</Typography.Text>
            <Button disabled={!picked.length} onClick={() => batch('approve', `已让 ${picked.length} 个网站上榜`)}>批量可以上榜</Button>
            <Popconfirm title={`隐藏选中的 ${picked.length} 个网站？`} description="隐藏后不在任何榜单和搜索里出现，可以在“手动隐藏”里找回。" disabled={!picked.length}
              onConfirm={() => batch('hide', `已隐藏 ${picked.length} 个网站`)}>
              <Button danger disabled={!picked.length}>批量隐藏</Button>
            </Popconfirm>
          </Space>
        </Space>
      )}
      <Table rowKey="id" size="middle" loading={loading} dataSource={data?.items || []}
        rowSelection={reviewing ? { selectedRowKeys: picked, onChange: setPicked, preserveSelectedRowKeys: false } : undefined} scroll={{ x: query.filter === 'review' ? 1120 : 1000 }}
        onRow={(r) => ({ onClick: (e) => { if (!e.target.closest('.ant-table-selection-column')) setOpenId(r.id); }, style: { cursor: 'pointer' } })}
        pagination={{ current: query.page, pageSize: query.per, total: data?.total, showSizeChanger: true, pageSizeOptions: [20, 50, 100, 200],
          showTotal: (t) => `共 ${fmtNum(t)} 个`, onChange: (page, per) => setQuery((q) => ({ ...q, page, per })) }}
        columns={[
          { title: '排名', dataIndex: 'latest_rank', width: 90, render: (r) => (r ? `#${fmtNum(r)}` : '—') },
          { title: '网站', width: 220, render: (_, r) => (
            <div style={{ minWidth: 0 }}>
              <Typography.Text strong>{r.name || <Typography.Text type="secondary">（没有名称）</Typography.Text>}</Typography.Text>
              <div><Typography.Text type="secondary" style={{ fontSize: 12 }}>{r.domain}</Typography.Text></div>
            </div>
          ) },
          { title: '分类', dataIndex: 'category', width: 100, render: (c) => catLabel[c] || c || '—' },
          { title: '国家', dataIndex: 'country', width: 70, render: (c) => c || '—' },
          { title: '月访问（估）', dataIndex: 'latest_visits', width: 120, align: 'right', render: fmtNum },
          { title: '3 个月', dataIndex: 'growth_3m', width: 90, align: 'right', render: (g) => <span style={{ color: g > 0 ? '#f53f3f' : g < 0 ? '#00a870' : undefined }}>{fmtPct(g)}</span> },
          { title: '状态', width: 210, render: (_, r) => <StatusTags s={r} /> },
          query.filter === 'review'
            ? { title: '处理', width: 170, render: (_, r) => (
              <Space size={4}>
                <Button size="small" type="primary" ghost onClick={decide(r, { board_approved: true }, '已确认，可以上榜')}>可以上榜</Button>
                <Button size="small" danger onClick={decide(r, { hidden: true }, '已隐藏')}>隐藏</Button>
              </Space>
            ) }
            : { title: '', width: 48, render: (_, r) => <Button type="text" size="small" icon={<EditOutlined />} aria-label="编辑" /> },
        ]} />
      <SiteDrawer id={openId} onClose={() => setOpenId(null)} onSaved={reload} />
      <AddSite open={adding} onClose={() => setAdding(false)} onAdded={(s) => { setAdding(false); reload(); setOpenId(s.id); }} />
    </Card>
  );
}

function AddSite({ open, onClose, onAdded }) {
  const [domain, setDomain] = useState('');
  const [busy, setBusy] = useState(false);
  const act = useAction();
  const add = async () => {
    setBusy(true);
    const r = await act(() => api('/sites', { method: 'POST', body: { domain } }), null);
    setBusy(false);
    if (r) { setDomain(''); onAdded(r); }
  };
  return (
    <Modal title="添加网站" open={open} onCancel={onClose} onOk={add} okText="添加并抓取" confirmLoading={busy} destroyOnHidden>
      <Typography.Paragraph type="secondary">填写域名，系统会马上抓取首页的名称、简介和收款方式。不在 Tranco 榜单里的网站没有排名，只会出现在搜索和网站报告页。</Typography.Paragraph>
      <Input placeholder="example.com" value={domain} onChange={(e) => setDomain(e.target.value)} onPressEnter={add} autoFocus />
    </Modal>
  );
}

function SiteDrawer({ id, onClose, onSaved }) {
  const [site, setSite] = useState(null);
  const [form] = Form.useForm();
  const [saving, setSaving] = useState(false);
  const [crawling, setCrawling] = useState(false);
  const { categories } = useMeta();
  const { message } = AntApp.useApp();
  const act = useAction();

  const load = () => api(`/sites/${id}`).then((s) => { setSite(s); form.setFieldsValue({ ...s, locked: true }); });
  useEffect(() => { setSite(null); if (id) load().catch((e) => message.error(e.message)); }, [id]);

  const save = async () => {
    const { locked, ...values } = await form.validateFields();
    setSaving(true);
    const r = await act(() => api(`/sites/${id}`, { method: 'PATCH', body: { site: values, locked } }));
    setSaving(false);
    if (r) { onSaved(); onClose(); }
  };
  const recrawl = async () => {
    setCrawling(true);
    const r = await act(() => api(`/sites/${id}/recrawl`, { method: 'POST' }), '已重新抓取');
    setCrawling(false);
    if (r) { load(); onSaved(); }
  };

  return (
    <Drawer title={site ? (site.name || site.domain) : '网站'} width={640} open={!!id} onClose={onClose} destroyOnHidden
      extra={<Space>
        {site && <Button icon={<ExportOutlined />} href={siteUrl(site.domain)} target="_blank">前台查看</Button>}
        <Button type="primary" loading={saving} onClick={save} disabled={!site}>保存</Button>
      </Space>}>
      {site && (
        <>
          <Descriptions size="small" column={2} style={{ marginBottom: 16 }} items={[
            { label: '域名', children: <a href={`https://${site.domain}`} target="_blank" rel="noreferrer noopener">{site.domain}</a> },
            { label: '排名', children: site.latest_rank ? `#${fmtNum(site.latest_rank)}` : '无' },
            { label: '月访问（估）', children: fmtNum(site.latest_visits) },
            { label: '3 个月增长', children: fmtPct(site.growth_3m) },
            { label: '注册日期', children: fmtDay(site.registered_on) },
            { label: '首次上榜', children: fmtDay(site.first_seen_on) },
            { label: '网页语言', children: site.html_lang || '—' },
            { label: '收款方式', children: site.payment_providers?.length ? site.payment_providers.join('、') : '—' },
            { label: '上次抓取', children: fmtDate(site.crawled_at) },
            { label: '站长', children: site.claims?.length ? site.claims.map((c) => <Tag key={c.id} color="blue">{c.verified_by} 验证</Tag>) : '未认领' },
          ]} />
          {site.claimed_at && <Alert type="info" showIcon style={{ marginBottom: 16 }} message="这个网站由站长认领，名称和简介是站长自己填写的。修改前最好先和站长确认。" />}
          <Form form={form} layout="vertical">
            <Row gutter={16}>
              <Col span={14}><Form.Item name="name" label="名称" extra="留空的网站不会出现在榜单里"><Input maxLength={80} /></Form.Item></Col>
              <Col span={6}><Form.Item name="category" label="分类"><Select options={categories} /></Form.Item></Col>
              <Col span={4}><Form.Item name="country" label="国家" rules={[{ pattern: /^$|^[A-Za-z]{2}$/, message: '两个字母' }]}><Input placeholder="CN" maxLength={2} /></Form.Item></Col>
            </Row>
            <Form.Item name="description" label="简介"><Input.TextArea autoSize={{ minRows: 2, maxRows: 6 }} maxLength={300} showCount /></Form.Item>
            <Space size={24} wrap style={{ marginBottom: 12 }}>
              <Form.Item name="hidden" label="手动隐藏" valuePropName="checked" style={{ margin: 0 }}><Switch /></Form.Item>
              <Form.Item name="adult" label="成人内容" valuePropName="checked" style={{ margin: 0 }}><Switch /></Form.Item>
              <Form.Item name="spam" label="垃圾 / 博彩" valuePropName="checked" style={{ margin: 0 }}><Switch /></Form.Item>
              <Form.Item name="listed" label="首页能打开" valuePropName="checked" style={{ margin: 0 }}><Switch /></Form.Item>
              <Form.Item name="board_approved" label="允许上榜" tooltip="没有像样的名称或简介的网站，默认不进增长榜、新站榜和变现榜。确认是正常网站就打开" valuePropName="checked" style={{ margin: 0 }}><Switch /></Form.Item>
            </Space>
            <Form.Item name="locked" valuePropName="checked" extra="勾选后，自动抓取和重新分类都不会改动这里的名称、分类和标记。">
              <Checkbox>人工核对过，锁定这些信息</Checkbox>
            </Form.Item>
          </Form>
          <Button icon={<ReloadOutlined />} loading={crawling} onClick={recrawl}>重新抓取首页</Button>
          <Typography.Text type="secondary" style={{ marginLeft: 12, fontSize: 12 }}>更新收款方式、网页语言；锁定的信息不会变</Typography.Text>
          {site.history?.length > 0 && (
            <>
              <Divider orientation="left" plain>最近 12 个月</Divider>
              <Table size="small" rowKey="month" pagination={false} dataSource={[...site.history].reverse()} columns={[
                { title: '月份', dataIndex: 'month' },
                { title: '排名', dataIndex: 'rank', align: 'right', render: (r) => `#${fmtNum(r)}` },
                { title: '月访问（估）', dataIndex: 'visits', align: 'right', render: fmtNum },
              ]} />
            </>
          )}
        </>
      )}
    </Drawer>
  );
}
