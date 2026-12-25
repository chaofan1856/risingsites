import React, { useEffect, useState } from 'react';
import { Alert, Button, Card, Result, Skeleton, Space, Typography } from 'antd';
import { RobotOutlined } from '@ant-design/icons';
import { api } from '../api';
import { useAction, useRouter } from '../shared';

const PARAMS = ['client_id', 'redirect_uri', 'response_type', 'code_challenge', 'code_challenge_method', 'state'];

// Grok sends the owner here to ask for access.
export default function AgentAuthorize() {
  const [ask] = useState(() => { const q = new URLSearchParams(window.location.search); return Object.fromEntries(PARAMS.map((k) => [k, q.get(k) || ''])); });
  const [info, setInfo] = useState(null);
  const [error, setError] = useState(null);
  const [busy, setBusy] = useState(false);
  const { navigate } = useRouter();
  const act = useAction();
  useEffect(() => { api('/agent/authorize', { query: ask }).then(setInfo).catch((e) => setError(e.message)); }, [ask]);

  if (error) return <Result status="warning" title="不能允许这个连接" subTitle={error} extra={<Button onClick={() => navigate('/admin/agent')}>回到 Grok 连接</Button>} />;
  if (!info) return <Skeleton active />;
  const allow = async () => {
    setBusy(true);
    const r = await act(() => api('/agent/authorize', { method: 'POST', body: ask }), null);
    if (r) window.location.assign(r.redirect); else setBusy(false);
  };
  return (
    <Card style={{ maxWidth: 560, margin: '24px auto' }} title={<Space><RobotOutlined /><span>“{info.name}”想连接飞网后台</span></Space>}>
      <Typography.Paragraph>允许后会回到 <Typography.Text strong>{info.host}</Typography.Text></Typography.Paragraph>
      {!info.known && <Alert style={{ marginBottom: 16 }} type="warning" showIcon message="这不是 Grok 的常见地址" description="Grok 的地址一般以 grok.com 或 x.ai 结尾。如果不是你刚刚自己发起的连接，请不要允许。" />}
      <Typography.Paragraph strong style={{ marginBottom: 4 }}>它可以</Typography.Paragraph>
      <ul style={{ marginTop: 0, paddingLeft: 20 }}>
        <li>查看文章（包括草稿）、网站资料、SEO 和部分系统设置</li>
        <li>{info.direct ? '直接修改这些内容和更新数据，马上在网站上生效' : '提交修改或申请更新数据，由你在“Grok 连接”里确认后才生效'}</li>
      </ul>
      <Typography.Paragraph strong style={{ marginBottom: 4 }}>它不可以</Typography.Paragraph>
      <ul style={{ marginTop: 0, paddingLeft: 20 }}>
        <li>{info.direct ? '删除内容、隐藏网站，或自己打开自动发邮件和发帖' : '自己让修改上线，或删除内容'}</li>
        <li>看到密钥、会员和订单、用户邮箱、邮件记录</li>
      </ul>
      <Space>
        <Button type="primary" loading={busy} onClick={allow}>允许</Button>
        <Button onClick={() => navigate('/admin/agent')}>不允许</Button>
      </Space>
    </Card>
  );
}
