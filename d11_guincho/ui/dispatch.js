const box=document.getElementById('dispatch');const esc=x=>String(x??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));let last='';
window.addEventListener('message',e=>{const m=e.data;if(m.action!=='dispatch')return;const serialized=JSON.stringify(m);if(serialized===last)return;last=serialized;const c=m.call;box.hidden=!c;if(!c)return;box.classList.toggle('expanded',m.accepted&&m.expanded);const k=m.keys||{};const t=m.t||{};const ty=m.types||{};const loc=p=>esc(p?.label||(p?Math.round(p.x)+', '+Math.round(p.y):t.tbd));box.innerHTML=`<div class="dispatch-top"><strong><span style="color:var(--accent)">${esc(t.brand)}</span> <span class="dispatch-code">${esc(t.code)}${c.id}</span></strong><span class="dispatch-state">${m.accepted?esc(t.on_call):esc(t.pending)}</span>${m.accepted?`<kbd>${esc(k.expand)}</kbd><span>${m.expanded?'−':'+'}</span>`:''}</div><h3>${esc(c.title)}</h3><p>${loc(c.pickup)}</p><div class="dispatch-meta">${esc(ty[c.type]||c.type)} · ${esc(c.car)}<span>${esc(t.currency)}${esc(c.pay)}</span></div>${m.accepted&&m.expanded?`<div class="dispatch-expanded"><div class="dispatch-description">${esc(c.description)}</div><dl><div><dt>${esc(t.pickup)}</dt><dd>${loc(c.pickup)}</dd></div><div><dt>${esc(t.drop)}</dt><dd>${loc(c.drop)}</dd></div></dl></div>`:''}<div class="dispatch-actions">${m.accepted?`<button><kbd>${esc(k.gps)}</kbd> ${esc(t.gps)}</button><button><kbd>${esc(k.details)}</kbd> ${esc(t.details)}</button>`:`<button class="accept-action"><kbd>${esc(k.accept)}</kbd> ${esc(t.accept)}</button><button><kbd>${esc(k.decline)}</kbd> ${esc(t.decline)}</button>`}</div>`});
const instructionRoot=document.getElementById('tow-instructions');
const instructionTimers={};
window.addEventListener('message',({data:m})=>{
 if(m.action!=='towInstruction'||!['cable','delivery'].includes(m.kind))return;
 let panel=document.getElementById('tow-hint-'+m.kind);
 clearTimeout(instructionTimers[m.kind]);
 if(m.hidden){panel?.remove();return}
 if(!panel){panel=document.createElement('article');panel.id='tow-hint-'+m.kind;panel.className='tow-instruction';instructionRoot.append(panel)}
 const meter=m.kind==='cable'&&Number.isFinite(m.value)&&Number.isFinite(m.maximum)&&m.maximum>0;
 const percentage=meter?Math.max(0,Math.min(100,m.value/m.maximum*100)):0;
 panel.innerHTML=`<div class="tow-instruction-head"><span><b>${esc(m.brand)}</b></span><strong>${esc(m.title)}</strong>${meter?`<small>${m.value.toFixed(1)} / ${m.maximum.toFixed(0)} m</small>`:''}</div><p>${esc(m.description)}</p>${meter?`<div class="tow-meter" role="meter" aria-label="${esc(m.meterLabel||'')}" aria-valuemin="0" aria-valuemax="${m.maximum}" aria-valuenow="${m.value}"><i style="width:${percentage}%;${percentage>87?'background:#e5b677':''}"></i></div>`:''}`;
 instructionTimers[m.kind]=setTimeout(()=>panel.remove(),m.kind==='delivery'?1800:650); // a entrega e reenviada a cada 1 s: tem de durar mais que isso
});
