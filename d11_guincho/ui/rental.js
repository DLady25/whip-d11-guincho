(() => {
 const root=document.getElementById('rental');
 const escape=x=>String(x??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
 let data=null,selected=1,busy=false,t={};
 const money=x=>new Intl.NumberFormat(t.locale||'en-US',{style:'currency',currency:t.currency||'USD',maximumFractionDigits:0}).format(x);
 const truck='<svg viewBox="0 0 40 28" fill="none" aria-hidden="true"><path d="M3 8h21v13H3zM24 13h7l6 6v2H24M6 5h16" stroke="currentColor" stroke-width="2"/><circle cx="10" cy="23" r="3" fill="currentColor"/><circle cx="30" cy="23" r="3" fill="currentColor"/></svg>';
 async function post(action,body={}){const r=await fetch(`https://${GetParentResourceName()}/${action}`,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(body)});return r.json()}
 const photos={'Flatbed':'d11_flatbed','Sandstorm D205':'onx_towstorm','Bison 45XD':'onx_tftowson','Bison 45XD Crew':'onx_tftowson2'};
 const picture=name=>photos[name]?`<span class="rental-photo">${truck}<img src="vehicles/${photos[name]}.webp" alt=""></span>`:truck;
 function render(){
  root.innerHTML=`<div class="rental-card" role="dialog" aria-modal="true" aria-labelledby="rental-title"><header class="rental-top"><span class="rental-brand"><b>${escape(t.brand)}</b></span><span>${escape(t.desk)}</span><button id="rental-close" aria-label="${escape(t.close)}">×</button></header><div class="rental-body"><p class="rental-kicker">${escape(data.label)}</p><h2 id="rental-title">${escape(t.title)}</h2><p class="rental-subtitle">${escape(t.subtitle)}</p><div class="rental-models">${data.models.map((name,i)=>`<button class="rental-model ${selected===i+1?'selected':''}" data-model="${i+1}" aria-pressed="${selected===i+1}">${picture(name)}<span>${escape(name)}<small>${escape(t.flatbed)}</small></span><i>${selected===i+1?'✓':'○'}</i></button>`).join('')}</div><div class="rental-cost"><span>${escape(t.rent)}</span><strong>${money(data.rent)}</strong><span>${escape(t.deposit)}</span><strong>${money(data.deposit)}</strong></div><div class="rental-total"><span>${escape(t.total)}</span><strong>${money(data.rent+data.deposit)}</strong></div><p class="rental-note">${escape(t.note)}</p><p id="rental-error" role="alert"></p><button id="rental-confirm">${escape(t.confirm)} <span>↗</span></button><small class="rental-footer">${escape(t.footer)}</small></div></div>`;
  root.querySelectorAll('.rental-photo img').forEach(img=>{img.onerror=()=>img.remove();img.onload=()=>img.parentElement.classList.add('loaded');if(img.complete&&img.naturalWidth)img.onload()});
  root.querySelectorAll('[data-model]').forEach(button=>button.onclick=()=>{if(!busy){selected=Number(button.dataset.model);render()}});
  document.getElementById('rental-close').onclick=close;
  document.getElementById('rental-confirm').onclick=confirm;
 }
 async function close(){try{await post('rentalClose');root.hidden=true;data=null}catch{document.getElementById('rental-error').textContent=t.close_failed}}
 async function confirm(){if(busy||!data)return;busy=true;const button=document.getElementById('rental-confirm');button.disabled=true;button.textContent=t.confirming;try{const result=await post('rentalConfirm',{model:selected});if(!result.ok)throw Error(result.error||t.unconfirmed)}catch(e){const error=document.getElementById('rental-error');if(error)error.textContent=e.message}finally{busy=false;if(data&&!root.hidden){button.disabled=false;button.textContent=t.confirm+' ↗'}}}
 window.addEventListener('message',({data:m})=>{if(m.action!=='rental')return;root.hidden=!m.open;if(!m.open){data=null;return}data=m;t=m.t||{};selected=1;busy=false;render();document.documentElement.lang=t.locale||'en';document.getElementById('rental-confirm').focus()});
 window.addEventListener('keydown',e=>{if(e.key==='Escape'&&!root.hidden){e.preventDefault();close()}});
})();
