// Hospedeiro do whip_phone (mount mode: o whip_phone não aceita iframe). O client/app.lua registra este arquivo com
// exports.whip_phone:RegisterModule. Ele carrega o app (app.js) e o CSS que ficam ao lado e monta o app na caixa que o
// whip_phone entrega. A página do whip_phone não alcança os nossos NUI callbacks, então cada pedido vai por
// app.request('app') -> servidor (d11_guincho:app) -> cliente deste jogador -> volta (relé em server/job.lua).
// O whip_phone não tem galeria nem caixa de texto próprias: o app usa a caixa de texto dele mesmo.
(() => {
  const base = new URL('.', document.currentScript ? document.currentScript.src : 'https://cfx-nui-d11_guincho/ui/app/').href;
  const V = '20261227-doiscelulares';
  const ID = 'guincho';
  // Idioma: o client/app.lua poe ?lang= na URL deste arquivo (setr d11_guincho_locale). Os dois textos abaixo sao
  // os unicos que o whip_phone pede antes de o app falar com o servidor; o resto vem no 'state'.
  const src = document.currentScript ? document.currentScript.src : '';
  const lang = /[?&]lang=pt/.test(src) ? 'pt' : 'en';
  const WORDS = { en: { name: 'Tow', down: 'Service temporarily unavailable.' },
                  pt: { name: 'Guincho', down: 'Serviço temporariamente indisponível.' } }[lang];
  const loadScript = (src) => new Promise((ok, fail) => {
    if (window.TowApp) return ok();
    const s = document.createElement('script');
    s.src = src; s.onload = ok; s.onerror = fail;
    document.head.appendChild(s);
  });
  const ICON = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M2.5 15.5V12h9V8.5h4l3.5 4v3"/><path d="M11.5 12 7.5 6.5H4.5v2.6"/><path d="M4.5 9.1c-1.4 .9 .6 2.2 1.3 .9"/><circle cx="7" cy="16.5" r="2"/><circle cx="16.5" cy="16.5" r="2"/><path d="M9 16.5h5.5M2.5 15.5h2.4M18.6 15.5H21"/></svg>';
  // a barra de status e a barra inicial do whip_phone ficam por cima da caixa: o app fica dentro da área segura dele
  const SAFE = '\n#app{--qs-safe-top:var(--safe-top,0px);--qs-safe-bottom:var(--safe-bottom,0px)}\n';
  Promise.all([
    loadScript(base + 'app.js?v=' + V),
    fetch(base + 'style.css?v=' + V).then((r) => r.text()),
  ]).then(([, css]) => {
    const live = new Map();
    let wantPage = null;   // página pedida por um aviso tocado antes de o app montar
    WhipPhone.module({
      id: ID, name: WORDS.name, version: '1.1.0', order: 61, icon: ICON,
      css: css + SAFE,
      mount(app, el) {
        const request = (action, data = {}) => app.request('app', { ...data, action })
          .catch((e) => ({ ok: false, error: (e && e.reason) || WORDS.down }));
        const inst = window.TowApp.mount(el, { request, lang });
        live.set(el, inst);
        if (wantPage) { inst.go(wantPage); wantPage = null; }
      },
      update() {},
      // aviso tocado (server/job.lua manda args = { page }) ou aberto por outro app
      open(app, args) {
        const page = args && typeof args.page === 'string' ? args.page : null;
        if (!page) return;
        if (live.size) live.forEach((inst) => inst.go(page)); else wantPage = page;
      },
      // F6 do painel do chamado (client/app.lua, OpenTowApp): abre o app; o detalhe vem no próximo 'state'
      on: { show(app) { app.open(ID); live.forEach((inst) => inst.refresh()); } },
      unmount(app, el) { const inst = live.get(el); if (inst) inst.unmount(); live.delete(el); },
    });
  }).catch((e) => console.warn('[d11_guincho] the whip_phone app did not load:', e));
})();
