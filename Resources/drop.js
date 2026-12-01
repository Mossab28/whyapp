// Glisser-deposer de fichiers : WhatsApp Web, sous WebKit, allume et eteint sa zone « deposer ici » en boucle
// pendant le glisser. On prend la main sur les glisser de fichiers : une zone stable, puis les fichiers
// sont remis a WhatsApp comme un collage (le meme chemin qu'une capture collee avec Cmd+V).
(() => {
  if (window.__wtDrop) return;
  window.__wtDrop = true;

  const fr = /^fr\b/i.test(navigator.language || '');
  const T = fr
    ? { drop: 'Dépose pour envoyer', none: 'Ouvre une discussion pour envoyer un fichier' }
    : { drop: 'Drop to send', none: 'Open a chat to send a file' };
  const log = m => { try { window.webkit.messageHandlers.wtLog.postMessage(String(m)); } catch {} };

  const hasFiles = e => !!e.dataTransfer && [...(e.dataTransfer.types || [])].includes('Files');
  const composer = () => document.querySelector('#main footer [contenteditable="true"]');

  let depth = 0;
  let overlay = null;
  let safety = 0;

  function show() {
    if (!overlay) {
      overlay = document.createElement('div');
      overlay.className = 'wt-drop';
      overlay.innerHTML = '<div class="wt-drop-card"><svg viewBox="0 0 24 24" width="34" height="34" aria-hidden="true"><path fill="currentColor" d="M12 3a1 1 0 0 1 1 1v9.59l3.3-3.3a1 1 0 1 1 1.4 1.42l-5 5a1 1 0 0 1-1.4 0l-5-5a1 1 0 1 1 1.4-1.42l3.3 3.3V4a1 1 0 0 1 1-1zM5 19h14a1 1 0 1 1 0 2H5a1 1 0 1 1 0-2z"/></svg><span></span></div>';
      document.body.appendChild(overlay);
    }
    const main = document.getElementById('main');
    const r = (main || document.body).getBoundingClientRect();
    Object.assign(overlay.style, { left: `${r.left}px`, top: `${r.top}px`, width: `${r.width}px`, height: `${r.height}px` });
    overlay.classList.toggle('wt-drop-none', !composer());
    overlay.querySelector('span').textContent = composer() ? T.drop : T.none;
    overlay.classList.add('wt-on');
    clearTimeout(safety);
    // WebKit n'envoie pas toujours de dragleave en sortant de la fenetre : on range la zone d'elle-meme.
    safety = setTimeout(hide, 4000);
  }

  function hide() {
    depth = 0;
    clearTimeout(safety);
    if (overlay) overlay.classList.remove('wt-on');
  }

  function deliver(files) {
    const ed = composer();
    if (!files.length || !ed) return;
    const dt = new DataTransfer();
    for (const f of files) dt.items.add(f);
    ed.focus();
    const paste = new ClipboardEvent('paste', { clipboardData: dt, bubbles: true, cancelable: true });
    ed.dispatchEvent(paste);
    if (paste.defaultPrevented) return;
    // Repli : le champ fichier du trombone.
    const input = document.querySelector('#main input[type=file], footer input[type=file], input[type=file][accept="*"]');
    if (!input) return log('depot : aucun chemin pour remettre le fichier');
    input.files = dt.files;
    input.dispatchEvent(new Event('change', { bubbles: true }));
  }

  const own = e => {
    e.preventDefault();
    e.stopImmediatePropagation();
  };

  window.addEventListener('dragenter', e => {
    if (!hasFiles(e)) return;
    own(e);
    depth++;
    show();
  }, true);

  window.addEventListener('dragover', e => {
    if (!hasFiles(e)) return;
    own(e);
    e.dataTransfer.dropEffect = composer() ? 'copy' : 'none';
    show();
  }, true);

  window.addEventListener('dragleave', e => {
    if (!hasFiles(e)) return;
    e.stopImmediatePropagation();
    depth = Math.max(0, depth - 1);
    const out = e.clientX <= 0 || e.clientY <= 0 || e.clientX >= innerWidth || e.clientY >= innerHeight;
    if (depth === 0 || out) hide();
  }, true);

  window.addEventListener('drop', e => {
    if (!hasFiles(e)) return;
    own(e);
    hide();
    deliver([...e.dataTransfer.files]);
  }, true);

  window.addEventListener('dragend', hide, true);
  window.addEventListener('blur', hide);
})();
