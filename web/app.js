// pure-delivery page. The Lua side sends finished views (every text already in the player's language); this file only
// draws them and posts clicks back. Pieces: the courier panel, the offer card, the job HUD, notices, the progress bar,
// the [E] prompt, the location editor and its dialogs, and the sound effects (synthesized, nothing downloaded).

(() => {
  const $ = (id) => document.getElementById(id);
  const resource = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'pure-delivery';
  const inGame = typeof GetParentResourceName === 'function';

  function post(name, data) {
    if (!inGame) return Promise.resolve({ ok: true });
    return fetch(`https://${resource}/${name}`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json; charset=UTF-8' },
      body: JSON.stringify(data || {}),
    }).then((r) => r.json()).catch(() => ({ ok: false }));
  }

  function el(tag, cls, text) {
    const n = document.createElement(tag);
    if (cls) n.className = cls;
    if (text !== undefined && text !== null) n.textContent = String(text);
    return n;
  }

  function icon(id) {
    const ns = 'http://www.w3.org/2000/svg';
    const svg = document.createElementNS(ns, 'svg');
    const use = document.createElementNS(ns, 'use');
    use.setAttribute('href', `#${id}`);
    svg.append(use);
    return svg;
  }

  // shows a panel: unhide, then add `on` next frame so its transition runs
  function show(node) {
    clearTimeout(node._hide);
    node.hidden = false;
    requestAnimationFrame(() => requestAnimationFrame(() => node.classList.add('on')));
  }

  function hide(node, ms) {
    node.classList.remove('on');
    clearTimeout(node._hide);
    node._hide = setTimeout(() => { node.hidden = true; }, ms || 200);
  }

  // Sounds ---------------------------------------------------------------------------------------------------
  // Short sine / triangle notes, a soft attack and an exponential fade, through a low-pass. Each sound's `gain` is
  // balanced so they come out about equally loud; volume (Config.Sounds.volume) scales them all.

  const C5 = 523.25, D5 = 587.33, E5 = 659.25, G5 = 783.99, A5 = 880.0;
  const SOUNDS = {
    offer: { gain: 0.76, notes: [
      { t: 0.00, f: E5, dur: 0.34 }, { t: 0.00, f: E5 * 2, dur: 0.12, g: 0.12 },
      { t: 0.12, f: A5, dur: 0.44 }, { t: 0.12, f: A5 * 2, dur: 0.14, g: 0.12 },
    ] },
    accept: { gain: 1.0, notes: [{ t: 0.00, f: C5, dur: 0.20, type: 'triangle' }, { t: 0.07, f: G5, dur: 0.30, type: 'triangle' }] },
    decline: { gain: 1.2, notes: [{ t: 0.00, f: 493.88, to: 392.0, dur: 0.22, type: 'triangle' }] },
    miss: { gain: 1.0, notes: [{ t: 0.00, f: 440.0, dur: 0.18 }, { t: 0.10, f: 349.23, dur: 0.26 }] },
    pickup: { gain: 0.9, notes: [{ t: 0.00, f: D5, dur: 0.14, type: 'triangle' }, { t: 0.06, f: D5 * 2, dur: 0.30, type: 'triangle' }] },
    paid: { gain: 0.62, notes: [
      { t: 0.00, f: 1046.5, dur: 0.16 }, { t: 0.00, f: 2093.0, dur: 0.07, g: 0.10 },
      { t: 0.07, f: 1318.51, dur: 0.18 },
      { t: 0.14, f: 1567.98, dur: 0.44 }, { t: 0.14, f: 3135.96, dur: 0.12, g: 0.08 },
    ] },
    fail: { gain: 1.1, notes: [
      { t: 0.00, f: 349.23, dur: 0.16, type: 'triangle' }, { t: 0.00, f: 698.46, dur: 0.10, g: 0.12 },
      { t: 0.11, f: 261.63, dur: 0.26, type: 'triangle' }, { t: 0.11, f: 523.25, dur: 0.14, g: 0.12 },
    ] },
    signon: { gain: 0.8, notes: [{ t: 0.00, f: C5, dur: 0.24 }, { t: 0.09, f: E5, dur: 0.24 }, { t: 0.18, f: G5, dur: 0.38 }] },
    signoff: { gain: 0.8, notes: [{ t: 0.00, f: G5, dur: 0.24 }, { t: 0.09, f: E5, dur: 0.24 }, { t: 0.18, f: C5, dur: 0.38 }] },
    pause: { gain: 1.0, notes: [{ t: 0.00, f: E5, dur: 0.14 }, { t: 0.08, f: C5, dur: 0.24 }] },
    resume: { gain: 1.0, notes: [{ t: 0.00, f: C5, dur: 0.14 }, { t: 0.08, f: E5, dur: 0.24 }] },
  };

  function tone(c, out, at, n, level) {
    const osc = c.createOscillator();
    osc.type = n.type || 'sine';
    osc.frequency.setValueAtTime(n.f, at);
    if (n.to) osc.frequency.exponentialRampToValueAtTime(n.to, at + n.dur);
    const g = c.createGain();
    const peak = Math.max(0.0002, level * (n.g === undefined ? 0.5 : n.g));
    g.gain.setValueAtTime(0.0001, at);
    g.gain.exponentialRampToValueAtTime(peak, at + 0.006);
    g.gain.exponentialRampToValueAtTime(0.0001, at + n.dur);
    osc.connect(g);
    g.connect(out);
    osc.start(at);
    osc.stop(at + n.dur + 0.02);
  }

  function renderSound(c, name, volume) {
    const s = SOUNDS[name];
    const vol = Math.max(0, Math.min(1, Number(volume)));
    if (!s || !(vol > 0)) return;
    const lp = c.createBiquadFilter();
    lp.type = 'lowpass';
    lp.frequency.value = 4500;
    lp.Q.value = 0.5;
    lp.connect(c.destination);
    const at = c.currentTime + 0.02;
    s.notes.forEach((n) => tone(c, lp, at + n.t, n, vol * s.gain));
  }

  let audio = null;
  function playSound(name, volume) {
    if (!SOUNDS[name]) return;
    try {
      if (!audio) {
        const AC = window.AudioContext || window.webkitAudioContext;
        if (!AC) return;
        audio = new AC();
      }
      if (audio.state === 'suspended') audio.resume().then(() => renderSound(audio, name, volume)).catch(() => {});
      else renderSound(audio, name, volume);
    } catch (err) { /* no audio device */ }
  }

  // Stops (offer, HUD) ---------------------------------------------------------------------------------------

  function stopList(list, stops) {
    list.replaceChildren();
    (stops || []).forEach((s) => {
      const li = el('li', 'stop');
      let lead;
      if (typeof s.check === 'boolean') {
        lead = el('span', 'tick');
        if (s.check) li.classList.add('have');
      } else if (typeof s.n === 'string') {
        lead = el('span', 'qty', s.n);
      } else {
        lead = el('span', 'pin', s.n);
      }
      if (s.state === 'done') li.classList.add('done');
      if (s.state === 'next') li.classList.add('next');
      const text = el('span', 'stop-t', s.text);
      if (s.sub) { text.append(el('small', null, s.sub)); li.classList.add('two'); }
      li.append(lead, text, el('span', 'stop-v', s.value || ''));
      list.append(li);
    });
  }

  // Panel ----------------------------------------------------------------------------------------------------

  const board = $('board');
  let boardView = null;

  function renderBoard() {
    const v = boardView;
    if (!v) return;
    $('bEyebrow').textContent = v.eyebrow || '';
    $('bTitle').textContent = v.title || '';
    $('bClose').title = v.closeLabel || '';

    const stats = $('bStats');
    stats.replaceChildren();
    (v.stats || []).forEach((s) => {
      const t = el('div', 'tile');
      t.append(el('span', null, s.label), el('b', 'num', s.value));
      stats.append(t);
    });

    const hist = $('bHist');
    hist.replaceChildren();
    hist.hidden = !v.history;
    if (v.history) renderHistory(hist, v.history);

    $('bSection').textContent = v.sectionLabel || '';
    $('bSection').hidden = !v.sectionLabel;
    const rows = $('bRows');
    rows.replaceChildren();
    (v.cards || []).forEach((c) => {
      const row = el('div', 'row');
      const next = (c.tags || []).some((t) => t.warn);
      if (next) row.classList.add('sel');
      if (c.done) row.classList.add('done');
      const t = el('div', 'row-t');
      const b = el('b', null, c.title);
      (c.tags || []).forEach((tag) => b.append(el('span', 'tag', tag.text)));
      t.append(b, el('span', 'row-s', (c.meta || []).join(' · ')));
      row.append(t, el('em', null, c.pay || ''));
      rows.append(row);
    });
    $('bNote').textContent = (v.cards && v.cards.length) ? '' : (v.empty || '');

    const acts = $('bActs');
    acts.replaceChildren();
    (v.actions || []).forEach((a) => {
      const btn = el('button', a.main ? 'act pri' : (a.danger ? 'act red' : 'act'), a.label);
      btn.type = 'button';
      btn.addEventListener('click', () => post('action', { action: a.id }));
      acts.append(btn);
    });
  }

  $('bClose').addEventListener('click', () => post('action', { action: 'close' }));

  function renderHistory(box, h) {
    if (h.level) {
      const lv = el('div', 'lvl');
      const head = el('div', 'lvl-h');
      head.append(el('b', null, h.level.label), el('span', null, h.level.text));
      const track = el('div', 'track');
      const fill = el('i');
      fill.style.transform = `scaleX(${h.level.pct})`;
      track.append(fill);
      lv.append(head, track);
      box.append(lv);
    }
    if (h.chart && h.chart.length) {
      box.append(el('span', 'eyebrow', h.chartTitle));
      const chart = el('div', 'chart');
      h.chart.forEach((d) => {
        const c = el('div', 'bar-c');
        const bar = el('i');
        bar.style.transform = `scaleY(${Math.max(0.03, d.pct)})`;
        bar.title = d.value;
        c.append(bar, el('span', null, d.label));
        chart.append(c);
      });
      box.append(chart);
    }
    box.append(el('span', 'eyebrow', h.lastTitle));
    if (!h.rows || !h.rows.length) box.append(el('p', 'note', h.none));
    (h.rows || []).forEach((r) => {
      const row = el('div', 'row');
      const t = el('div', 'row-t');
      t.append(el('b', null, r.title));
      if (r.sub) t.append(el('span', 'row-s', r.sub));
      row.append(t, el('em', null, r.value));
      box.append(row);
    });
    if (h.leaders) {
      box.append(el('span', 'eyebrow', h.leadersTitle));
      h.leaders.forEach((r) => {
        const row = el('div', r.me ? 'row sel' : 'row');
        const t = el('div', 'row-t');
        t.append(el('b', null, r.name), el('span', 'row-s', r.sub));
        row.append(el('span', 'rank', r.rank), t, el('em', null, r.value));
        box.append(row);
      });
    }
  }

  // Shift summary ------------------------------------------------------------------------------------------
  let summaryTimer = null;
  function showSummary(d) {
    const box = $('summary');
    box.replaceChildren();
    box.append(el('h2', null, d.title));
    const tiles = el('div', 'tiles');
    (d.items || []).forEach((it) => {
      const t = el('div', 'tile');
      t.append(el('span', null, it.label), el('b', 'num', it.value));
      tiles.append(t);
    });
    box.append(tiles);
    show(box);
    clearTimeout(summaryTimer);
    summaryTimer = setTimeout(() => hide(box, 260), Math.max(3, Number(d.seconds) || 12) * 1000);
  }

  // Tutorial -----------------------------------------------------------------------------------------------
  function showTutorial(d) {
    const wrap = $('tutorial');
    const card = $('tutCard');
    let i = 0;
    const draw = () => {
      const st = d.steps[i];
      card.replaceChildren();
      const dots = el('div', 'tut-dots');
      d.steps.forEach((_, k) => dots.append(el('i', k === i ? 'on' : '')));
      const acts = el('div', 'acts');
      const last = i === d.steps.length - 1;
      const btn = el('button', 'act pri', last ? d.done : d.next);
      btn.type = 'button';
      btn.addEventListener('click', () => {
        if (last) { wrap.hidden = true; post('tutorialDone'); return; }
        i += 1;
        draw();
      });
      acts.append(btn);
      card.append(dots, el('h2', null, st.title), el('p', null, st.body), acts);
    };
    draw();
    wrap.hidden = false;
  }

  // Offer ----------------------------------------------------------------------------------------------------

  const offerEl = $('offer');
  let offer = null;
  let offerEnds = 0;
  let offerTimer = null;

  function offerTick() {
    if (!offer) return;
    const left = Math.max(0, (offerEnds - performance.now()) / 1000);
    $('oLeft').textContent = (offer.secondsFmt || '%d s').replace('%d', Math.ceil(left));
    if (left <= 0) clearInterval(offerTimer);
  }

  function showOffer(next) {
    clearInterval(offerTimer);
    offer = next;
    if (!next) { hide(offerEl, 220); return; }
    $('oIcon').replaceChildren(icon(next.kind === 'market' ? 'i-cart' : 'i-bag'));
    $('oEyebrow').textContent = next.tag ? `${next.eyebrow} · ${next.tag}` : (next.eyebrow || '');
    $('oTitle').textContent = next.title || '';
    const badges = $('oBadges');
    badges.replaceChildren();
    (next.badges || []).forEach((b) => badges.append(el('span', 'badge', b)));
    $('oMeta').textContent = (next.meta || []).join(' · ');
    $('oPayLabel').textContent = next.payLabel || '';
    $('oPay').textContent = next.pay || '';
    stopList($('oStops'), next.stops);
    $('oNote').textContent = next.note || '';
    $('oAcceptKey').textContent = next.accept ? next.accept.key : '';
    $('oAcceptLabel').textContent = next.accept ? next.accept.label : '';
    $('oDeclineKey').textContent = next.decline ? next.decline.key : '';
    $('oDeclineLabel').textContent = next.decline ? next.decline.label : '';

    const left = Math.max(0, Number(next.left) || 0);
    const windowS = Math.max(left, Number(next.window) || left || 1);
    offerEnds = performance.now() + left * 1000;
    const bar = $('oBar');
    bar.style.transition = 'none';
    bar.style.transform = `scaleX(${left / windowS})`;
    show(offerEl);
    requestAnimationFrame(() => requestAnimationFrame(() => {
      bar.style.transition = `transform ${left}s linear`;
      bar.style.transform = 'scaleX(0)';
    }));
    offerTick();
    offerTimer = setInterval(offerTick, 250);
  }

  // HUD ------------------------------------------------------------------------------------------------------

  const hudEl = $('hud');
  let hudData = null;
  let hudAt = 0;

  function clock(seconds) {
    const s = Math.max(0, Math.floor(seconds));
    return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`;
  }

  function hudLine(label, value, over) {
    const line = el('div', over ? 'h-line over' : 'h-line');
    line.append(el('span', null, label), el('b', null, value));
    return line;
  }

  function renderHud() {
    const h = hudData;
    if (!h) return;
    const since = (performance.now() - hudAt) / 1000;
    $('hTitle').textContent = h.title || '';
    $('hSub').textContent = h.sub || '';
    $('hStep').textContent = h.step || '';
    stopList($('hStops'), h.stops);
    const lines = $('hLines');
    lines.replaceChildren();
    (h.lines || []).forEach((l) => lines.append(hudLine(l.label, l.value)));
    if (h.timer) {
      const elapsed = h.timer.elapsed + since;
      lines.append(hudLine(h.timer.label, `${clock(elapsed)} / ${clock(h.timer.par)}`, elapsed > h.timer.par));
    }
    if (h.countdown) lines.append(hudLine(h.countdown.label, clock(h.countdown.left - since), h.countdown.left - since < 60));
    if (h.food) {
      const left = h.food.warmS - (h.food.elapsed + since);
      const word = left > h.food.warmS / 2 ? h.food.hot : (left > 0 ? h.food.warm : h.food.cold);
      lines.append(hudLine(h.food.label, left > 0 ? `${word} · ${clock(left)}` : word, left <= 0));
    }
    const warn = $('hWarn');
    warn.hidden = !h.warn;
    warn.textContent = h.warn || '';
  }

  function setHud(next) {
    hudData = next;
    hudAt = performance.now();
    if (!next) { hide(hudEl, 220); return; }
    renderHud();
    show(hudEl);
  }

  setInterval(() => { if (hudData && (hudData.timer || hudData.countdown || hudData.food)) renderHud(); }, 1000);

  // Notices --------------------------------------------------------------------------------------------------

  function toast(text, kind) {
    const box = $('toasts');
    const t = el('div', `toast ${kind || 'inform'}`);
    t.append(el('i'), el('span', null, text));
    box.prepend(t);
    while (box.children.length > 4) box.lastChild.remove();
    requestAnimationFrame(() => requestAnimationFrame(() => t.classList.add('on')));
    const ms = Math.min(9000, 3500 + String(text).length * 45);
    setTimeout(() => {
      t.classList.add('off');
      setTimeout(() => t.remove(), 200);
    }, ms);
  }

  // Progress and prompt --------------------------------------------------------------------------------------

  function setProgress(d) {
    const p = $('progress');
    const bar = $('pBar');
    if (!d.label) { p.hidden = true; return; }
    $('pLabel').textContent = d.label;
    $('pCancel').textContent = d.cancel || '';
    bar.style.transition = 'none';
    bar.style.transform = 'scaleX(0)';
    p.hidden = false;
    p.classList.remove('pop');
    void p.offsetWidth;
    p.classList.add('pop');
    requestAnimationFrame(() => requestAnimationFrame(() => {
      bar.style.transition = `transform ${Math.max(0, Number(d.duration) || 0)}ms linear`;
      bar.style.transform = 'scaleX(1)';
    }));
  }

  function setPrompt(d) {
    const p = $('prompt');
    if (!d.label) { p.hidden = true; return; }
    $('prKey').textContent = d.key || 'E';
    $('prLabel').textContent = d.label;
    if (p.hidden) {
      p.hidden = false;
      p.classList.remove('pop');
      void p.offsetWidth;
      p.classList.add('pop');
    }
  }

  // Dialogs --------------------------------------------------------------------------------------------------

  const modal = $('modal');
  let dialogDone = null;

  function closeDialog(result) {
    if (modal.hidden) return;
    modal.hidden = true;
    post('admin', { op: 'typing', on: false });
    const fn = dialogDone;
    dialogDone = null;
    if (fn) fn(result);
  }

  // { title, text, input: { label, value, placeholder }, ok, cancel, danger } -> Promise(value | true | null)
  function dialog(opts) {
    return new Promise((resolve) => {
      const d = $('dialog');
      d.replaceChildren();
      d.append(el('h2', null, opts.title));
      if (opts.text) d.append(el('p', null, opts.text));
      let input = null;
      if (opts.input) {
        const f = el('div', 'field');
        f.append(el('label', null, opts.input.label || ''));
        input = el(opts.input.area ? 'textarea' : 'input');
        if (!opts.input.area) { input.type = 'text'; input.maxLength = opts.input.max || 48; }
        input.value = opts.input.value || '';
        input.placeholder = opts.input.placeholder || '';
        input.addEventListener('focus', () => post('admin', { op: 'typing', on: true }));
        input.addEventListener('blur', () => post('admin', { op: 'typing', on: false }));
        input.addEventListener('keydown', (e) => {
          if (e.key === 'Enter' && !opts.input.area) { e.preventDefault(); closeDialog(input.value); }
        });
        f.append(input);
        d.append(f);
      }
      const acts = el('div', 'acts');
      const cancel = el('button', 'act', opts.cancel);
      cancel.type = 'button';
      cancel.addEventListener('click', () => closeDialog(null));
      const ok = el('button', opts.danger ? 'act danger' : 'act pri', opts.ok);
      ok.type = 'button';
      ok.addEventListener('click', () => closeDialog(input ? input.value : true));
      acts.append(cancel, ok);
      d.append(acts);
      dialogDone = resolve;
      modal.hidden = false;
      if (input) setTimeout(() => { input.focus(); input.select(); }, 30);
    });
  }

  modal.addEventListener('mousedown', (e) => { if (e.target === modal) closeDialog(null); });

  // Location editor ------------------------------------------------------------------------------------------

  const adminEl = $('admin');
  let admin = null;
  let adminCat = 'center';
  let adminSel = null;
  let adminMode = 'places';   // 'places' or 'settings'
  let setInfo = null;         // { schema, data: { values, changed } }, fetched when Settings opens
  let setLevel = 'basic';
  let setCat = null;

  function fmtDist(n) { return (admin.t.dist || '%d m').replace('%d', n); }

  function rowsOf(cat) {
    const c = admin.cats.find((x) => x.id === cat);
    return (c && c.rows) || [];
  }

  function selected() {
    if (adminCat === 'tools') return null;
    return rowsOf(adminCat).find((r) => r.key === adminSel) || null;
  }

  function adminAction(action, args) {
    return post('admin', { op: 'action', action, args: args || {} });
  }

  function copyText(text) {
    const ta = el('textarea');
    ta.value = text;
    ta.style.position = 'fixed';
    ta.style.opacity = '0';
    document.body.append(ta);
    ta.select();
    try { document.execCommand('copy'); } catch (e) { /* clipboard blocked */ }
    ta.remove();
  }

  function toolRows() {
    const t = admin.t;
    return [
      { key: 'nearest', label: t.nearest, sub: t.nearestDesc, run: () => post('admin', { op: 'nearest' }).then((r) => {
        if (r && r.ok) { adminCat = r.cat; adminSel = r.key; renderAdmin(); }
      }) },
      { key: 'markers', label: t.markers, sub: admin.markers ? t.markersOn : t.markersOff, toggle: admin.markers, run: () => post('admin', { op: 'markers' }) },
      { key: 'addRest', label: t.addRest, run: () => dialog({ title: t.addRest, input: { label: t.name }, ok: t.save, cancel: t.cancel })
        .then((v) => { if (v !== null && v.trim() !== '') adminAction('addRestaurant', { label: v }); }) },
      { key: 'addDoor', label: t.addDoor, run: () => dialog({ title: t.addDoor, input: { label: t.nameDoor }, ok: t.save, cancel: t.cancel })
        .then((v) => { if (v !== null) adminAction('addDoor', { label: v }); }) },
      { key: 'harvest', label: t.harvest, sub: t.harvestDesc, run: () => post('admin', { op: 'harvest' }) },
      { key: 'check', label: t.check, sub: t.checkDesc, run: () => post('admin', { op: 'check' }) },
      { key: 'measure', label: t.measure, sub: t.measureDesc, run: () => post('admin', { op: 'measure' }) },
      { key: 'copy', label: t.copy, sub: t.copyDesc, run: () => post('admin', { op: 'copy' }).then((r) => { if (r && r.text) copyText(r.text); }) },
      { key: 'export', label: t.export, sub: t.exportDesc, run: () => post('admin', { op: 'export' }).then((r) => { if (r && r.text) copyText(r.text); }) },
      { key: 'import', label: t.import, sub: t.importDesc, run: () => dialog({ title: t.import, input: { label: t.paste, area: true }, ok: t.import, cancel: t.cancel })
        .then((v) => { if (v) post('admin', { op: 'import', code: v }).then((r) => { if (r && r.data && setInfo) setInfo.data = r.data; }); }) },
      { key: 'resetAll', label: t.resetAll, danger: true, run: () => dialog({ title: t.resetAll, text: t.resetAllConfirm, ok: t.confirm, cancel: t.cancel, danger: true })
        .then((v) => { if (v) post('admin', { op: 'settingsReset' }).then((r) => { if (r && r.data && setInfo) { setInfo.data = r.data; renderAdmin(); } }); }) },
      { key: 'reset', label: t.reset, sub: t.resetDesc, danger: true, run: () => dialog({ title: t.reset, text: t.resetConfirm, ok: t.confirm, cancel: t.cancel, danger: true })
        .then((v) => { if (v) adminAction('reset'); }) },
    ];
  }

  function detailActions(row) {
    const t = admin.t;
    const list = [];
    if (adminCat === 'center') {
      list.push({ label: t.move, pri: true, run: () => adminAction(row.key === 'center' ? 'setCenterPed' : 'setCenterScooter') });
    } else if (adminCat === 'restaurants') {
      list.push({ label: t.move, pri: true, run: () => adminAction('setFront', { idx: row.key }) });
    } else {
      list.push({ label: t.move, pri: true, run: () => adminAction('moveDoor', { id: row.key }) });
    }
    list.push({ label: t.tp, run: () => post('admin', { op: 'tp', coords: row.coords }) });
    list.push({ label: t.mark, run: () => post('admin', { op: 'mark', coords: row.coords }) });
    if (adminCat === 'restaurants') {
      list.push({ label: t.rename, run: () => dialog({ title: t.rename, input: { label: t.name, value: row.label }, ok: t.save, cancel: t.cancel })
        .then((v) => { if (v !== null && v.trim() !== '') adminAction('renameRestaurant', { idx: row.key, label: v }); }) });
      list.push({ label: row.removed ? t.restore : t.remove, run: () => adminAction('toggleRestaurant', { idx: row.key }) });
      list.push({ label: (t.pay || 'Pay x%s').replace('%s', Number(row.payMult || 1).toFixed(2)), run: () => dialog({ title: t.menu ? row.label : '', text: t.payDesc, input: { label: 'x', value: String(row.payMult || 1), max: 6 }, ok: t.save, cancel: t.cancel })
        .then((v) => { if (v !== null && v !== '') adminAction('setRestaurantPay', { idx: row.key, value: Number(String(v).replace(',', '.')) }); }) });
      list.push({ label: t.menu, run: () => dialog({ title: `${row.label} · ${t.menu}`, text: t.menuDesc, input: { label: t.menu, value: row.menu || '', max: 400 }, ok: t.save, cancel: t.cancel })
        .then((v) => { if (v !== null) adminAction('setRestaurantMenu', { idx: row.key, value: v }); }) });
      list.push({ label: `${t.blip}: ${row.blip}`, run: () => adminAction('cycleRestaurantBlip', { idx: row.key }) });
      list.push({ label: `${t.job}: ${row.job || '—'}`, run: () => dialog({ title: `${row.label} · ${t.job}`, text: t.jobDesc, input: { label: t.job, value: row.job || '', max: 32 }, ok: t.save, cancel: t.cancel })
        .then((v) => { if (v !== null) adminAction('setRestaurantJob', { idx: row.key, value: v }); }) });
      if (row.custom) {
        list.push({ label: t.delete, red: true, run: () => dialog({ title: t.delete, text: t.deleteConfirm.replace('%s', row.label), ok: t.delete, cancel: t.cancel, danger: true })
          .then((v) => { if (v) adminAction('deleteRestaurant', { idx: row.key }); }) });
      }
    } else if (adminCat === 'doors') {
      list.push({ label: t.rename, run: () => dialog({ title: t.rename, input: { label: t.nameDoor, value: row.rawLabel }, ok: t.save, cancel: t.cancel })
        .then((v) => { if (v !== null) adminAction('renameDoor', { id: row.key, label: v }); }) });
      list.push({ label: t.delete, red: true, run: () => dialog({ title: t.delete, text: t.deleteConfirm.replace('%s', row.label), ok: t.delete, cancel: t.cancel, danger: true })
        .then((v) => { if (v) adminAction('deleteDoor', { id: row.key }); }) });
    }
    return list;
  }

  // Settings ---------------------------------------------------------------------------------------------------

  function fmtValue(row, v) {
    const st = setInfo.schema.t;
    if (row.type === 'bool') return v ? st.on : st.off;
    if (row.type === 'choice' || row.type === 'preset') {
      const c = (row.choices || []).find((x) => x.value === v);
      return c ? c.label : st.custom;
    }
    if (row.type === 'text') return v === '' || v === undefined || v === null ? '—' : String(v);
    const n = Number(v);
    if (row.fmt === 'money') return `$${n}`;
    if (row.fmt === 'percent') return `${Math.round(n * 1000) / 10}%`;
    if (row.fmt === 'seconds') return n >= 120 && n % 60 === 0 ? `${n / 60} min` : `${n} s`;
    if (row.fmt === 'metres') return `${n} m`;
    return String(Math.round(n * 1000) / 1000);
  }

  function setValue(row, value) {
    post('admin', { op: 'settingsSet', key: row.key, value }).then((r) => {
      if (r && r.data) { setInfo.data = r.data; renderAdmin(); }
    });
  }

  function stepValue(row, dir) {
    const v = setInfo.data.values[row.key];
    if (row.type === 'number') {
      const step = row.step || 1;
      let n = Math.round((Number(v) + dir * step) * 1000) / 1000;
      n = Math.max(row.min, Math.min(row.max, n));
      if (n !== Number(v)) setValue(row, n);
      return;
    }
    const list = row.choices || [];
    let i = list.findIndex((c) => c.value === v);
    if (i < 0) i = dir > 0 ? -1 : 0;
    const next = list[(i + dir + list.length) % list.length];
    if (next) setValue(row, next.value);
  }

  function typeValue(row) {
    const t = admin.t;
    const v = setInfo.data.values[row.key];
    dialog({
      title: row.label, text: row.desc,
      input: { label: row.type === 'number' ? `${row.min} – ${row.max}` : '', value: v === undefined || v === null ? '' : String(v), max: 64 },
      ok: t.save, cancel: t.cancel,
    }).then((out) => {
      if (out === null) return;
      setValue(row, row.type === 'number' ? Number(String(out).replace(',', '.')) : out);
    });
  }

  function settingRow(row) {
    const st = setInfo.schema.t;
    const v = setInfo.data.values[row.key];
    const changed = setInfo.data.changed[row.key];
    const line = el('div', 'srow');
    const left = el('div', 'row-t');
    const b = el('b');
    if (changed) b.append(el('i', 'dot'));
    b.append(el('span', null, row.label));
    if (row.restart) b.append(el('span', 'rtag', st.restart));
    left.append(b);
    if (row.desc) left.append(el('span', 'row-s', row.desc));
    line.append(left);

    if (changed) {
      const undo = el('button', 'mini');
      undo.type = 'button';
      undo.title = st.reset;
      undo.append(icon('i-undo'));
      undo.addEventListener('click', () => post('admin', { op: 'settingsReset', key: row.key }).then((r) => {
        if (r && r.data) { setInfo.data = r.data; renderAdmin(); }
      }));
      line.append(undo);
    }

    const ctl = el('div', 'sval');
    if (row.type === 'bool') {
      const sw = el('button', v ? 'switch on' : 'switch');
      sw.type = 'button';
      sw.addEventListener('click', () => setValue(row, !v));
      ctl.append(sw);
    } else if (row.type === 'text') {
      const val = el('button', 'v', fmtValue(row, v));
      val.type = 'button';
      val.addEventListener('click', () => typeValue(row));
      ctl.append(val);
    } else {
      const minus = el('button', 'arr', '‹');
      const plus = el('button', 'arr', '›');
      minus.type = 'button';
      plus.type = 'button';
      if (row.type === 'number') {
        minus.disabled = Number(v) <= row.min;
        plus.disabled = Number(v) >= row.max;
      }
      minus.addEventListener('click', () => stepValue(row, -1));
      plus.addEventListener('click', () => stepValue(row, 1));
      const val = el(row.type === 'number' ? 'button' : 'span', 'v', fmtValue(row, v));
      if (row.type === 'number') { val.type = 'button'; val.addEventListener('click', () => typeValue(row)); }
      ctl.append(minus, val, plus);
    }
    line.append(ctl);
    return line;
  }

  // Tabs: one white pill per tab group that slides to the picked tab. FLIP: the pill's box is set once to the new
  // tab, then it starts from the old tab's box with a transform and eases to none. `key` names the group, so a
  // container reused for another group (places tabs / Basic-Advanced) jumps instead of sliding between them.
  function pill(box, key) {
    const target = box.querySelector(':scope > .on');
    let p = box.querySelector(':scope > .pill');
    if (!target) { if (p) p.remove(); box._pill = null; return; }
    if (!target.offsetWidth) {
      // not laid out yet (the panel is still hidden): measure next frame
      if (!box._pillWait) {
        box._pillWait = true;
        requestAnimationFrame(() => { box._pillWait = false; pill(box, key); });
      }
      return;
    }
    if (!p) { p = el('i', 'pill'); box.prepend(p); }
    const r = { x: target.offsetLeft, y: target.offsetTop, w: target.offsetWidth, h: target.offsetHeight };
    const prev = box._pill && box._pill.key === key ? box._pill : null;
    p.style.transition = 'none';
    p.style.left = `${r.x}px`;
    p.style.top = `${r.y}px`;
    p.style.width = `${r.w}px`;
    p.style.height = `${r.h}px`;
    box._pill = { key, x: r.x, y: r.y, w: r.w, h: r.h };
    if (!prev || (prev.x === r.x && prev.y === r.y && prev.w === r.w && prev.h === r.h)) {
      p.style.transform = 'none';
      return;
    }
    p.style.transform = `translate(${prev.x - r.x}px, ${prev.y - r.y}px) scale(${prev.w / r.w}, ${prev.h / r.h})`;
    void p.offsetWidth;
    p.style.transition = 'transform 280ms cubic-bezier(0.2, 0.9, 0.3, 1.1)';
    p.style.transform = 'none';
  }

  function renderSettings(rows) {
    const st = setInfo.schema.t;
    const cats = $('aCats');
    cats.className = 'seg seg-2';
    cats.replaceChildren();
    [['basic', st.basic], ['advanced', st.advanced]].forEach(([id, label]) => {
      const b = el('button', setLevel === id ? 'on' : '', label);
      b.type = 'button';
      b.addEventListener('click', () => { setLevel = id; rows.scrollTop = 0; renderAdmin(); });
      cats.append(b);
    });
    pill(cats, 'level');
    const chips = $('aChips');
    chips.replaceChildren();
    chips.hidden = setLevel !== 'advanced';
    const all = setInfo.schema.rows;
    if (!setCat) setCat = setInfo.schema.cats[0].id;
    if (setLevel === 'advanced') {
      setInfo.schema.cats.filter((c) => all.some((r) => r.cat === c.id && r.type !== 'preset')).forEach((c) => {
        const b = el('button', c.id === setCat ? 'chip on' : 'chip', c.label);
        b.type = 'button';
        b.addEventListener('click', () => { setCat = c.id; rows.scrollTop = 0; renderAdmin(); });
        chips.append(b);
      });
      pill(chips, 'chips');
      all.filter((r) => r.cat === setCat && r.type !== 'preset').forEach((r) => rows.append(settingRow(r)));
    } else {
      // Basic: the few rows that matter, under their category names
      setInfo.schema.cats.forEach((c) => {
        const list = all.filter((r) => r.cat === c.id && r.basic);
        if (!list.length) return;
        rows.append(el('div', 'grp', c.label));
        list.forEach((r) => rows.append(settingRow(r)));
      });
    }
  }

  function openSettings() {
    adminMode = 'settings';
    if (setInfo) { renderAdmin(); return; }
    post('admin', { op: 'settings' }).then((r) => {
      if (r && r.ok && r.schema && r.data) setInfo = { schema: r.schema, data: r.data };
      renderAdmin();
    });
  }

  function renderAdmin() {
    if (!admin) return;
    $('aTitle').textContent = admin.title;
    $('aSub').textContent = admin.sub;
    $('aHint').textContent = admin.hint;
    $('aClose').title = admin.t.close;

    const mode = $('aMode');
    mode.replaceChildren();
    [['places', admin.t.places || 'Places'], ['settings', admin.t.settings || 'Settings']].forEach(([id, label]) => {
      const b = el('button', adminMode === id ? 'on' : '', label);
      b.type = 'button';
      b.addEventListener('click', () => { if (id === 'settings') openSettings(); else { adminMode = 'places'; renderAdmin(); } });
      mode.append(b);
    });
    pill(mode, 'mode');

    if (adminMode === 'settings' && setInfo) {
      const rows = $('aRows');
      const keep = rows.scrollTop;
      rows.replaceChildren();
      $('aDetail').hidden = true;
      renderSettings(rows);
      rows.scrollTop = keep;
      return;
    }
    $('aChips').hidden = true;

    const cats = $('aCats');
    cats.className = 'seg';
    cats.replaceChildren();
    admin.cats.forEach((c) => {
      const b = el('button', c.id === adminCat ? 'on' : '', c.label);
      b.type = 'button';
      b.addEventListener('click', () => { adminCat = c.id; adminSel = null; renderAdmin(); });
      cats.append(b);
    });
    pill(cats, 'places');

    const rows = $('aRows');
    const keepScroll = rows.scrollTop;
    rows.replaceChildren();
    if (adminCat === 'tools') {
      toolRows().forEach((r) => {
        const row = el('button', 'row');
        row.type = 'button';
        const t = el('div', 'row-t');
        const b = el('b', null, r.label);
        if (r.danger) b.style.color = 'var(--red-soft)';
        t.append(b);
        if (r.sub) t.append(el('span', 'row-s', r.sub));
        row.append(t);
        if (typeof r.toggle === 'boolean') row.append(el('span', r.toggle ? 'switch on' : 'switch'));
        row.addEventListener('click', r.run);
        rows.append(row);
      });
    } else {
      const list = rowsOf(adminCat);
      if (adminSel === null && list.length) adminSel = list[0].key;
      list.forEach((r) => {
        const row = el('button', r.key === adminSel ? 'row sel' : 'row');
        row.type = 'button';
        const t = el('div', 'row-t');
        const b = el('b', null, r.label);
        t.append(b);
        if (r.sub) t.append(el('span', 'row-s', r.sub));
        if (r.removed) row.classList.add('done');
        row.append(t, el('em', null, fmtDist(r.dist)));
        row.addEventListener('click', () => { adminSel = r.key; renderAdmin(); });
        rows.append(row);
      });
    }
    rows.scrollTop = keepScroll;

    const det = $('aDetail');
    const row = selected();
    det.replaceChildren();
    if (!row) { det.hidden = true; return; }
    det.hidden = false;
    const head = el('div', 'detail-t');
    head.append(el('b', null, row.label), el('span', null, row.desc || ''));
    const grid = el('div', 'grid-acts');
    detailActions(row).forEach((a) => {
      const btn = el('button', a.pri ? 'act pri' : (a.red ? 'act red' : 'act'), a.label);
      btn.type = 'button';
      btn.addEventListener('click', a.run);
      grid.append(btn);
    });
    det.append(head, grid);
  }

  function setAdmin(view) {
    if (!view) {
      admin = null;
      closeDialog(null);
      hide(adminEl, 220);
      return;
    }
    const first = !admin;
    admin = view;
    renderAdmin();
    if (first) show(adminEl);
  }

  $('aClose').addEventListener('click', () => post('admin', { op: 'close' }));

  window.addEventListener('keydown', (e) => {
    if (e.key !== 'Escape') return;
    if (!modal.hidden) { closeDialog(null); return; }
    if (admin) { post('admin', { op: 'close' }); return; }
    if (!board.hidden) post('action', { action: 'close' });
  });

  // Messages -------------------------------------------------------------------------------------------------

  window.addEventListener('message', (e) => {
    const d = e.data || {};
    switch (d.action) {
      case 'board': boardView = d.view; renderBoard(); show(board); break;
      case 'closeBoard': boardView = null; hide(board, 220); break;
      case 'hud': setHud(d.hud || null); break;
      case 'offer': showOffer(d.offer || null); break;
      case 'sound': playSound(d.name, d.volume); break;
      case 'toast': toast(d.text, d.kind); break;
      case 'progress': setProgress(d); break;
      case 'prompt': setPrompt(d); break;
      case 'admin': setAdmin(d.view || null); break;
      case 'summary': showSummary(d); break;
      case 'tutorial': showTutorial(d); break;
      default: break;
    }
  });

  // Browser preview: index.html?demo (offer + HUD), ?demo=board, ?demo=market, ?demo=admin. Never used in game.
  const demo = new URLSearchParams(location.search).get('demo');
  if (demo === null || inGame) return;
  document.body.style.background = '#6f7480';
  const send = (data) => window.postMessage(data, '*');
  if (demo === 'admin') {
    const t = { move: 'Move here', tp: 'Teleport', mark: 'Waypoint', rename: 'Rename', remove: 'Disable', restore: 'Enable', delete: 'Delete',
      addRest: 'Add restaurant here', addDoor: 'Add door here', nearest: 'Nearest point', nearestDesc: 'Open the point you stand at.',
      markers: 'Markers', markersOn: 'Shown while the editor is closed too', markersOff: 'Shown only while the editor is open',
      copy: 'Copy position', copyDesc: 'vec4 of where you stand, printed in F8 and copied.', reset: 'Reset to config.lua',
      resetDesc: 'Drops every change made in game.', resetConfirm: 'Drop every location change made in game?', deleteConfirm: 'Delete %s for good?',
      name: 'Name', nameDoor: 'Door label (empty = street name)', save: 'Save', cancel: 'Cancel', confirm: 'Confirm', dist: '%d m away', close: 'Close' };
    const doors = [];
    const streets = ['Grove Street', 'Forum Drive', 'Mirror Park Blvd', 'Nikola Place', 'West Mirror Drive', 'Carson Avenue', 'Jamestown Street', 'Brouge Avenue', 'Covenant Avenue', 'Strawberry Avenue', 'Davis Avenue', 'Macdonald Street'];
    streets.concat(streets, streets).forEach((s, i) => {
      doors.push({ key: `d${i}`, label: s, rawLabel: '', dist: 40 + i * 37, sub: `Door ${i + 1}`, desc: 'Stand at the front door, facing out of the house.', coords: { x: 0, y: 0, z: 0 } });
    });
    send({ action: 'admin', view: {
      title: 'Delivery locations', sub: '5 restaurants · 38 doors', hint: 'Keyboard walks while this is open · Esc closes', markers: true, t,
      cats: [
        { id: 'center', label: 'Courier Hub', rows: [
          { key: 'center', label: 'Hub clerk', desc: 'Stand where the clerk should be, facing the street.', dist: 12, coords: {} },
          { key: 'center_scooter', label: 'Scooter spot', desc: 'Stand at the kerb, facing the way the scooter should face.', dist: 44, coords: {} },
        ] },
        { id: 'restaurants', label: 'Restaurants', rows: [
          { key: 1, label: 'Burger Shot', sub: 'Default', dist: 820, desc: 'Stand in front of the restaurant door, facing the street.', coords: {} },
          { key: 2, label: 'Up-n-Atom Burger', sub: 'Default', dist: 1640, coords: {} },
          { key: 3, label: 'Bean Machine', sub: 'Disabled', removed: true, dist: 960, coords: {} },
          { key: 6, label: 'Taco Libre', sub: 'Added in game', custom: true, dist: 210, coords: {} },
        ] },
        { id: 'doors', label: 'Doors', rows: doors },
        { id: 'tools', label: 'Tools' },
      ],
    } });
    toast('Burger Shot moved here.', 'success');
    const q = new URLSearchParams(location.search);
    setTimeout(() => {
      if (q.get('tab')) { adminCat = q.get('tab'); adminSel = null; renderAdmin(); $('aRows').scrollTop = 140; }
      if (q.get('mode') === 'settings' && window.demoSettings) {
        setInfo = window.demoSettings;
        adminMode = 'settings';
        setLevel = q.get('level') || 'basic';
        setCat = q.get('cat');
        renderAdmin();
      }
      if (q.get('dialog')) dialog({ title: t.rename, input: { label: t.nameDoor, value: 'Forum Drive' }, ok: t.save, cancel: t.cancel });
    }, 50);
  } else {
    send({ action: 'board', view: demo === 'board' ? {
      eyebrow: 'Food delivery', title: 'Courier Hub',
      stats: [{ label: 'Deliveries', value: '37' }, { label: 'Today', value: '$420' }, { label: 'Total', value: '$5,180' }],
      empty: 'On shift, orders arrive as offers: the restaurant, the distance and the estimated pay. Accept and the restaurant is marked; collect the bag at the front and bring it to the customer\'s door. The scooter deposit ($50) comes back when you return the scooter in one piece.',
      actions: [{ id: 'clockOnOwn', label: 'Own vehicle' }, { id: 'clockOnScooter', label: 'Start with scooter', main: true }],
    } : {
      eyebrow: 'Food delivery', title: 'Courier',
      stats: [{ label: 'This shift', value: '$318' }, { label: 'Deliveries', value: '4' }, { label: 'Streak', value: '+4%' }],
      sectionLabel: 'Your orders · Burger Shot',
      cards: [
        { title: 'Grove Street', tags: [{ text: 'Delivered' }], meta: ['1.2 km', '+ tip'], pay: '$49–92', done: true },
        { title: 'Forum Drive', tags: [{ text: 'Next', warn: true }], meta: ['1.9 km', '+ tip'], pay: '$58–107' },
        { title: 'Carson Avenue', meta: ['2.6 km', '+ tip'], pay: '$66–118' },
      ],
      actions: [{ id: 'abandon', label: 'Drop order', danger: true }, { id: 'clockOff', label: 'End shift' }],
    } });
    if (demo === 'market') {
      send({ action: 'offer', offer: {
        kind: 'market', eyebrow: 'Market order', tag: '8 items', title: '24/7 Strawberry',
        meta: ['Store 0.6 km', 'Drop-off 1.4 km', '~3 min'], payLabel: 'Estimated pay', pay: '$76–162',
        stops: [{ n: '2x', text: 'Burger', value: '~$20' }, { n: '1x', text: 'Water', value: '~$10' }, { n: '3x', text: 'Cola', value: '~$30' }],
        note: 'Shopping refunded at the door (~$60)', left: 17, window: 20, secondsFmt: '%d s',
        accept: { key: 'Enter', label: 'Accept' }, decline: { key: 'Backspace', label: 'Decline' },
      } });
      send({ action: 'hud', hud: {
        title: 'Delivery', sub: 'Market', step: 'Shop at 24/7 Strawberry',
        stops: [{ check: true, text: '2x Burger', value: '2/2' }, { check: false, text: '1x Water', value: '0/1' }, { check: false, text: '3x Cola', value: '1/3' }],
        lines: [{ label: 'Refund (est.)', value: '~$60' }], countdown: { label: 'Time left', left: 1140 },
      } });
    } else {
      send({ action: 'offer', offer: {
        kind: 'food', eyebrow: 'New order', tag: '3 orders', title: 'Burger Shot', badges: ['Rush +20%', 'Surge Davis +25%'],
        meta: ['Pickup 0.8 km', 'Drop-off 4.1 km', '~9 min'], payLabel: 'Estimated pay', pay: '$173–321',
        stops: [{ n: 1, text: 'Grove Street', sub: '2x Bleeder, Fries', value: '1.2 km' }, { n: 2, text: 'Forum Drive', sub: 'Money Shot', value: '1.9 km' }, { n: 3, text: 'Carson Avenue', sub: 'Heart Stopper, eCola', value: '2.6 km' }],
        left: 17, window: 20, secondsFmt: '%d s',
        accept: { key: 'Enter', label: 'Accept' }, decline: { key: 'Backspace', label: 'Decline' },
      } });
      send({ action: 'hud', hud: {
        title: 'Delivery', sub: '3 orders', step: 'Deliver to Forum Drive',
        stops: [{ n: 1, text: 'Grove Street', state: 'done' }, { n: 2, text: 'Forum Drive', state: 'next' }, { n: 3, text: 'Carson Avenue', state: '' }],
        timer: { label: 'Time', elapsed: 312, par: 640 }, countdown: { label: 'Time left', left: 1020 },
        food: { label: 'Food', warmS: 480, elapsed: 312, hot: 'Hot', warm: 'Cooling', cold: 'Cold' },
        warn: 'Back to your scooter: the shift ends in 240 s.',
      } });
    }
    if (demo === 'history') {
      send({ action: 'offer', offer: null });
      send({ action: 'board', view: {
        eyebrow: 'Food delivery', title: 'History',
        stats: [{ label: 'This week', value: '$1,284' }, { label: 'Best streak', value: '9' }, { label: 'Rating', value: '4.7 ★' }],
        history: {
          level: { label: 'Level · Courier', text: '310 / 500 XP to Pro', pct: 0.45 },
          chartTitle: 'This week',
          chart: [['Mon', 0.4], ['Tue', 0.7], ['Wed', 0.2], ['Thu', 1], ['Fri', 0.55], ['Sat', 0.85], ['Sun', 0.3]].map(([label, pct]) => ({ label, pct, value: '$' })),
          lastTitle: 'Last deliveries',
          rows: [{ title: 'Burger Shot', sub: '5 ★', value: '$84' }, { title: '24/7 Strawberry', sub: '4 ★', value: '$121' }, { title: "Pearl's Seafood", sub: '5 ★', value: '$96' }],
          leadersTitle: 'Top couriers this week',
          leaders: [{ rank: 1, name: 'Marcus Reyes', sub: 'Deliveries 41', value: '$3,920' }, { rank: 2, name: 'You', sub: 'Deliveries 14', value: '$1,284', me: true }, { rank: 3, name: 'Ava Chen', sub: 'Deliveries 11', value: '$1,010' }],
        },
        actions: [{ id: 'back', label: 'Back' }],
      } });
    }
    if (demo === 'summary') {
      send({ action: 'summary', title: 'Shift over', seconds: 30, items: [
        { label: 'Deliveries', value: '12' }, { label: 'Earned', value: '$1,064' }, { label: 'Tips', value: '$118' },
        { label: 'Best streak', value: '7' }, { label: 'Time', value: '64 min' }, { label: 'Avg rating', value: '4.6 ★' }] });
      send({ action: 'tutorial', next: 'Next', done: 'Got it', steps: [
        { title: 'Offers come to you', body: 'While on shift, order offers pop up on the right: the restaurant, the distance and the pay. Press Enter to accept or Backspace to decline.' },
        { title: 'Collect at the front', body: '' }] });
    }
    send({ action: 'prompt', key: 'E', label: 'Hand over order' });
    send({ action: 'progress', label: 'Handing over the order...', duration: 3000, cancel: 'Cancel' });
    toast('Delivered: $84 (tip $9, bonus 7%).', 'success');
    toast('Order collected. The door is marked on your map.', 'inform');
  }
})();
