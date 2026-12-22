(function () {
  'use strict';
  var app = document.getElementById('app');
  var v = null, at = 0, page = 'home', hist = null, ask = null, busy = false, timer = null, toastTimer = null, pay = null, paid = null;

  function T(k, fb) { return (v && v.t && v.t[k]) || fb || k; }
  function esc(s) { return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]; }); }
  function money(n) { return '$' + Math.floor(Math.abs(+n || 0)).toLocaleString('en-US'); }
  function km(m) { return ((+m || 0) / 1000).toFixed(1) + ' km'; }
  function mmss(s) { s = Math.max(0, Math.floor(s)); return Math.floor(s / 60) + ':' + String(s % 60).padStart(2, '0'); }
  function fmt(s) { var a = [].slice.call(arguments, 1), i = 0; return String(s).replace(/%[ds]/g, function () { return a[i++] == null ? '' : a[i - 1]; }); }
  function since() { return (Date.now() - at) / 1000; }
  function when(t) {
    var d = new Date((t < 1e12 ? t * 1000 : t)), now = new Date();
    var hm = String(d.getHours()).padStart(2, '0') + ':' + String(d.getMinutes()).padStart(2, '0');
    return d.toDateString() === now.toDateString() ? hm : d.toLocaleDateString() + ' ' + hm;
  }

  function toast(text) {
    var old = document.querySelector('.toast'); if (old) old.remove();
    var el = document.createElement('div'); el.className = 'toast'; el.textContent = text; document.body.appendChild(el);
    clearTimeout(toastTimer); toastTimer = setTimeout(function () { el.remove(); }, 2600);
  }

  function take(state) {
    if (!state || typeof state !== 'object' || !('onDuty' in state)) return;
    if (pay) state.payTo = pay;
    v = state; at = Date.now();
    tick(); render();
  }

  function tick() {
    var want = !!(v && v.onDuty && (v.offer || v.job));
    if (want && !timer) timer = setInterval(render, 1000);
    if (!want && timer) { clearInterval(timer); timer = null; }
  }

  function call(name, data) {
    if (busy) return Promise.resolve();
    busy = true;
    return PurePhone.request(name, data || {}).then(function (r) {
      busy = false;
      if (r && r.error) { toast(r.error); return r; }
      if (r && typeof r === 'object' && 'onDuty' in r) take(r);
      return r;
    }, function (e) {
      busy = false;
      toast(e && e.code ? T('no_answer', 'No answer') + ' (' + e.code + ')' : T('no_answer', 'No answer'));
    });
  }

  function hero(eb, title, big, sub, kind) {
    return '<div class="hero ' + (kind || '') + '"><span class="eb">' + esc(eb) + '</span><span class="t">' + esc(title) + '</span>'
      + (big ? '<span class="big">' + esc(big) + '</span>' : '') + (sub ? '<span class="sub">' + esc(sub) + '</span>' : '') + '</div>';
  }
  function tile(label, value) { return '<div class="tile"><span>' + esc(label) + '</span><b>' + esc(value) + '</b></div>'; }
  function row(o) {
    var tagName = o.act ? 'button' : 'div';
    return '<' + tagName + ' class="row' + (o.act ? ' act' : '') + (o.danger ? ' danger' : '') + '"' + (o.act ? ' type="button" data-act="' + o.act + '"' : '')
      + (o.what ? ' data-what="' + esc(o.what) + '"' : '') + '>'
      + (o.lead || '') + '<div class="main"><span>' + (o.html ? o.label : esc(o.label)) + '</span>'
      + (o.sub ? '<small>' + esc(o.sub) + '</small>' : '') + '</div>'
      + (o.value != null ? '<span class="val">' + (o.html ? o.value : esc(o.value)) + '</span>' : '')
      + (o.act && o.chev !== false ? '<span class="chev">›</span>' : '') + '</' + tagName + '>';
  }
  function group(header, rows, footer) {
    return '<section class="group">' + (header ? '<h2>' + esc(header) + '</h2>' : '') + rows.join('')
      + (footer ? '<div class="row"><div class="main"><small>' + esc(footer) + '</small></div></div>' : '') + '</section>';
  }
  function bar(total, left) {
    if (!total || left == null) return '';
    var gone = Math.max(0, total - left);
    return '<div class="bar"><i style="animation-duration:' + total + 's;animation-delay:-' + gone.toFixed(2) + 's"></i></div>';
  }
  function lines(m) { return m.lines.map(function (l) { return row({ label: l.qty + '× ' + l.label, value: money(l.qty * (l.price || 0)) }); }); }

  function offerView() {
    var f = v.offer, left = Math.max(0, (f.left || 0) - since()), market = f.kind === 'market' && f.market;
    var stops = market ? lines(f.market) : f.orders.map(function (o, i) {
      return row({ label: o.label || T('door_fallback') + ' ' + (i + 1), sub: o.items || '', value: km(o.meters) });
    });
    return hero(T('ph_offer'), market ? f.market.store : (f.restLabel || ''), money(f.payMin) + '–' + money(f.payMax),
      km(f.pickupM) + ' · ' + km(f.rideM) + ' · ' + mmss(left), 'offer')
      + bar(f.window || f.left, left)
      + group(market ? T('ph_list') : T('o_pay'), stops, market ? fmt(T('ph_refund'), f.market.estimate || 0) : '')
      + '<div class="two"><button type="button" class="plain" data-act="decline">' + esc(T('o_decline')) + '</button>'
      + '<button type="button" class="green" data-act="accept">' + esc(T('o_accept')) + '</button></div>';
  }

  function jobView() {
    var j = v.job, left = Math.max(0, (j.timeLeft || 0) - since()), market = j.kind === 'market' && j.market, step;
    if (market && j.phase === 'shop') step = fmt(T('ph_shop'), j.market.store);
    else if (j.phase === 'pickup') step = fmt(T('ph_pickup'), j.restLabel || '');
    else step = T('ph_deliver');
    function name(o) { return o.label || T('door_fallback') + ' ' + (j.orders.indexOf(o) + 1); }
    var photos = j.orders.filter(function (o) { return o.placed && !o.delivered; });
    if (photos.length) step = fmt(T('h_photo'), name(photos[0]));
    var stops = j.orders.map(function (o) {
      return row({ label: esc(name(o)), sub: o.items || km(o.meters), html: true,
        value: o.delivered ? '<span class="tag done">' + esc(T('ui_tag_done')) + '</span>' : esc(money(o.payMin) + '+') });
    });
    return hero(T('ph_order'), market ? j.market.store : (j.restLabel || ''), mmss(left), step, '')
      + group('', photos.map(function (o) {
        return row({ label: T('t_photo'), sub: photos.length > 1 ? name(o) : '', act: 'photo', what: o.id });
      }).concat(row({ label: T('ph_route'), act: 'route' })))
      + (market ? group(T('ph_list'), lines(j.market), fmt(T('ph_refund'), j.market.estimate || 0)) : '')
      + group(T('ui_deliveries'), stops)
      + group('', [row({ label: T('ui_abandon'), act: 'ask', what: 'abandon', danger: true, chev: false })]);
  }

  function shiftView() {
    var work;
    if (v.offer && !v.job) work = offerView();
    else if (v.job) work = jobView();
    else work = hero(v.level ? T('ui_level') + ' · ' + v.level : T('ph_app'), v.paused ? T('ui_pause') : T('ph_now'), null,
      v.paused ? T('ui_paused_note') : T('ui_waiting_phone'), v.paused ? 'off' : '');
    var tiles = '<div class="tiles">' + tile(T('ui_earned'), money(v.earned)) + tile(T('ui_deliveries'), String(v.orders || 0))
      + tile(T('ui_streak'), '+' + (v.streakPct || 0) + '%') + (v.rating ? tile(T('ui_rating'), (+v.rating).toFixed(1) + ' ★') : '') + '</div>';
    var rows = [];
    if (!v.job) rows.push(row({ label: v.paused ? T('ui_resume') : T('ui_pause'), act: 'pause', chev: false }));
    if (v.payTo) rows.push(row({ label: T('ui_pay_into'), value: T(v.payTo === 'cash' ? 'ui_cash' : 'ui_bank'), act: 'payto', chev: false }));
    if (v.canScooter) rows.push(row({ label: T('ui_new_scooter'), act: 'scooter', chev: false }));
    if (v.history) rows.push(row({ label: T('ui_history'), act: 'history' }));
    rows.push(row({ label: T('ui_stop'), act: 'ask', what: 'stop', danger: true, chev: false }));
    return work + tiles + group('', rows);
  }

  function offView() {
    var tiles = '<div class="tiles">' + tile(T('ui_deliveries'), String(v.deliveries || 0)) + tile(T('ui_today'), money(v.today))
      + tile(T('ui_total'), money(v.total)) + '</div>';
    var rows = [row({ label: T('ui_mark_hub'), sub: v.hub || '', act: 'route' })];
    if (v.history) rows.push(row({ label: T('ui_history'), act: 'history' }));
    return hero(T('ph_app'), v.hub || '', null, T('ui_offduty_phone'), 'off') + tiles + group('', rows);
  }

  function historyView() {
    var nav = '<div class="nav"><button type="button" data-act="back">‹ ' + esc(T('ph_app')) + '</button><b>' + esc(T('ui_history')) + '</b></div>';
    if (!hist) return nav + '<div class="empty">…</div>';
    var top = Math.max.apply(null, [1].concat(hist.days.map(function (d) { return d.value; })));
    var week = hist.days.reduce(function (a, d) { return a + d.value; }, 0);
    var chart = '<section class="group"><div class="chart">' + hist.days.map(function (d) {
      return '<div class="col"><div class="colbar"><i style="transform:scaleY(' + (d.value / top).toFixed(3) + ')"></i></div><span>' + esc(d.label) + '</span></div>';
    }).join('') + '</div></section>';
    var tiles = '<div class="tiles">' + tile(T('hi_week'), money(week)) + tile(T('hi_best'), String(hist.bestStreak || 0))
      + (hist.rating ? tile(T('ui_rating'), (+hist.rating).toFixed(1) + ' ★') : '') + '</div>';
    var level = hist.level ? group('', [row({ label: T('ui_level') + ' · ' + hist.level.label,
      sub: hist.level.to ? hist.level.xp + ' / ' + hist.level.to + ' XP → ' + hist.level.next : hist.level.xp + ' XP' })]) : '';
    var last = (hist.rows || []).slice(0, 15).map(function (r) {
      return row({ label: r.place || '?', sub: when(r.at) + (r.stars ? ' · ' + r.stars + ' ★' : ''), value: money(r.pay) });
    });
    var leaders = (hist.leaders || []).map(function (r, i) {
      return row({ lead: '<span class="rank' + (r.me ? ' me' : '') + '">' + (i + 1) + '</span>', label: r.name || '?',
        sub: T('ui_deliveries') + ' ' + (r.count || 0), value: money(r.earned) });
    });
    return nav + chart + tiles + level + group(T('hi_last'), last, last.length ? '' : T('hi_none'))
      + (leaders.length ? group(T('hi_leaders'), leaders) : '');
  }

  function sheetView() {
    if (!ask) return '';
    var text = ask === 'stop' ? T('ph_confirm_stop') : T('ph_confirm_abandon');
    var go = ask === 'stop' ? T('ui_stop') : T('ui_abandon');
    return '<div class="sheet-bg" data-act="closeSheet"><div class="sheet"><p>' + esc(text) + '</p><div class="two">'
      + '<button type="button" class="plain" data-act="closeSheet">' + esc(T('ui_back')) + '</button>'
      + '<button type="button" class="red" data-act="' + (ask === 'stop' ? 'signoff' : 'abandon') + '">' + esc(go) + '</button></div></div></div>';
  }

  function render() {
    var keep = app.scrollTop, body;
    if (!v) body = '<h1>' + esc(T('ph_app', 'Courier')) + '</h1><div class="empty">…</div>';
    else if (page === 'history') body = historyView();
    else body = '<h1>' + esc(T('ph_app', 'Courier')) + '</h1>' + (v.onDuty ? shiftView() : offView());
    app.innerHTML = '<main>' + body + '</main>' + sheetView();
    app.scrollTop = keep;
  }

  function choosePay() {
    var sending = !!pay;
    if (!sending) paid = v.payTo;
    pay = v.payTo = v.payTo === 'cash' ? 'bank' : 'cash';
    render();
    if (!sending) sendPay();
  }
  function sendPay() {
    var sent = pay;
    function settle() {
      pay = null;
      if (v) v.payTo = paid;
      render();
    }
    PurePhone.request('payto', { to: sent }).then(function (r) {
      if (!r || r.error) { toast(r && r.error || T('no_answer', 'No answer')); return settle(); }
      paid = sent;
      if (pay === sent) return settle();
      setTimeout(sendPay, 350);
    }, function () { toast(T('no_answer', 'No answer')); settle(); });
  }

  var ACTS = {
    accept: function () { if (v && v.offer) call('accept', { id: v.offer.id }); },
    decline: function () { if (v && v.offer) call('decline', { id: v.offer.id }); },
    pause: function () { call('pause'); },
    payto: choosePay,
    scooter: function () { call('scooter'); },
    photo: function (el) { call('photo', { id: el.getAttribute('data-what') }); },
    route: function () { call('route').then(function (r) { if (r === true) toast(T('ph_route')); }); },
    ask: function (el) { ask = el.getAttribute('data-what'); render(); },
    closeSheet: function () { ask = null; render(); },
    signoff: function () { ask = null; call('signoff').then(function () { toast(T('ph_signed_off')); }); },
    abandon: function () { ask = null; call('abandon'); },
    history: function () {
      page = 'history'; hist = null; render();
      PurePhone.request('history', {}).then(function (h) { if (h && !h.error) { hist = h; render(); } else { page = 'home'; render(); } },
        function () { page = 'home'; render(); toast(T('no_answer', 'No answer')); });
    },
    back: function () { page = 'home'; render(); },
  };
  app.addEventListener('click', function (e) {
    var el = e.target.closest('[data-act]');
    if (!el) return;
    if (el.classList.contains('sheet-bg') && e.target !== el) return;
    var fn = ACTS[el.getAttribute('data-act')];
    if (fn) fn(el);
  });

  PurePhone.onPush('state', take);
  PurePhone.onPush('offerGone', function () { });
  PurePhone.on('open', function () { page = 'home'; call('state'); });
  PurePhone.ready(function () { render(); call('state'); });
})();
