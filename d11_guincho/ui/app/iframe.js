// Hospedeiro de iframe (qs-smartphone): monta o app na página inteira e fala com o jogo pelo NUI callback tow:action.
// A galeria de fotos e a caixa de texto vêm da ponte do qs (QSPhoneBridge, carregada pelo index.html); sem a ponte o
// app avisa que não há galeria e usa a sua própria caixa de texto.
(() => {
  const RES = 'd11_guincho';
  // Idioma: o client/app.lua poe ?lang= na URL desta pagina (setr d11_guincho_locale).
  const lang = new URLSearchParams(location.search).get('lang') === 'pt' ? 'pt' : 'en';
  const WORDS = { en: { gallery: 'QS gallery unavailable.' }, pt: { gallery: 'Galeria QS indisponível.' } }[lang];
  const post = (name, body, ms) => fetch(`https://${RES}/${name}`, {
    method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body),
    signal: ms ? AbortSignal.timeout(ms) : undefined,
  });
  const phone = window.QSPhoneBridge && window.QSPhoneBridge.create({ appId: 'd11tow', targetOrigin: 'https://cfx-nui-qs-smartphone' });
  const host = {
    lang,
    request: (action, data = {}) => post('tow:action', { ...data, action }, 20000).then((r) => r.json()),
    async pickPhoto() {
      if (!phone) throw Error(WORDS.gallery);
      const media = await phone.api.pickGalleryMedia({ mediaFilter: 'photos' });
      return (media && (media.url || (media.media && media.media.url))) || null;
    },
  };
  if (phone) host.textPrompt = (o) => phone.api.openTextPrompt(o);
  document.documentElement.lang = lang === 'pt' ? 'pt-BR' : 'en';
  window.TowApp.mount(document.getElementById('root'), host);

  // Teclado: enquanto um campo do app tem foco, o jogo não recebe as teclas. Aluguel curto e renovável (client/app.lua),
  // para o jogo voltar a receber mesmo se o iframe fechar sem avisar.
  let typingActive = false;
  const sendTyping = (active) => { post('tow:typing', { active }).catch(() => {}); };
  const syncTyping = () => {
    const el = document.activeElement;
    const active = !document.hidden && document.hasFocus() && !!el && (el.matches('input,textarea,select') || el.isContentEditable);
    if (active || typingActive) { typingActive = active; sendTyping(active); }
  };
  const release = () => { typingActive = false; sendTyping(false); };
  document.addEventListener('focusin', syncTyping);
  document.addEventListener('focusout', () => setTimeout(syncTyping, 0));
  document.addEventListener('visibilitychange', syncTyping);
  window.addEventListener('blur', release);
  window.addEventListener('pagehide', release);
  setInterval(syncTyping, 500);
})();
