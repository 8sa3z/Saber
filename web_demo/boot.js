// تشغيل النسخة التجريبية: قاعدة البيانات داخل المتصفح ثم التطبيق
import { startDatabase, resetDatabase, handle, DEMO_HOST, FakeRealtimeSocket } from './server.js';

const overlay = document.getElementById('demo-loading');
const status = document.getElementById('demo-status');
const setStatus = (t) => { if (status) status.textContent = t; };

// توجيه طلبات التطبيق إلى الخادم المحلي بدل الإنترنت
const realFetch = window.fetch.bind(window);
window.fetch = (input, init) => {
  const url = typeof input === 'string' ? input : input instanceof URL ? input.href : input.url;
  if (url && url.startsWith(DEMO_HOST)) {
    const req = input instanceof Request && !init ? input : new Request(url, init);
    return handle(req);
  }
  return realFetch(input, init);
};
// Flutter يحمّل الصور عبر XMLHttpRequest، فنوجهه أيضاً للخادم المحلي
const X = XMLHttpRequest.prototype;
const orig = { open: X.open, send: X.send, setRequestHeader: X.setRequestHeader, getResponseHeader: X.getResponseHeader, getAllResponseHeaders: X.getAllResponseHeaders };
X.open = function (method, url, ...rest) {
  if (String(url).startsWith(DEMO_HOST)) { this._demo = { method, url: String(url), headers: {} }; return; }
  this._demo = null;
  return orig.open.call(this, method, url, ...rest);
};
X.setRequestHeader = function (k, v) { if (this._demo) { this._demo.headers[k] = v; return; } return orig.setRequestHeader.call(this, k, v); };
X.getResponseHeader = function (k) { return this._demo ? (this._demoRes?.headers.get(k) ?? null) : orig.getResponseHeader.call(this, k); };
X.getAllResponseHeaders = function () {
  if (!this._demo) return orig.getAllResponseHeaders.call(this);
  return [...(this._demoRes?.headers ?? [])].map(([k, v]) => `${k}: ${v}`).join('\r\n');
};
X.send = function (body) {
  if (!this._demo) return orig.send.call(this, body);
  const d = this._demo;
  const fire = (type) => { const ev = new ProgressEvent(type); this.dispatchEvent(ev); const h = this['on' + type]; if (typeof h === 'function') h.call(this, ev); };
  handle(new Request(d.url, { method: d.method, headers: d.headers, body: ['GET', 'HEAD'].includes(d.method) ? undefined : body }))
    .then(async (res) => {
      const buf = await res.arrayBuffer();
      this._demoRes = res;
      const text = () => new TextDecoder().decode(buf);
      const response = this.responseType === 'arraybuffer' ? buf : this.responseType === 'blob' ? new Blob([buf]) : this.responseType === 'json' ? JSON.parse(text() || 'null') : text();
      const props = { status: res.status, statusText: res.statusText, readyState: 4, response, responseURL: d.url };
      if (!this.responseType || this.responseType === 'text') props.responseText = text();
      for (const [k, v] of Object.entries(props)) Object.defineProperty(this, k, { value: v, configurable: true });
      fire('readystatechange'); fire('load'); fire('loadend');
    })
    .catch(() => { Object.defineProperty(this, 'status', { value: 0, configurable: true }); fire('error'); fire('loadend'); });
};

const RealWebSocket = window.WebSocket;
window.WebSocket = function (url, protocols) {
  if (String(url).startsWith(DEMO_HOST.replace('https', 'wss'))) return new FakeRealtimeSocket(url);
  return new RealWebSocket(url, protocols);
};
Object.assign(window.WebSocket, { CONNECTING: 0, OPEN: 1, CLOSING: 2, CLOSED: 3 });

function demoBar() {
  const bar = document.getElementById('demo-bar');
  bar.hidden = false;
  document.getElementById('demo-toggle').addEventListener('click', () => {
    const panel = document.getElementById('demo-panel');
    panel.hidden = !panel.hidden;
  });
  const confirmBox = document.getElementById('demo-confirm');
  document.getElementById('demo-reset').addEventListener('click', () => { confirmBox.hidden = false; });
  document.getElementById('demo-reset-no').addEventListener('click', () => { confirmBox.hidden = true; });
  document.getElementById('demo-reset-yes').addEventListener('click', async () => {
    confirmBox.textContent = 'جارٍ إعادة الضبط…';
    try { localStorage.clear(); } catch (_) {}
    await resetDatabase();
    location.reload();
  });
  for (const b of document.querySelectorAll('[data-copy]')) {
    b.addEventListener('click', () => {
      navigator.clipboard?.writeText(b.dataset.copy).then(() => { b.dataset.done = '1'; setTimeout(() => delete b.dataset.done, 1200); }, () => {});
    });
  }
}

try {
  await startDatabase(setStatus);
  demoBar();
  const s = document.createElement('script');
  s.src = 'flutter_bootstrap.js';
  s.async = true;
  document.body.appendChild(s);
  // إخفاء شاشة التحميل عند ظهور التطبيق
  const watch = setInterval(() => {
    if (document.querySelector('flutter-view, flt-glass-pane')) {
      clearInterval(watch);
      setTimeout(() => overlay?.remove(), 600);
    }
  }, 200);
} catch (e) {
  console.error(e);
  setStatus('تعذر تشغيل النسخة التجريبية: ' + (e?.message || e));
}
