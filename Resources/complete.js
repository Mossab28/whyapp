// Autocompletion : une suite en gris apres le curseur, Tab pour l'accepter, Echap pour la cacher.
// Elle apprend de tes propres messages (ceux charges dans WhatsApp, ceux que tu envoies, d'ici ou du
// telephone) et les garde sur le Mac (voir Style.swift). Rien ne part sur un serveur.
(() => {
  if (window.__wtComplete) return;
  window.__wtComplete = true;

  const log = m => { try { window.webkit.messageHandlers.wtLog.postMessage(String(m)); } catch {} };
  const native = msg => window.webkit.messageHandlers.wtStyle.postMessage(msg);

  // ---------- le modele : des suites de « morceaux » (un mot et ce qui le suit, ponctuation et espace) ----------
  // On garde ta facon d'ecrire telle quelle : « dis ! » et « dis! » sont deux morceaux differents.
  const END = '\u0003';
  const key = c => c.trim().toLowerCase();
  const texts = new Map();   // id du message -> texte
  let next1 = new Map(), next2 = new Map(), uni = new Map(), whole = new Map();

  const chunksOf = t => (t.match(/\S+\s*/g) || []).map(c => c.replace(/\s+$/, s => (s.includes('\n') ? '\n' : ' ')));
  const bump = (map, k, v) => {
    let m = map.get(k);
    if (!m) map.set(k, (m = new Map()));
    m.set(v, (m.get(v) || 0) + 1);
  };

  function learn(text) {
    const t = String(text || '').trim();
    if (!t || t.length > 600 || /^https?:\/\/\S+$/.test(t)) return;
    const ch = chunksOf(t);
    let p2 = '', p1 = '^';
    ch.forEach((c, i) => {
      const k = key(c);
      bump(next1, p1, c);
      if (p2) bump(next2, p2 + '\u0001' + p1, c);
      bump(uni, k.slice(0, 1), c);
      p2 = p1;
      p1 = k;
      if (i === ch.length - 1) {
        bump(next1, p1, END);
        if (p2) bump(next2, p2 + '\u0001' + p1, END);
      }
    });
    const w = t.toLowerCase();
    const e = whole.get(w);
    if (e) e.n++;
    else whole.set(w, { text: t, n: 1 });
  }

  function add(id, text) {
    if (!id || texts.has(id) || typeof text !== 'string' || !text.trim()) return false;
    texts.set(id, text);
    learn(text);
    return true;
  }

  // ---------- les suggestions ----------
  const best = (m, filter) => {
    let top = null, n = 0, total = 0;
    for (const [c, k] of m) {
      if (filter && !filter(c)) continue;
      total += k;
      if (k > n) { n = k; top = c; }
    }
    return top ? { c: top, n, p: n / total } : null;
  };

  function suggest(before) {
    if (!before.trim() || before.length > 400) return '';
    const lower = before.toLowerCase();

    // 1. Un message que tu envoies souvent, dont tu as tape le debut.
    if (before.length >= 3) {
      let hit = null;
      for (const [w, e] of whole) if (e.n >= 2 && w.length > lower.length && w.startsWith(lower) && (!hit || e.n > hit.n)) hit = e;
      if (hit) return hit.text.slice(before.length);
    }

    const ch = chunksOf(before);
    const partial = /\s$/.test(before) ? '' : ch.pop() || '';
    const ctx = ch.map(key);
    let p1 = ctx.length ? ctx[ctx.length - 1] : '^';
    let p2 = ctx.length > 1 ? ctx[ctx.length - 2] : ctx.length === 1 ? '^' : '';
    let out = '';

    // 2. Finir le mot en cours, ou proposer le mot suivant si on est sur d'en avoir un.
    const pk = partial.toLowerCase();
    const fits = c => c !== END && c.toLowerCase().startsWith(pk) && c.trim().toLowerCase() !== pk;
    const pick = () => {
      const tri = p2 && next2.get(p2 + '\u0001' + p1);
      const bi = next1.get(p1);
      if (partial) {
        // le mot tape est deja un mot entier ici (« je te ») : on ne le transforme pas en « temps »,
        // on passe a la suite
        const ctxDist = tri || bi;
        const exact = ctxDist && best(ctxDist, c => c !== END && key(c) === pk);
        const a = (tri && best(tri, fits)) || (bi && best(bi, fits));
        if (exact && (!a || exact.n >= a.n)) return exact.c;
        if (a && (a.n >= 2 || partial.length >= 3)) return a.c;
        if (partial.length < 2) return null;
        const u = uni.get(pk.slice(0, 1));
        const b = u && best(u, fits);
        return b && b.n >= 3 ? b.c : null;
      }
      const a = (tri && best(tri)) || (bi && best(bi));
      return a && a.c !== END && a.n >= 2 && a.p >= 0.4 ? a.c : null;
    };
    const first = pick();
    if (!first) return '';
    out = first.slice(partial.length);
    p2 = p1;
    p1 = key(first);

    // 3. Continuer tant que la suite est nette chez toi (jusqu'a quatre morceaux).
    for (let i = 0; i < 4 && !/\n$/.test(out) && out.length < 60; i++) {
      const m = next2.get(p2 + '\u0001' + p1) || next1.get(p1);
      const a = m && best(m);
      if (!a || a.c === END || a.n < 2 || a.p < 0.5) break;
      out += a.c;
      p2 = p1;
      p1 = key(a.c);
    }
    return out.replace(/\n$/, '');
  }

  // ---------- l'affichage dans la zone de saisie ----------
  const ghost = document.createElement('span');
  ghost.className = 'wt-ghost';
  ghost.setAttribute('aria-hidden', 'true');
  let current = '';
  let editor = null;

  const composer = () => document.querySelector('#main footer [contenteditable="true"]');

  function caretInfo(ed) {
    const sel = getSelection();
    if (!sel.rangeCount || !sel.isCollapsed || !ed.contains(sel.anchorNode)) return null;
    const r = sel.getRangeAt(0);
    const head = document.createRange();
    head.selectNodeContents(ed);
    head.setEnd(r.endContainer, r.endOffset);
    const tail = document.createRange();
    tail.selectNodeContents(ed);
    tail.setStart(r.endContainer, r.endOffset);
    if (tail.toString().replace(/​/g, '').trim()) return null;   // on ne propose qu'en fin de texte
    let rect = r.getClientRects()[0];
    if (!rect || !rect.height) {
      // curseur pose sur un element (pas dans un texte) : on se cale sur le dernier caractere ecrit,
      // sans toucher au DOM de l'editeur
      const walk = document.createTreeWalker(ed, NodeFilter.SHOW_TEXT);
      let last = null;
      while (walk.nextNode()) if (walk.currentNode.length) last = walk.currentNode;
      if (!last) return null;
      const c = document.createRange();
      c.setStart(last, last.length - 1);
      c.setEnd(last, last.length);
      const b = c.getBoundingClientRect();
      rect = { right: b.right, top: b.top, height: b.height };
    }
    return { before: head.toString().replace(/​/g, ''), rect };
  }

  function hide() {
    current = '';
    ghost.remove();
  }

  function update() {
    const ed = composer();
    if (!ed || document.activeElement !== ed) return hide();
    const info = caretInfo(ed);
    if (!info) return hide();
    const s = suggest(info.before);
    if (!s.trim()) return hide();
    const box = ed.getBoundingClientRect();
    const room = box.right - info.rect.right - 4;
    if (room < 24) return hide();
    const cs = getComputedStyle(ed);
    current = s;
    editor = ed;
    ghost.textContent = s;
    Object.assign(ghost.style, {
      left: `${info.rect.right}px`,
      top: `${info.rect.top + info.rect.height / 2}px`,
      maxWidth: `${room}px`,
      font: cs.font,
      fontFamily: cs.fontFamily,
      fontSize: cs.fontSize,
      fontWeight: cs.fontWeight,
      letterSpacing: cs.letterSpacing,
    });
    if (!ghost.isConnected) document.body.appendChild(ghost);
  }

  let tick = 0;
  const later = () => { clearTimeout(tick); tick = setTimeout(update, 12); };

  // Une liste de WhatsApp ouverte au-dessus de la saisie (mentions @, emojis :) garde la main sur Tab.
  function whatsappList() {
    const main = document.getElementById('main');
    if (!main) return false;
    const m = main.getBoundingClientRect();
    return [...document.querySelectorAll('[role="listbox"], [role="option"]')].some(el => {
      if (!el.offsetParent || el.closest('#pane-side')) return false;
      const r = el.getBoundingClientRect();
      return r.width && r.left < m.right && r.right > m.left && r.top < m.bottom && r.bottom > m.top;
    });
  }

  document.addEventListener('keydown', e => {
    if (e.key !== 'Tab' && e.key !== 'Escape') return;
    const ed = composer();
    if (!ed || e.target !== ed || e.isComposing) return;
    if (e.key === 'Escape') {
      if (!current) return;
      e.preventDefault();
      e.stopImmediatePropagation();
      return hide();
    }
    if (e.shiftKey || e.altKey || e.ctrlKey || e.metaKey) return;
    // Suggestion recalculee a l'instant de la frappe : deux Tab rapides ne tombent plus dans le vide.
    clearTimeout(tick);
    update();
    if (!current && whatsappList()) {
      // WhatsApp s'en sert peut-etre pour choisir dans sa liste ; si la touche fait quand meme sortir
      // le curseur de la saisie (vers le bouton d'envoi), on l'y remet aussitot.
      setTimeout(() => {
        const ae = document.activeElement;
        if (ed.isConnected && ae !== ed && !ed.contains(ae)) ed.focus();
      }, 0);
      return;
    }
    // Dans la zone de saisie, Tab ne quitte jamais le texte : sans suggestion, il ne fait rien
    // (avant, il sautait au bouton suivant, celui d'envoi).
    e.preventDefault();
    e.stopImmediatePropagation();
    if (!current || e.repeat) return;
    const s = current;
    hide();
    document.execCommand('insertText', false, s);
    later();
  }, true);
  for (const ev of ['input', 'selectionchange', 'focusin', 'focusout', 'compositionend']) document.addEventListener(ev, later, true);
  window.addEventListener('resize', later);
  document.addEventListener('scroll', later, true);

  // ---------- l'apprentissage ----------
  let Msg = null;
  const pending = [];
  let flushT = 0;
  const flush = () => {
    flushT = 0;
    while (pending.length) native({ add: pending.splice(0, 2000) }).catch(() => {});
  };
  function take(m) {
    if (!m || !m.id || !m.id.fromMe || m.type !== 'chat' || typeof m.body !== 'string') return;
    if (add(m.id.id, m.body)) {
      pending.push([m.id.id, m.body]);
      if (!flushT) flushT = setTimeout(flush, 3000);
    }
  }

  // Premiers lancements : la recherche locale de WhatsApp relit ton historique (dechiffre, sans rien marquer
  // comme lu) ; on y prend tes messages qui contiennent des mots courants, par petits paquets (une grosse
  // recherche fait monter la page a plus d'un Go et macOS la tue). L'avancement est note AVANT chaque mot :
  // si la page tombe, on reprend au mot suivant, jamais en boucle. Ensuite on apprend au fil de l'eau.
  const SEED = ['je', 'ok', 'tu', 'de', 'pas', 'on', 'oui', 'non', 'mais', 'merci', "c'est", 'ça', 'bien', 'bon', 'trop',
    'frère', 'wesh', 'mdr', 'grave', 'vas-y', 'demain', 'moi', 'toi', 'vous', 'the', 'you', 'to', 'it', 'and', 'yes', 'hello', 'top'];
  async function seed(from) {
    phase = 'relecture';
    let F = null;
    try { F = window.require('WAWebDBMessageFindLocal'); } catch {}
    if (!F || !F.msgFindSearch) return log('style : recherche locale introuvable');
    const before = texts.size;
    for (let i = from; i < SEED.length; i++) {
      try { await native({ seedAt: i + 1 }); } catch { return; }
      try {
        const r = await F.msgFindSearch({ searchTerm: SEED[i], count: 300 });
        for (const m of (r && r.messages) || []) take(m);
      } catch {}
      flush();
      await new Promise(r => setTimeout(r, 1500));
    }
    phase = 'relu';
    log(`style : historique relu, ${texts.size - before} messages ajoutes`);
  }

  async function start() {
    let seedAt = 0;
    phase = 'lecture';
    try {
      const saved = await native({ load: true });
      for (const [id, t] of (saved && saved.texts) || []) add(id, t);
      seedAt = (saved && saved.seedAt) || 0;
    } catch (e) { log(`style : lecture impossible (${e})`); }
    phase = 'attente';
    const wait = setInterval(() => {
      try { Msg = window.require('WAWebCollections').Msg; } catch { Msg = null; }
      if (!Msg) return;
      clearInterval(wait);
      try {
        for (const m of Msg.getModelsArray()) take(m);
        if (typeof Msg.on === 'function') Msg.on('add', take);
      } catch (e) { log(`style : ${e}`); }
      phase = 'pret';
      log(`style : ${texts.size} messages appris`);
      if (seedAt < SEED.length) setTimeout(() => seed(seedAt), 15000);
    }, 2000);
  }
  start();
})();
