(() => {
  const { kit: K, icons: I } = window.WhipPhone;
  const GLYPH = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><circle cx="6" cy="17.5" r="2.5"/><circle cx="18" cy="17.5" r="2.5"/><path d="M8.5 17.5h6.2l2.3-6.5h-3.5M17 11l-1.4-4.5H13"/><path d="M3.5 13.5h6.5l1.5 4"/><rect x="3" y="8" width="5.5" height="5" rx="1"/></svg>';
  const BAG = '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M7 7V6a5 5 0 0 1 10 0v1h3l-1 14H5L4 7h3zm2 0h6V6a3 3 0 0 0-6 0v1z"/></svg>';
  const CART = '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M3 3h2.6l.6 2H21l-2.2 8.2a2 2 0 0 1-1.9 1.5H8.6l.5 1.8H19v2H7.6L4.1 5H3V3zm5.5 16.5a1.5 1.5 0 1 1 0 3 1.5 1.5 0 0 1 0-3zm9 0a1.5 1.5 0 1 1 0 3 1.5 1.5 0 0 1 0-3z"/></svg>';
  const ROUTE = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="6" cy="18" r="2.2"/><path d="M6 15.8V12a3 3 0 0 1 3-3h6a3 3 0 0 0 0-6h-3"/><path d="M17.5 14.5l1.5 1.5 3-3"/></svg>';

  const CAMERA = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M4 8h3.2l1.6-2.5h6.4L16.8 8H20a1 1 0 0 1 1 1v9.5a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1V9a1 1 0 0 1 1-1z"/><circle cx="12" cy="13.3" r="3.4"/></svg>';

  const money = (n) => '$' + Math.floor(Math.abs(+n || 0)).toLocaleString('en-US');
  const km = (m) => ((+m || 0) / 1000).toFixed(1) + ' km';
  const mmss = (s) => { s = Math.max(0, Math.floor(s)); return Math.floor(s / 60) + ':' + String(s % 60).padStart(2, '0'); };
  const T = (app, k, fb) => (app.state.v && app.state.v.t && app.state.v.t[k]) || fb || k;
  const fmt = (s, ...a) => { let i = 0; return String(s).replace(/%[ds]|%\.\d?f/g, () => (a[i++] ?? '')); };

  const since = (s) => (Date.now() - (s.at || Date.now())) / 1000;

  async function load(app) {
    const s = app.state;
    try { take(app, await app.request('state')); s.error = null; }
    catch (e) { s.error = e.reason || 'No answer'; }
    s.loaded = true;
  }

  function take(app, v) {
    const s = app.state;
    if (!v || typeof v !== 'object') return;
    if (s.pay) v.payTo = s.pay;
    s.v = v; s.at = Date.now();
    if (!v.offer) app.dismiss('offer');
    tick(app);
  }

  function tick(app) {
    const s = app.state, v = s.v || {};
    const want = !!(v.onDuty && (v.offer || v.job)) && app.visible;
    if (want && !s.timer) s.timer = setInterval(() => app.render(), 1000);
    if (!want && s.timer) { clearInterval(s.timer); s.timer = null; }
  }

  const stat = (label, value) => `<div class="cr-tile"><span>${K.esc(label)}</span><b>${K.esc(value)}</b></div>`;

  function hero(app, eyebrow, title, big, sub, kind = '') {
    return `<div class="cr-hero ${kind}"><span class="cr-eb">${K.esc(eyebrow)}</span><span class="cr-t">${K.esc(title)}</span>`
      + (big ? `<b class="cr-big">${K.esc(big)}</b>` : '') + (sub ? `<span class="cr-sub">${K.esc(sub)}</span>` : '') + '</div>';
  }

  function bar(total, left) {
    if (!total || left == null) return '';
    const gone = Math.max(0, total - left);
    return `<div class="cr-bar"><i style="animation-duration:${total}s;animation-delay:-${gone.toFixed(2)}s"></i></div>`;
  }

  function offerView(app) {
    const s = app.state, v = s.v, f = v.offer;
    const left = Math.max(0, (f.left || 0) - since(s));
    const market = f.kind === 'market' && f.market;
    const rows = market
      ? f.market.lines.map((l) => K.row({ label: `${l.qty}x ${l.label}`, value: money(l.qty * (l.price || 0)) }))
      : f.orders.map((o, i) => K.row({ label: K.esc(o.label || `${T(app, 'door_fallback')} ${i + 1}`), sub: K.esc(o.items || ''), value: km(o.meters), html: true }));
    return hero(app, T(app, 'ph_offer'), market ? f.market.store : (f.restLabel || ''), `${money(f.payMin)}–${money(f.payMax)}`,
      `${km(f.pickupM)} · ${km(f.rideM)} · ${mmss(left)}`, 'offer')
      + bar(f.window || f.left, left)
      + K.list(rows, { header: market ? T(app, 'ph_list') : T(app, 'o_pay'), footer: market ? fmt(T(app, 'ph_refund'), f.market.estimate || 0) : '' })
      + `<div class="cr-two">${K.button({ label: T(app, 'o_decline'), act: 'decline', kind: 'gray', hint: T(app, 'o_decline') })}`
      + `${K.button({ label: T(app, 'o_accept'), act: 'accept', kind: 'green', hint: T(app, 'o_accept') })}</div>`;
  }

  function jobView(app) {
    const s = app.state, v = s.v, j = v.job;
    const left = Math.max(0, (j.timeLeft || 0) - since(s));
    const market = j.kind === 'market' && j.market;
    let step;
    if (market && j.phase === 'shop') step = fmt(T(app, 'ph_shop'), j.market.store);
    else if (j.phase === 'pickup') step = fmt(T(app, 'ph_pickup'), j.restLabel || '');
    else step = T(app, 'ph_deliver');
    const name = (o) => o.label || `${T(app, 'door_fallback')} ${j.orders.indexOf(o) + 1}`;
    const photos = j.orders.filter((o) => o.placed && !o.delivered);
    if (photos.length) step = fmt(T(app, 'h_photo'), name(photos[0]));
    const stops = j.orders.map((o) => K.row({
      icon: o.delivered ? I.check : (market ? CART : BAG),
      label: K.esc(name(o)),
      sub: K.esc(o.items || km(o.meters)),
      value: o.delivered ? `<em class="cr-tag done">${K.esc(T(app, 'ui_tag_done'))}</em>` : `${money(o.payMin)}+`,
      html: true,
    }));
    const list = market ? K.list(j.market.lines.map((l) => K.row({ label: `${l.qty}x ${l.label}`, value: money(l.qty * (l.price || 0)) })),
      { header: T(app, 'ph_list'), footer: fmt(T(app, 'ph_refund'), j.market.estimate || 0) }) : '';
    return hero(app, T(app, 'ph_order'), market ? j.market.store : (j.restLabel || ''), mmss(left), step, 'job')
      + K.list([
        ...photos.map((o) => K.row({ icon: CAMERA, label: T(app, 't_photo'), sub: photos.length > 1 ? name(o) : '', act: 'photo', d: { id: o.id }, hint: T(app, 't_photo') })),
        K.row({ icon: ROUTE, label: T(app, 'ph_route'), act: 'route', hint: T(app, 'ph_route') }),
      ])
      + list
      + K.list(stops, { header: T(app, 'ui_deliveries') })
      + K.list([K.row({ label: T(app, 'ui_abandon'), act: 'ask', d: { what: 'abandon' }, tone: 'danger', chev: false, hint: T(app, 'ui_abandon') })]);
  }

  function workView(app) {
    const v = app.state.v;
    if (v.offer && !v.job) return offerView(app);
    if (v.job) return jobView(app);
    return hero(app, v.level ? `${T(app, 'ui_level')} · ${v.level}` : T(app, 'ph_app'), v.paused ? T(app, 'ui_pause') : T(app, 'ph_now'),
      null, v.paused ? T(app, 'ui_paused_note') : T(app, 'ui_waiting_phone'), v.paused ? 'off' : '');
  }

  function summaryView(app) {
    const v = app.state.v;
    const tiles = `<div class="cr-tiles">${stat(T(app, 'ui_earned'), money(v.earned))}${stat(T(app, 'ui_deliveries'), String(v.orders || 0))}`
      + `${stat(T(app, 'ui_streak'), `+${v.streakPct || 0}%`)}` + (v.rating ? stat(T(app, 'ui_rating'), `${(+v.rating).toFixed(1)} ★`) : '') + '</div>';
    const controls = [];
    if (!v.job) controls.push(K.row({ label: v.paused ? T(app, 'ui_resume') : T(app, 'ui_pause'), act: 'pause', chev: false, hint: v.paused ? T(app, 'ui_resume') : T(app, 'ui_pause') }));
    if (v.payTo) controls.push(K.row({ label: T(app, 'ui_pay_into'), value: T(app, v.payTo === 'cash' ? 'ui_cash' : 'ui_bank'), act: 'payto', chev: false, hint: T(app, 'ui_pay_into') }));
    if (v.canScooter) controls.push(K.row({ label: T(app, 'ui_new_scooter'), act: 'scooter', chev: false, hint: T(app, 'ui_new_scooter') }));
    if (v.history) controls.push(K.row({ icon: I.recent, label: T(app, 'ui_history'), act: 'history', hint: T(app, 'ui_history') }));
    controls.push(K.row({ label: T(app, 'ui_stop'), act: 'ask', d: { what: 'stop' }, tone: 'danger', chev: false, hint: T(app, 'ui_stop') }));
    return tiles + K.list(controls);
  }

  function shiftView(app) { return workView(app) + summaryView(app); }

  function offView(app) {
    const v = app.state.v || {};
    const tiles = `<div class="cr-tiles">${stat(T(app, 'ui_deliveries'), String(v.deliveries || 0))}${stat(T(app, 'ui_today'), money(v.today))}${stat(T(app, 'ui_total'), money(v.total))}</div>`;
    const rows = [K.row({ icon: ROUTE, label: T(app, 'ui_mark_hub'), sub: K.esc(v.hub || ''), act: 'route', hint: T(app, 'ph_route'), html: true })];
    if (v.history) rows.push(K.row({ icon: I.recent, label: T(app, 'ui_history'), act: 'history', hint: T(app, 'ui_history') }));
    return hero(app, T(app, 'ph_app'), v.hub || '', null, T(app, 'ui_offduty_phone'), 'off') + tiles + K.list(rows);
  }

  function historyView(app) {
    const s = app.state, h = s.hist;
    const nav = K.nav({ back: T(app, 'ph_app'), act: 'closeHistory', title: T(app, 'ui_history') });
    if (!h) return nav + K.empty({ icon: I.recent, title: '…' });
    const top = Math.max(1, ...h.days.map((d) => d.value));
    const week = h.days.reduce((a, d) => a + d.value, 0);
    const chart = `<div class="cr-chart">${h.days.map((d) => `<div class="cr-col"><div class="cr-colbar"><i style="transform:scaleY(${(d.value / top).toFixed(3)})"></i></div><span>${K.esc(d.label)}</span></div>`).join('')}</div>`;
    const tiles = `<div class="cr-tiles">${stat(T(app, 'hi_week'), money(week))}${stat(T(app, 'hi_best'), String(h.bestStreak || 0))}`
      + (h.rating ? stat(T(app, 'ui_rating'), `${(+h.rating).toFixed(1)} ★`) : '') + '</div>';
    const level = h.level ? K.list([K.row({ label: `${T(app, 'ui_level')} · ${h.level.label}`, sub: h.level.to ? `${h.level.xp} / ${h.level.to} XP → ${h.level.next}` : `${h.level.xp} XP`, chev: false })]) : '';
    const last = (h.rows || []).slice(0, 15).map((r) => K.row({ label: r.place || '?', sub: `${K.fmtWhen(r.at)}${r.stars ? ' · ' + r.stars + ' ★' : ''}`, value: money(r.pay) }));
    const leaders = (h.leaders || []).map((r, i) => K.row({ av: `<span class="cr-rank${r.me ? ' me' : ''}">${i + 1}</span>`, label: r.name || '?', sub: `${T(app, 'ui_deliveries')} ${r.count || 0}`, value: money(r.earned) }));
    return nav + K.scroll(
      `<div class="cr-card">${chart}</div>` + tiles + level
      + K.list(last, { header: T(app, 'hi_last'), footer: last.length ? '' : T(app, 'hi_none') })
      + (leaders.length ? K.list(leaders, { header: T(app, 'hi_leaders'), inset: 56 }) : ''));
  }

  function sheet(app) {
    const s = app.state, ask = s.ask;
    if (!ask) return '';
    const text = ask === 'stop' ? T(app, 'ph_confirm_stop') : T(app, 'ph_confirm_abandon');
    const go = ask === 'stop' ? T(app, 'ui_stop') : T(app, 'ui_abandon');
    return K.sheet({ title: text, close: 'closeSheet', body: `<div class="cr-two">${K.button({ label: T(app, 'ui_back'), act: 'closeSheet', kind: 'gray' })}${K.button({ label: go, act: ask === 'stop' ? 'signoff' : 'abandon', kind: 'red' })}</div>` });
  }

  async function call(app, action, args) {
    const s = app.state;
    if (s.busy) return;
    s.busy = true;
    try { const r = await app.request(action, args); if (r && typeof r === 'object' && 'onDuty' in r) take(app, r); }
    catch (e) { app.toast(e.reason || 'No answer'); }
    s.busy = false;
  }

  async function choosePay(app) {
    const s = app.state, sending = !!s.pay;
    if (!sending) s.paid = s.v.payTo;
    s.pay = s.v.payTo = s.v.payTo === 'cash' ? 'bank' : 'cash';
    app.render();
    if (sending) return;
    let sent;
    do {
      if (sent) await new Promise((r) => setTimeout(r, 350));
      sent = s.pay;
      try { await app.request('payto', { to: sent }); s.paid = sent; }
      catch (e) { app.toast(e.reason || 'No answer'); break; }
    } while (s.pay !== sent);
    s.pay = null;
    if (s.v) s.v.payTo = s.paid;
    app.render();
  }

  WhipPhone.module({
    id: 'courier', name: 'Courier', version: '1.0.0', order: 40, icon: GLYPH,
    css: `
.cr-hero{display:flex;flex-direction:column;align-items:flex-start;gap:2px;margin:2px 16px 14px;padding:15px 18px 14px;border-radius:18px;color:#fff;
  background:#16a34a;background-image:linear-gradient(135deg,rgba(255,255,255,.22),rgba(255,255,255,0) 55%,rgba(0,0,0,.28));box-shadow:0 8px 22px rgba(0,0,0,.28)}
.cr-hero.offer{background-color:var(--accent)}
.cr-hero.off{background-color:#475569}
.cr-hero .cr-eb{font-size:11.5px;font-weight:700;letter-spacing:.6px;text-transform:uppercase;opacity:.85}
.cr-hero .cr-t{font-size:16px;font-weight:600;opacity:.95;max-width:100%;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.cr-hero .cr-big{font-family:var(--font-display);font-size:34px;font-weight:700;letter-spacing:-.8px;font-variant-numeric:tabular-nums;margin-top:8px;line-height:1.05}
.cr-hero .cr-sub{font-size:13px;opacity:.85;font-variant-numeric:tabular-nums}
.cr-bar{height:4px;margin:-6px 16px 16px;border-radius:2px;background:var(--fill);overflow:hidden}
.cr-bar i{display:block;height:100%;background:var(--accent);transform-origin:left center;animation-name:cr-run;animation-timing-function:linear;animation-fill-mode:both}
@keyframes cr-run{from{transform:scaleX(1)}to{transform:scaleX(0)}}
.cr-tiles{display:grid;grid-template-columns:repeat(auto-fit,minmax(64px,1fr));gap:6px;padding:0 16px 18px}
.cr-tile{display:flex;flex-direction:column;gap:2px;padding:9px 10px;border-radius:12px;background:var(--bg2);min-width:0}
.cr-tile span{font-size:11px;font-weight:600;color:var(--text2);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.cr-tile b{font-size:16px;font-weight:700;font-variant-numeric:tabular-nums;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.cr-two{display:flex;gap:10px;padding:0 16px 22px}
.cr-two .btn{flex:1}
.sheet .cr-two{padding:0}
.cr-tag{font-style:normal;font-size:12px;font-weight:700;padding:2px 9px;border-radius:20px;background:var(--fill);color:var(--text2)}
.cr-tag.done{background:var(--green);color:#fff}
.cr-card{margin:0 16px 18px;padding:14px 12px 10px;border-radius:14px;background:var(--bg2)}
.cr-chart{display:flex;align-items:flex-end;gap:6px;height:110px}
.cr-col{flex:1;display:flex;flex-direction:column;align-items:center;gap:6px;height:100%}
.cr-colbar{flex:1;width:100%;max-width:26px;border-radius:6px;background:var(--fill);overflow:hidden;display:flex;align-items:flex-end}
.cr-colbar i{display:block;width:100%;height:100%;background:#16a34a;transform-origin:bottom center;transition:transform .35s ease}
.cr-col span{font-size:11px;font-weight:600;color:var(--text2)}
.cr-rank{display:inline-flex;align-items:center;justify-content:center;width:30px;height:30px;border-radius:15px;background:var(--fill);font-weight:700;font-variant-numeric:tabular-nums}
.cr-rank.me{background:#16a34a;color:#fff}
`,
    state: () => ({ v: null, loaded: false, error: null, at: 0, page: null, hist: null, ask: null, busy: false, timer: null, pay: null, paid: null }),

    session(app) { app.state.loaded = false; app.state.v = null; load(app); },
    open(app) { load(app); tick(app); },
    close(app) { const s = app.state; s.page = null; s.ask = null; tick(app); },
    presence(app) { tick(app); },
    destroy(app) { if (app.state.timer) clearInterval(app.state.timer); },

    route: (app) => app.state.ask ? 'ask' : app.state.page || 'home',
    back(app) {
      const s = app.state;
      if (s.ask) { s.ask = null; return true; }
      if (s.page) { s.page = null; return true; }
      return false;
    },
    badge: (app) => (app.state.v && app.state.v.offer && !app.state.v.job ? 1 : 0),
    info(app) {
      const v = app.state.v;
      if (!v) return '';
      if (!v.onDuty) return T(app, 'ui_offduty_phone');
      return `${T(app, 'ui_earned')}: ${money(v.earned)}`;
    },
    x(app) {
      const v = app.state.v;
      if (!v || app.state.page || app.state.ask) return null;
      if (v.offer && !v.job) return { label: T(app, 'o_accept'), run: () => call(app, 'accept', { id: v.offer.id }) };
      return { label: T(app, 'ph_route'), run: () => call(app, 'route', {}) };
    },

    render(app, view) {
      const s = app.state;
      if (!s.loaded) return K.title(T(app, 'ph_app', 'Courier')) + K.empty({ icon: GLYPH, title: '…' });
      if (s.error && !s.v) return K.title('Courier') + K.empty({ icon: GLYPH, title: 'No connection', text: s.error, action: { label: 'Try again', act: 'reload' } });
      const v = s.v || {};
      const title = K.title(T(app, 'ph_app', 'Courier'));
      if (view && view.size === 'tablet') {
        const side = title + K.scroll(v.onDuty ? summaryView(app) : offView(app));
        const head = K.nav({ title: v.job ? T(app, 'ph_order') : v.offer ? T(app, 'ph_offer') : '' });
        const main = s.page === 'history' ? historyView(app)
          : head + K.scroll(v.onDuty ? workView(app) : K.empty({ icon: GLYPH, title: T(app, 'ph_app'), text: T(app, 'ui_offduty_phone') }));
        return K.screen('split', K.split(side, main, `cr-${v.onDuty ? 'on' : 'off'}-${s.page || ''}`) + sheet(app));
      }
      if (s.page === 'history') return K.screen('history', historyView(app), { slide: true });
      return K.screen(v.onDuty ? 'shift' : 'off', title + K.scroll(v.onDuty ? shiftView(app) : offView(app)) + sheet(app));
    },

    actions: {
      reload(app) { app.state.loaded = false; return load(app); },
      accept(app, d) { const v = app.state.v; const id = (d && d.id) || (v && v.offer && v.offer.id); if (id) return call(app, 'accept', { id }); },
      decline(app, d) { const v = app.state.v; const id = (d && d.id) || (v && v.offer && v.offer.id); if (id) return call(app, 'decline', { id }); },
      pause(app) { return call(app, 'pause', {}); },
      payto(app) { return choosePay(app); },
      scooter(app) { return call(app, 'scooter', {}); },
      photo(app, d) { return call(app, 'photo', { id: d.id }); },
      route(app) { return call(app, 'route', {}).then(() => app.toast(T(app, 'ph_route'))); },
      ask(app, d) { app.state.ask = d.what; },
      closeSheet(app) { app.state.ask = null; },
      signoff(app) { app.state.ask = null; return call(app, 'signoff', {}).then(() => app.toast(T(app, 'ph_signed_off'))); },
      abandon(app) { app.state.ask = null; return call(app, 'abandon', {}); },
      async history(app) {
        const s = app.state;
        s.page = 'history'; s.hist = null;
        try { s.hist = await app.request('history', {}); } catch (e) { s.page = null; app.toast(e.reason || 'No answer'); }
      },
      closeHistory(app) { app.state.page = null; },
    },

    on: {
      state(app, v) { take(app, v); },
      offerGone(app) { app.dismiss('offer'); },
    },
  });
})();
