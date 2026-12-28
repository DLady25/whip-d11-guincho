// App Guincho do celular. Um app só, para qualquer celular: TowApp.mount(root, host) desenha dentro de `root`
// (qualquer elemento) e só fala com o jogo pelo `host`:
//   host.request(action, data)  -> Promise da resposta (client/app.lua, appAction)
//   host.pickPhoto()            -> opcional: Promise da URL https de uma foto da galeria do celular (ou null)
//   host.textPrompt({ title, message }) -> opcional: caixa de texto do próprio celular (Promise do texto ou null);
//                                  sem ela o app abre a sua própria caixa
// Devolve { unmount(), refresh(), go(page) }. Hospedeiros: iframe.js (qs-smartphone e qualquer celular de iframe) e
// whip.js (whip_phone, mount mode). Sem globais e sem onclick no HTML: tudo é ouvido em `root`.
(function () {
'use strict';
// Boot strings: the two lines the app shows before the first answer from the server arrives (the dictionary comes
// with it, in `state.i18n`). The host says which language in `host.lang` (the ?lang= of the page it loaded us from).
const BOOT = {
  en: { brand: 'TOW', my_vehicles: 'My vehicles', connecting: 'Connecting to dispatch...' },
  pt: { brand: 'GUINCHO', my_vehicles: 'Meus veículos', connecting: 'Conectando à central…' },
};
const SHELL = (b) => `<main id="app">
  <header class="top"><div class="brand"><span class="badge-logo">LS</span><strong>${b.brand}</strong></div><button class="avatar" data-go="owner" aria-label="${b.my_vehicles}">⌂</button></header>
  <div class="screen" id="screen"><p class="empty">${b.connecting}</p></div>
  <nav class="nav" id="nav"></nav>
  <div id="overlay"></div>
  <div id="toasts" role="status"></div>
</main>`;
const ICONS = {
  home: '<path d="m3 10 9-7 9 7v10H3z"/><path d="M9 20v-7h6v7"/>',
  calls: '<path d="M6 3h12v18H6zM9 7h6M9 11h6M9 15h3"/>',
  truck: '<path d="M2 7h12v10H2zM14 10h5l3 4v3h-8"/><circle cx="6" cy="18" r="2"/><circle cx="18" cy="18" r="2"/>',
  report: '<path d="M5 3h10l4 4v14H5zM9 11h6M9 15h6M12 7v0"/>',
  owner: '<path d="m5 10 2-5h10l2 5v9H5zM5 11h14M8 15h1M15 15h1"/>',
};
const PAGE_IDS = ['home', 'calls', 'truck', 'report', 'owner'];
// Filters match call.type, which the server keeps as a fixed internal value; `types` turns it into the player's language.
const FILTER_TYPES = [null, 'Polícia', 'NPC', 'Particular', 'Irregularidade'];
const ic = (n) => `<svg class="icon" viewBox="0 0 24 24" aria-hidden="true">${ICONS[n]}</svg>`;
const esc = (x) => String(x ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));


function createApp(root, host) {
const boot = BOOT[host.lang === 'pt' ? 'pt' : 'en'];
let T = boot;
const tx = (k) => String(T[k] ?? boot[k] ?? '');
const fmt = (k, ...a) => tx(k).replace(/%s/g, () => a.shift());
const money = (x) => new Intl.NumberFormat(T.locale || 'en-US', { style: 'currency', currency: T.currency || 'USD', maximumFractionDigits: 0 }).format(x || 0);
let types = {};
const kindOf = (v) => types[v] || v;
root.lang = host.lang === 'pt' ? 'pt-BR' : 'en';
root.innerHTML = SHELL(boot);
const $ = (s) => root.querySelector(s);
const screen = $('#screen'), overlay = $('#overlay');
// telas largas (celular dobrável aberto, tablet): pela forma da caixa do app, não da janela
const fit = () => { const w = root.clientWidth, h = root.clientHeight; root.classList.toggle('tw-wide', h > 0 && w / h >= 0.8); };
const ro = typeof ResizeObserver === 'function' ? new ResizeObserver(fit) : null;
if (ro) ro.observe(root);
fit();
const timers = [], listeners = [];
const every = (fn, ms) => { timers.push(setInterval(fn, ms)); };
const on = (type, fn) => { root.addEventListener(type, fn); listeners.push([type, fn]); };
const hasGallery = typeof host.pickPhoto === 'function';
let state = null, page = 'home', detailId = null, busy = false, filter = null, photo = null, selectedVehicle = null, toastTimer = 0, dead = false;

function toast(text) {
  const box = $('#toasts');
  box.textContent = '';
  const el = document.createElement('div');
  el.className = 'toast';
  el.textContent = text;
  box.append(el);
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => el.remove(), 4000);
}
const rpc = (action, data = {}) => host.request(action, data);
async function refresh() {
  try {
    const value = await rpc('state');
    if (dead) return;
    if (!value || !value.ok) throw Error((value && value.error) || tx('no_answer'));
    state = value;
    if (value.i18n) { T = value.i18n; root.lang = T.lang || root.lang; }
    if (value.types) types = value.types;
    if (value.openDetail) { page = 'calls'; detailId = value.openDetail; }
    render();
  } catch (e) { if (!state && !dead) screen.innerHTML = '<p class="empty">' + esc(e.message) + '</p>'; }
}
async function act(action, data = {}) {
  if (busy) return;
  busy = true;
  try {
    const result = await rpc(action, data);
    if (!result || !result.ok) throw Error((result && result.error) || tx('failed'));
    toast(tx('done'));
    await refresh();
    return result;
  } catch (e) { toast(e.message); } finally { busy = false; }
}
function go(p) {
  if (p === 'report' && page !== 'report') { photo = null; selectedVehicle = null; }
  page = p; detailId = null;
  render();
  screen.scrollTop = 0;
}
function detail(id) { detailId = id; page = 'calls'; render(); screen.scrollTop = 0; }
const title = (k, h) => `<div class="eyebrow light">${k}</div><div class="heading"><h2>${h}</h2></div>`;

// ---- caixas por cima da tela
function closeOverlay() { overlay.innerHTML = ''; }
function modal(inner) { overlay.innerHTML = `<div class="modal-wrap" role="dialog" aria-modal="true"><div class="modal">${inner}</div></div>`; }
function confirmAction(heading, text, action) {
  modal(`<h3>${esc(heading)}</h3><p>${esc(text)}</p><button class="primary" data-modal="ok">${esc(tx('confirm'))}</button><button class="secondary" data-modal="cancel">${esc(tx('back'))}</button>`);
  overlay.querySelector('[data-modal="ok"]').onclick = () => { closeOverlay(); action(); };
  overlay.querySelector('[data-modal="cancel"]').onclick = closeOverlay;
}
/** Texto digitado: a caixa do próprio celular quando ele tem uma (qs-smartphone), senão a do app. */
function askText(heading, message) {
  if (typeof host.textPrompt === 'function') return host.textPrompt({ title: heading, message });
  return new Promise((resolve) => {
    modal(`<h3>${esc(heading)}</h3><p>${esc(message)}</p><textarea id="promptText" minlength="10" maxlength="500"></textarea><button class="primary" data-modal="ok" style="margin-top:12px">${esc(tx('continue'))}</button><button class="secondary" data-modal="cancel">${esc(tx('back'))}</button>`);
    const done = (v) => { closeOverlay(); resolve(v); };
    overlay.querySelector('[data-modal="ok"]').onclick = () => {
      const text = overlay.querySelector('#promptText').value.trim();
      if (text.length < 10) return toast(tx('min_letters'));
      done(text);
    };
    overlay.querySelector('[data-modal="cancel"]').onclick = () => done(null);
    overlay.querySelector('#promptText').focus();
  });
}
async function chooseVehicle() {
  const result = await rpc('vehicles');
  if (!result || !result.ok) throw Error((result && result.error) || tx('failed'));
  if (!result.vehicles.length) throw Error(tx('no_nearby'));
  return new Promise((resolve) => {
    modal(`<h3>${esc(tx('nearby_title'))}</h3><p>${esc(tx('nearby_text'))}</p>${result.vehicles.map((v, i) => `<button class="secondary" data-vehicle="${i}">${esc(v.plate)} · ${esc(v.model)} · ${v.distance} m</button>`).join('')}<button class="secondary" data-modal="cancel">${esc(tx('back'))}</button>`);
    const done = (v) => { closeOverlay(); resolve(v); };
    overlay.querySelectorAll('[data-vehicle]').forEach((button) => { button.onclick = () => done(result.vehicles[Number(button.dataset.vehicle)]); });
    overlay.querySelector('[data-modal="cancel"]').onclick = () => done(null);
  });
}

// ---- telas
const place = (p) => esc((p && p.label) || (p ? `${Math.round(p.x)}, ${Math.round(p.y)}` : tx('tbd')));
function distance(p) {
  if (!p || !state.position) return '';
  return (Math.hypot(p.x - state.position.x, p.y - state.position.y) / 1000).toFixed(1) + ' km';
}
function card(c) {
  return `<article class="card"><div class="row"><span class="pill blue">${esc(kindOf(c.type))}</span><span class="muted">${distance(c.pickup)}</span></div><h4>${esc(c.title)}</h4><div class="muted">${place(c.pickup)}</div><div class="meta"><span>${esc(tx('vehicle_only'))}</span><span class="money">${money(c.pay)}</span></div><button class="secondary" data-detail="${c.id}">${esc(tx('see_call'))} ↗</button></article>`;
}
function homePage() {
  const request = state.request
    ? `<div class="card"><h3>${esc(tx('your_request'))}</h3><p>${esc(state.request.status === 'open' ? tx('waiting_operator') : tx('operator_coming'))}</p>${state.request.status === 'open' ? `<button class="secondary" data-cancel-request="${state.request.id}">${esc(tx('cancel_request'))}</button>` : ''}</div>`
    : `<button class="secondary" data-private>${esc(tx('ask_private'))} · ${money(state.privatePrice)}</button>`;
  return title(tx('home_kicker'), tx('home_title'))
    + `<div class="card hero"><span class="stamp">TOW</span><span class="pill">● ${esc(state.onDuty ? tx('on_duty') : tx('off_duty'))}</span><h3>${esc(state.onDuty ? tx('ready_line') : tx('idle_line'))}</h3><p>${esc(tx('duty_text'))}</p><button class="primary" data-do="duty">${esc(state.onDuty ? tx('clock_off') : tx('clock_on'))} ↗</button></div>`
    + `<div class="split"><div class="card stat"><span class="eyebrow light">${esc(tx('earned'))}</span><strong>${money(state.earned)}</strong><small>${esc(fmt('jobs_done', state.completed))}</small></div><div class="card stat"><span class="eyebrow light">${esc(tx('your_truck'))}</span><strong>${esc(state.rental ? tx('rented') : tx('not_rented'))}</strong><button class="link" data-go="truck">${esc(tx('see_fleet'))} ↗</button></div></div>`
    + (state.active ? card(state.active) : '<div class="empty">' + esc(state.onDuty ? tx('waiting_calls') : tx('clock_on_hint')) + '</div>')
    + request;
}
function callPage(c) {
  const mine = state.active && state.active.id === c.id;
  const head = `<button class="back" data-go="calls">← ${esc(tx('back_to_calls'))}</button>` + title(esc(kindOf(c.type)), esc(c.title))
    + `<div class="card"><span class="pill blue">${esc(c.status)}</span><h4>${esc(c.car)}</h4><p class="muted">${esc(c.description)}</p><div class="steps"><div class="step done">${esc(tx('step_pickup'))}<small>${place(c.pickup)}</small></div><div class="step">${esc(tx('step_load'))}</div><div class="step">${esc(tx('step_drop'))}<small>${place(c.drop)}</small></div></div><div class="money">${money(c.pay)}</div></div>`;
  if (!mine) return head + `<button class="primary" data-accept="${c.id}">${esc(tx('accept_call'))} ↗</button>`;
  return head + `<button class="primary" data-gps="${c.id}">${esc(tx('gps_pickup'))} ↗</button>`
    + (c.drop ? `<button class="secondary" data-gps="${c.id}" data-dest>${esc(tx('gps_drop'))} ↗</button>` : '')
    + (c.type === 'Particular' ? `<label class="field">${esc(tx('agreed_drop'))}</label><select id="destination">${state.points.map((p, i) => (p.kind === 'drop' ? `<option value="${i + 1}">${esc(p.label)}</option>` : '')).join('')}</select><button class="secondary" data-destination="${c.id}">${esc(tx('confirm_drop'))}</button>` : '')
    + (c.type === 'NPC' && c.repairable !== false ? `<button class="secondary" data-repair="${c.id}">${esc(tx('repair_btn'))}</button>` : '')
    + `<p class="notice">${esc(tx('auto_close'))}</p><button class="secondary" data-cancel="${c.id}">${esc(tx('cancel_call'))}</button>`;
}
function callsPage() {
  const c = detailId && state.calls.find((x) => x.id === detailId);
  if (c) return callPage(c);
  return title(tx('calls_kicker'), tx('calls_title'))
    + `<div class="tabs">${FILTER_TYPES.map((v) => `<button class="${filter === v ? 'active' : ''}" data-filter="${v == null ? '' : esc(v)}">${esc(v == null ? tx('filter_all') : kindOf(v))}</button>`).join('')}</div>`
    + `<div class="grid-wide">${state.calls.filter((x) => filter == null || x.type === filter).map(card).join('') || `<p class="empty">${esc(tx('no_calls'))}</p>`}</div>`;
}
function truckPage() {
  return title(tx('truck_kicker'), tx('truck_title'))
    + `<div class="card"><p class="muted">${esc(tx('truck_text'))}</p>${state.rental ? `<span class="pill blue">${esc(tx('rental_active'))}</span><h4>${esc(state.rental.model)}</h4>` : ''}</div>`
    + state.points.map((p, i) => (p.kind === 'rental' ? `<div class="card"><h4>${esc(p.label)}</h4><button class="primary" data-gps-point="${i + 1}">${esc(tx('mark_rental'))} ↗</button></div>` : '')).join('')
    + (state.points.some((p) => p.kind === 'rental') ? '' : `<p class="empty">${esc(tx('no_rental_point'))}</p>`);
}
// Servidor antigo (sem o campo) = foto obrigatória, como sempre foi.
function photoNeeded() { return !state || state.photoRequired !== false; }
function reportPage() {
  // O servidor só exige foto quando há celular com galeria (qs-smartphone). Se ele exige e este celular não tem
  // galeria (whip_phone ao lado do qs), o app avisa em vez de deixar preencher à toa.
  if (photoNeeded() && !hasGallery) {
    return title(tx('report_kicker'), tx('report_title'))
      + `<div class="notice">${esc(tx('photo_needed'))}</div>`;
  }
  const reasons = ['reason_access', 'reason_parking', 'reason_abandoned', 'reason_road']
    .map((k) => `<option>${esc(tx(k))}</option>`).join('');
  const form = `<form id="reportForm"><button class="secondary" type="button" id="reportVehicle" data-report-vehicle>${esc(tx('pick_vehicle'))}</button><label class="field">${esc(tx('reason'))}</label><select id="reason">${reasons}</select><label class="field" for="description">${esc(tx('describe'))}</label><textarea id="description" required minlength="10" maxlength="500"></textarea>`;
  if (!hasGallery) {
    return title(tx('report_kicker'), tx('report_title'))
      + `<div class="notice">${esc(tx('report_hint'))}</div>${form}<button class="primary" style="margin-top:16px" type="submit">${esc(tx('file_removal'))}</button></form>`;
  }
  return title(tx('report_kicker'), tx('report_title'))
    + `<div class="notice">${esc(tx('report_hint_photo'))}</div>${form}<button class="photo" type="button" data-photo>${esc(photo ? '✓ ' + tx('photo_attached') : tx('attach_photo'))}</button><button class="primary" style="margin-top:16px" type="submit">${esc(tx('file_removal'))}</button></form>`;
}
function ownerPage() {
  return title(tx('owner_kicker'), tx('owner_title'))
    + (state.history.map((r) => `<div class="card"><span class="pill blue">${esc(r.status)}</span><h4>${esc(r.car)}</h4><p class="muted">${esc(r.description)}</p>${r.photo && /^https:\/\//.test(r.photo) ? `<img class="proof" src="${esc(r.photo)}" alt="${esc(tx('photo_alt'))}">` : ''}<p class="muted">${place(r.drop)}</p>${r.drop ? `<button class="primary" data-gps="${r.id}">${esc(tx('find_yard'))} ↗</button>` : ''}</div>`).join('') || `<p class="empty">${esc(tx('owner_empty'))}</p>`);
}
function render() {
  if (!state) return;
  $('#nav').innerHTML = PAGE_IDS.map((id) => `<button class="${page === id ? 'active' : ''}" data-go="${id}">${ic(id)}<span>${esc(tx('nav_' + id))}</span></button>`).join('');
  screen.innerHTML = page === 'calls' ? callsPage() : page === 'truck' ? truckPage() : page === 'report' ? reportPage() : page === 'owner' ? ownerPage() : homePage();
}

// ---- remoção com foto e pedido particular
async function selectReportVehicle() {
  try {
    const v = await chooseVehicle();
    if (!v) return;
    if (selectedVehicle !== v.vehicle) {
      photo = null;
      const button = $('.photo');   // a ficha sem foto (celular sem galeria) não tem este botão
      if (button) button.textContent = tx('attach_photo');
    }
    selectedVehicle = v.vehicle;
    $('#reportVehicle').textContent = v.plate + ' · ' + v.model;
  } catch (e) { toast(e.message); }
}
async function attachGalleryPhoto() {
  try {
    if (!selectedVehicle) throw Error(tx('pick_before_photo'));
    const nearby = await rpc('vehicles');
    if (!nearby || !nearby.ok || !nearby.vehicles.some((v) => v.vehicle === selectedVehicle)) throw Error(tx('vehicle_left'));
    const url = await host.pickPhoto();
    if (!url) return;
    photo = url;
    const button = $('.photo');
    if (button) button.textContent = '✓ ' + tx('photo_attached');
  } catch (e) { toast(e.message); }
}
async function privateRequest() {
  try {
    const vehicle = await chooseVehicle();
    if (!vehicle) return;
    const description = await askText(fmt('private_title', vehicle.plate), fmt('private_text', money(state.privatePrice)));
    if (!description) return;
    confirmAction(tx('private_confirm'), fmt('private_hold', vehicle.plate + ' · ' + vehicle.model, money(state.privatePrice)),
      () => act('private', { vehicle: vehicle.vehicle, description }));
  } catch (e) { toast(e.message); }
}

on('click', (ev) => {
  const b = ev.target.closest && ev.target.closest('button');
  if (!b || !root.contains(b) || overlay.contains(b)) return;   // as caixas do #overlay têm os seus próprios cliques
  const d = b.dataset;
  if (d.go) return go(d.go);
  if (d.detail) return detail(Number(d.detail));
  if (d.filter !== undefined) { filter = d.filter || null; return render(); }
  if (d.do) return act(d.do);
  if (d.accept) return act('accept', { id: Number(d.accept) });
  if (d.gps) return act('gps', 'dest' in d ? { id: Number(d.gps), destination: true } : { id: Number(d.gps) });
  if (d.gpsPoint) return act('gps', { point: Number(d.gpsPoint) });
  if (d.destination) return act('destination', { id: Number(d.destination), point: Number($('#destination').value) });
  if (d.repair) return act('repair', { id: Number(d.repair) });
  if (d.cancel) return confirmAction(tx('cancel_confirm'), tx('cancel_text'), () => act('cancel', { id: Number(d.cancel) }));
  if (d.cancelRequest) return confirmAction(tx('cancel_req_title'), tx('cancel_req_text'), () => act('cancelRequest', { id: Number(d.cancelRequest) }));
  if ('private' in d) return privateRequest();
  if ('reportVehicle' in d) return selectReportVehicle();
  if ('photo' in d) return attachGalleryPhoto();
});
on('submit', async (ev) => {
  if (!ev.target || ev.target.id !== 'reportForm') return;
  ev.preventDefault();
  if (photoNeeded() && (!photo || !selectedVehicle)) return toast(tx('need_photo'));
  if (!selectedVehicle) return toast(tx('need_vehicle'));
  await act('report', { vehicle: selectedVehicle, photo: photo || undefined, reason: $('#reason').value, description: $('#description').value });
});

refresh();
every(() => { if (!busy && page !== 'report' && !document.hidden) refresh(); }, 8000);

return {
  refresh,
  go(p) { if (PAGE_IDS.includes(p)) { if (state) go(p); else page = p; } },
  unmount() {
    dead = true;
    timers.forEach(clearInterval);
    clearTimeout(toastTimer);
    if (ro) ro.disconnect();
    listeners.forEach(([type, fn]) => root.removeEventListener(type, fn));
    root.innerHTML = '';
  },
};
}
window.TowApp = { mount: (root, host) => createApp(root, host) };
})();
