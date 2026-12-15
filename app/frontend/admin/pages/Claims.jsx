import React, { useState } from 'react';
import { Button, Card, Empty, Popconfirm, Segmented, Space, Table, Tag, Typography } from 'antd';
import { CheckOutlined, ExportOutlined, UndoOutlined } from '@ant-design/icons';
import { api } from '../api';
import { fmtDate, fmtNum, siteUrl, useAction, useApi, useRouter } from '../shared';

const PROOF = { dns: 'DNS 记录', file: '验证文件', meta: '网页标签' };

export default function Claims() {
  const [query, setQuery] = useState({ filter: 'open', page: 1, per: 50 });
  const [data, loading, reload] = useApi('/claims', query);
  const { reloadBadges } = useRouter();
  const act = useAction();
  const after = () => { reload(); reloadBadges(); };

  const setDone = async (r, done) => { if (await act(() => api(`/claims/${r.id}`, { method: 'PATCH', body: { done } }), done ? '已标记为处理完' : '已改回待处理')) after(); };
  const revoke = async (r) => { if (await act(() => api(`/claims/${r.id}`, { method: 'DELETE' }), '已撤销认领')) after(); };

  return (
    <Card>
      <Space style={{ marginBottom: 16, width: '100%', justifyContent: 'space-between' }} wrap>
        <Segmented value={query.filter} onChange={(filter) => setQuery({ ...query, filter, page: 1 })}
          options={[{ value: 'open', label: '待处理反馈' }, { value: 'feedback', label: '全部反馈' }, { value: 'all', label: '全部认领' }]} />
        <Typography.Text type="secondary">站长验证网站所有权后可以修改名称、简介和分类，并给我们留言。</Typography.Text>
      </Space>
      <Table rowKey="id" loading={loading} dataSource={data?.items || []} scroll={{ x: 900 }}
        locale={{ emptyText: <Empty description={query.filter === 'open' ? '没有待处理的反馈' : '还没有记录'} /> }}
        pagination={{ current: query.page, pageSize: query.per, total: data?.total, showTotal: (t) => `共 ${fmtNum(t)} 条`, onChange: (page) => setQuery({ ...query, page }) }}
        columns={[
          { title: '网站', width: 220, render: (_, r) => (
            <div>
              <Typography.Text strong>{r.name || r.domain}</Typography.Text>
              <div><a href={siteUrl(r.domain)} target="_blank" rel="noreferrer" style={{ fontSize: 12 }}>{r.domain} <ExportOutlined /></a></div>
            </div>
          ) },
          { title: '验证方式', width: 150, render: (_, r) => <Space direction="vertical" size={0}><Tag>{PROOF[r.verified_by] || r.verified_by}</Tag><Typography.Text type="secondary" style={{ fontSize: 12 }}>{fmtDate(r.verified_at)}</Typography.Text></Space> },
          { title: '站长反馈', render: (_, r) => (r.feedback
            ? <div><Typography.Paragraph style={{ whiteSpace: 'pre-wrap', marginBottom: 4 }} ellipsis={{ rows: 3, expandable: true, symbol: '展开' }}>{r.feedback}</Typography.Paragraph>
                <Typography.Text type="secondary" style={{ fontSize: 12 }}>{fmtDate(r.feedback_at)}</Typography.Text></div>
            : <Typography.Text type="secondary">—</Typography.Text>) },
          { title: '状态', width: 100, render: (_, r) => (!r.feedback ? null : r.feedback_done_at ? <Tag color="green">已处理</Tag> : <Tag color="orange">待处理</Tag>) },
          { title: '操作', width: 200, render: (_, r) => (
            <Space size={4}>
              {r.feedback && (r.feedback_done_at
                ? <Button size="small" icon={<UndoOutlined />} onClick={() => setDone(r, false)}>改回待处理</Button>
                : <Button size="small" type="primary" icon={<CheckOutlined />} onClick={() => setDone(r, true)}>处理完</Button>)}
              <Popconfirm title="撤销这个认领？" description="站长的私密链接会失效，网站信息保留。" onConfirm={() => revoke(r)}>
                <Button size="small" danger type="text">撤销</Button>
              </Popconfirm>
            </Space>
          ) },
        ]} />
    </Card>
  );
}
