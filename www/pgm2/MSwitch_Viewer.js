// Read-only MSwitch report viewer. Never interpret log text as markup or commands.
export function parse(text){
 const rows=[], parents=new Map(), types=new Map(), events=new Map(), branches=new Map()
 let device='',time='',call='',run='',event='',record
 for(const line of text.split(/\r?\n/)){
  const stamp=line.match(/^(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d)(?:\.\d+)? \[(?:[678]|6\+7)\]/)
  const h=line.trimStart(), parts=h.split(' | ')
  if(stamp){
   time=stamp[1];device=parts[1]||''
   run=h.match(/EINMALDIAGNOSE START \| (\S+)/)?.[1]||run
   const marker=/AUFRUF (START|ENDE)/.test(parts[0])
   call=parts[marker?3:2]?.match(/^ID (\d+\.\d+-\d+)/)?.[1]||''
   if(marker&&call){
    const link=h.match(/(?:Ursprungs|Eltern)-Aufruf (\d+\.\d+-\d+)/)?.[1]
    if(link)parents.set(call,link)
    if(!types.has(call))types.set(call,parts[2])
   }
   event=h.match(/\bEvent(?: empfangen)?: (.*?)(?: \||$)/i)?.[1]||''
   if(call&&event)events.set(call,event)
  }else if(record&&!/^(?:(?:FEHLER|WARNUNG|HINWEIS|ABBRUCH)\s*[|:]|\d+\. Zweig |# MSwitch)/i.test(h)){
   record.raw+='\n'+line;continue
  }
  if(!stamp){call='';event=''}
  const safe=h.split(/(?:Event empfangen|Event|Befehl|Prüfe Aktion|Ausdruck):/i)[0]
  const id=safe.match(/\bID\s*:?\s*(\d+)\b(?![.-])/i)?.[1]||''
  const branch=safe.match(/(?:Zweig | \| )([^\s|]+-AbsCmd\d+)\b/i)?.[1]||''
  if(branch&&id){
   const key=device+'|'+id
   if(!branches.has(key))branches.set(key,branch)
   else if(branches.get(key)!==branch)branches.set(key,'')
  }
  record={raw:line,time,device,run,call,id,branch,event:event||events.get(call)||'',
   cmd:safe.match(/\bCMD[12]\b/i)?.[0]?.toUpperCase()||'',
   level:h.match(/(?:^| \| )(FEHLER|WARNUNG|HINWEIS|ABBRUCH)\s*[|:]/i)?.[1].toUpperCase()||'',
   cond:/NICHT ERFÜLLT/i.test(h)?'−':/\bERFÜLLT\b/i.test(h)?'+':''}
  rows.push(record)
 }
 const roots=new Map()
 for(const r of rows){
  let k=r.call;const path=new Set()
  while(parents.has(k)&&!path.has(k)&&!roots.has(k)){path.add(k);k=parents.get(k)}
  r.root=roots.get(k)||k
  for(const p of path)roots.set(p,r.root)
  r.source=types.get(r.root)||''
  r.event ||=events.get(r.root)||''
  if(r.id)r.branch ||=branches.get(r.device+'|'+r.id)||''
 }
 return rows
}
// Access is checked on the actual FHEM host, not on the browser or a saved setting.
export async function viewerAccess(feature="report"){
 try{
  const u=new URL(location.pathname,location.href)
  u.searchParams.set('XHR','1')
  u.searchParams.set('cmd','get MSwitch_Config developerAccess')
  const res=await window.MSwitchTransport.request(u,{cache:'no-store',credentials:'same-origin'})
  if(!res.ok)return false
  const d=await res.json()
  return +d.ok===1&&+d.experimental===1&&+(feature==="live"?d.liveAllowed:d.allowed)===1
 }catch{return false}
}
function setAccess(panel,allowed){
 const summary=panel.querySelector('summary'),state=panel.querySelector('[data-viewer-state]')
 panel.dataset.viewerAllowed=allowed?'1':'0'
 summary.setAttribute('aria-disabled',allowed?'false':'true')
 summary.style.cursor=allowed?'pointer':'not-allowed'
 summary.style.opacity=allowed?'1':'.65'
 state.textContent=panel.querySelector(allowed?'[data-viewer-allowed]':'[data-viewer-locked]').textContent
 if(!allowed){
  panel.open=false
  delete panel.dataset.ready
  panel.lastElementChild.replaceChildren()
 }
}
export async function bindAccess(panel){
 if(panel.dataset.viewerBound)return
 panel.dataset.viewerBound='1'
 setAccess(panel,false)
 panel.addEventListener('toggle',async()=>{
  if(!panel.open)return
  if(panel.dataset.viewerAllowed!=='1'){panel.open=false;return}
  try{await openPanel(panel)}catch{setAccess(panel,false)}
 })
 setAccess(panel,await viewerAccess())
}
export async function openPanel(panel){
 if(!await viewerAccess()){setAccess(panel,false);return}
 if(!panel.open||panel.dataset.ready)return
 setAccess(panel,true)
 const labels=panel.querySelector('[data-labels]').textContent.split('~')
 const flowLabels=panel.querySelector('[data-flow-labels]')?.textContent.split('~')||[]
 const developerWarning=panel.querySelector('[data-viewer-warning]')?.textContent||''
 const host=panel.lastElementChild
 host.replaceChildren()
 const style=el(host,'style')
 style.textContent=logStyle
 host.classList.add('mv-ui')
 const upload=el(host,'details');upload.open=true;el(upload,'summary',labels[45])
 const drop=el(upload,'div',labels[0]+' ')
 drop.style.cssText='padding:14px;border:1px dashed currentColor;margin:10px 0'
 const file=el(drop,'input');file.type='file';file.style.maxWidth='100%'
 const lab=el(upload,'label',labels[31])
 const paste=el(lab,'textarea')
 paste.rows=5;paste.spellcheck=false;paste.autocomplete='off'
 paste.style.cssText='display:block;width:100%;box-sizing:border-box;resize:vertical;font:13px monospace;margin:6px 0'
 const read=button(upload,labels[32],async()=>{
  const value=paste.value
  if(!value.trim()){paste.focus();return}
  await load(new File([value],'Clipboard.txt'))
 })
 button(upload,labels[33],()=>{paste.value='';paste.focus()})
 const status=el(host,'p');status.setAttribute('role','status')
 const body=el(host,'section')
 let generation=0
 file.onchange=()=>load(file.files[0])
 drop.ondragover=e=>e.preventDefault()
 drop.ondrop=e=>{e.preventDefault();load(e.dataTransfer.files[0])}
 function clear(){upload.open=true;paste.value="";generation++;body.replaceChildren();file.value='';status.textContent=''}
 async function load(f){
  if(!f)return
  const token=++generation;file.value=""
  try{
   if(!await viewerAccess()){setAccess(panel,false);return}
   if(token!==generation||!host.isConnected)return
   if(f.size>16*1024*1024)throw Error()
   let text=(await f.text()).replace(/^\uFEFF/,'')
   if(token!==generation)return
   if(/^# MSwitch Regression \+ Browser v[12]\r?\n/.test(text)&&!text.includes('\0')){
    regression(text,f.name)
    return
   }
   if(text.includes('\0')||!/^.*\[(?:[678]|6\+7)\] .* \| /m.test(text))throw Error()
   const originalText=text
   // Recover timestamp boundaries when the clipboard flattened the log.
   text=text.replace(/[ \t](?=\d{4}-\d\d-\d\d \d\d:\d\d:\d\d(?:\.\d+)? \[(?:[678]|6\+7)\] (?:[=!]+ AUFRUF |ENTSCHEIDUNG \||TECHNIK \||DIAGNOSE \|))/g,'\n')
   const rows=parse(text)
   if(!rows.some(r=>r.time))throw Error()
   clear();show(rows,originalText,f.name)
  }catch{if(token===generation){body.replaceChildren();status.textContent=labels[1]}}
 }
 function regression(text,name){
  const legacy=text.startsWith('# MSwitch Regression + Browser v1')
  const ranges=[[101,132,"Basis"],[133,140,"Delay"],[141,144,"Repeat"],[145,147,"Basis"],[148,160,"Events"],[161,162,"Basis"],[163,165,"Timer"],[166,178,"FreeCmd"],[300,333,"Logik"],[334,337,"Zweige"],[338,338,"Events"],[339,343,"Zweige"],[344,344,"Events"],[345,345,"Zweige"],[346,358,"Delay"],[359,361,"Repeat"],[362,363,"Schutz"],[364,397,"Logik"],[398,401,"Zweige"],[402,402,"Events"],[403,407,"Zweige"],[408,408,"Events"],[409,409,"Zweige"],[410,422,"Delay"],[423,425,"Repeat"],[426,427,"Schutz"],[500,513,"Events"],[514,530,"Timer"],[700,731,"FreeCmd"],[800,803,"Repeat"],[804,807,"FreeCmd"],[900,963,"Attribute"],[970,973,"Attribute"],[1000,1039,"Vorgaben"],[1100,1123,"Diagnose"],[1124,1143,"Safemode"],[1200,1213,"Zaehler"],[1214,1229,"Historie"],[1230,1244,"Messwerte"],[1300,1306,"Konfiguration"],[1307,1307,"Ereignisse"],[1308,1308,"Konfiguration"],[1309,1317,"Ereignisse"],[1318,1321,"Konfiguration"],[1322,1329,"Zufall"],[1400,1441,"Generator"],[1500,1504,"Zeitwerte"],[1505,1525,"Laufzeit"],[1526,1528,"Daten"],[1529,1532,"Sicherung"],[1533,1539,"Daten"],[1540,1544,"HTTP"],[1600,1634,"Sperren"],[1635,1653,"Diagnose"],[1700,1706,"Bedienung"],[1707,1713,"Web"],[1714,1721,"Bedienung"],[1722,1735,"Kalender"],[1800,1827,"Setlisten"],[1828,1835,"SetMagic"],[1836,1843,"Prioritaet"],[1844,1846,"Zeitwerte"],[1847,1854,"Safemode"],[1900,1922,"Web"],[1923,1928,"Diagnose"],[1929,1934,"Sicherung"],[2000,2011,"Befehle"],[2012,2058,"Quellen"],[2100,2105,"Setlisten"],[2106,2107,"Daten"],[2108,2111,"Konfiguration"],[2112,2115,"Generator"],[2116,2118,"FreeCmd"],[3000,3022,"Ressourcen"],[3100,3108,"Web"],[3200,3204,"Diagnose"],[3300,3325,"Delay"],[3326,3326,"FreeCmd"],[3327,3352,"Delay"],[3353,3353,"FreeCmd"],[3400,3410,"Delay"],[3411,3427,"Diagnose"],[3428,3429,"Generator"],[3500,3628,"Lernregeln"],[3629,3682,"Autokorrektur"],[3683,3832,"Klammern"],[3833,3888,"Zeitplanung"],[3889,3948,"Zuordnung"],[3949,4046,"Lernspeicher"],[4047,4076,"Auswahl"],[4077,4096,"Lernspeicher"],[4097,4212,"Level 8"],[5001,5019,"Umgebung"]]
  const lines=text.split(/\r?\n/),start=lines.indexOf('[Regression]'),end=lines.lastIndexOf('[Browser]')
  if(start<1||end<=start)throw Error()
  const records=[]
  for(const line of lines.slice(start+1,end)){
   const m=/^(PASS|FAIL|WARN|SKIP) \| T(\d+) \| (.*)$/.exec(line)
   if(!m){if(records.length)records.at(-1).parts.push(line);continue}
   const [,result,id,rest]=m,cut=rest.indexOf(' | ')
   const group=legacy?ranges.find(([a,b])=>+id>=a&&+id<=b)?.[2]:cut<0?'':rest.slice(0,cut)
   records.push({result,id,group:group||labels[40],title:legacy||cut<0?rest:rest.slice(cut+3),parts:[]})
  }
  if(!records.length)throw Error()
  clear();upload.open=false;status.textContent=name
  button(body,labels[27],clear)
  const style='white-space:pre-wrap;overflow-wrap:anywhere;max-height:44vh;overflow:auto'
  el(body,'div',lines.slice(1,start).join('\n').trim()).style.cssText=style
  const browser=el(body,'details');browser.open=true
  el(browser,'summary',labels[38])
  function download(kind,rows,total,meta=[]){
   if(!rows.length)return
   const content=['# MSwitch '+kind,lines.find(l=>l.startsWith('Run: '))||'',...meta,
     rows.length+' / '+total,'',...rows].join('\n').replace(/\n/g,'\r\n')
   const a=document.createElement('a')
   a.download='MSwitch_'+kind+'_'+new Date().toISOString().replace(/[:.]/g,'-')+'.txt'
   a.href=URL.createObjectURL(new Blob(['\uFEFF',content],{type:'text/plain;charset=utf-8'}))
   a.click();setTimeout(()=>URL.revokeObjectURL(a.href),30000)
  }
  const checks=[],meta=[],extra=[]
  for(const line of lines.slice(end+1)){
   const m=/^(PASS|FAIL|WARN|SKIP)\s*·\s*/.exec(line)
   if(m)checks.push({result:m[1],line})
   else if(line.trim())(checks.length?extra:meta).push(line)
  }
  el(browser,'div',meta.join('\n')).style.cssText=style
  const tools=el(browser,'div')
  tools.style.cssText='display:flex;gap:10px;flex-wrap:wrap;align-items:center;margin:8px 0'
  const states=new Map()
  for(const [i,key] of ['FAIL','WARN','SKIP','PASS'].entries()){
   const lab=el(tools,'label'),c=el(lab,'input')
   c.type='checkbox';c.value=key;states.set(key,c)
   el(lab,'span',' '+labels[[2,3,36,37][i]]+' ('+checks.filter(r=>r.result===key).length+')')
  }
  button(tools,labels[25],()=>{states.forEach(c=>c.checked=false);refreshChecks()})
  let matches=[]
  const saveChecks=button(tools,labels[43],()=>download('Browser',matches,checks.length,meta.filter(l=>/^(Browser @|UTC:)/.test(l))))
  const tally=el(tools,'span'),output=el(browser,'pre')
  output.style.cssText=style
  function refreshChecks(){
   const all=![...states.values()].some(c=>c.checked)
   matches=checks.filter(r=>all||states.get(r.result).checked).map(r=>r.line)
   saveChecks.disabled=!matches.length
   tally.textContent=matches.length+' / '+checks.length
   output.textContent=matches.join('\n')||labels[42]
   if(all&&extra.length)output.textContent+='\n'+extra.join('\n')
  }
  tools.oninput=refreshChecks;refreshChecks()
  el(body,'h3',labels[39])
  if(legacy)el(body,'p',labels[41])
  const bar=el(body,'div')
  bar.style.cssText='display:flex;gap:10px;flex-wrap:wrap;align-items:center;margin:8px 0'
  const group=el(el(bar,'label',labels[34]+' '),'select')
  el(group,'option',labels[5]).value=''
  for(const g of [...new Set(records.map(r=>r.group))].sort())el(group,'option',g).value=g
  const num=el(el(bar,'label',labels[35]+' '),'input')
  num.type='search';num.placeholder='T5001';num.style.width='9em'
  const choices=new Map()
  for(const [i,key] of ['FAIL','WARN','SKIP','PASS'].entries()){
   const lab=el(bar,'label'),c=el(lab,'input')
   c.type='checkbox';c.value=key;choices.set(key,c)
   el(lab,'span',' '+labels[[2,3,36,37][i]]+' ('+records.filter(r=>r.result===key).length+')')
  }
  button(bar,labels[25],()=>{group.value=num.value='';choices.forEach(c=>c.checked=false);filter()})
  const nav=el(body,'div'),prev=button(nav,'◀',()=>{page--;draw()}),count=el(nav,'span'),next=button(nav,'▶',()=>{page++;draw()})
  const list=el(body,'section');list.style.cssText='max-height:60vh;overflow:auto;overflow-wrap:anywhere'
  const saveRows=button(bar,labels[44],()=>download('Regression',hits.map(r=>[r.result+' | T'+r.id+' | '+r.group+' | '+r.title,...r.parts].join('\n')),records.length,legacy?[labels[41]]:[]))
  let page=0,hits=[]
  function filter(){
   const selected=[...choices].filter(([,c])=>c.checked).map(([k])=>k)
   const id=num.value.trim().replace(/^T/i,'')
   hits=records.filter(r=>(!group.value||group.value===r.group)&&(!id||r.id===id)&&(!selected.length||selected.includes(r.result)))
   saveRows.disabled=!hits.length
   page=0;draw()
  }
  function draw(){
   list.replaceChildren();list.scrollTop=0
   prev.disabled=!page;next.disabled=(page+1)*100>=hits.length
   count.textContent=' '+hits.length+' / '+records.length+' · '+(page+1)+' / '+Math.max(1,Math.ceil(hits.length/100))+' '
   if(!hits.length)el(list,'p',labels[42])
   for(const r of hits.slice(page*100,page*100+100)){
    const row=el(list,'details')
    row.style.cssText='padding:6px;border-left:4px solid '+({FAIL:'#b42318',WARN:'#c08000',SKIP:'#808692',PASS:'#28784e'}[r.result])
    el(row,'summary',[r.result,r.group,'T'+r.id,r.title].join(' · '))
    el(row,'pre',r.parts.join('\n').trim()).style.cssText=style
   }
  }
  bar.oninput=filter;filter()
  const original=el(body,'details');el(original,'summary',labels[28])
  original.ontoggle=()=>{original.querySelector('pre')?.remove();if(original.open)el(original,'pre',text).style.cssText=style}
 }
 function show(rows,text,name){
  const times=rows.filter(r=>r.time)
  const totals=['FEHLER','WARNUNG','HINWEIS'].map((l,i)=>labels[2+i]+' '+rows.filter(r=>r.level===l).length)
  const a=times[0].time,b=times.at(-1).time
  const seconds=(Date.parse(b.replace(' ','T')+'Z')-Date.parse(a.replace(' ','T')+'Z'))/1000
  status.textContent=[name,text.match(/^# MSwitch .*/m)?.[0]||[...new Set(times.map(r=>r.device))].slice(0,5).join(', '),a+' – '+b+' ('+seconds+' s)',...totals,/ausgelassen|begrenzt;|ABBRUCH:/.test(text)?labels[30]:''].filter(Boolean).join(' · ')
  upload.open=false
  const openFlow=async focus=>{
    if(launch.disabled)return
    launch.disabled=true
    try{
     await displayReport(rows,text,labels,flowLabels,()=>launch.isConnected,developerWarning)
    }catch(e){hint.textContent=flowLabels[79]||labels[1]}
    finally{launch.disabled=false}
  }
  const launcher=el(body,'div');launcher.className='mv-tools'
  const launch=button(launcher,flowLabels[0]||'Ablauf-Viewer',()=>openFlow())
  launch.style.cssText='background:#196240;color:white;font-weight:600;padding:9px 16px'
  const hint=el(launcher,'small','')
  button(launcher,labels[27],clear)

 }
 panel.dataset.ready='1'
}
 function el(p,t,v){
  const n=document.createElement(t);if(v!=null)n.textContent=v;p.append(n);return n
 }
 function button(p,v,fn){const b=el(p,'button',v);b.type='button';b.onclick=fn;return b}
const logStyle=`
 [data-msw-viewer] {container-type:inline-size;min-width:0}
 [data-msw-viewer] .mv-ui {--accent:var(--msw-accent,#20673d);--edge:var(--msw-border,#adaf99);--paper:var(--msw-bg,#ffffec);min-width:0;line-height:1.45}
 [data-msw-viewer] .mv-ui :is(input,textarea,select,button){box-sizing:border-box;font:inherit;color:inherit;max-width:100%;margin:0;border:1px solid var(--edge);background:var(--paper);border-radius:5px;padding:7px 10px;min-height:37px}
 [data-msw-viewer] .mv-ui button{cursor:pointer;color:var(--accent);border-color:var(--accent);width:auto;height:auto;white-space:normal;box-shadow:none}
 [data-msw-viewer] .mv-ui button:disabled{opacity:.5;cursor:default}
 [data-msw-viewer] .mv-ui button:enabled:hover,[data-msw-viewer] .mv-ui button[aria-pressed=true]{background:var(--msw-soft,#dcebd4);box-shadow:inset 0 0 0 1px var(--accent)}
 [data-msw-viewer] .mv-ui summary{cursor:pointer;color:var(--accent);font-weight:600;padding:8px 0}
 [data-msw-viewer] .mv-ui .mv-chips,[data-msw-viewer] .mv-ui .mv-grid{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:9px;margin:12px 0}
 [data-msw-viewer] .mv-ui .mv-grid{grid-template-columns:repeat(4,minmax(0,1fr))}
 [data-msw-viewer] .mv-ui .mv-grid label{min-width:0;display:block;font:inherit}
 [data-msw-viewer] .mv-ui .mv-grid :is(input,select){height:40px;margin-top:4px;color:var(--accent)}
 [data-msw-viewer] .mv-ui .mv-chips{max-height:270px;overflow:auto}
 [data-msw-viewer] .mv-ui .mv-chips button{display:grid;grid-template-columns:5em 1fr;align-items:center;text-align:left;width:100%;border-color:var(--edge);min-height:54px}
 [data-msw-viewer] .mv-ui .mv-chips span{overflow-wrap:anywhere;min-width:0;color:var(--msw-text,#26382d)}
 [data-msw-viewer] .mv-ui .mv-chips small{color:var(--accent);display:block}
 [data-msw-viewer] .mv-ui .mv-tools{display:flex;gap:8px;align-items:center;flex-wrap:wrap;margin:10px 0}
 [data-msw-viewer] .mv-ui .mv-tools label{display:flex;gap:6px;align-items:center}
 [data-msw-viewer] .mv-ui input[type=checkbox]{width:17px;height:17px;min-height:0;accent-color:var(--accent)}
 [data-msw-viewer] .mv-ui .mv-log{resize:vertical;min-height:190px;height:44vh;overflow:auto;border:1px solid var(--edge);background:var(--paper);padding:9px;border-radius:5px;white-space:pre-wrap;overflow-wrap:anywhere;font:13px/1.65 monospace}
 [data-msw-viewer] .mv-ui .mv-log button{display:inline;padding:0;border:0;background:transparent;min-height:0;font:inherit;text-decoration:underline;color:var(--accent)}
 [data-msw-viewer] .mv-ui .mv-log article{padding-left:6px;white-space:pre-wrap}
 [data-msw-viewer] .mv-ui .mv-log article+article.start{border-top:1px solid var(--edge);padding-top:7px;margin-top:7px}
 [data-msw-viewer] .mv-ui [hidden]{display:none!important}
 @container(max-width:900px){[data-msw-viewer] .mv-ui .mv-grid{grid-template-columns:repeat(2,minmax(0,1fr))}}
 @container(max-width:560px){[data-msw-viewer] .mv-ui :is(.mv-grid,.mv-chips){grid-template-columns:minmax(0,1fr)}[data-msw-viewer] .mv-ui .mv-grid label{grid-column:auto!important}}
 `

export async function openReport(text,strings,ready){
 if(!await viewerAccess())throw Error('developer-access')
 const rows=parse(text)
 if(!rows.some(r=>r.time))throw Error()
 return displayReport(rows,text,strings.log.split('~'),strings.flow.split('~'),ready,strings.warning)
}
async function displayReport(rows,text,labels,flowLabels,ready,warning){
 if(!await viewerAccess())throw Error('developer-access')
 const m=await import('./MSwitch_Ablauf.js?v=7')
 if(ready())m.openFlow(rows,flowLabels,null,mountLog,labels,text,warning)
  function mountLog(wrapper,openFlow){
  wrapper.dataset.mswViewer=''
  el(wrapper,'style',logStyle)
  const body=el(wrapper,'div');body.className='mv-ui'
  const filterBox=el(body,'details');filterBox.open=true;el(filterBox,'summary',labels[46])
  el(filterBox,'small',labels[47])
  const activity=new Map()
  let incoming=''
  for(const r of rows){
   if(r.event&&r.raw.includes('Event empfangen:'))incoming=r.time.slice(11)+' · '+r.event
   if(!r.id)continue
   if(!activity.has(r.id))activity.set(r.id,{targets:new Set(),count:0,last:''})
   const a=activity.get(r.id);a.count++
   if(r.branch)a.targets.add(r.branch)
   if(/\bAUSFÜHRUNG: an FHEM\/Perl übergeben \| ID \d+ \|/.test(r.raw))a.last=r.time.slice(11)+' · '+r.cmd
  }
  if(activity.size)el(filterBox,'h4',labels[48])
  if(incoming)el(filterBox,'div',labels[49]+' · '+incoming).style.color='var(--accent)'
  const chips=el(filterBox,'div');chips.className='mv-chips';chips.hidden=!activity.size
  const grid=el(filterBox,'div');grid.className='mv-grid'
  const extra=el(filterBox,'details');const advanced=el(extra,'summary',labels[51])
  const more=el(extra,'div');more.className='mv-grid'
  const controls={},buttons=new Map()
  function field(key,title,values,type,base=more){
   const l=el(base,'label',title)
   const c=controls[key]=el(l,type?'input':'select')
   c.style.cssText='display:block;width:100%;min-width:0;box-sizing:border-box'
   if(type){c.type=type;if(type==='datetime-local')c.step=1}
   else{
    el(c,'option',labels[5]).value=''
    const options=values||[...new Set(rows.map(r=>r[key]).filter(Boolean))].sort((a,b)=>a.localeCompare(b,undefined,{numeric:true}))
    for(const v of options)el(c,'option',v).value=v
   }
   c.oninput=filter
   return c
  }
  for(const [k,i] of [['cmd',10],['cond',16],['level',15],['source',13]])field(k,labels[i],null,null,grid)
  for(const [k,i] of [['call',11],['q',23]]){
   const c=field(k,labels[i],null,'search',grid);c.parentElement.style.gridColumn='span 2'
  }
  for(const [k,i] of [['device',6],['run',7],['branch',8],['root',12],['event',14]])field(k,labels[i])
  field('kind',labels[17],labels.slice(18,21))
  field('from',labels[21],null,'datetime-local');field('to',labels[22],null,'datetime-local')
  const ids=new Set()
  for(const [id,a] of [...activity].sort((a,b)=>Number(a[0])-Number(b[0]))){
    const chip=button(chips,'',()=>{if(ids.has(id))ids.delete(id);else ids.add(id);filter()})
    el(chip,'b','ID '+id)
    const target=el(chip,'span',[...a.targets].join(', ')||a.count+' '+labels[52])
    el(target,'small',a.last?labels[53]+' · '+a.last:labels[50]);buttons.set(id,chip)
  }
  const actions=el(filterBox,'div');actions.className='mv-tools'
  const ctx=el(actions,'label'),general=el(ctx,'input')
  general.type='checkbox';general.onchange=filter;el(ctx,'span',labels[24])
  const ex=el(actions,'label'),exclude=el(ex,'input');ex.hidden=!activity.size;exclude.type='checkbox';exclude.onchange=filter;el(ex,'span',labels[29])
  const tools=el(body,'div');tools.className='mv-tools'
  let hits=[],page=0,pos=-1
  const reset=()=>{ids.clear();for(const c of Object.values(controls))c.value='';general.checked=exclude.checked=false;filter()}
  button(tools,labels[25],reset)
  for(const d of [-1,1])button(tools,(d<0?'◀ ':'▶ ')+labels[2],()=>{
   for(let j=1;j<=hits.length;j++){
    const i=((pos<0&&d<0?0:pos)+d*j+hits.length)%hits.length
    if(hits[i].level==='FEHLER'){pos=i;page=Math.floor(i/100);draw();view.children[i%100].scrollIntoView({block:'center'});break}
   }
  })
  button(tools,labels[26],()=>{
   const link=document.createElement('a');link.download='MSwitch-filter.txt'
   link.href=URL.createObjectURL(new Blob([hits.map(r=>r.raw).join('\n')],{type:'text/plain'}));link.click();setTimeout(()=>URL.revokeObjectURL(link.href),30000)
  })
  const original=el(body,'details');el(original,'summary',labels[28])
  original.ontoggle=()=>{original.querySelector('pre')?.remove();if(original.open)el(original,'pre',text).style.cssText='max-height:50vh;overflow:auto;white-space:pre-wrap'}
  const nav=el(body,'div'),prev=button(nav,'◀',()=>{page--;draw()}),count=el(nav,'span'),next=button(nav,'▶',()=>{page++;draw()})
  nav.className='mv-tools'
  const view=el(body,'div');view.className='mv-log'
  function filter(){
   const {q,from,to,kind,call,...exact}=Object.fromEntries(Object.entries(controls).map(([k,c])=>[k,c.value]))
   const re=[/delay|verz[oö]ger|timer/i,/repeat|wiederhol/i,/FEHLER|WARNUNG/][labels.indexOf(kind)-18]
   const selected=Object.entries(exact).filter(([,v])=>v)
   for(const [id,btn] of buttons)btn.setAttribute('aria-pressed',String(ids.has(id)))
   const active=[...more.querySelectorAll('input,select')].filter(e=>e.value)
   advanced.textContent=labels[51]+(active.length?' ('+active.length+')':'')
   if(controls.root.value)extra.open=true
   hits=rows.filter(r=>(!call||r.call.includes(call.trim()))&&(!ids.size||ids.has(r.id)!==exclude.checked)&&selected.every(([k,v])=>r[k]===v)&&(!q||r.raw.toLowerCase().includes(q.toLowerCase()))&&(!from||r.time>=from.replace('T',' '))&&(!to||r.time<=to.replace('T',' ')+(to.length===16?':59':''))&&(!re||re.test(r.raw)))
   if(general.checked){
    const roots=new Set(hits.map(r=>r.root).filter(Boolean)),set=new Set(hits)
    hits=rows.filter(r=>set.has(r)||(!r.id&&roots.has(r.root)))
   }
   pos=-1;page=0;draw()
  }
  function draw(){
   view.replaceChildren();view.scrollTop=0
   prev.disabled=!page;next.disabled=(page+1)*100>=hits.length
   count.textContent=' '+hits.length+' / '+rows.length+' · '+(page+1)+' / '+Math.max(1,Math.ceil(hits.length/100))+' '
   for(const [j,r] of hits.slice(page*100,page*100+100).entries()){
    const item=el(view,'article')
    item.style.borderLeft='3px solid '+({FEHLER:'#bf3029',WARNUNG:'#d59219',HINWEIS:'#3792cb',ABBRUCH:'#bf3029'}[r.level]||'transparent')
    if(page*100+j===pos)item.style.background='#ffaa0055'
    if(r.raw.includes('AUFRUF START'))item.className='start'
    const match=r.call&&r.raw.indexOf('ID '+r.call)
    if(r.call&&match>=0){
      item.append(r.raw.slice(0,match))
      const link=button(item,'ID '+r.call,()=>openFlow(r))
      link.title=flowLabels[0]+' · '+r.root
      item.append(r.raw.slice(match+3+r.call.length))
    }else item.textContent=r.raw
   }
   if(!hits.length)el(view,'p',labels[42])
  }
  filter()
  }
}

