import React, { useEffect, useState } from 'react';
import { Alert, App as AntApp, Button, Card, Checkbox, Col, Divider, Form, Input, List, Popconfirm, Row, Skeleton, Space, Switch, Table, Tabs, Tag, Typography } from 'antd';
import { PlusOutlined, SendOutlined } from '@ant-design/icons';
import { api } from '../api';
import FormDrawer from '../components/FormDrawer';
import { LocaleFields, SecretStatus, useAction, useApi, useRouter } from '../shared';

// Loads one settings group into a form and saves it back. Field names drop the group prefix.
export function useSettings(group) {
  const [form] = Form.useForm();
  const [data, loading, reload] = useApi(`/settings/${group}`);
  const [saving, setSaving] = useState(false);
  const act = useAction();

  useEffect(() => {
    if (!data) return;
    const values = {};
    Object.entries(data).forEach(([k, v]) => { values[k.split('.')[1]] = v && typeof v === 'object' && 'set' in v ? '' : v; });
    form.setFieldsValue(values);
  }, [data]);

  const save = async (clear = []) => {
    const values = await form.validateFields();
    const settings = Object.fromEntries(Object.entries(values).map(([k, v]) => [`${group}.${k}`, v ?? '']));
    setSaving(true);
    const r = await act(() => api(`/settings/${group}`, { method: 'PATCH', body: { settings, clear } }));
    setSaving(false);
    if (r) reload();
  };
  return { form, data, loading, saving, save };
}

const handleRule = { pattern: /^$|^@?[A-Za-z0-9_]{1,32}$/, message: '只填账号名，字母、数字或下划线' };
const Steps = ({ items }) => <ol style={{ paddingLeft: 18, margin: 0 }}>{items.map((t, i) => <li key={i}>{t}</li>)}</ol>;

function SiteTab() {
  const { form, data, loading, saving, save } = useSettings('site');
  if (loading && !data) return <Skeleton active />;
  return (
    <Row gutter={24}>
      <Col xs={24} lg={14}>
        <Form form={form} layout="vertical">
          <Form.Item name="notice" label="页面顶部提示条" valuePropName="checked"
            extra="每页顶部的黄色提示：“网站排名来自 Tranco 公开数据，访问量都是估算值”。正式上线后可以关闭；数据说明在“方法说明”页一直都有。">
            <Switch />
          </Form.Item>
          <Divider orientation="left" plain>联系方式（显示在“联系我们”页）</Divider>
          <Row gutter={16}>
            <Col xs={24} md={12}><Form.Item name="x" label="X（Twitter）账号" rules={[handleRule]} extra="例如 risingsites，留空显示“即将开通”"><Input addonBefore="x.com/" placeholder="risingsites" /></Form.Item></Col>
            <Col xs={24} md={12}><Form.Item name="telegram" label="Telegram 频道或群" rules={[handleRule]} extra="例如 risingsites，留空显示“即将开通”"><Input addonBefore="t.me/" placeholder="risingsites" /></Form.Item></Col>
          </Row>
          <Button type="primary" loading={saving} onClick={() => save()}>保存</Button>
        </Form>
      </Col>
      <Col xs={24} lg={10}>
        <Alert type="info" showIcon message="管理员账号" description="后台账号和密码在服务器环境变量 ADMIN_EMAIL、ADMIN_PASSWORD 里设置，不放在数据库。改密码后所有设备都会退出登录。" />
      </Col>
    </Row>
  );
}

function MailTab() {
  const { form, data, loading, saving, save } = useSettings('mail');
  const [to, setTo] = useState('');
  const [domains, setDomains] = useState(null);
  const act = useAction();
  const { message } = AntApp.useApp();
  if (loading && !data) return <Skeleton active />;
  const key = data?.['mail.resend_api_key'];

  const test = async () => {
    const r = await act(() => api('/settings/mail/test', { method: 'POST', body: { to } }), null);
    if (r) message.success(r.via === 'resend' ? `测试邮件已通过 Resend 发到 ${to}` : '还没有 API Key：测试邮件写进了服务器的 tmp/mails 目录');
  };
  const checkDomains = async () => { const r = await act(() => api('/settings/mail/domains'), null); if (r) setDomains(r); };

  return (
    <Row gutter={24}>
      <Col xs={24} lg={14}>
        <Form form={form} layout="vertical">
          <Form.Item name="resend_api_key" label={<Space>Resend API Key <SecretStatus info={key} /></Space>} extra="以 re_ 开头。加密保存，保存后不再显示；留空表示不修改。"
            rules={[{ pattern: /^$|^re_/, message: '应以 re_ 开头' }]}>
            <Input.Password placeholder={key?.set ? '已设置（留空保持不变）' : 're_xxxxxxxx'} autoComplete="off" />
          </Form.Item>
          <Form.Item name="from" label="发件人" rules={[{ required: true, message: '请填写发件人' }]} extra="格式：名称 <地址>。地址的域名必须已在 Resend 验证">
            <Input placeholder="RisingSites <report@risingsites.com>" />
          </Form.Item>
          <Form.Item name="reply_to" label="回复地址（Reply-To）" rules={[{ type: 'email', message: '邮箱格式不正确' }]} extra="读者直接回复月报时发到这里；留空则回复到发件人">
            <Input placeholder="hello@risingsites.com" />
          </Form.Item>
          <Form.Item name="notify_to" label="站长反馈通知" rules={[{ type: 'email', message: '邮箱格式不正确' }]} extra="站长在认领页面留言时，发一封通知到这个邮箱；留空则只在后台显示">
            <Input placeholder="you@example.com" />
          </Form.Item>
          <Space>
            <Button type="primary" loading={saving} onClick={() => save()}>保存</Button>
            {key?.set && !key.from_env && <Popconfirm title="删除已保存的 API Key？邮件将无法发送" onConfirm={() => save(['mail.resend_api_key'])}><Button danger>删除 API Key</Button></Popconfirm>}
          </Space>
        </Form>
        <Divider />
        <Typography.Title level={5}>发送测试邮件</Typography.Title>
        <Space.Compact style={{ width: '100%', maxWidth: 460 }}>
          <Input placeholder="收件邮箱" value={to} onChange={(e) => setTo(e.target.value)} />
          <Button type="primary" icon={<SendOutlined />} onClick={test} disabled={!to}>发送</Button>
        </Space.Compact>
        <Divider />
        <Space style={{ marginBottom: 12 }}><Typography.Title level={5} style={{ margin: 0 }}>发件域名状态</Typography.Title><Button size="small" onClick={checkDomains} disabled={!key?.set}>从 Resend 读取</Button></Space>
        {domains && (
          <List size="small" bordered dataSource={domains} locale={{ emptyText: 'Resend 账号下还没有域名' }}
            renderItem={(d) => <List.Item><Space><b>{d.name}</b><Tag color={d.status === 'verified' ? 'green' : 'orange'}>{d.status}</Tag><Typography.Text type="secondary">{d.region}</Typography.Text></Space></List.Item>} />
        )}
      </Col>
      <Col xs={24} lg={10}>
        <Alert type="info" showIcon message="接通 Resend" description={<Steps items={[
          '登录 resend.com → Domains → Add Domain，填入发件域名（如 risingsites.com）',
          '按提示把 SPF、DKIM 记录加到域名 DNS，等状态变成 verified',
          'API Keys → Create API Key。只发信选 Sending access；想在这里看域名状态选 Full access',
          '把 Key 粘贴到左侧保存，再发一封测试邮件',
        ]} />} />
        <Alert style={{ marginTop: 16 }} type="info" showIcon message="网站会发哪些邮件" description={<Steps items={[
          '订阅确认信：有人在网站上订阅月报时',
          '每月月报：在“月报订阅”页点发送',
          '站长反馈通知：填了上面的通知邮箱时',
        ]} />} />
      </Col>
    </Row>
  );
}

function SeoPages() {
  const [data, loading, reload] = useApi('/seo_pages');
  const [edit, setEdit] = useState(null);
  const act = useAction();
  const submit = async (v) => {
    const body = { seo_page: v };
    if (await act(() => (edit.id ? api(`/seo_pages/${edit.id}`, { method: 'PATCH', body }) : api('/seo_pages', { method: 'POST', body })))) { setEdit(null); reload(); }
  };
  const remove = async (id) => { if (await act(() => api(`/seo_pages/${id}`, { method: 'DELETE' }), '已删除')) reload(); };

  return (
    <>
      <Space style={{ width: '100%', justifyContent: 'space-between', marginBottom: 12 }} wrap>
        <Typography.Text type="secondary">给某一个页面单独指定标题、描述，或禁止收录。中文页面没有语言前缀（如 /trending），其他语言带前缀（如 /en/trending）。</Typography.Text>
        <Button icon={<PlusOutlined />} onClick={() => setEdit({ noindex: false })}>添加页面</Button>
      </Space>
      <Table rowKey="id" size="small" loading={loading} dataSource={data || []} pagination={false} locale={{ emptyText: '还没有单页设置' }}
        columns={[
          { title: '路径', dataIndex: 'path', render: (p) => <a href={p} target="_blank" rel="noreferrer">{p}</a> },
          { title: '标题', dataIndex: 'title', ellipsis: true },
          { title: '描述', dataIndex: 'description', ellipsis: true },
          { title: '收录', dataIndex: 'noindex', width: 80, render: (n) => (n ? <Tag color="red">禁止</Tag> : <Tag color="green">允许</Tag>) },
          { title: '', width: 120, render: (_, r) => (
            <Space size={0}>
              <Button type="link" size="small" onClick={() => setEdit(r)}>编辑</Button>
              <Popconfirm title="删除？" onConfirm={() => remove(r.id)}><Button type="link" size="small" danger>删除</Button></Popconfirm>
            </Space>
          ) },
        ]} />
      <FormDrawer title="单页 SEO" open={!!edit} initial={edit} onClose={() => setEdit(null)} onSubmit={submit} width={560}>
        <Form.Item name="path" label="页面路径" rules={[{ required: true, pattern: /^\/\S*$/, message: '以 / 开头，例如 /trending 或 /en/trending' }]}><Input placeholder="/trending" /></Form.Item>
        <Form.Item name="title" label="标题（替换整个标题，建议 60 个字符以内）"><Input showCount maxLength={120} /></Form.Item>
        <Form.Item name="description" label="描述（建议 160 个字符以内）"><Input.TextArea rows={3} showCount maxLength={300} /></Form.Item>
        <Form.Item name="noindex" valuePropName="checked"><Checkbox>禁止搜索引擎收录这个页面</Checkbox></Form.Item>
      </FormDrawer>
    </>
  );
}

function SeoTab() {
  const { form, data, loading, saving, save } = useSettings('seo');
  if (loading && !data) return <Skeleton active />;
  return (
    <>
      <Form form={form} layout="vertical">
        <Form.Item name="indexing" label="允许搜索引擎收录" valuePropName="checked"
          extra="关闭时所有页面输出 noindex、robots.txt 禁止抓取（预览阶段用）。正式上线时打开，站点地图会自动提交给 robots.txt。">
          <Switch />
        </Form.Item>
        <LocaleFields name="titles" label="首页标题" maxLength={70} extra="留空使用内置的“RisingSites 飞网 · 每月发现正在起飞的网站”" />
        <LocaleFields name="descriptions" label="默认描述" textarea maxLength={200} extra="页面没有自己的描述时使用（网站报告、榜单等页面会自动生成描述）" />
        <Form.Item name="og_image" label="默认分享图" rules={[{ pattern: /^$|^https:\/\/\S+$/, message: '需要 https:// 开头的完整网址' }]} extra="1200×630，分享到社交平台时显示；留空使用内置图">
          <Input placeholder="https://risingsites.com/og.png" />
        </Form.Item>
        <Typography.Title level={5}>站长平台验证</Typography.Title>
        <Typography.Paragraph type="secondary">只填 meta 标签里 content 的值，不要整段标签。网站有六种语言，建议都验证：百度（中文）、Naver（韩文）、Yandex（俄文）。</Typography.Paragraph>
        <Row gutter={16}>
          {[['google_verification', 'Google Search Console'], ['bing_verification', 'Bing Webmaster'], ['baidu_verification', '百度搜索资源平台'], ['naver_verification', 'Naver Search Advisor'], ['yandex_verification', 'Yandex Webmaster']].map(([k, l]) => (
            <Col xs={24} md={12} key={k}><Form.Item name={k} label={l}><Input /></Form.Item></Col>
          ))}
        </Row>
        <Button type="primary" loading={saving} onClick={() => save()}>保存</Button>
      </Form>
      <Divider />
      <Typography.Title level={5}>单页设置</Typography.Title>
      <SeoPages />
    </>
  );
}

function LoginTab() {
  const { form, data, loading, saving, save } = useSettings('login');
  const { navigate } = useRouter();
  if (loading && !data) return <Skeleton active />;
  const secret = data?.['login.google_client_secret'];
  const callback = `${window.location.origin}/auth/google/callback`;
  return (
    <Row gutter={24}>
      <Col xs={24} lg={14}>
        <Form form={form} layout="vertical">
          <Typography.Paragraph type="secondary" style={{ marginTop: 0 }}>
            访客登录后能看完整榜单、全部历史数据和下载 CSV。邮箱登录不用配置（登录链接通过上面的 Resend 发送）；填好下面两项后，登录页会出现“用 Google 账号登录”。
          </Typography.Paragraph>
          <Form.Item name="google_client_id" label="Google OAuth 客户端 ID" rules={[{ pattern: /^$|\.apps\.googleusercontent\.com$/, message: '应以 .apps.googleusercontent.com 结尾' }]}>
            <Input placeholder="1234567890-xxxx.apps.googleusercontent.com" />
          </Form.Item>
          <Form.Item name="google_client_secret" label={<Space>客户端密钥 <SecretStatus info={secret} /></Space>} extra="加密保存，保存后不再显示；留空表示不修改">
            <Input.Password placeholder={secret?.set ? '已设置（留空保持不变）' : 'GOCSPX-...'} autoComplete="new-password" />
          </Form.Item>
          <Space>
            <Button type="primary" loading={saving} onClick={() => save()}>保存</Button>
            {secret?.set && <Popconfirm title="删除已保存的客户端密钥？" description="删除后 Google 登录会关闭。" onConfirm={() => save(['login.google_client_secret'])}><Button danger>删除密钥</Button></Popconfirm>}
            <Button onClick={() => navigate('/admin/users')}>查看注册用户</Button>
          </Space>
        </Form>
      </Col>
      <Col xs={24} lg={10}>
        <Alert type="info" showIcon message="开启 Google 登录（一次性）" description={<Steps items={[
          'Google Cloud 控制台 → API 和服务 → OAuth 同意屏幕：用户类型选“外部”，填应用名称和支持邮箱，发布为“正式版”',
          '凭据 → 创建凭据 → OAuth 客户端 ID → 应用类型选“Web 应用”',
          <>“已获授权的重定向 URI”添加：<Typography.Text code copyable>{callback}</Typography.Text></>,
          '把生成的客户端 ID 和客户端密钥填到左侧，保存',
        ]} />} />
      </Col>
    </Row>
  );
}

function AnalyticsTab() {
  const { form, data, loading, saving, save } = useSettings('analytics');
  const { navigate } = useRouter();
  if (loading && !data) return <Skeleton active />;
  const creds = data?.['analytics.ga_credentials'];
  return (
    <Row gutter={24}>
      <Col xs={24} lg={14}>
        <Form form={form} layout="vertical">
          <Typography.Title level={5} style={{ marginTop: 0 }}>前台统计代码</Typography.Title>
          <Form.Item name="ga_measurement_id" label="GA4 衡量 ID" rules={[{ pattern: /^$|^G-[A-Z0-9]+$/, message: '格式应为 G-XXXXXXX' }]}
            extra="填写后全站加载 Google Analytics。访客在 Cookie 提示里点“同意”后才记录；点“拒绝”则不记录。">
            <Input placeholder="G-XXXXXXXXXX" />
          </Form.Item>
          <Form.Item name="gtm_id" label="Google 跟踪代码管理器（GTM）容器 ID（可选）" rules={[{ pattern: /^$|^GTM-[A-Z0-9]+$/, message: '格式应为 GTM-XXXXXXX' }]}
            extra="已经在用 GTM 管理代码时才填。填了 GTM 后，上面的衡量 ID 不再单独加载，请在 GTM 里配置 GA4。">
            <Input placeholder="GTM-XXXXXXX" />
          </Form.Item>
          <Divider />
          <Typography.Title level={5}>在后台查看访问数据</Typography.Title>
          <Form.Item name="ga_property_id" label="GA4 媒体资源 ID" extra="GA 管理 → 媒体资源设置 里的纯数字 ID" rules={[{ pattern: /^\d*$/, message: '只填数字' }]}>
            <Input placeholder="123456789" />
          </Form.Item>
          <Form.Item name="ga_credentials" label={<Space>服务账号密钥（JSON） <SecretStatus info={creds} /></Space>} extra="加密保存，保存后不再显示；留空表示不修改">
            <Input.TextArea rows={5} placeholder={creds?.set ? '已设置（留空保持不变）' : '{ "type": "service_account", "client_email": "...", "private_key": "..." }'} />
          </Form.Item>
          <Space>
            <Button type="primary" loading={saving} onClick={() => save()}>保存</Button>
            {creds?.set && <Popconfirm title="删除已保存的服务账号密钥？" onConfirm={() => save(['analytics.ga_credentials'])}><Button danger>删除密钥</Button></Popconfirm>}
            <Button onClick={() => navigate('/admin/analytics')}>查看访问统计</Button>
          </Space>
        </Form>
      </Col>
      <Col xs={24} lg={10}>
        <Alert type="info" showIcon message="开始统计（一次性）" description={<Steps items={[
          'analytics.google.com → 管理 → 创建媒体资源（网站），得到 G- 开头的衡量 ID',
          '把衡量 ID 填到左侧保存，前台会出现 Cookie 同意提示',
        ]} />} />
        <Alert style={{ marginTop: 16 }} type="info" showIcon message="在后台看报表（一次性）" description={<Steps items={[
          'Google Cloud 控制台新建（或选择）项目，启用 “Google Analytics Data API”',
          'IAM → 服务账号 → 新建，进入“密钥” → 添加密钥 → JSON，下载文件',
          'GA4 管理 → 媒体资源访问权限管理 → 添加用户：填服务账号邮箱（xxx@xxx.iam.gserviceaccount.com），角色“查看者”',
          '把 JSON 文件内容粘贴到左侧，填写媒体资源 ID，保存',
        ]} />} />
      </Col>
    </Row>
  );
}

// Affiliate links for the registrar buttons on the domain check page (Registrars on the server).
const AFFILIATE_KEYS = ['namecheap', 'porkbun', 'spaceship', 'dynadot', 'godaddy'];
const affiliateRule = { pattern: /^$|^https:\/\/\S*(\{domain\}|\{url\})\S*$/, message: '以 https:// 开头，并包含 {domain} 或 {url}' };

function AffiliateTab() {
  const { form, data, loading, saving, save } = useSettings('affiliate');
  if (loading && !data) return <Skeleton active />;
  const names = data?.names || {};
  const clicks = data?.clicks || {};
  const rows = AFFILIATE_KEYS.map((k) => ({ key: k, name: names[k] || k, on: !!data?.[`affiliate.${k}`], d7: clicks[k]?.[7] || 0, d30: clicks[k]?.[30] || 0 }));
  return (
    <Row gutter={24}>
      <Col xs={24} lg={14}>
        <Form form={form} layout="vertical">
          <Typography.Paragraph type="secondary" style={{ marginTop: 0 }}>
            域名检查页上，没被注册的域名旁边有“去注册”按钮。填了推广链接的注册商排在前面（最多显示 2 个），访客点进去注册，你拿佣金；都不填时显示 Namecheap 和 Porkbun 的普通链接。
            填了任意一个推广链接后，页面底部会自动加一句“部分注册链接是推广链接”的说明。
          </Typography.Paragraph>
          {AFFILIATE_KEYS.map((k) => (
            <Form.Item key={k} name={k} label={names[k] || k} rules={[affiliateRule]}>
              <Input placeholder="https://…{domain}… 或 https://…?u={url}" />
            </Form.Item>
          ))}
          <Button type="primary" loading={saving} onClick={() => save()}>保存</Button>
        </Form>
      </Col>
      <Col xs={24} lg={10}>
        <Alert type="info" showIcon message="怎么填" description={<Steps items={[
          '先在注册商的推广（Affiliate）计划注册，拿到你的推广链接',
          <>链接里用 <Typography.Text code>{'{domain}'}</Typography.Text> 代表访客要注册的域名，例如 https://注册商/search?domain={'{domain}'}&ref=你的ID</>,
          <>如果推广平台（如 Impact、CJ）是把目标网址包在链接里，用 <Typography.Text code>{'{url}'}</Typography.Text> 代表这个注册商的搜索页网址，例如 https://平台链接?u={'{url}'}</>,
          '保存后到前台“域名检查”查一个没被注册的名字，点按钮确认能跳到注册页',
        ]} />} />
        <Card size="small" title="点击次数" style={{ marginTop: 16 }}>
          <Table size="small" pagination={false} dataSource={rows} columns={[
            { title: '注册商', dataIndex: 'name', render: (n, r) => <Space>{n}{r.on ? <Tag color="green">推广链接</Tag> : <Tag>普通链接</Tag>}</Space> },
            { title: '近 7 天', dataIndex: 'd7', align: 'right' },
            { title: '近 30 天', dataIndex: 'd30', align: 'right' },
          ]} />
          <Typography.Paragraph type="secondary" style={{ marginTop: 8, marginBottom: 0 }}>只记点击次数，不记访客信息；搜索引擎爬虫的点击不算。实际注册和佣金以推广平台的后台为准。</Typography.Paragraph>
        </Card>
      </Col>
    </Row>
  );
}

export default function Settings() {
  const [tab, setTab] = useState(new URLSearchParams(window.location.search).get('tab') || 'site');
  const change = (k) => { setTab(k); window.history.replaceState({}, '', `/admin/settings?tab=${k}`); };
  return (
    <Card>
      <Tabs activeKey={tab} onChange={change} destroyOnHidden items={[
        { key: 'site', label: '网站信息', children: <SiteTab /> },
        { key: 'mail', label: '邮件（Resend）', children: <MailTab /> },
        { key: 'seo', label: 'SEO', children: <SeoTab /> },
        { key: 'analytics', label: '访问统计（Google Analytics）', children: <AnalyticsTab /> },
        { key: 'login', label: '用户登录', children: <LoginTab /> },
        { key: 'affiliate', label: '推广链接', children: <AffiliateTab /> },
      ]} />
    </Card>
  );
}
