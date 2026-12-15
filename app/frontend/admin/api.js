// Thin fetch wrapper for /admin/api: JSON in/out, CSRF token, sign-in handling.
let csrf = document.querySelector('meta[name="csrf-token"]')?.content;
let onUnauthorized = () => {};

export const setCsrf = (token) => { if (token) csrf = token; };
export const setUnauthorizedHandler = (fn) => { onUnauthorized = fn; };

export class ApiError extends Error {
  constructor(message, status, data) {
    super(message);
    this.status = status;
    this.data = data;
  }
}

export async function api(path, { method = 'GET', body, query } = {}) {
  let url = `/admin/api${path}`;
  if (query) {
    const q = new URLSearchParams(Object.entries(query).filter(([, v]) => v !== undefined && v !== null && v !== ''));
    if ([...q].length) url += `?${q}`;
  }
  const res = await fetch(url, {
    method,
    credentials: 'same-origin',
    headers: { Accept: 'application/json', 'X-CSRF-Token': csrf, ...(body ? { 'Content-Type': 'application/json' } : {}) },
    body: body ? JSON.stringify(body) : undefined,
  });
  if (res.status === 204) return null;
  const data = await res.json().catch(() => ({}));
  if (res.status === 401 && !path.startsWith('/session')) onUnauthorized();
  if (!res.ok) throw new ApiError(data.error || `请求失败（${res.status}）`, res.status, data);
  return data;
}
