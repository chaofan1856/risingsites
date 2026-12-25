// Covers are drawn here, in the console's browser (cover.js), and uploaded.
import { api } from './api';
import { drawCover } from './cover';

export async function makeCover(id) {
  const data = await api(`/articles/${id}/cover`);
  await document.fonts?.ready;
  return api(`/articles/${id}/cover`, { method: 'POST', body: { image: drawCover(data) } });
}

// Share pictures of a monthly report page, one per language.
export async function reportCovers(month = 'latest') {
  const data = await api(`/reports/${month}/cover`);
  await document.fonts?.ready;
  for (const d of data.locales) await api(`/reports/${month}/cover`, { method: 'POST', body: { locale: d.locale, image: drawCover(d) } });
  return data.month;
}

// Draws whatever is missing or shows an older title. Returns how many were made.
let busy = false;
const failed = new Set(); // not again until the console is reloaded
export async function drawMissing() {
  if (busy) return 0;
  busy = true;
  let made = 0;
  const attempt = async (key, draw, count) => {
    if (failed.has(key)) return;
    try { await draw(); made += count; } catch { failed.add(key); }
  };
  try {
    const due = await api('/articles/covers_due');
    for (const id of due.articles) await attempt(id, () => makeCover(id), 1);
    if (due.report) await attempt(due.report, () => reportCovers(due.report), 6);
  } catch { /* signed out or offline: next time */ } finally { busy = false; }
  return made;
}
