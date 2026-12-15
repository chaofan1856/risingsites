import React, { useState } from 'react';
import { Button, Card, Input, Select, Space, Table, Tag, Tooltip, Typography } from 'antd';
import { fmtDate, fmtNum, useApi, useRouter } from '../shared';

const STATUS = { sending: <Tag color="processing">发送中</Tag>, sent: <Tag color="green">已发送</Tag>, failed: <Tag color="red">失败</Tag>, logged: <Tag>本地文件</Tag> };
const KINDS = { 'subscription.confirm': '订阅确认', 'subscription.monthly': '月报', 'admin.test_email': '测试邮件', 'admin.owner_feedback': '站长反馈通知' };

export default function Emails() {
  const [query, setQuery] = useState({ status: '', kind: '', q: '', page: 1, per: 50 });
  const [data, loading] = useApi('/emails', query);
  const { navigate } = useRouter();
  const set = (patch) => setQuery({ ...query, page: 1, ...patch });
  return (
    <Card>
      <Space wrap style={{ marginBottom: 16, width: '100%', justifyContent: 'space-between' }}>
        <Space wrap>
          <Select value={query.status} onChange={(status) => set({ status })} style={{ width: 120 }}
            options={[{ value: '', label: '全部状态' }, { value: 'sent', label: '已发送' }, { value: 'failed', label: '失败' }, { value: 'logged', label: '本地文件' }]} />
          <Select value={query.kind} onChange={(kind) => set({ kind })} style={{ width: 140 }}
            options={[{ value: '', label: '全部类型' }, ...(data?.kinds || []).map((k) => ({ value: k, label: KINDS[k] || k }))]} />
          <Input.Search placeholder="收件邮箱" allowClear onSearch={(q) => set({ q })} style={{ width: 220 }} />
        </Space>
        <Typography.Text type="secondary">只记录收件人、主题和结果，不保存邮件正文。<Button type="link" size="small" onClick={() => navigate('/admin/settings?tab=mail')}>邮件设置</Button></Typography.Text>
      </Space>
      <Table rowKey="id" loading={loading} dataSource={data?.items || []} scroll={{ x: 800 }}
        pagination={{ current: query.page, pageSize: query.per, total: data?.total, showTotal: (t) => `共 ${fmtNum(t)} 封`, onChange: (page) => setQuery({ ...query, page }) }}
        columns={[
          { title: '时间', dataIndex: 'created_at', width: 170, render: fmtDate },
          { title: '类型', dataIndex: 'kind', width: 120, render: (k) => KINDS[k] || k || '—' },
          { title: '收件人', dataIndex: 'to_address', width: 240, ellipsis: true },
          { title: '主题', dataIndex: 'subject', ellipsis: true },
          { title: '结果', width: 110, render: (_, r) => (r.error ? <Tooltip title={r.error}>{STATUS[r.status]}</Tooltip> : STATUS[r.status]) },
        ]} />
    </Card>
  );
}
