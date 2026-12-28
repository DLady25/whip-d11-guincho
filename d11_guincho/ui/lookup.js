(() => {
 const root=document.getElementById('lookup');
 const escape=x=>String(x??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
 let t={},types={};
 const money=x=>new Intl.NumberFormat(t.locale||'en-US',{style:'currency',currency:t.currency||'USD',maximumFractionDigits:0}).format(x||0);
 const kind=x=>types[x]||x;
 const icon=d=>`<svg class="lk-icon" viewBox="0 0 24 24" aria-hidden="true">${d}</svg>`;
 const car=icon('<path d="M5 16h14M6 16l1.5-5h9L18 16M4 16v3h3v-3M17 16v3h3v-3"/><circle cx="8" cy="13.5" r=".6"/><circle cx="16" cy="13.5" r=".6"/>');
 const pin=icon('<path d="M12 21s6-5.4 6-11a6 6 0 0 0-12 0c0 5.6 6 11 6 11z"/><circle cx="12" cy="10" r="2"/>');
 const camera=icon('<path d="M4 8h3l2-2h6l2 2h3v11H4z"/><circle cx="12" cy="13" r="3.5"/>');
 const shield=icon('<path d="M12 3l7 3v5c0 4.5-3 8-7 10-4-2-7-5.5-7-10V6z"/>');
 const STATUS=()=>({yard:['attention',t.status_yard],transport:['neutral',t.status_transport],released:['good',t.status_released],review:['critical',t.status_review]});
 const UNIT=()=>({free:['good',t.unit_free],busy:['attention',t.unit_busy],transport:['attention',t.unit_transport]});
 const HINT=()=>({yard:t.hint_yard,transport:t.hint_transport,released:t.hint_released,review:t.hint_review});
 const status=(map,key,fallback,suffix='')=>{const [tone,label]=map[key]||map[fallback];return `<span class="lk-status" data-tone="${tone}">${label}${suffix}</span>`};
 let data=null,now=0,tab='home',sel=0;
 const fmt=(s,...a)=>String(s??'').replace(/%s/g,()=>a.shift());
 async function post(action,body={}){const r=await fetch(`https://${GetParentResourceName()}/${action}`,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(body)});return r.json()}
 const when=t=>{const d=new Date(t*1000),today=new Date(now*1000),y=new Date(today);y.setDate(today.getDate()-1);
  const h=d.toLocaleTimeString(t.locale||'en-US',{hour:'2-digit',minute:'2-digit'});
  return d.toDateString()===today.toDateString()?fmt(t.today,h):d.toDateString()===y.toDateString()?fmt(t.yesterday,h):`${d.toLocaleDateString(t.locale||'en-US',{day:'2-digit',month:'2-digit'})}, ${h}`};
 const ago=t=>{const m=Math.max(0,Math.round((now-t)/60));return m<60?`${m} min`:`${Math.floor(m/60)}h${String(m%60).padStart(2,'0')}`};
 function home(){
  const s=data.stats;
  return `<div class="lk-stats"><div class="lk-stat"><span class="lk-label">${escape(t.stat_on_duty)}</span><b>${s.onDuty}</b></div><div class="lk-stat"><span class="lk-label">${escape(t.stat_trucks)}</span><b>${s.trucks}</b></div><div class="lk-stat"><span class="lk-label">${escape(t.stat_open)}</span><b>${s.open}</b></div><div class="lk-stat"><span class="lk-label">${escape(t.stat_in_yard)}</span><b>${s.inYard}</b></div></div>
  <span class="lk-label">${escape(t.how_it_works)}</span><ol class="lk-steps">
  <li><i>1</i><div><strong>${escape(t.step1_title)}</strong>${escape(t.step1_text)}</div></li>
  <li><i>2</i><div><strong>${escape(t.step2_title)}</strong>${escape(t.step2_text)}</div></li>
  <li><i>3</i><div><strong>${escape(t.step3_title)}</strong>${escape(t.step3_text)}</div></li>
  <li><i>4</i><div><strong>${escape(t.step4_title)}</strong>${escape(fmt(t.step4_text,money(data.rental),money(data.deposit)))}</div></li>
  <li><i>5</i><div><strong>${escape(t.step5_title)}</strong>${escape(t.step5_text)}</div></li></ol>`;
 }
 function feed(){
  if(!data.feed.length)return `<p class="lk-none">${escape(fmt(t.feed_empty,data.days))}</p>`;
  return `<table class="lk-table"><tr><th>${escape(t.col_when)}</th><th>${escape(t.col_plate)}</th><th>${escape(t.col_reason)}</th><th>${escape(t.col_place)}</th><th>${escape(t.col_status)}</th></tr>${data.feed.map(i=>`<tr><td class="m">${when(i.created)}</td><td class="lk-mono">${escape(i.plate)}</td><td>${escape(i.type==='Polícia'?t.police_removal:i.title)}</td><td class="m">${escape(i.from||'—')}</td><td>${status(STATUS(),i.status,'transport')}</td></tr>`).join('')}</table>
  <p class="lk-hint">${escape(t.feed_hint)}</p>`;
 }
 function detail(i){
  const photo=i.photo?`<img src="${escape(i.photo)}" alt="">`:'';
  const placeholder=i.type==='Polícia'?`${shield} ${escape(t.no_photo_police)}`:`${camera} ${escape(t.no_photo)}`;
  const where=i.status==='released'?t.already_released:i.drop?.label||t.awaiting_drop;
  return `<div class="lk-photo">${placeholder}${photo}</div>
   <span class="lk-label">${escape(i.type==='Polícia'?t.police_removal:t.irregular)} · ${escape(t.record_no)} ${escape(i.id)}</span>
   <h2 class="lk-reason">${escape(i.title)}</h2><p class="lk-desc">${escape(i.description)}</p>
   <div class="lk-grid">
    <div class="lk-field"><span class="lk-label">${escape(t.field_status)}</span><span class="lk-value">${status(STATUS(),i.status,'transport')}</span></div>
    <div class="lk-field"><span class="lk-label">${escape(t.field_by)}</span><span class="lk-value">${escape(i.by)}</span></div>
    <div class="lk-field"><span class="lk-label">${escape(t.field_from)}</span><span class="lk-value">${escape(i.from||t.no_place)}</span></div>
    <div class="lk-field"><span class="lk-label">${escape(t.field_where)}</span><span class="lk-value">${escape(where)}</span></div>
   </div>
   ${i.status==='yard'&&i.drop?`<div class="lk-actions"><button class="lk-btn" id="lk-gps">${pin} ${escape(t.gps_button)}</button></div>`:''}
   <p class="lk-hint">${escape(HINT()[i.status]||'')}</p>`;
 }
 function mine(){
  const items=data.mine;
  if(!items.length)return `<div class="lk-empty"><span class="lk-label">${escape(fmt(t.mine_empty_label,data.days))}</span><h2 class="lk-reason">${escape(t.mine_empty_title)}</h2><p class="lk-desc">${escape(t.mine_empty_text)}</p></div>`;
  return `<ul class="lk-list">${items.map((i,n)=>{const map=STATUS(),tone=(map[i.status]||map.transport)[0];
    return `<li><button class="lk-item ${n===sel?'sel':''}" data-i="${n}" data-tone="${tone}" aria-pressed="${n===sel}"><span class="lk-item-in">${car}<span class="lk-item-main"><span class="lk-plate">${escape(i.plate)}</span><span class="lk-when">${when(i.created)}</span></span>${status(STATUS(),i.status,'transport')}</span></button></li>`}).join('')}</ul>
   <section class="lk-detail" aria-live="polite">${detail(items[sel])}</section>`;
 }
 function team(){
  const {me,units,queue}=data.team,c=me.call;
  const head=c?`<div class="lk-me" data-tone="attention"><div class="lk-item-main"><span class="lk-label">${escape(fmt(t.you_on_duty,ago(me.since)))}</span><span class="lk-plate">${escape(fmt(t.call_no,c.id,kind(c.type)))}</span><span class="lk-when">${escape(c.from||'')}${c.drop?.label?' → '+escape(c.drop.label):''}</span></div>${status(UNIT(),c.loaded?'transport':'busy','busy')}</div>`
   :`<div class="lk-me"><div class="lk-item-main"><span class="lk-label">${escape(fmt(t.you_on_duty,ago(me.since)))}</span><span class="lk-plate">${escape(t.free_for_calls)}</span><span class="lk-when">${escape(t.free_hint)}</span></div>${status(UNIT(),'free','free')}</div>`;
  const unitRows=units.map(u=>{const map=UNIT(),tone=(map[u.status]||map.free)[0];return `<tr><td><span class="lk-dot" data-tone="${tone}"></span></td><td>${u.me?escape(t.you):escape(u.name)}</td><td class="m">${escape(u.truck||t.no_truck)}</td><td>${status(UNIT(),u.status,'free',u.call?` #${escape(u.call)}`:'')}</td><td class="m">${escape(u.zone||'—')}</td></tr>`}).join('');
  const queueRows=queue.length?`<table class="lk-table"><tr><th>${escape(t.col_no)}</th><th>${escape(t.col_type)}</th><th>${escape(t.col_place)}</th><th>${escape(t.col_open_for)}</th><th>${escape(t.col_value)}</th></tr>${queue.map(q=>`<tr><td class="lk-mono">#${escape(q.id)}</td><td>${escape(q.type==='NPC'?kind('NPC')+' · '+q.title:kind(q.type))}</td><td class="m">${escape(q.from||'—')}</td><td class="m">${ago(q.created)}</td><td>${money(q.pay)}</td></tr>`).join('')}</table>`:`<p class="lk-none">${escape(t.queue_empty)}</p>`;
  return `${head}<div class="lk-stats"><div class="lk-stat"><span class="lk-label">${escape(t.stat_today)}</span><b>${me.today}</b></div><div class="lk-stat"><span class="lk-label">${escape(t.stat_earned)}</span><b>${money(me.earned)}</b></div><div class="lk-stat"><span class="lk-label">${escape(t.stat_month)}</span><b>${me.month}</b></div><div class="lk-stat"><span class="lk-label">${escape(t.stat_units)}</span><b>${units.length}</b></div></div>
  <span class="lk-label lk-sub">${escape(t.units_out)}</span><table class="lk-table"><tr><th></th><th>${escape(t.col_operator)}</th><th>${escape(t.col_truck)}</th><th>${escape(t.col_status)}</th><th>${escape(t.col_area)}</th></tr>${unitRows}</table>
  <span class="lk-label lk-sub">${escape(t.queue)}</span>${queueRows}`;
 }
 function render(){
  const tabs=[['home',t.tab_home],['feed',t.tab_feed,data.feed.length],['mine',t.tab_mine,data.mine.length]];
  if(data.team)tabs.push(['team',t.tab_team,data.team.units.length]);
  const body={home,feed,mine,team}[tab]();
  root.innerHTML=`<div class="lk-sheet" role="dialog" aria-modal="true" aria-labelledby="lk-title"><header class="lk-head"><div><span class="lk-kicker">${escape(t.kicker)}</span><h1 id="lk-title">${escape(t.heading)}</h1></div><span class="lk-range">${escape(fmt(t.range,data.days))}</span><button class="lk-close" id="lk-close" aria-label="${escape(t.close||'Close')}">×</button></header>
   <nav class="lk-tabs" role="tablist">${tabs.map(([k,l,n])=>`<button class="lk-tab ${k===tab?'sel':''}" role="tab" aria-selected="${k===tab}" data-tab="${k}">${escape(l)}${n?`<small>${n}</small>`:''}</button>`).join('')}</nav>
   <div class="lk-pane ${tab==='mine'&&data.mine.length?'flush':''}">${body}</div>
   <p class="lk-foot">${escape(tab==='team'?t.foot_team:t.foot_other)}</p></div>`;
  root.querySelectorAll('.lk-photo img').forEach(img=>img.onerror=()=>img.remove());
  root.querySelectorAll('[data-tab]').forEach(b=>b.onclick=()=>{tab=b.dataset.tab;render()});
  root.querySelectorAll('[data-i]').forEach(b=>b.onclick=()=>{sel=Number(b.dataset.i);render()});
  document.getElementById('lk-close').onclick=close;
  const gps=document.getElementById('lk-gps');if(gps)gps.onclick=()=>post('lookupGps',{id:data.mine[sel].id});
 }
 function close(){root.hidden=true;data=null;post('lookupClose').catch(()=>{})}
 window.addEventListener('message',({data:m})=>{if(m.action!=='lookup')return;root.hidden=!m.open;if(!m.open){data=null;return}
  t=m.t||{};types=m.types||{};
  document.documentElement.lang=t.locale||'en';
  const c=m.central||{};data={days:c.days||7,mine:c.mine||[],feed:c.feed||[],stats:c.stats||{onDuty:0,trucks:0,open:0,inYard:0},team:c.team,rental:c.rental,deposit:c.deposit};
  now=m.now||Math.floor(Date.now()/1000);sel=0;tab=data.mine.some(i=>i.status!=='released')?'mine':'home';render()});
 window.addEventListener('keydown',e=>{if(e.key==='Escape'&&!root.hidden){e.preventDefault();close()}});
})();
