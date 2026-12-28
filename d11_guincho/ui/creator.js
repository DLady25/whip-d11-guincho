// /guinchocreator (client/creator.lua): pontos do trabalho (gizmo do whip_core) e calibracao dos guinchos.
(()=>{
const root=document.getElementById('creator');
let st=null,tab='job',form=null,toastTimer=0,jsonText='',t={};
const fmt=(s,...a)=>String(s??'').replace(/%s/g,()=>a.shift());
const esc=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const post=(n,d)=>fetch(`https://${GetParentResourceName()}/${n}`,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(d||{})}).then(r=>r.json()).catch(()=>({ok:false,error:t.no_answer}));
const KINDS=()=>[['spawn',t.kind_spawn,'#62b5ff',t.kind_spawn_hint],['rental',t.kind_rental,'#ffbf78',t.kind_rental_hint],['return',t.kind_return,'#a8c5aa',t.kind_return_hint],['drop',t.kind_drop,'#e0a49e',t.kind_drop_hint],['lookup',t.kind_lookup,'#d9b26a',t.kind_lookup_hint]];
const KIND=()=>Object.fromEntries(KINDS().map(k=>[k[0],{label:k[1],color:k[2],hint:k[3]}]));

function toast(text,error){
  const old=root.querySelector('.cr-toast');if(old)old.remove();
  const sheet=root.querySelector('.cr-sheet');if(!text||!sheet)return;
  const el=document.createElement('div');el.className='cr-toast'+(error?' error':'');el.textContent=text;
  sheet.appendChild(el);
  clearTimeout(toastTimer);toastTimer=setTimeout(()=>el.remove(),3500);
}
async function call(action,data){
  const r=await post('creator:call',Object.assign({action},data||{}));
  if(r.state)st=r.state;
  if(!r.ok)toast(r.error||t.failed,true);
  render();return r;
}
async function vehicle(what,data){
  const r=await post('creator:vehicle',Object.assign({what},data||{}));
  if(r.state)st=r.state;
  if(!r.ok&&r.error)toast(r.error,true);
  render();return r;
}

function spawnOptions(sel){
  const spawns=(st.points||[]).filter(p=>p.kind==='spawn');
  if(!spawns.length)return `<option value="">${esc(t.no_spawn)}</option>`;
  return spawns.map(p=>`<option value="${p.index}"${p.index===sel?' selected':''}>${p.index} · ${esc(p.label)}</option>`).join('');
}

function jobTab(){
  let h='';
  if(form){
    const k=KIND()[form.kind];
    h+=`<div class="cr-form"><span class="cr-label">${esc(form.index?t.edit:t.new)} · ${esc(k.label)}</span>
      <label class="cr-label">${esc(t.name)}</label><input id="cr-name" maxlength="60" value="${esc(form.label||'')}" placeholder="${esc(t.name_hint)}">
      ${form.kind==='rental'?`<label class="cr-label">${esc(t.linked_spawn)}</label><select id="cr-spawn">${spawnOptions(form.spawn)}</select>`:''}
      ${form.index?'':`<div class="cr-note">${esc(k.hint)} ${esc(t.place_hint)}</div>`}
      <div class="cr-acts"><button class="cr-btn" data-a="cancel">${esc(t.cancel)}</button><button class="cr-btn primary" data-a="${form.index?'save-edit':'place-new'}">${esc(form.index?t.save:t.place)}</button></div></div>`;
  }else{
    h+=`<span class="cr-label cr-section">${esc(t.add_point)}</span><div class="cr-add">${KINDS().map(k=>`<button class="cr-btn" data-a="new" data-kind="${k[0]}"><span class="cr-dot" style="display:inline-block;background:${k[2]};margin-right:6px"></span>${esc(k[1])}</button>`).join('')}<button class="cr-btn" data-a="npc">${esc(t.npc_call)}</button></div>`;
  }
  for(const [kind] of KINDS()){
    const list=(st.points||[]).filter(p=>p.kind===kind);
    if(!list.length)continue;
    const k=KIND()[kind];
    h+=`<span class="cr-label cr-section">${esc(k.label)} · ${list.length}</span>`;
    for(const p of list){
      const link=kind==='rental'?(()=>{const s=(st.points||[]).find(q=>q.index===p.spawn);return ' · '+esc(t.spot)+' '+(s?esc(s.label):'?')})():'';
      h+=`<div class="cr-row"><span class="cr-dot" style="background:${k.color}"></span><span class="cr-main"><span class="cr-name">${esc(p.label)}</span><span class="cr-sub">#${p.index} · ${p.dist} m${link}</span></span>
        <span class="cr-acts"><button class="cr-btn" data-a="gps" data-i="${p.index}">${esc(t.gps)}</button><button class="cr-btn" data-a="goto" data-i="${p.index}">${esc(t.goto)}</button><button class="cr-btn" data-a="move" data-i="${p.index}">${esc(t.move)}</button><button class="cr-btn" data-a="edit" data-i="${p.index}">${esc(t.edit)}</button><button class="cr-btn danger" data-a="remove" data-i="${p.index}">×</button></span></div>`;
    }
  }
  if(!(st.points||[]).length)h+=`<div class="cr-note">${esc(t.no_points)}</div>`;
  return h;
}

function vehicleTab(){
  const v=st.vehicle;let h='';
  h+=`<span class="cr-label cr-section">${esc(t.trucks)}</span>`;
  for(const m of st.models||[]){
    const tag=m.saved?`<span class="cr-tag good">${esc(t.tag_saved)}</span>`:m.calibrated?`<span class="cr-tag blue">${esc(t.tag_default)}</span>`:`<span class="cr-tag warn">${esc(t.tag_none)}</span>`;
    h+=`<div class="cr-row"><span class="cr-main"><span class="cr-name">${esc(m.label)}</span><span class="cr-sub">${esc(m.model)}${m.boneCount?' · '+m.boneCount+' '+esc(t.bones):''}</span></span>${tag}
      <span class="cr-acts"><button class="cr-btn" data-a="spawn" data-m="${esc(m.model)}">${esc(t.bring)}</button>${m.saved?`<button class="cr-btn danger" data-a="reset" data-m="${esc(m.model)}">${esc(t.reset)}</button>`:''}</span></div>`;
  }
  h+=`<div class="cr-acts" style="margin-top:8px"><button class="cr-btn primary" data-a="select">${esc(t.use_nearest)}</button></div>`;
  if(!v){h+=`<div class="cr-note">${esc(t.pick_truck)}</div>`;return h;}
  h+=`<span class="cr-label cr-section">${esc(t.calibrating)} · ${esc(v.label)}</span>`;
  if(v.hasProfile&&!v.profileMatches)h+=`<div class="cr-note warn">${esc(t.profile_mismatch)}</div>`;
  h+=`<div class="cr-note">${v.boneCount} ${esc(t.bones)} · ${esc(t.platform)} ${v.bone!=null?(v.bone===-1?esc(t.bed_loose):esc(t.bone)+' '+v.bone):esc(t.bed_unknown)} · ${v.driving?esc(t.driving):esc(t.aim_hint)}</div>`;
  const step=(on,title,sub,btn)=>`<div class="cr-step"><span class="cr-check${on?' on':''}">${on?'✓':''}</span><span class="cr-main"><span class="cr-name">${title}</span><span class="cr-sub">${sub}</span></span>${btn||''}</div>`;
  h+=`<span class="cr-label cr-section">${esc(t.step1)}</span>`;
  h+=step(v.closed,esc(t.ramp_closed),esc(t.ramp_closed_hint),`<button class="cr-btn" data-a="sample" data-w="closed">${esc(t.capture)}</button>`);
  h+=step(v.open,esc(t.ramp_open),esc(t.ramp_open_hint),`<button class="cr-btn" data-a="sample" data-w="open">${esc(t.capture)}</button>`);
  h+=`<span class="cr-label cr-section">${esc(t.step2)}</span>`;
  for(const m of v.marks){
    h+=step(m.bone!=null,esc(m.label),m.bone!=null?(m.bone===-1?esc(t.bed):esc(t.bone)+' '+m.bone)+(m.platform?' · '+esc(t.platform):''):esc(t.not_marked),`<button class="cr-btn" data-a="mark" data-k="${m.key}">${esc(m.bone!=null?t.remark:t.mark)}</button>`);
  }
  h+=`<div class="cr-acts" style="margin:6px 0"><button class="cr-btn" data-a="markers">${esc(v.markers?t.hide:t.show)} ${esc(t.markers)}</button><button class="cr-btn" data-a="json">${esc(t.copy_json)}</button><button class="cr-btn danger" data-a="clear">${esc(t.clear_draft)}</button></div>`;
  h+=`<span class="cr-label cr-section">${esc(t.step3)}</span>`;
  if(v.ready){
    const m=v.measured;
    h+=`<div class="cr-note ok">${esc(fmt(t.measured,m.width.toFixed(2),m.length.toFixed(2),m.maxWidth.toFixed(2),m.maxLength.toFixed(2)))}</div>
      <div class="cr-acts"><button class="cr-btn primary" data-a="save">${esc(t.save_all)}</button></div>`;
  }else h+=`<div class="cr-note warn">${esc(v.why||t.missing_steps)}</div>`;
  if(jsonText)h+=`<textarea class="cr-json" readonly>${esc(jsonText)}</textarea>`;
  return h;
}

function render(){
  if(!st){root.hidden=true;return}
  root.hidden=false;
  root.innerHTML=`<div class="cr-sheet"><header class="cr-head"><div><span class="cr-kicker">${esc(t.head_kicker)}</span><h1>${esc(tab==='job'?t.head_job:t.head_vehicle)}</h1></div><button class="cr-close" data-a="close" aria-label="${esc(t.close)}">×</button></header>
    <nav class="cr-tabs"><button class="cr-tab${tab==='job'?' sel':''}" data-tab="job">${esc(t.tab_job)}</button><button class="cr-tab${tab==='vehicle'?' sel':''}" data-tab="vehicle">${esc(t.tab_vehicle)}</button></nav>
    <div class="cr-body">${tab==='job'?jobTab():vehicleTab()}</div></div>`;
  const ta=root.querySelector('.cr-json');if(ta){ta.select();try{document.execCommand('copy');}catch(e){}}
}

root.addEventListener('click',async e=>{
  const el=e.target.closest('[data-tab],[data-a]');if(!el)return;
  if(el.dataset.tab){tab=el.dataset.tab;form=null;jsonText='';render();return}
  const a=el.dataset.a,i=Number(el.dataset.i);
  const p=(st.points||[]).find(q=>q.index===i);
  if(a==='close'){st=null;form=null;render();post('creator:close');return}
  if(a==='new'){form={kind:el.dataset.kind};render();root.querySelector('#cr-name')?.focus();return}
  if(a==='edit'&&p){form={kind:p.kind,index:p.index,label:p.label,spawn:p.spawn};render();return}
  if(a==='cancel'){form=null;render();return}
  if(a==='place-new'||a==='save-edit'){
    const label=root.querySelector('#cr-name').value.trim();
    const spawn=Number(root.querySelector('#cr-spawn')?.value)||undefined;
    if(label.length<2){toast(t.name_it,true);return}
    if(form.kind==='rental'&&!spawn){toast(t.pick_spawn,true);return}
    if(a==='save-edit'){const r=await call('edit',{index:form.index,label,spawn});if(r.ok){form=null;toast(t.saved);render()}return}
    const f=form;form=null;post('creator:place',{kind:f.kind,label,spawn});return
  }
  if(a==='move'&&p){post('creator:place',{kind:p.kind,index:p.index,label:p.label});return}
  if(a==='remove'&&p){if(el.dataset.sure){const r=await call('remove',{index:i});if(r.ok)toast(t.point_removed)}else{el.dataset.sure='1';el.textContent=t.remove_q}return}
  if(a==='gps'){await post('creator:gps',{index:i});toast(t.gps_set);return}
  if(a==='goto'){await post('creator:goto',{index:i});return}
  if(a==='npc'){const r=await call('npc');if(r.ok)toast(t.searching);return}
  if(a==='select'){jsonText='';const r=await vehicle('select');if(r.ok)toast(t.truck_picked);return}
  if(a==='spawn'){await vehicle('spawn',{model:el.dataset.m});return}
  if(a==='reset'){if(el.dataset.sure){const r=await call('profileReset',{model:el.dataset.m});if(r.ok)toast(t.back_to_default)}else{el.dataset.sure='1';el.textContent=t.confirm_q}return}
  if(a==='sample'){const r=await vehicle('sample',{which:el.dataset.w});if(r.ok)toast(t.sample_saved);return}
  if(a==='mark'){await vehicle('mark',{key:el.dataset.k});return}
  if(a==='markers'){await vehicle('markers');return}
  if(a==='clear'){if(el.dataset.sure){jsonText='';await vehicle('clear');toast(t.draft_cleared)}else{el.dataset.sure='1';el.textContent=t.clear_q}return}
  if(a==='json'){const r=await vehicle('json');if(r.ok){jsonText=r.json;render();toast(t.json_copied)}return}
  if(a==='save'){const r=await vehicle('save');if(r.ok){toast(t.profile_saved)}return}
});

window.addEventListener('keydown',e=>{if(e.key==='Escape'&&st){if(form){form=null;render();return}st=null;render();post('creator:close')}});
window.addEventListener('message',({data:m})=>{
  if(!m||m.action!=='creator')return;
  if(m.open===false){st=null;render();return}
  if(m.t)t=m.t;
  if(m.tab)tab=m.tab;
  if(m.state)st=m.state;
  if(m.open||m.state)render();
  if(m.toast)toast(m.toast,m.error);
});
})();
