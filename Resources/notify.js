// Les notifications de WhatsApp Web passent par macOS (WebKit n'en fournit pas aux apps).
(() => {
  const handlers = new Map();
  const prefix = Math.random().toString(36).slice(2, 8);
  let seq = 0;
  const post = msg => { try { window.webkit.messageHandlers.wtNotify.postMessage(msg); } catch {} };

  class WTNotification extends EventTarget {
    constructor(title, options = {}) {
      super();
      this.title = String(title);
      this.body = String(options.body || '');
      this.tag = String(options.tag || '');
      this.icon = options.icon || '';
      this.data = options.data;
      this.onclick = this.onclose = this.onshow = this.onerror = null;
      this._id = `${prefix}-${++seq}`;
      handlers.set(this._id, this);
      post({ id: this._id, title: this.title, body: this.body });
    }
    close() {
      handlers.delete(this._id);
      post({ close: this._id });
    }
    static get permission() { return 'granted'; }
    static requestPermission(cb) {
      if (typeof cb === 'function') cb('granted');
      return Promise.resolve('granted');
    }
  }

  window.__wtNotifClick = id => {
    const n = handlers.get(id);
    if (!n) return;
    const ev = new Event('click');
    if (typeof n.onclick === 'function') n.onclick(ev);
    n.dispatchEvent(ev);
  };
  Object.defineProperty(window, 'Notification', { value: WTNotification, configurable: true, writable: true });
})();
