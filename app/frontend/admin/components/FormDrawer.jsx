import React, { useEffect, useState } from 'react';
import { Button, Drawer, Form, Space } from 'antd';

// Drawer with a form: fills `initial` when opened, calls onSubmit(values) on save.
export default function FormDrawer({ title, open, initial, onClose, onSubmit, width = 640, children }) {
  const [form] = Form.useForm();
  const [saving, setSaving] = useState(false);

  useEffect(() => {
    if (!open) return;
    form.resetFields();
    form.setFieldsValue(initial || {});
  }, [open, initial]);

  const save = async () => {
    const values = await form.validateFields();
    setSaving(true);
    try { await onSubmit(values); } finally { setSaving(false); }
  };

  return (
    <Drawer title={title} width={width} open={open} onClose={onClose} destroyOnHidden
      extra={<Space><Button onClick={onClose}>取消</Button><Button type="primary" loading={saving} onClick={save}>保存</Button></Space>}>
      <Form form={form} layout="vertical" requiredMark="optional">{children}</Form>
    </Drawer>
  );
}
