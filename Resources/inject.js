// Couche de transcription : repere les vocaux (recus et envoyes), ajoute « Voir la transcription »
// sous le lecteur, recupere le son dechiffre et le fait transcrire par l'app.
(() => {
  if (window.__wtLoaded) return;
  window.__wtLoaded = true;

  const FR = {
    show: 'Voir la transcription',
    hide: 'Masquer la transcription',
    busy: 'Transcription…',
    empty: 'Aucune parole détectée',
    fail: 'Transcription indisponible',
    retry: 'Réessayer',
  };
  const EN = {
    show: 'View transcript',
    hide: 'Hide transcript',
    busy: 'Transcribing…',
    empty: 'No speech detected',
    fail: 'Transcript unavailable',
    retry: 'Try again',
  };
  const L = /^fr\b/i.test(navigator.language || '') ? FR : EN;

  const log = m => { try { window.webkit.messageHandlers.wtLog.postMessage(String(m)); } catch {} };

  // Etat de WhatsApp Web dans le journal de l'app (chargement, qr, pret) et premieres erreurs de page.
  let lastState = '';
  const stateTimer = setInterval(() => {
    const st = document.getElementById('pane-side') ? 'pret' : document.querySelector('canvas') ? 'qr' : 'chargement';
    if (st !== lastState) {
      lastState = st;
      log(`etat: ${st}`);
    }
    if (st === 'pret') clearInterval(stateTimer);
  }, 2000);
  let errors = 0;
  window.addEventListener('error', e => {
    if (errors++ < 5) log(`erreur page: ${e.message} (${(e.filename || '').split('/').pop()}:${e.lineno})`);
  });
  window.addEventListener('unhandledrejection', e => {
    if (errors++ < 5) log(`promesse rejetee: ${e.reason && e.reason.message ? e.reason.message : e.reason}`);
  });

  // id du message -> { text, open, busy, error }
  const state = new Map();
  let Msg = null;
  let DM = null;
  let index = new Map();
  let indexedAt = 0;

  function modules() {
    if (Msg && DM) return true;
    try {
      Msg = window.require('WAWebCollections').Msg;
      DM = window.require('WAWebDownloadManager').downloadManager;
    } catch {
      Msg = DM = null;
    }
    if (Msg && DM && !modules.ok) {
      modules.ok = true;
      log('modules prets');
    }
    return !!(Msg && DM);
  }

  function findMsg(id) {
    const hit = index.get(id);
    if (hit) return hit;
    const now = performance.now();
    if (now - indexedAt < 400) return null;
    indexedAt = now;
    index = new Map();
    for (const m of Msg.getModelsArray()) index.set(m.id.id, m);
    return index.get(id) || null;
  }

  // Telemetrie interne de WhatsApp : on lui passe un objet muet.
  const mute = new Proxy({}, { get: (_t, p) => (p === 'then' ? undefined : () => mute) });

  function audioOf(m) {
    return DM.downloadAndMaybeDecrypt({
      directPath: m.directPath,
      encFilehash: m.encFilehash,
      filehash: m.filehash,
      mediaKey: m.mediaKey,
      mediaKeyTimestamp: m.mediaKeyTimestamp,
      type: m.type,
      mimetype: m.mimetype,
      signal: new AbortController().signal,
      downloadQpl: mute,
    });
  }

  function toBase64(buf) {
    const bytes = new Uint8Array(buf);
    let s = '';
    for (let i = 0; i < bytes.length; i += 0x8000) s += String.fromCharCode.apply(null, bytes.subarray(i, i + 0x8000));
    return btoa(s);
  }

  async function run(id) {
    const s = state.get(id);
    const m = findMsg(id);
    if (!s || !m || s.busy) return;
    s.busy = true;
    s.error = false;
    renderAll(id);
    try {
      const audio = await audioOf(m);
      const res = await window.webkit.messageHandlers.wtTranscribe.postMessage({ audio: toBase64(audio) });
      s.text = (res && res.text) || '';
      s.open = true;
    } catch (err) {
      s.error = true;
      log(`echec transcription: ${err && err.message ? err.message : err}`);
    }
    s.busy = false;
    renderAll(id);
  }

  function onClick(e) {
    const btn = e.target.closest('[data-wt-action]');
    if (!btn) return;
    e.preventDefault();
    e.stopPropagation();
    const id = btn.closest('[data-wt-for]').getAttribute('data-wt-for');
    const s = state.get(id);
    if (!s || s.busy) return;
    if (s.text != null && !s.error) {
      s.open = !s.open;
      renderAll(id);
    } else {
      run(id);
    }
  }

  function build(id) {
    const box = document.createElement('div');
    box.className = 'wt-box';
    box.setAttribute('data-wt-for', id);
    box.innerHTML = '<div class="wt-text" dir="auto"></div><div class="wt-line"><button type="button" class="wt-link" data-wt-action></button></div>';
    box.addEventListener('click', onClick, true);
    box.addEventListener('mousedown', e => e.stopPropagation(), true);
    return box;
  }

  function render(box, s) {
    const text = box.querySelector('.wt-text');
    const link = box.querySelector('.wt-link');
    const shown = s.open && s.text != null && !s.error;
    box.classList.toggle('wt-open', shown);
    box.classList.toggle('wt-busy', !!s.busy);
    box.classList.toggle('wt-error', !!s.error);
    text.textContent = shown ? s.text || L.empty : '';
    text.classList.toggle('wt-muted', shown && !s.text);
    link.textContent = s.busy ? L.busy : s.error ? `${L.fail}. ${L.retry}` : shown ? L.hide : L.show;
    link.disabled = !!s.busy;
  }

  function renderAll(id) {
    const s = state.get(id);
    for (const box of document.querySelectorAll(`.wt-box[data-wt-for="${CSS.escape(id)}"]`)) render(box, s);
  }

  // Le lecteur et l'heure vivent dans le meme conteneur ; on s'insere juste apres le lecteur.
  function anchorOf(row) {
    const slider = row.querySelector('[role="slider"]');
    const meta = row.querySelector('[data-testid="msg-meta"]');
    if (!slider || !meta) return null;
    const holder = meta.parentElement && meta.parentElement.parentElement;
    if (!holder || !holder.contains(slider)) return null;
    let player = slider;
    while (player.parentElement && player.parentElement !== holder) player = player.parentElement;
    return player.parentElement === holder ? { player } : null;
  }

  // Sur un vocal, WhatsApp place l'heure sous la fin de l'onde (a 85 px du bord, a cause de l'avatar).
  // Avec notre ligne en bas de bulle, elle reprend sa place de message texte : au bord droit.
  function pinMeta(row) {
    const meta = row.querySelector('[data-testid="msg-meta"]');
    const wrap = meta && meta.parentElement;
    if (wrap && wrap.style.getPropertyValue('right') !== '10px') wrap.style.setProperty('right', '10px', 'important');
  }

  function scan() {
    scheduled = false;
    const main = document.getElementById('main');
    if (!main || !modules()) return;
    for (const row of main.querySelectorAll('[data-id]')) {
      const id = row.getAttribute('data-id');
      if (row.querySelector('.wt-box')) {
        pinMeta(row);
        continue;
      }
      if (row.getAttribute('data-wt-skip') === id) continue;
      const m = findMsg(id);
      if (!m) continue;
      if (m.type !== 'ptt') {
        row.setAttribute('data-wt-skip', id);
        continue;
      }
      const a = anchorOf(row);
      if (!a) continue;
      if (!state.has(id)) state.set(id, { text: null, open: false, busy: false, error: false });
      const box = build(id);
      render(box, state.get(id));
      a.player.after(box);
      pinMeta(row);
      if (!scan.first) {
        scan.first = true;
        log('premier vocal equipe');
      }
    }
  }

  // Une passe toutes les 150 ms au plus, et seulement quand la page change.
  let scheduled = false;
  const schedule = () => {
    if (!scheduled) {
      scheduled = true;
      setTimeout(scan, 150);
    }
  };
  new MutationObserver(schedule).observe(document.body, { childList: true, subtree: true });
  schedule();
})();
