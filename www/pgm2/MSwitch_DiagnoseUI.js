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

export async function live(host,area,liveBox,strings){
 const [{parse},{groupCalls},{mount}]=await Promise.all([import('./MSwitch_Viewer.js?v=12'),import('./MSwitch_Ablauf.js?v=6'),import('./MSwitch_Baum.js?v=3')])
 const t=strings.flow.split('~'),u=t.slice(128)
 const root=host.shadowRoot||host.attachShadow({mode:'open'});root.replaceChildren()
 const el=(p,k,v,cls='')=>{const x=document.createElement(k);x.className=cls;x.textContent=v??'';p.append(x);return x}
 el(root,'style',':host{display:block;color:#203a30;background:#fffffa;padding:12px;border:1px solid #bccbb1;border-radius:8px;margin:10px 0;font:14px/1.5 system-ui}*{box-sizing:border-box}button,select{cursor:pointer;color:inherit;background:#fffffa;border:1px solid #adc1a6;border-radius:6px;padding:7px}button:hover{background:#edf6e3}.main{background:#22663c;color:white}label{margin-right:15px;display:inline-block}small{color:#526751}input{accent-color:#21683d}summary{cursor:pointer}')
 const check=(name,on)=>{const label=el(root,'label','');const x=el(label,'input','');x.type='checkbox';x.checked=on;label.append(name);return x}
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
  if(document.hidden||pause.checked||!host.getClientRects().length)return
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
  if(!selected)return
  key=selected.id
  dispose=mount(body,calls,selected,t,el,c=>{key=c.id;follow.checked=false},previous)
 }
 follow.onchange=pause.onchange=()=>{last=null;draw()}
 body.addEventListener('click',e=>{if(e.target.closest('.main')||e.target.closest('.bt .pane details'))pause.checked=true},true)
 const timer=setInterval(draw,450)
 function stop(){clearInterval(timer);dispose?.();root.replaceChildren();both.checked=true;monitor();style.remove()}
 draw();return stop
}
