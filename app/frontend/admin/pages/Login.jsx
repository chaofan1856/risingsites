import React, { useState } from 'react';
import { Alert, Button, Card, Form, Input, Typography } from 'antd';
import { LockOutlined, UserOutlined } from '@ant-design/icons';
import { api } from '../api';
import { BRAND, BrandMark, Wordmark } from '../brand';

export default function Login({ configured, onDone }) {
  const [error, setError] = useState(null);
  const [loading, setLoading] = useState(false);

  const submit = async (values) => {
    setLoading(true);
    setError(null);
    try { onDone(await api('/session', { method: 'POST', body: values })); }
    catch (e) { setError(e.message); }
    finally { setLoading(false); }
  };

  return (
    <div style={{ minHeight: '100vh', display: 'grid', placeItems: 'center', padding: 24 }}>
      <div style={{ width: 380, maxWidth: '100%' }}>
        <div style={{ display: 'flex', alignItems: 'center', gap: 10, justifyContent: 'center', marginBottom: 8 }}><BrandMark size={36} /><Wordmark size={22} /></div>
        <Typography.Paragraph type="secondary" style={{ textAlign: 'center', marginBottom: 24 }}>{BRAND.tagline}</Typography.Paragraph>
        <Card>
          <Typography.Title level={4} style={{ marginTop: 0 }}>登录管理后台</Typography.Title>
          {!configured && <Alert type="warning" showIcon style={{ marginBottom: 16 }} message="服务器还没有设置管理员账号" description="请在服务器上设置环境变量 ADMIN_EMAIL 和 ADMIN_PASSWORD，然后重启。" />}
          {error && <Alert type="error" showIcon style={{ marginBottom: 16 }} message={error} />}
          <Form layout="vertical" onFinish={submit} requiredMark={false}>
            <Form.Item name="email" label="账号" rules={[{ required: true, message: '请输入账号' }]}>
              <Input prefix={<UserOutlined />} autoComplete="username" size="large" autoFocus />
            </Form.Item>
            <Form.Item name="password" label="密码" rules={[{ required: true, message: '请输入密码' }]}>
              <Input.Password prefix={<LockOutlined />} autoComplete="current-password" size="large" />
            </Form.Item>
            <Button type="primary" htmlType="submit" block size="large" loading={loading}>登录</Button>
          </Form>
        </Card>
      </div>
    </div>
  );
}
