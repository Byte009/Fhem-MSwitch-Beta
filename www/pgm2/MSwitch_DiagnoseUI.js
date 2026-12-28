// Local export. Never insert report values as HTML or send the report to a server.
export function download({data,names,rows,analysis,first,hits,summary,states},t){
 const d=document.implementation.createHTMLDocument(t[1])
 d.documentElement.lang=t[0].startsWith('Test')?'de':'en'
 const put=(p,k,v,cls='')=>{const e=d.createElement(k);if(v!=null)e.textContent=v;e.className=cls;p.append(e);return e}
 const meta=put(d.head,'meta');meta.setAttribute('charset','UTF-8')
 const policy=put(d.head,'meta');policy.httpEquiv='Content-Security-Policy';policy.content="default-src 'none'; style-src 'unsafe-inline'"
 const vp=put(d.head,'meta');vp.name='viewport';vp.content='width=device-width,initial-scale=1'
 put(d.head,'style','body{max-width:980px;margin:auto;padding:20px;font:15px/1.5 system-ui;color:#203928;background:#fafbf4;overflow-wrap:anywhere}h1{margin:0}h2{font-size:18px}h3{margin:0;font-size:16px}article,header{background:white;border:1px solid #dfe5da;border-left:5px solid #469460;padding:12px;margin:9px 0;border-radius:6px;break-inside:avoid}.error{border-color:#b84236;background:#fff0eb}.warning{border-left-color:#d59623;background:#fff8e0}.optional,.notice{border-left-color:#4084ac}p{white-space:pre-wrap;margin:5px 0}small{color:#596659}@media print{body{font-size:11pt;padding:0}article{padding:5px;margin:4px}}')
 const head=put(d.body,'header',null,data.status==='done'?'':'error')
 put(head,'h1','MSwitch · '+t[1])
 put(head,'h2',data.status==='done'?t[3]:t[2])
 put(head,'small',[data.runId,+data.scanOnly?t[4]:t[5],t[6]+' '+new Date().toLocaleString()].join(' · '))
 put(head,'p',summary);if(data.process)put(head,'p',data.process)
 const shared=new Map()
 for(const n of names)for(const m of analysis[n]?.missing||[]){if(!shared.has(m))shared.set(m,new Set());shared.get(m).add(n)}
 const common=[...shared].filter(([,s])=>s.size>1)
 if(common.length){put(d.body,'h2',t[16]);for(const [k,s] of common)put(d.body,'p',k+' → '+[...s].join(', '))}
 for(const n of names){
  const m=analysis[n]||{},row=put(d.body,'article',null,rows[n])
  put(row,'h3',[n,states[rows[n]]||rows[n],+m.disabled?t[7]:'',+hits[n]?t[21]+' '+hits[n]:''].filter(Boolean).join(' · '))
  const line=(...xs)=>put(row,'p',xs.filter(x=>x!=null&&x!=='').join(' · '))
  for(const x of m.issues||[]){line(x.severity,x.code,x.branch,x.field,x.cause,x.value);if(x.tip)line(t[8],x.tip)}
  if(first[n]){line(t[17],first[n].count);for(const x of [first[n].first,...(first[n].recent||[])])if(x)line(x.at+' s',x.source,x.event,x.reason,x.command,x.detail)}
  if(+data.runtimeWarnings?.[n])line(t[20],data.runtimeWarnings[n])
  for(const v of m.notes||[])line(v)
  if(+m.repairs)line(t[8],m.repairs+(+m.limited?'+':''))
  for(const x of m.options||[])line(x.code,x.branch,x.member,x.field,x.cmd?'CMD'+x.cmd:'')
  if(m.history?.length){put(row,'b',t[18]);for(const x of m.history)line(x)}
 }
 const a=document.createElement('a')
 a.download='MSwitch-Level8-'+String(data.runId||Date.now()).replace(/[^\w.-]/g,'_')+'-'+data.status+'.html'
 a.href=URL.createObjectURL(new Blob(['<!doctype html>',d.documentElement.outerHTML],{type:'text/html;charset=utf-8'}))
 a.click();setTimeout(()=>URL.revokeObjectURL(a.href),30000)
}

// Only UI entry points are gated; the ordinary log and report download stay independent.
async function liveAccess(){
 try{return await (await import('./MSwitch_Viewer.js?v=15')).viewerAccess('live')}
 catch{return false}
}
export function bindLive(toolbar,area,liveBox,strings){
 const words=strings.flow.split('~'),button=document.createElement('button'),host=document.createElement('div')
 const warning=document.createElement('small')
 warning.className='msw-live-tree-warning'
 warning.textContent=strings.warning
 button.type='button';button.className='msw-modern-control msw-live-tree'
 button.innerHTML='<svg aria-hidden="true" focusable="false" width="15" height="15" viewBox="0 0 18 18" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linejoin="round"><path d="M7 2h4v4H7zM9 6v3M4 12V9h10v3M2 12h4v4H2zM12 12h4v4h-4z"/></svg>'
 const label=document.createElement('span')
 label.textContent=words[137]+' · '+strings.risk
 button.append(label);button.setAttribute('aria-expanded','false')
 let active=false,permission=null,pending=false,epoch=0,opening=false,mountEpoch=0,disposeTree
 const eligible=()=>area.isConnected&&area.dataset.mswLevel==='7'&&area.dataset.mswTreeEligible==='1'
 const paint=()=>{
  button.disabled=permission!==true||opening
  button.setAttribute('aria-disabled',button.disabled?'true':'false')
  button.title=strings.experimental+' · '+(permission===true?strings.allowed:strings.locked)+' · '+strings.warning
 }
 const closeTree=()=>{
  mountEpoch++;opening=false
  const stop=disposeTree;disposeTree=null
  try{stop?.()}finally{host.remove();button.setAttribute('aria-expanded','false');paint()}
 }
 const revoke=()=>{permission=false;closeTree()}
 async function check(){
  const stamp=epoch;pending=true;paint()
  const ok=await liveAccess()
  if(stamp!==epoch||!eligible())return
  pending=false;permission=ok
  if(!ok)closeTree()
  paint()
 }
 function sync(){
  if(!eligible()){
   if(active){active=false;epoch++;permission=null;pending=false;closeTree()}
   button.remove();warning.remove();return
  }
  if(!active){active=true;permission=null}
  if(!button.isConnected)toolbar.append(button)
  if(!warning.isConnected)toolbar.after(warning)
  paint()
  if(permission===null&&!pending)check()
 }
 button.onclick=async()=>{
  if(!eligible()||permission!==true||opening)return
  if(host.isConnected){closeTree();return}
  const ticket=++mountEpoch;opening=true;paint();area.before(host)
  try{
   const stop=await live(host,area,liveBox,strings,revoke)
   if(ticket!==mountEpoch||!eligible()||permission!==true||!host.isConnected){stop();return}
   disposeTree=stop;button.setAttribute('aria-expanded','true')
  }catch(e){
   if(ticket!==mountEpoch)return
   if(e.message==='developer-access')revoke()
   else{host.remove();button.setAttribute('aria-expanded','false')}
  }finally{if(ticket===mountEpoch){opening=false;paint()}}
 }
 paint()
 return sync
}
export async function live(host,area,liveBox,strings,onRevoked){
 if(!await liveAccess())throw Error('developer-access')
 if(!host.isConnected||area.dataset.mswLevel!=='7'||area.dataset.mswTreeEligible!=='1')throw Error('viewer-closed')
 const [{parse},{groupCalls},{mount}]=await Promise.all([import('./MSwitch_Viewer.js?v=15'),import('./MSwitch_Ablauf.js?v=7'),import('./MSwitch_Baum.js?v=4')])
 if(!host.isConnected||area.dataset.mswLevel!=='7'||area.dataset.mswTreeEligible!=='1')throw Error('viewer-closed')
 const t=strings.flow.split('~'),u=t.slice(128)
 const root=host.shadowRoot||host.attachShadow({mode:'open'});root.replaceChildren()
 const el=(p,k,v,cls='')=>{const x=document.createElement(k);x.className=cls;x.textContent=v??'';p.append(x);return x}
 el(root,'style',':host{display:block;color:#203a30;background:#fffffa;padding:12px;border:1px solid #bccbb1;border-radius:8px;margin:10px 0;font:14px/1.5 system-ui}*{box-sizing:border-box}button,select{cursor:pointer;color:inherit;background:#fffffa;border:1px solid #adc1a6;border-radius:6px;padding:7px}button:hover{background:#edf6e3}.main{background:#22663c;color:white}label{margin-right:15px;display:inline-block}small{color:#526751}input{accent-color:#21683d}summary{cursor:pointer}')
 const check=(name,on)=>{const label=el(root,'label','');const x=el(label,'input','');x.type='checkbox';x.checked=on;label.append(name);return x}
 const trigger=area.closest('details')?.querySelector('.msw-live-tree')
 const notice=el(root,'p',strings.warning);notice.style.cssText='color:#987023;margin:0 0 8px;font-weight:600'
 const toolbar=el(root,'div','')
 toolbar.style.cssText='display:flex;flex-wrap:wrap;gap:8px;align-items:center;margin-bottom:10px'
 let modern=false,expert=false,big=false,refresh
 const control=(name,fn)=>{const b=el(toolbar,'button',name);b.type='button';b.onclick=fn;return b}
 const mode=control('',()=>switchMode())
 const standard=control('Standard',()=>{expert=false;update()})
 const advanced=control('Experte',()=>{expert=true;update()})
 const zoom=control('A+',()=>{big=!big;update()})
 const full=control(t[3],async()=>{try{if(document.fullscreenElement===host)await document.exitFullscreen();else await host.requestFullscreen()}catch{full.textContent='Vollbild nicht verfügbar'}})
 full.hidden=!host.requestFullscreen
 host.onfullscreenchange=()=>{full.textContent=document.fullscreenElement===host?t[4]:t[3]}
 const close=control(t[4],()=>trigger.click())
 close.style.marginLeft='auto'
 el(root,'style',':host(:fullscreen){overflow:auto;margin:0}button[aria-pressed=true]{background:#24653c;color:white}')
 function update(){
  mode.textContent=modern?'⇄ Klassisch anzeigen':'⇄ Diagnose anzeigen'
  standard.hidden=advanced.hidden=zoom.hidden=!modern
  standard.setAttribute('aria-pressed',!expert);advanced.setAttribute('aria-pressed',expert)
  zoom.textContent=big?'A−':'A+'
  refresh?.()
 }
 function switchMode(){modern=!modern;update()}
 update()
 const follow=check(u[11],true),pause=check(u[12],false),note=el(root,'small',''),body=el(root,'div','')
 const both=check(t[150],false)
 const style=document.createElement('style')
 style.textContent='details[data-msw-tree-only] :is(textarea#log,.msw-trace,.msw-technical){display:none!important}'
 host.append(style)
 const monitor=()=>{
  const details=area.closest('details')
  if(!details)return
  details.toggleAttribute('data-msw-tree-only',!both.checked)
  area.mswTreeOnly=!both.checked
  if(!area.mswTreeOnly)area.mswBuffer?.resume?.()
 }
 both.onchange=monitor;monitor()
 const parsed=new WeakMap()
 let groups=new Map(),priorTail=null,priorHead=null
 function collect(entries){
  const links=new Map(),buckets=new Map()
  for(const entry of entries){
   if(!parsed.has(entry))parsed.set(entry,parse(entry.text).filter(r=>r.call))
   for(const r of parsed.get(entry)){
    if(r.root&&r.root!==r.call)links.set(r.call,r.root)
   }
  }
  for(const entry of entries)for(const r of parsed.get(entry)){
   let k=r.call
   const seen=new Set()
   while(links.has(k)&&!seen.has(k)){seen.add(k);k=links.get(k)}
   if(!buckets.has(k))buckets.set(k,[])
   buckets.get(k).push(r)
  }
  const next=new Map(),result=[]
  for(const [id,rows] of buckets){
   const old=groups.get(id)
   const calls=old&&old.rows.length===rows.length&&old.rows[0]===rows[0]&&old.rows.at(-1)===rows.at(-1)?old.calls:groupCalls(rows,t)
   next.set(id,{rows,calls});result.push(...calls)
  }
  groups=next
  return result
 }
 let last=null,dispose,key='',stamp=''
 const draw=()=>{
  if(!host.isConnected){stop();return}
  if(root.activeElement?.classList.contains("source")||document.hidden||pause.checked||!host.getClientRects().length)return
  const entries=area.mswBuffer?.entries
  const txt=entries?entries.length:area.value
  const active=liveBox?.checked||area.dataset.mswDiagnostic==='1'
  if(last===txt&&stamp===String(active)&&(!entries||(entries.at(-1)===priorTail&&entries[0]===priorHead)))return
  priorTail=entries?.at(-1);priorHead=entries?.[0]
  last=txt;stamp=String(active)
  const calls=entries?collect(entries):groupCalls(parse(txt).filter(r=>r.call),t)
  const previous=dispose?.state?.()
  dispose?.();dispose=null;body.replaceChildren()
  const latest=calls.at(-1),selected=follow.checked?latest:calls.find(c=>c.id===key)||latest
  note.textContent=[!active?u[13]:'',selected?u[14]+' '+new Date().toLocaleTimeString():u[10],u[19]].filter(Boolean).join(' · ')
  refresh=null;if(!selected)return
  key=selected.id
  refresh=(state=dispose?.state?.())=>{
   dispose?.();body.replaceChildren()
   dispose=mount(body,calls,calls.find(c=>c.id===key)||selected,t,el,c=>{key=c.id;follow.checked=false;if(modern)pause.checked=true},state,{modern,expert,big})
  }
  refresh(previous)
 }
 follow.onchange=()=>{if(follow.checked)pause.checked=false;last=null;draw()};pause.onchange=()=>{last=null;draw()}
 body.addEventListener('click',e=>{if(e.target.closest('.main')||e.target.closest('.bt .pane details'))pause.checked=true},true)
 const timer=setInterval(draw,450)
 // Revalidate only while this optional viewer is mounted: one request per 30 s,
 // no extra permission polling for normal logging or disabled devices.
 let stopped=false,checking=false
 const permitTimer=setInterval(async()=>{
  if(stopped||checking)return
  if(!host.isConnected){stop();return}
  checking=true
  try{if(!await liveAccess()&&!stopped){stop();onRevoked?.()}}finally{checking=false}
 },30000)
 function stop(){
  if(stopped)return
  stopped=true;host.onfullscreenchange=null;clearInterval(timer);clearInterval(permitTimer)
  try{dispose?.();root.replaceChildren()}finally{both.checked=true;monitor();style.remove()}
 }
 try{draw()}catch(e){stop();throw e}
 return stop
}
