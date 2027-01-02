// MSwitch_AssetBuild='20270102b8035'; optional diagnosis UI, scoped submodules.

// Copy from the actual visible text field, including on insecure FHEMWEB HTTP.
async function mswCopySelectedText(field){
 const selectAll=()=>{
  try{field.focus({preventScroll:true})}catch{field.focus()}
  field.select();field.setSelectionRange(0,field.value.length)
 }
 selectAll()
 // The synchronous path preserves the actual click gesture even without HTTPS.
 try{if(document.execCommand('copy'))return true}catch{}
 try{
  if(typeof navigator.clipboard?.writeText==='function'){
   await navigator.clipboard.writeText(field.value)
   return true
  }
 }catch{}
 selectAll()
 return false
}

// Compact restriction indicator is independent of permission, even on disabled controls.
// MSW_RELEASE_TEMP: Markierung nur für installierte Entwicklungssperren.
function mswRestrictionMark(parent,label='Gesperrter Bereich',key='viewer'){
 if(!window.MSwitchRestricted?.[key])return
 const mark=document.createElement('span');mark.className='msw-restriction-icon msw-restriction-dynamic'
 mark.textContent='ⓘ';mark.title=label;mark.tabIndex=0
 mark.setAttribute('role','img');mark.setAttribute('aria-label',label)
 mark.style.cssText='position:relative;display:inline-block;flex:none;margin-inline-start:.35em;font-size:.95em;font-weight:600;line-height:1;vertical-align:middle;white-space:nowrap;cursor:help;color:inherit'
 const tip=document.createElement('span');tip.textContent=label;tip.setAttribute('aria-hidden','true')
 tip.style.cssText='display:none;position:absolute;z-index:100;inset-inline-end:0;top:calc(100% + 4px);padding:5px 8px;border-radius:4px;background:#33433a;color:#fff;font:12px/1.3 system-ui,sans-serif;white-space:nowrap;box-shadow:0 2px 6px #0002;pointer-events:none'
 mark.append(tip);parent.append(mark)
 const show=()=>{tip.style.display='block'},hide=()=>{tip.style.display='none'}
 mark.addEventListener('focus',show);mark.addEventListener('blur',hide)
 mark.addEventListener('click',e=>{e.preventDefault();e.stopPropagation();mark.focus();show()})
 mark.addEventListener('keydown',e=>{if(e.key==='Escape'){hide();mark.blur();e.stopPropagation()}else if(e.key==='Enter'||e.key===' '){e.preventDefault();e.stopPropagation();show()}})
 return mark
}
function mswMarkControl(button,label,key='viewer'){
 const group=document.createElement('span')
 group.style.cssText='display:inline-flex;align-items:center;gap:3px;min-width:0;max-width:100%'
 button.before(group);group.append(button);mswRestrictionMark(group,label,key)
 if(window.MSwitchRestricted?.[key])button.title=label||'Gesperrter Bereich';return group
}

// ---- Ablauf ----
const __mswAblauf=(()=>{
// Read-only log grouping. No commands or external dependencies.
function groupCalls(rows,t){
 const groups=new Map(),edges=new Map(),roots=new Map()
 const context=r=>JSON.stringify([r.device,r.run])+'/'
 const link=r=>r.raw.split('\n',1)[0].match(/(?:Eltern|Ursprungs)-Aufruf (\d+\.\d+-\d+)/)?.[1]
 for(const r of rows){
   if(!r.call||!/^.+?\] [=!]+ AUFRUF (?:START|ENDE) /.test(r.raw))continue
   const ref=link(r)
   if(ref)edges.set(context(r)+r.call,ref)
 }
 function root(r){
   let id=r.call
   const prefix=context(r),path=new Set()
   while(edges.has(prefix+id)){
    if(roots.has(prefix+id)){id=roots.get(prefix+id);break}
    if(path.has(id)){id=[...path].sort()[0];break}
    path.add(id);id=edges.get(prefix+id)
   }
   for(const node of path)roots.set(prefix+node,id)
   return id
 }
 let unassigned=0
 for(const r of rows){
   if(!r.call&&!r.raw.trim())continue
   const id=r.call?root(r):'',key=id?context(r)+id:'?'+(++unassigned)
   if(!groups.has(key))groups.set(key,{device:r.device||'—',id,steps:[],ids:new Set(),cmds:new Set(),events:new Set(),time:r.time?.slice(11)||'—',date:r.time?.slice(0,10)||'',repeats:0})
   const c=groups.get(key),head=r.raw.split('\n',1)[0],parts=head.split(' | ')
   const marker=/AUFRUF (START|ENDE)/.test(parts[0]),start=/AUFRUF START/.test(parts[0])
   const offset=3+(parts[3]?.startsWith('TEST ')?1:0)
   const body=r.call&&!marker?parts.slice(offset+1).join(' | ')||parts.at(-1):head
   const reason=r.raw.match(/^\s*Grund:\s*(.+)$/mi)?.[1]
   const cmd=r.raw.match(/^\s*Befehl:\s*(.+)$/mi)?.[1]
   const branch=r.id||body.match(/\bZweig-ID (\d+)/)?.[1]
   if(branch)c.ids.add(branch)
   const requested=body.match(/\bIDs: ([\d, ]+)/)?.[1]
   if(requested)for(const n of requested.split(/[ ,]+/))if(n)c.ids.add(n)
   if(r.cmd)c.cmds.add(r.cmd)
   if(r.event)c.events.add(r.event)
   let kind='neutral',title=t[53],value=body
   if(marker){
     title=start?t[39]:t[40];value=(parts[2]||'').replace(/^>>> | <<<$/g,'')
     if(!start)value+=' · '+(head.match(/Dauer: ([\d.,]+ s)/)?.[1]||r.call)
     else if(/DELAY/.test(value)){title=t[45];kind='info'}
     else if(/WIEDERHOLUNG/.test(value)){title=t[47];kind='info';c.repeats++}
     if(r.call===id){if(start)c.started=true;else c.ended=true}
   }else if(/^Event empfangen:/i.test(body)){kind='info';title=t[41];value=r.event||body}
   else if(r.level==='FEHLER'||r.level==='ABBRUCH'||/\b(?:FEHLER|FEHLGESCHLAGEN|FEHLERRÜCKGABE|FEHLERRUECKGABE)\b/i.test(body.replace(/OHNE FEHLERR(?:Ü|UE)CKGABE/ig,''))){kind='error';title=t[33];value=reason||body}
   else if(r.level==='WARNUNG'){kind='warn';title=t[34]}
   else if(/SIMULATION/i.test(body)){title=t[68];kind='info'}
   else if(/AUSFÜHRUNG: an FHEM\/Perl übergeben/i.test(body)){title=t[48];kind='ok';value=cmd||body}
   else if(/NICHT ERFÜLLT/i.test(body)){title=t[43];kind='warn';value=reason||body}
   else if(/kein CMD-Trigger passt/i.test(body)){title=t[65];kind='warn'}
   else if(/übersprungen|abgebrochen|verworfen/i.test(body)){title=t[36];kind='warn';value=reason||body}
   else if(/Delay geplant|Verzögerung geplant/i.test(body)){kind='info';title=t[44]}
   else if(/Wiederholung geplant/i.test(body)){kind='info';title=t[46]}
   else if(/\bERFÜLLT\b/i.test(body)){kind='ok';title=t[42];value=reason||body}
   else if(/Prüfe Aktion:/.test(body)){title=t[50]}
   else if(/ANGEFORDERT/.test(body)){kind='info';title=t[49]}
   else if(/Ausführung freigegeben/.test(body)){kind='ok';title=t[64]}
   else if(/Triggerbedingung/.test(body)){title=t[51]}
   else if(/ENTSCHEIDUNG/.test(parts[0]))title=t[52]
   if(!marker&&branch)value='ID '+branch+' · '+value.replace(/ \| ID \d+ \| /,' · ')
   const message=body.replace(/^(?:CMD[12] \| )?(?:[^|]+-AbsCmd\d+ \| ID \d+ \| )?/,'')
   const stop=!marker&&!/^Event empfangen:/.test(body)&&(/^(?:Weitere Zweige abgebrochen|Abgebrochen\b|ABBRUCH\s*[:|])/i.test(message)||r.level==='ABBRUCH')
   const option=stop&&message.includes('Abbruchoption')
   if(stop){title=option?t[88]:t[89];kind='warn'}
   const comparison=r.raw.match(/^\s*Tatsächlicher Vergleich:\s*(.+)$/mi)?.[1]
   const cause=option?t[90]:comparison||reason||message.replace(/^(?:Abgebrochen|ABBRUCH)\s*[:|]?\s*/i,'')||t[91]
   c.steps.push({stop,option,cause,branch,cmd:r.cmd,target:r.branch,time:r.time?.slice(11)||'—',raw:r.raw,cid:r.call,child:r.call!==id,kind,title,value,detail:reason&&reason!==value?reason:'',fail:kind==='error',sent:title===t[48],skip:[t[43],t[65],t[36]].includes(title),plan:title===t[44]||title===t[46]})
 }
 const calls=[...groups.values()]
 for(const c of calls){
  const first=c.steps.find(s=>s.fail)||c.steps.find(s=>s.title===t[34]),sent=c.steps.filter(s=>s.sent).length,skip=c.steps.find(s=>s.skip)
  const missing=!c.steps.some(s=>!s.child)
  if(missing)for(const s of c.steps)s.child=s.cid!==c.steps[0].cid
  c.stop=c.steps.find(s=>s.stop)
  const result=c.stop&&!first?.fail?(c.stop.option?88:89):first?first.fail?33:34:sent?skip?66:35:skip?36:c.steps.some(s=>s.plan)?37:c.steps.some(s=>s.title===t[68])?68:38
  c.type=result===33?'error':[34,36,66,88,89].includes(result)?'warn':result===35?'ok':'info'
  c.state=t[result];c.event=[...c.events].join(' · ')||c.steps[0].value
  c.cmd=[...c.cmds].join(', ');c.branch=[...c.ids].join(', ')
  c.meta=[c.cmd,c.branch&&'ID '+c.branch].filter(Boolean).join(' · ')
  c.why=[missing?t[63]:c.id&&(!c.started||!c.ended)?t[74]:'',first?.value||(c.stop?'':skip?.value)||'',sent?sent+' '+t[sent===1?77:55]+'. '+t[56]:t[54],c.repeats?c.repeats+' '+t[72]:''].filter(Boolean).join(' ')
 }
 return calls
}
function openFlow(rows,t,focus,mountLog,labels,text,warning){
 const calls=groupCalls(rows.filter(r=>r.call),t)
 const holder=document.createElement('div'),root=holder.attachShadow({mode:'open'});holder.dataset.mswTouch='1'
 const css=document.createElement('style');css.textContent="select,select option,select optgroup{font-family:system-ui,sans-serif!important;font-size:16px!important;font-weight:400!important;font-style:normal!important;text-size-adjust:100%;-webkit-text-size-adjust:100%}\n*{box-sizing:border-box}:host{margin:0;background:#e8ebde;color:#203a30;font:15px/1.45 system-ui,sans-serif;--line:#d7dfd1;--green:#196240;--soft:#eef5e9;--muted:#596b61}button,input,select{font:inherit;color:inherit;min-height:36px;border:1px solid #becdbc;background:#fffffa;border-radius:6px;padding:6px 11px}button{cursor:pointer;font-weight:550;white-space:nowrap}button:hover:not(:disabled){background:#e2efd9;border-color:#629379}button:disabled{opacity:.42;cursor:default}:focus-visible{outline:3px solid #439c83;outline-offset:1px}button.main,button.main:hover:not(:disabled){background:var(--green);color:white;border-color:var(--green)}small,.muted,label{color:var(--muted);font-size:13px}h1,h2,p{margin:0}h2{font-size:21px}.flex,header,footer,.tools,.heading{display:flex;align-items:center;gap:8px}.spread,header,footer,.heading{justify-content:space-between}#launch{margin:24vh auto;text-align:center}#launch p{margin:14px}#win{position:fixed;inset:3vh 2vw auto;width:96vw;height:94vh;resize:both;min-width:min(760px,100vw);min-height:min(480px,100dvh);max-width:100vw;max-height:100dvh;overflow:hidden;display:flex;flex-direction:column;background:#fffffa;border:1px solid #aebdaa;border-radius:12px;box-shadow:0 12px 50px #19342326;font-size:14px}#win.full{inset:0!important;width:100vw!important;height:100dvh!important;resize:none;border-radius:0}header{background:#154f38;color:white;padding:11px 18px;cursor:move;touch-action:none;user-select:none}header strong{font-size:17px}header button{background:transparent;color:white;border:1px solid #ffffff50}header button:hover:not(:disabled){background:#ffffff20}header small{color:#d0e9cb}.tag{padding:4px 9px;border-radius:5px;font-weight:600;font-size:12px;display:inline-block;background:var(--bg,#fff2cc);color:var(--fg,#754b09)}.tools{padding:12px 18px;gap:12px;background:#f4f6ed;border-bottom:1px solid var(--line);align-items:end;flex-wrap:wrap}.tools label{flex:1;min-width:100px}.tools label:last-of-type{flex:1.55}.tools select,.tools input{display:block;width:100%;margin-top:4px;font-size:14px;color:#234635}.tools .err{color:#a03930;border-color:#d6afa5}.split{display:grid;grid-template-columns:clamp(265px,25%,350px) minmax(0,1fr);flex:1;min-height:0}aside,main{display:flex;flex-direction:column;min-height:0;min-width:0}aside{background:#f7f8f2;border-right:1px solid var(--line)}.heading{padding:13px 17px;border-bottom:1px solid var(--line)}#list,#flow{overflow:auto;min-height:0;scrollbar-color:#b3c5b7 transparent}#list{padding:8px}.row{display:block;text-align:left;width:100%;border:1px solid transparent;border-bottom-color:var(--line);padding:11px 10px;background:transparent;white-space:normal;font-weight:400}.row[aria-current=true]{background:#e4f1df;border-color:#8fb495;box-shadow:inset 4px 0 var(--green)}.row strong{display:block;margin:4px 0 2px}.row small{display:block;overflow-wrap:anywhere}time,code,pre{font:13px/1.55 ui-monospace,Consolas,monospace}time{font-weight:600}.ok{--bg:#e0f1df;--fg:#17623c}.error{--bg:#fce5de;--fg:#a02f26}.warn{--bg:#fff0cd;--fg:#805108}.info{--bg:#e5eff9;--fg:#215d88}.neutral{--bg:#edf0e9;--fg:#526456}.intro{padding:17px 22px 12px}.intro .flex{flex-wrap:wrap}.intro p{margin:9px 0 3px}.intro code{color:var(--muted)}.tabs{display:flex;flex-wrap:wrap;align-items:center;gap:8px;padding:0 22px 10px;border-bottom:1px solid var(--line)}.tabs button{border:0;background:none;color:var(--muted)}.tabs button[aria-pressed=true]{color:var(--green);background:#e2efde}.tabs label{margin-left:auto;display:flex;align-items:center;gap:6px}input[type=checkbox]{accent-color:var(--green);width:17px;height:17px;min-height:0}#flow{padding:10px 22px 24px;flex:1}details{position:relative}summary{cursor:pointer;list-style:none;display:grid;grid-template-columns:68px 28px minmax(140px, .85fr) minmax(100px,1.4fr) 16px;align-items:center;gap:10px;min-height:60px;border-bottom:1px solid #e8ebdf;padding:8px 0}summary::-webkit-details-marker{display:none}summary:hover{background:#f5f8ee}summary:after{content:'›';font-size:21px;color:#6b816e}details[open] summary:after{transform:rotate(90deg)}.dot{width:26px;height:26px;background:var(--bg);color:var(--fg);border-radius:50%;display:grid;place-items:center;position:relative;font-weight:bold}.dot:before,.dot:after{content:'';position:absolute;left:12px;width:2px;height:18px;background:#dfe7d9}.dot:before{bottom:100%}.dot:after{top:100%}details:first-child .dot:before,details:last-child .dot:after{display:none}.value{overflow-wrap:anywhere;color:var(--fg)}.tech,pre{background:#f4f6ed;border-radius:6px;padding:14px;overflow-wrap:anywhere;white-space:pre-wrap}.tech{margin:4px 0 8px 105px}.tech code{display:block;margin-top:8px;color:#3b5f50}.tech small{display:block;margin-bottom:6px}details.error{background:#fff6f0}footer{padding:9px 17px;background:#f4f6ed;border-top:1px solid var(--line);flex-wrap:wrap}#mobile{display:none}[hidden]{display:none!important}.empty{padding:28px 20px}.empty button{margin-top:15px}\n@media(max-width:980px){.tools{gap:6px;padding:8px}.tools label{min-width:90px}.tools button{font-size:13px}.intro,#flow,.tabs{padding-left:12px;padding-right:12px}summary{grid-template-columns:64px 26px 1fr 15px;gap:5px}.value{grid-column:3;grid-row:2}.dot,summary time,summary:after{grid-row:1/3}.tech{margin-left:10px}}\n@media(max-width:780px),(max-height:550px){#win{inset:0!important;width:100vw!important;height:100dvh!important;resize:none;border-radius:0;min-width:0;overflow:auto}header{cursor:default;padding:8px}header strong{font-size:14px}header small,#max,footer small{display:none}#mobile{display:block}.tools label,.tools label:last-of-type{flex:1 1 43%;min-width:0}.tools button{flex:1}.split{display:flex;min-height:325px}aside{width:100%}main{width:100%}#win:not(.listing) aside,#win.listing main{display:none}.intro{padding-top:10px}.intro h2{font-size:17px}.intro code{font-size:11px}.tabs{gap:3px}.tabs button{font-size:13px;padding:4px 7px}.tabs label{margin-left:0}footer{padding:6px;gap:4px}footer button{padding:6px 8px;font-size:12px}summary{font-size:13px}.tech{margin:0}.intro p{font-size:13px}}\ndialog{padding:0;border:0;background:transparent;color:#203a30;font:15px/1.45 system-ui,sans-serif;overflow:visible}dialog::backdrop{background:#122c2190}#win{overflow-wrap:anywhere;--green:#196240;--line:#d7dfd1;--soft:#eef5e9;--muted:#596b61}.intro{max-height:24vh;overflow:auto}#flow{min-height:110px}.tools label{min-width:0}#list{scroll-behavior:auto}";css.textContent+=":is(button,input[type=button],input[type=submit],input[type=reset]){box-sizing:border-box!important;min-height:44px!important;height:auto!important;max-width:100%!important;\n font-family:system-ui,sans-serif!important;font-weight:500!important;font-size:14px!important;font-style:normal!important;\n line-height:1.25!important;letter-spacing:normal!important;white-space:normal!important;overflow-wrap:break-word!important;\n padding:6px 9px!important;text-align:center!important;align-items:center!important;justify-content:center!important}\n@media(max-width:720px),(pointer:coarse){:is(button,input[type=button],input[type=submit],input[type=reset]){padding:5px 6px!important}}\n:is(.tools,.bar,.flex,.rail,.th-nav,div[style*=\"flex\"]):has(>button+button){align-items:stretch!important;flex-wrap:wrap}\n:is(.tools,.bar,.flex,.rail,.th-nav,div[style*=\"flex\"])>button{align-self:stretch!important;min-width:0;flex:1 1 132px}\n";root.append(css)
 const modal=document.createElement('dialog');root.append(modal)
 modal.innerHTML="<section id=\"win\" aria-label=\"%1%\">\n<header><div class=\"flex\"><strong>MSwitch · %1%</strong><small>Level 8</small><span class=\"tag\">%2%</span></div><div class=\"flex\"><button id=\"max\">⛶ %3%</button><button id=\"close\" aria-label=\"%4%\">✕</button></div></header>\n<div class=\"tools\">\n<label>%5%<select id=\"device\"></select></label><label>%6%<select id=\"branch\"></select></label><label>%7%<select id=\"cmd\"></select></label><label>%8%<select id=\"state\"></select></label><label>%78%<input id=\"query\" type=\"search\" placeholder=\"%10%\"></label>\n<button id=\"reset\">%11%</button><button id=\"error\" class=\"err\">↓ %12%</button>\n</div>\n<div class=\"split\">\n<aside><div class=\"heading\"><b>%13%</b><small id=\"count\"></small></div><div id=\"list\"></div></aside>\n<main><div class=\"intro\" id=\"intro\"></div>\n<div class=\"tabs\"><button id=\"timeline\" aria-pressed=\"true\">%14%</button><button id=\"raw\" aria-pressed=\"false\">%15%</button><label><input id=\"linked\" type=\"checkbox\" checked>%16%</label></div>\n<div id=\"flow\"></div></main></div>\n<footer><div class=\"flex\"><button id=\"mobile\">%13%</button><button id=\"prev\" aria-label=\"%17%\">←</button><span id=\"pos\"></span><button id=\"next\" aria-label=\"%18%\">→</button></div><small>%19%</small><button class=\"main\" id=\"download\">%20% ↓</button></footer>\n</section>\n"
 const trans=v=>v.replace(/%(\d+)%/g,(_,n)=>t[n])
 for(const node of modal.querySelectorAll('*')){
  for(const part of node.childNodes)if(part.nodeType===3)part.nodeValue=trans(part.nodeValue)
  for(const attr of ['aria-label','placeholder'])if(node.hasAttribute(attr))node.setAttribute(attr,trans(node.getAttribute(attr)))
 }
 mswRestrictionMark(modal.querySelector('header .flex'),warning||undefined)
 const $=id=>root.getElementById(id),win=$('win'),filters=['device','branch','cmd','state'],marks={ok:'✓',error:'!',warn:'–',info:'i',neutral:'•'}
 let selected=calls.find(c=>focus&&c.steps.some(s=>s.cid===focus.call&&s.raw===focus.raw)&&c.device===focus.device)||calls.find(c=>c.id)||calls[0],visible=calls,raw=false
 function el(parent,tag,text,cls=''){let e=document.createElement(tag);e.className=cls;e.textContent=text;parent.append(e);return e}
 function tag(p,c){el(p,'span',c.state,'tag '+c.type)}
 const values=(c,k)=>k==='branch'?[...c.ids]:k==='cmd'?[...c.cmds]:[c[k]]
 for(const k of filters){
  $(k).add(new Option(t[21],''))
  for(const v of [...new Set(calls.flatMap(c=>values(c,k)))].sort((a,b)=>a.localeCompare(b,undefined,{numeric:true})))$(k).add(new Option(k==='branch'?'ID '+v:v,v))
  $(k).onchange=filter
 }
 function filter(){
  const q=$('query').value.toLowerCase().trim()
  visible=calls.filter(c=>filters.every(k=>!$(k).value||values(c,k).includes($(k).value))&&(!q||[c.event,c.id,...c.steps.map(s=>s.cid)].some(v=>v?.toLowerCase().includes(q))))
  if(!visible.includes(selected))selected=visible[0]
  render()
 }
 function reset(){for(const k of [...filters,'query'])$(k).value='';filter()}
 function pick(c){if(!c)return;selected=c;win.classList.remove('listing');render()}
 function steps(){
  const id=$('branch').value,all=selected.steps.filter(s=>$('linked').checked||!s.child)
  if(!id)return all
  const related=new Set(all.filter(s=>s.branch===id).map(s=>s.cid))
  return all.filter(s=>s.branch===id||(!s.branch&&related.has(s.cid)&&/AUFRUF (START|ENDE)/.test(s.raw)))
 }
 function render(){
  const list=$('list'),intro=$('intro'),flow=$('flow'),idx=visible.indexOf(selected)
  list.replaceChildren();intro.replaceChildren();flow.replaceChildren();flow.scrollTop=0
  $('mobile').textContent=win.classList.contains('listing')?t[14]:t[13]
  $('count').textContent=visible.length+' '+t[22]+' '+calls.length
  $('pos').textContent=(idx+1)+' / '+visible.length
  $('prev').disabled=idx<=0;$('next').disabled=idx<0||idx===visible.length-1
  $('download').disabled=!selected;$('error').disabled=!visible.some(c=>c.type==='error')
  root.querySelector('.tabs').hidden=!selected
  const offset=Math.max(0,Math.floor(idx/150)*150)
  if(offset)el(list,'button','↑ '+t[59]).onclick=()=>pick(visible[offset-1])
  for(const c of visible.slice(offset,offset+150)){
   const r=el(list,'button','','row'),line=el(r,'div','','flex spread')
   r.setAttribute('aria-current',String(c===selected));el(line,'time',c.time);tag(line,c)
   el(r,'strong',c.device);el(r,'small',c.event.slice(0,95));el(r,'small',c.meta)
   r.onclick=()=>pick(c)
  }
  if(offset+150<visible.length)el(list,'button','↓ '+t[59]).onclick=()=>pick(visible[offset+150])
  if(!selected){el(intro,'h2',t[23]);el(list,'p',t[24],'empty');el(flow,'button',t[25]).onclick=reset;return}
  const row=list.querySelector('[aria-current=true]')
  if(row.offsetTop-list.offsetTop<list.scrollTop||row.offsetTop-list.offsetTop+row.offsetHeight>list.scrollTop+list.clientHeight)list.scrollTop=row.offsetTop-list.offsetTop-30
  const c=selected,h=el(intro,'div','','flex spread'),left=el(h,'div','','flex')
  el(left,'h2',c.device);tag(left,c);el(h,'b',[c.date,c.time,c.meta].filter(Boolean).join(' · '))
  el(intro,'code',c.id?t[26]+' '+c.id:t[58])
  const active=steps(),omitted=c.steps.length-active.length
  const id=$('branch').value
  const problem=active.find(s=>s.stop)||active.find(s=>s.fail)||active.find(s=>s.skip||s.title===t[34])
  const issue=problem||(!active.length||!id?c.stop:null)
  if(issue){
   const box=el(intro,'div','','alert'+(issue.stop||issue.fail?' halt':''))
   const jump=el(box,'button',issue.stop?t[96]:t[92])
   el(box,'strong',[issue.time,issue.title,issue.cmd,issue.branch&&'ID '+issue.branch,issue.target].filter(Boolean).join(' · '))
   const pair=issue.cause.match(/^if \("([^"]*)" eq "([^"]*)"\)$/)
   el(box,'div',pair?t[95]+' „'+pair[2]+'“ · '+t[98]+' „'+pair[1]+'“':issue.cause)
   jump.onclick=()=>{
    if(!active.includes(issue)){$('branch').value='';$('linked').checked=true;filter()}
    raw=false;render()
    const n=steps().indexOf(issue)
    while(n>=flow.querySelectorAll('details').length&&flow.lastElementChild?.tagName==='BUTTON')flow.lastElementChild.click()
    const d=flow.querySelectorAll('details')[n]
    if(d){d.open=true;d.scrollIntoView({block:'center'});d.querySelector('summary').focus({preventScroll:true})}
   }
  }
  if(id)el(intro,'p','ID '+id+' · '+(active.length?active.length+' / '+c.steps.length:c.steps.some(s=>s.branch===id)?t[97]:t[93]))
  else if(!issue||omitted)el(intro,'p',omitted?omitted+' '+t[27]:c.why)
  intro.scrollTop=0
  $('timeline').setAttribute('aria-pressed',String(!raw));$('raw').setAttribute('aria-pressed',String(raw))
  if(raw){el(flow,'pre',active.map(s=>s.raw).join('\n'));return}
  function chunk(start){
   for(const s of active.slice(start,start+150)){
    const d=el(flow,'details','',s.kind),head=el(d,'summary','')
    if(s.stop)d.classList.add('halt')
    el(head,'time',s.time);el(head,'span',marks[s.kind],'dot');el(head,'b',s.title);el(head,'span',s.value.slice(0,360)+(s.value.length>360?'…':''),'value')
    const box=el(d,'div','','tech')
    el(box,'small',s.cid?(s.child?t[28]:t[29])+' · '+s.cid:t[58])
    if(s.detail)el(box,'div',s.detail)
    el(box,'code',s.raw)
   }
   if(start+150<active.length){const more=el(flow,'button',t[60]);more.onclick=()=>{more.remove();chunk(start+150)}}
  }
  chunk(0)
 }
 $('query').oninput=filter;$('reset').onclick=reset;$('prev').onclick=()=>pick(visible[visible.indexOf(selected)-1]);$('next').onclick=()=>pick(visible[visible.indexOf(selected)+1])
 $('error').onclick=()=>{let i=visible.indexOf(selected);pick([...visible.slice(i+1),...visible.slice(0,i+1)].find(c=>c.type==='error'))}
 $('linked').onchange=render;$('raw').onclick=()=>{raw=true;render()};$('timeline').onclick=()=>{raw=false;render()}
 $('mobile').onclick=()=>{win.classList.toggle('listing');render()}
 $('download').onclick=()=>{
  const a=document.createElement('a'),c=selected
  const report=['MSwitch · '+c.device,t[26]+' '+(c.id||'—'),c.event,$('branch').value?'ID '+$('branch').value:c.meta,$('linked').checked?t[30]:t[31],'',...steps().map(s=>raw?s.raw:s.time+' · '+s.title+' · '+s.value+'\n'+s.raw)].join('\n')
  a.href=URL.createObjectURL(new Blob(['\uFEFF'+report],{type:'text/plain;charset=utf-8'}));a.download=(c.device+'-'+c.id).replace(/[^\w.-]/g,'_')+'.txt';a.click();setTimeout(()=>URL.revokeObjectURL(a.href),3000)
 }
 $('close').onclick=()=>modal.close()
 $('max').onclick=()=>{$('max').textContent=win.classList.toggle('full')?'↙ '+t[32]:'⛶ '+t[3]}
 const bar=root.querySelector('header')
 bar.onpointerdown=e=>{
  if(e.target.closest('button')||win.classList.contains('full')||innerWidth<=780)return
  const x=e.clientX-win.offsetLeft,y=e.clientY-win.offsetTop
  bar.setPointerCapture(e.pointerId)
  bar.onpointermove=m=>{win.style.left=Math.max(0,Math.min(innerWidth-win.offsetWidth,m.clientX-x))+'px';win.style.top=Math.max(0,Math.min(innerHeight-win.offsetHeight,m.clientY-y))+'px'}
  bar.onlostpointercapture=()=>bar.onpointermove=null
 }
 const resize=()=>{win.style.left='';win.style.top=''}
 modal.onclose=()=>{window.removeEventListener('resize',resize);holder.remove()}
 document.body.append(holder)

 css.textContent+='.intro{overflow:auto;max-height:38vh;flex-shrink:0}.alert{background:#fff3ce;border-left:4px solid #c88912;padding:8px;margin-top:6px;overflow-wrap:anywhere;display:flow-root}.alert button{float:right;margin-left:6px}.halt{background:#ffebe5!important;color:#812a1b;border-left:4px solid #bb462e}.alert strong{display:block}[hidden]{display:none!important}.modes{display:flex;gap:6px;flex-wrap:wrap;padding:8px 12px;border-bottom:1px solid var(--line)}.modes button{white-space:normal;flex:auto}.report{overflow:auto;min-height:0;flex:1;padding:14px;overscroll-behavior:contain}.finding{padding:12px;background:#f4f6ed;margin-top:10px;border-left:4px solid #3884ac}.finding p{margin-top:5px}.report input[type=checkbox]{min-height:0}.report summary{cursor:pointer}.report pre{white-space:pre-wrap}'
 const views=[...win.children].filter(e=>!e.matches('header,style'))
 const modes=el(win,'nav','','modes');win.insertBefore(modes,views[0])
 const config=el(win,'div','','report'),log=el(win,'div','','report')
 const scans=[],findings=[]
 let scanning=false,manual=''
 for(const r of rows){
  const first=r.raw.split('\n',1)[0].trim()
  if(first.includes('MANUELL BEENDET'))manual=r.time
  if(/\|\s*KONFIGURATIONSPR(?:UE|Ü)FUNG\s*\|/.test(first)){
   scanning=true;scans.push([r.device,first.includes('Interner Fehler')?first.split('|').at(-1):'',...[t[85],...labels.slice(2,5)].map((name,i)=>{
    const n=first.match(new RegExp('\\b'+['Zweige','FEHLER','WARNUNG','HINWEIS'][i]+'\\s+(\\d+)','i'))
    return n?name+' '+n[1]:''
   })].filter(Boolean).join(' · '))
  }else if(scanning&&!r.call&&/^(FEHLER|WARNUNG|HINWEIS|ABBRUCH)\s*[|:]/.test(first)){
   findings.push([r,first.split(/\s*\|\s*/)])
  }else if(r.call||/^\d{4}-|^# MSwitch/.test(first))scanning=false
 }
 const modeButtons=new Map()
 function addMode(key,title){
  const b=el(modes,'button',title);b.onclick=()=>switchMode(key);modeButtons.set(key,b)
 }
 if(calls.length)addMode('calls',t[80]+' ('+calls.length+')')
 const tree=el(win,'div','','report');let stopTree,epoch=0,treeState,treeView={modern:false,expert:false,big:false}
 if(calls.length)addMode('tree',t[99])
 modal.addEventListener('close',()=>{epoch++;stopTree?.()})
 if(scans.length){
  addMode('config',t[81])
  el(config,'h2',t[81])
  if(!calls.length)el(config,'p',t[83])
  if(manual)el(config,'p',manual+' · '+t[94])
  for(const s of scans)el(config,'h3',s)
  if(!findings.length)el(config,'p',t[86])
  for(const [r,parts] of findings){
   const box=el(config,'div','','finding')
   box.style.borderColor=({FEHLER:'#bf3029',WARNUNG:'#d59219',ABBRUCH:'#bf3029'})[r.level]||'#3884ac'
   el(box,'strong',[r.device,...parts.slice(0,2)].filter(Boolean).join(' · '))
   el(box,'p',parts[2]||'')
   el(box,'p',parts.slice(3).join(' | '))
   if(r.raw.includes('\n')){const d=el(box,'details','');el(d,'summary',labels[28]);el(d,'pre',r.raw)}
  }
 }
 if(scans.length){
  for(const match of text.matchAll(/^\s*LOESUNGSVORSCHLAEGE\s*\n=+\s*\n([\s\S]*?)(?=^-{10,}|(?![\s\S]))/gm)){
   el(config,'h3',t[87]);el(config,'pre',match[1].trim())
  }
 }
 addMode('log',t[82])
 function switchMode(key){
  const token=++epoch
  treeState=stopTree?.state?.()||treeState;stopTree?.();stopTree=null;tree.hidden=key!=='tree';tree.replaceChildren()
  if(key==='tree')Promise.resolve(__mswBaum).then(m=>{
   if(token!==epoch||!modal.open)return
   const tools=el(tree,'div','','modes'),body=el(tree,'div','')
   const redraw=(view)=>{
    treeView={...view}
    treeState=stopTree?.state?.()||treeState
    stopTree?.();body.replaceChildren()
    stopTree=m.mount(body,calls,selected,t,el,c=>{if(!visible.includes(c))reset();pick(c)},treeState,view)
   }
   const view=m.viewControls(tools,el,redraw,treeView)
   redraw(view)
  }).catch(()=>{if(token===epoch)tree.textContent=t[79]})
  for(const [k,b] of modeButtons){b.classList.toggle('main',k===key);b.setAttribute('aria-pressed',String(k===key))}
  views.forEach(e=>e.hidden=key!=='calls')
  config.hidden=key!=='config';log.hidden=key!=='log'
  if(key==='log'&&!log.firstChild)mountLog(log,r=>{
   const c=calls.find(c=>c.device===r.device&&c.steps.some(s=>s.cid===r.call&&s.raw===r.raw))
   if(c){switchMode('calls');reset();raw=false;$('linked').checked=true;pick(c)}
  })
 }
 switchMode(calls.length?'tree':scans.length?'config':'log')
 try{modal.showModal();render();window.addEventListener('resize',resize)}catch(e){holder.remove();throw e}
}

return {groupCalls,openFlow};
})();

// ---- Baum ----
const __mswBaum=(()=>{
// Read-only rendering of recorded calls. Log strings are always text.
// Shared presentation controls for live and recorded calls.
function viewControls(toolbar,el,onChange,initial={}){
 const view={modern:false,expert:false,big:false,...initial}
 const control=(name,fn)=>{const b=el(toolbar,'button',name);b.type='button';b.onclick=fn;return b}
 const mode=control('',()=>{view.modern=!view.modern;update()})
 const standard=control('Standard',()=>{view.expert=false;update()})
 const advanced=control('Experte',()=>{view.expert=true;update()})
 const zoom=control('A+',()=>{view.big=!view.big;update()})
 function update(notify=true){
  mode.textContent=view.modern?'⇄ Klassisch anzeigen':'⇄ Diagnose anzeigen'
  standard.hidden=advanced.hidden=zoom.hidden=!view.modern
  standard.setAttribute('aria-pressed',String(!view.expert));advanced.setAttribute('aria-pressed',String(view.expert))
  zoom.textContent=view.big?'A−':'A+'
  if(notify)onChange(view)
 }
 update(false)
 return view
}
function mount(host,calls,current,t,el,select,prior,view={}){
 const {modern,expert,big}=view
 const box=el(host,'section','',modern?'bt readable':'bt')
 el(box,'style',`
.readable{--size:${big?18:14}px}
.bt.readable :is(button,p,small,time,select,.bar span){font-size:var(--size);line-height:1.45}
.bt.readable .line{background:#fff;border-left-width:5px;padding:7px}
.bt.readable .line.on{background:#ecf6ed}
.bt.readable .line small{color:inherit}
.bt.readable .line.bad{color:#932615}
.bt.readable .line.skip{color:#765000}
.bt.readable .controlled,.bt.readable .line.controlled{background:#fff1cf;color:#684500;border-color:#cc9315}
.bt.readable .source{width:100%;font-weight:600;max-width:100%;padding:10px;background:#edf6eb}
.bt.readable .rail{display:grid;grid-template-columns:max-content 1fr;align-items:center;gap:6px;max-height:32vh}
.bt.readable .rail button{max-width:none;min-width:0}
.bt.readable .track{display:flex;gap:5px;flex-wrap:wrap;border-bottom:1px solid #dfe6dc;padding:4px}
.bt{color:#243b2c;container-type:inline-size}
.bt .bar,.bt .cards,.bt .rail,.bt .line{display:flex;gap:7px;align-items:center}
.bt .bar{flex-wrap:wrap;margin:9px 0}
.bt .cards,.bt .rail{overflow:auto;padding:3px;align-items:stretch}
.bt button{white-space:normal;text-align:left;font-size:13px}
.bt .cards button{flex:1;min-width:215px;padding:12px}
.bt small,.bt b{display:block;overflow-wrap:anywhere}
.bt .grid{display:grid;grid-template-columns:minmax(0,1.8fr) minmax(250px,1fr);gap:12px}
.bt .pane,.bt .banner{padding:12px;border:1px solid #c5cbb4;border-radius:9px;background:#fffff6}
.bt .pane{overflow:auto;max-height:54vh;min-width:0}
.bt .kids{margin-left:12px;border-left:2px solid #bccbb1;padding-left:17px}
.bt .line{margin:7px 0;position:relative;border:1px solid #cad6c0;border-left:4px solid #528558;padding:3px 6px;border-radius:6px;background:#f1f8eb}
.bt .kids>.line:before{content:'';position:absolute;left:-23px;top:50%;width:19px;border-top:2px solid #bccbb1}
.bt .line button{background:transparent;color:inherit;padding:4px;border:none;min-width:0}
.bt .line .item{flex:1;overflow-wrap:anywhere}
.bt .line time{font:12px monospace}
.bt .bad,.bt .bad:hover{background:#ffebe5;color:#922c20;border-color:#c45c49}
.bt .skip{background:#fff2cf;color:#795511;border-color:#d6a23e}
.bt .wait{background:#edf6ff;color:#215d93;border-color:#5995ca}
.bt .again{background:#f6eeff;color:#643c87;border-color:#9468b1}
.bt .none{background:#f2f2ef;border-style:dashed;color:#60665e}
.bt .on{outline:2px solid #297647;outline-offset:1px}
.bt .bad.on{outline-color:#ab3826}
.bt .rail button{min-width:144px;max-width:185px;flex-shrink:0;overflow-wrap:anywhere}
.bt .pane p,.bt pre{margin:8px 0;white-space:pre-wrap;overflow-wrap:anywhere;font-size:13px}
.bt .pane h3{margin:0 0 8px}
.bt .pane summary{color:#246237;display:flex;align-items:center;gap:8px;min-height:44px;overflow-wrap:normal;word-break:normal;flex-wrap:wrap}
.bt .pane summary::after{margin-left:auto;flex:none}
.bt .bar span{padding:3px 6px;font-size:12px;border-radius:5px}
@container(max-width:760px){.bt .grid{grid-template-columns:1fr}.bt .kids{padding-left:7px;margin-left:4px}.bt .kids>.line:before{width:9px;left:-13px}.bt .pane{padding:7px}.bt .line{gap:3px}.bt .line time{font-size:10px}.bt select{max-width:100%}}
`)
 const btn=(p,label,fn,cls='')=>{const b=el(p,'button',label,cls);b.type='button';b.onclick=fn;return b}
 const bar=p=>el(p,'div','','bar')
 let reuse=prior?.reuse||new Map()
 let timer,playing,focus,sequence,rail,pane,info,nodes,root,groups,fold,filter,issues,call,problem
 const u=t.slice(99)
 function halt(){clearInterval(timer);timer=null;if(playing)playing.textContent='▶ '+u[9]}
 function read(c){
  groups=new Map();nodes=[];fold=new Set()
  const make=(key,title,s,type,parent)=>{const n={key,title,s,type,parent,children:[],log:[]};parent?.children.push(n);nodes.push(n);return n}
  root=make('',c.event,c.steps.find(x=>x.title===t[41])||c.steps[0],'',null)
  sequence=[root]
  const group=(id,s)=>{
   if(!groups.has(id))groups.set(id,make(id,'ID '+id,s,'none',root))
   return groups.get(id)
  }
  const sources=new Map()
  for(const s of c.steps){
   const head=s.raw.split('\n')[0]
   const request=head.match(/\| ANGEFORDERT \|.*\| IDs: ([\d, ]+)/)
   if(request)for(const id of request[1].split(/[ ,]+/).filter(Boolean))group(id,s)
   const g=s.branch?group(s.branch,s):root
   g.log.push(s)
   if(g!==root&&g.type==='none') {g.type='';g.s=s}
   const cmd=s.raw.match(/^\s*Befehl:\s*(.+)$/mi)?.[1]||''
   const dispatch=cmd.match(/^set \S+ exec_cmd_[12] ID ([\d,]+)/)
   if(dispatch&&s.sent&&g!==root){
    g.name=u[23]
    for(const id of dispatch[1].split(',').filter(Boolean))if(id!==g.key)sources.set(id,g)
   }
   if(s.target&&!g.name)g.name=s.target
   const reading=cmd.match(/^setreading \S+ (\S+)/i)
   if(s.sent&&reading)g.name=reading[1]
   let type='',title=s.title
   if(s.stop||s.fail)type='bad'
   else if(s.skip||s.kind==='warn')type='skip'
   else if(s.title===t[44]||s.title===t[45]||s.sent&&/ \| Delay$/i.test(head))type='wait'
   else if(s.title===t[46]||s.title===t[47]||s.sent&&/ \| Wiederholung$/i.test(head))type='again'
   else if(!s.sent&&(s.title!==t[42]||/Konfiguriert: <keine>/.test(s.raw)))continue
   if(g===root&&(s.title===t[45]||s.title===t[47]))continue
   if(s.skip&&g.lastSkip===s.cid&&/Übersprungen: Bedingung/i.test(head))continue
   if(s.skip)g.lastSkip=s.cid
   if(s.sent&&type==='wait')title=t[45]
   if(s.sent&&type==='again')title=t[47]+' · '+(g.count=(g.count||0)+1)
   if(s.plan)title+=' · '+(head.match(/\d\d:\d\d:\d\d(?= \| ID )/)?.[0]||'')
   const n=make(g.key,title,s,type,g);n.log.push(s);n.command=cmd
   if(s.stop||s.fail||s.skip||type==='skip'||s.plan||s.sent)sequence.push(n)
   if(g!==root&&(!g.best||rank(type)>rank(g.best.type)||s.stop||s.sent&&type===g.best.type)){g.best=n;g.type=type}
  }
  function rank(k){return ['','wait','again','skip','bad'].indexOf(k)}
  for(const g of groups.values()){
   const p=sources.get(g.key)
   if(p&&!sources.has(p.key)){g.parent=p;p.children.push(g)}
   g.title+=' · '+(g.name||g.best?.title|| (g.type==='none'?u[17]:t[38]))
  }
  root.children=root.children.filter(n=>n.parent===root)
  problem=sequence.find(n=>n.s.stop)||sequence.find(n=>n.s.fail)||sequence.find(n=>n.type==='skip')
  focus=problem||root
 }
 function start(c){
  halt();call=c;read(c)
  while(box.children.length>1)box.lastChild.remove()
  const top=bar(box)
  if(modern){
   el(top,'b','Eingegangene Auslöser · '+calls.length)
   const source=el(top,'select','','source')
   source.setAttribute('aria-label','Eingegangene Auslöser')
   for(let i=calls.length-1;i>=0;i--){
    const v=calls[i]
    source.add(new Option([v.time,(v.events?.size?[...v.events].join(' · '):v.event)||'Kein Ereignis protokolliert',v.device,v.cmd,'#'+(i+1)].filter(Boolean).join(' · '),i,false,v===c))
   }
   source.onchange=()=>change(calls[source.value])
   el(top,'small','Auswahl pausiert die Ansicht. Zum Fortsetzen „Neuestem Aufruf folgen“ aktivieren.')
  }else{
  if(calls.length>6){
   const choices=el(top,'select','');choices.setAttribute('aria-label',u[21])
   calls.forEach((v,i)=>choices.add(new Option(v.time+' · '+v.device+' · '+v.event.slice(0,60),i,false,v===c)))
   choices.onchange=()=>change(calls[choices.value])
  }
  const cards=el(box,'div','','cards')
  const offset=Math.max(0,Math.min(calls.length-6,calls.indexOf(c)-2))
  for(const v of calls.slice(offset,offset+6)){
   const b=btn(cards,v.time+' · '+v.cmd+' · '+v.state,()=>change(v),(v.stop?'bad ':'')+(v===c?'on':''))
   el(b,'small',v.device+' · '+v.event.slice(0,80))
  }
  cards.scrollLeft=cards.querySelector('.on').offsetLeft-cards.firstChild.offsetLeft
  }
  const tools=bar(box)
  el(tools,'b',t[6]);filter=el(tools,'select','');filter.setAttribute('aria-label',t[6])
  filter.add(new Option(t[21],''))
  for(const k of groups.keys())filter.add(new Option('ID '+k,k))
  btn(tools,'⊞ '+u[2],()=>{reset();draw()})
  btn(tools,'⊟ '+u[3],()=>{halt();fold=new Set([...groups.values()].filter(g=>!g.children.some(n=>groups.get(n.key)===n)));draw()})
  const label=el(tools,'label','');issues=el(label,'input','');issues.type='checkbox';label.append(u[4])
  issues.onchange=()=>{halt();filter.value='';fold.clear();focus=issues.checked?problem||root:root;draw()}
  filter.onchange=()=>isolate(filter.value)
  if(problem){
   const banner=el(box,'div','', 'banner '+(modern&&problem.s.stop&&!problem.s.fail?'controlled':problem.type))
   el(banner,'b',caption(problem)+(problem.s.target?' · '+problem.s.target:''));el(banner,'div',problem.s.cause)
   btn(tools,problem.s.stop?'■ '+t[96]:t[92],()=>jump(problem),'bad')
  }
  if(modern){
   const move=d=>{const list=sequence.filter(x=>x.type==='skip'||x.type==='bad'),i=list.indexOf(focus);if(list.length)jump(list[(i<0?(d>0?0:list.length-1):(i+d+list.length)%list.length)])}
   if(problem){btn(tools,'‹ Auffälligkeit',()=>move(-1));btn(tools,'Auffälligkeit ›',()=>move(1))}
  }
  const grid=el(box,'div','','grid')
  pane=el(grid,'div','','pane');info=el(grid,'div','','pane')
  const legend=bar(box)
  for(const [k,v] of [['',t[35]],['wait',u[18]],['again',u[19]],['skip',t[36]],['bad',u[16]],['none',u[17]]])el(legend,'span',v,k)
  el(box,'b',u[6]);rail=el(box,'div','','rail')
  const nav=bar(box)
  btn(nav,'◀ '+u[7],()=>step(-1))
  playing=btn(nav,'▶ '+u[9],play,'main')
  btn(nav,u[8]+' ▶',()=>step(1))
  el(nav,'small',t[19]);draw()
 }
 function change(c){select(c);start(c)}
 function caption(n){return [n.s.time,n.s.cmd,n.key&&'ID '+n.key,n.title].filter(Boolean).join(' · ')}
 function reset(){halt();filter.value='';issues.checked=false;fold.clear()}
 function isolate(id){reset();filter.value=id;focus=groups.get(id)||root;draw()}
 function jump(n){reset();focus=n;draw(true)}
 function events(){return sequence.filter(n=>(!filter.value||n.key===filter.value)&&(!issues.checked||['bad','skip','none'].includes(n.type)))}
 function step(d){halt();const a=events();if(a.length){focus=a[Math.max(0,Math.min(a.length-1,a.indexOf(focus)+d))];fold.clear();draw(true)}}
 function play(){
  if(timer)return halt()
  const a=events();if(!a.length)return
  let i=0;fold.clear();playing.textContent='Ⅱ '+u[10]
  const tick=()=>{focus=a[i++];draw(true);if(i===a.length)halt()}
  timer=setInterval(tick,1200);tick()
 }

 function draw(scroll=false){
  const keep=pane.scrollTop
  pane.replaceChildren();info.replaceChildren();rail.replaceChildren()
  el(pane,'h3',u[1])
  const wanted=groups.get(filter.value)
  function show(n){
   if(n===root)return true
   if(issues.checked)return ['bad','skip','none'].includes(n.type)||n.children.some(show)
   return (!filter.value||!!wanted)&&( !wanted||n===wanted||wanted.parent===n||n.parent===wanted&&groups.get(n.key)!==n)
  }
  let active
  const old=reuse;reuse=new Map()
  function paint(p,n){
   const token=n===root?'root':groups.get(n.key)===n?'g'+n.key:n.s
   const cl='line '+(modern&&n.s.stop&&!n.s.fail?'controlled':n.type)+(focus===n?' on':'')
   const before=old.get(token)
   const line=before?.line||el(p,'div','',cl)
   if(before){p.append(line);line.className=cl}
   reuse.set(token,{line})
   if(n===focus)active=line
   const kids=n.children.filter(show)
   const sub=n.type==='none'?t[93]:n.best?.title||n.command
   const sig=JSON.stringify([!!kids.length,fold.has(n),n.title,sub,n.s.time,n.type])
   reuse.get(token).sig=sig
   if(before?.sig===sig){
    const sw=line.querySelector('button:not(.item)')
    if(sw)sw.onclick=()=>{halt();fold.has(n)?fold.delete(n):fold.add(n);draw()}
    line.querySelector('.item').onclick=()=>{halt();focus=n;draw()}
   }else{
   line.replaceChildren()
   if(kids.length){
    const sw=btn(line,fold.has(n)?'▶':'▼',()=>{halt();fold.has(n)?fold.delete(n):fold.add(n);draw()})
    sw.setAttribute('aria-label',u[25]);sw.setAttribute('aria-expanded',!fold.has(n))
   }
   const b=btn(line,n.title,()=>{halt();focus=n;draw()},'item')
   if(sub)el(b,'small',sub)
   el(line,'time',n.type==='none'?'—':n.s.time)
   }
   if(kids.length&&!fold.has(n)){
    const k=el(p,'div','','kids')
    for(const child of kids)paint(k,child)
   }
  }
  paint(pane,root)
  if(issues.checked&&!problem)el(pane,'p',t[24])
  pane.scrollTop=keep
  if(scroll&&active)pane.scrollTop+=active.getBoundingClientRect().top-pane.getBoundingClientRect().top-pane.clientHeight/2
  const n=focus,s=n.best?.s||n.s
  el(info,'h3',u[5]);el(info,'b',n.title)
  el(info,'small',call.device+' · '+s.cmd)
  const elapsed=(Date.parse(s.raw.slice(0,19).replace(' ','T')+'Z')-Date.parse(call.date+'T'+call.time+'Z'))/1000
  if(n.type!=='none')el(info,'p',u[14]+' · '+s.time+(Number.isFinite(elapsed)?' · '+u[11]+' '+elapsed+' s':''))
  el(info,'small',t[26]+' · '+s.cid)
  const msg=n.type==='none'?t[93]:s.stop||s.fail||s.skip?s.cause:s.value
  const pair=msg.match(/^if \("([^"]*)" eq "([^"]*)"\)$/)
  const note=el(info,'div','','banner '+(modern&&s.stop&&!s.fail?'controlled':n.type))
  if(modern){
   if(s.stop&&!s.fail)el(note,'p','Weitere Zweige wurden gestoppt. Bereits geplante Aktionen können noch folgen.')
   if(pair&&s.skip)el(note,'p','Der gelesene Wert stimmt nicht mit der Bedingung überein. Dieser Schritt wurde übersprungen.')
   if(n.command)el(info,'p',n.command)
   if(filter.value)btn(info,'Alle IDs zeigen',()=>jump(n))
  }
  el(note,'b',n.type==='none'?u[17]:s.title)
  el(note,'p',pair?t[95]+' „'+pair[2]+'“ · '+t[98]+' „'+pair[1]+'“':msg)
  if(n.type==='none'&&problem?.s.stop)btn(info,t[96],()=>jump(problem))
  if(n.key)btn(info,u[13]+' · '+n.key,()=>isolate(n.key))
  const tech=el(info,'details','');el(tech,'summary',u[12])
  tech.ontoggle=()=>{if(tech.open&&!tech.querySelector('pre'))el(tech,'pre',(n.log.length?n.log:[s]).map(x=>x.raw).join('\n'))}
  if(modern&&expert)tech.open=true
  const a=events(),pos=a.indexOf(n)
  if(modern){
   const lanes=new Map()
   for(const x of a.slice(Math.max(0,pos-40),Math.max(80,pos+41))){
    if(!lanes.has(x.key)){
     btn(rail,x.key?'ID '+x.key:'Start',()=>x.key?isolate(x.key):jump(root))
     lanes.set(x.key,el(rail,'div','','track'))
    }
    const b=btn(lanes.get(x.key),x.s.time+' · '+x.title,()=>jump(x),(x.s.stop&&!x.s.fail?'controlled':x.type)+(x===n?' on':''))
    b.title=x.command||x.s.cause||x.title
   }
   return
  }
  let marked
  for(const x of a.slice(Math.max(0,pos-40),Math.max(80,pos+41))){
   const b=btn(rail,x.s.time+(x.key?' · ID '+x.key:''),()=>{halt();focus=x;fold.clear();draw(true)},x.type+(x===n?' on':''))
   el(b,'small',x.title.slice(0,70));if(x===n)marked=b
  }
  if(marked)rail.scrollLeft=marked.offsetLeft-rail.firstChild.offsetLeft-rail.clientWidth/3
 }
 const state=()=>({reuse,id:call.id,filter:filter.value,issues:issues.checked,collapsed:[...fold].map(n=>n.key),focus:focus.key,leaf:groups.get(focus.key)!==focus,step:focus.s.raw,top:pane.scrollTop})
 start(current||calls[0])
 if(prior){
  if(prior.filter){if(!groups.has(prior.filter))filter.add(new Option("ID "+prior.filter,prior.filter));filter.value=prior.filter}
  issues.checked=prior.issues
  fold=new Set(prior.collapsed.map(k=>k?groups.get(k):root).filter(Boolean))
  if(prior.id===call.id)focus=nodes.find(n=>n.key===prior.focus&&(!prior.leaf||groups.get(n.key)!==n)&&n.s.raw===prior.step)||groups.get(filter.value)||focus
  else if(filter.value)focus=groups.get(filter.value)
  draw();if(prior.id===call.id)pane.scrollTop=prior.top
 }
 halt.state=state
 return halt
}


return {mount,viewControls};
})();

// ---- Viewer ----
const __mswViewer=(()=>{
// Read-only MSwitch report viewer. Never interpret log text as markup or commands.
function parse(text){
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
async function featureAccess(){
 const c2=new URL(import.meta.url).searchParams.get('c2')||document.querySelector('#msw-modern-root')?.dataset.mswDevice||new URL(location.href).searchParams.get('detail');
 if(c2 && /^[a-zA-Z0-9._-]+$/.test(c2)){
  const body=new URLSearchParams({XHR:'1',cmd:'get '+c2+' config2 access'});
  const r=await window.MSwitchTransport.request(location.pathname,{method:'POST',body,credentials:'same-origin',cache:'no-store'});
  return r.ok?await r.json():null;
 }
 return null;
}
async function viewerAccess(feature="report"){
 const d=await featureAccess()
 return !!d&&+(feature==="live"?d.liveAllowed:d.allowed)===1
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
async function bindAccess(panel){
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
function splitSupportText(x,label){
 const marker='\n'+label+'\n'+'─'.repeat(60)+'\n'
 const start='\n[[MSW_DEVICE_V1]]\n',end='\n[[/MSW_DEVICE_V1]]\n',log='\n[[MSW_LEVEL8_V1]]\n'
 const at=x.indexOf(start),to=x.indexOf(end),pos=x.indexOf(log)
 if(at<0&&to<0&&pos<0){
  const legacy=x.lastIndexOf(marker)
  return {config:legacy<0?x:x.slice(0,legacy),report:legacy<0?'':x.slice(legacy+marker.length).replace(/\n$/,'')}
 }
 if(at<0||to<=at||pos<=to||[start,end,log].some(m=>x.indexOf(m)!==x.lastIndexOf(m)))return null
 const body=x.slice(pos+log.length),line=body.indexOf('\n'+'─'.repeat(60)+'\n')
 if(line<0||body.slice(0,line).trim().includes('\n'))return null
 return {config:x.slice(0,at),snapshot:x.slice(at+start.length,to),report:body.slice(line+62).replace(/\n$/,'')}
}
// Read-only: only extract complete, uniquely named installation blocks.
function splitSupportDefinitions(config){
 const parts=[...config.matchAll(/^>>> (UT_[a-f0-9]{8}_[\w.-]+\.cfg)\n─{60}\n([\s\S]*?)\n<<< \1$/gm)]
 const starts=(config.match(/^>>> /gm)||[]).length,ends=(config.match(/^<<< /gm)||[]).length
 if(!parts.length||parts.length>151||parts.length!==starts||parts.length!==ends||config.includes('\0')||new Set(parts.map(p=>p[1])).size!==parts.length||parts.some(p=>!p[2].trim()))return null
 return {names:parts.map(p=>p[1].slice(0,-4)),text:parts.map(p=>p[2]).join('\n\n')}
}
function supportPane(root,panel,g){
 const t=panel.querySelector('[data-support-import]').textContent.split('~')
 const nav=el(root,'div');nav.style.cssText='display:flex;gap:8px;flex-wrap:wrap;margin:8px 0'
 const a=button(nav,t[0],()=>show(0)),b=button(nav,t[1],()=>show(1))
 const logs=el(root,'div'),s=el(root,'div')
 
 const restriction=panel.querySelector('[data-restriction-label]').textContent
 a.disabled=!+g.allowed;b.disabled=!+g.importAllowed
 mswMarkControl(a,restriction);mswMarkControl(b,restriction,'import')
 function show(i){
  logs.hidden=i!==0;s.hidden=i!==1
  
  a.setAttribute('aria-pressed',String(i===0));b.setAttribute('aria-pressed',String(i===1))
 }
 show(+g.allowed?0:+g.importAllowed?1:2)
 if(!+g.importAllowed)return logs
 el(s,'p',t[15])
 const lab=el(s,'label',t[2]+' '),file=el(lab,'input');file.type='file';file.accept='.txt,text/plain'
 const input=el(s,'textarea');input.placeholder=t[3];input.setAttribute('aria-label',t[3]);input.style.cssText='display:block;width:100%;margin:10px 0';input.rows=5
 const read=button(s,t[4],()=>preview(input.value)),clear=button(s,t[16],()=>{reset();file.value=input.value=''})
 const notice=el(s,'p');notice.setAttribute('role','status')
 const result=el(s,'div')
 let seq=0
 function reset(){seq++;notice.textContent='';result.replaceChildren()}
 input.oninput=()=>{reset();file.value=''}
 file.onchange=async()=>{const f=file.files[0];if(!f)return;reset();input.value='';const id=seq;if(f.size>10485760){notice.textContent=t[20];return}
 try{const x=await f.text();if(id===seq)preview(x)}catch{notice.textContent=t[8]}}
 function preview(text){
  reset()
  if(text.length>10485760){notice.textContent=t[20];return}
  const x=text.replace(/^\uFEFF/,'').replace(/\r\n?/g,'\n')
  const parsed=splitSupportText(x,panel.querySelector('[data-support-log]').textContent)
  const config=parsed?.config||''
  const definitions=el(result,'section'),list=el(result,'div'),original=el(result,'details')
  el(original,'summary',t[17]);const orig=el(original,'textarea');orig.value=text;orig.readOnly=true;orig.rows=18;orig.style.cssText='display:block;width:100%;font:13px/1.5 monospace'
  if(!parsed){notice.textContent=panel.querySelector('[data-support-error]').textContent;return}
  const {report,snapshot}=parsed
  if(snapshot){
   const lines=snapshot.trim().split('\n'),box=el(list,'details')
   el(box,'summary',lines[0])
   el(box,'pre',lines.slice(2).join('\n')).style.cssText='max-height:42vh;overflow:auto;white-space:pre-wrap;overflow-wrap:anywhere;font:14px/1.5 monospace;padding:12px;background:var(--paper)'
  }
  const ticket=seq
  if(!report.includes('\0')&&/^.*\[8\] .* \| /m.test(report)){
   const launch=button(result,t[23],async()=>{
    launch.disabled=true
    try{await openReport(report,{log:panel.querySelector('[data-labels]').textContent,flow:panel.querySelector('[data-flow-labels]').textContent,warning:panel.querySelector('[data-restriction-label]')?.textContent},()=>seq===ticket&&s.isConnected&&!s.hidden&&panel.open)}
    catch{if(seq===ticket)notice.textContent=t[24]}
    finally{launch.disabled=false}
   })
   mswMarkControl(launch,restriction);launch.disabled=!+g.allowed;if(!launch.disabled)launch.click()
  }else notice.textContent=t[24]
  const extracted=splitSupportDefinitions(config)
  if(!extracted||x.includes('\0')){notice.textContent=t[8];return}
  if(new TextEncoder().encode(extracted.text).length>524288){notice.textContent=t[20];return}
  definitions.style.cssText='margin:12px 0;padding:12px;border:1px solid var(--edge,#aaa);border-radius:8px;min-width:0'
  const head=el(definitions,'div');head.style.cssText='display:flex;align-items:center;justify-content:space-between;gap:8px;flex-wrap:wrap'
  el(head,'strong',t[22]+' · '+extracted.names.length+' '+t[21]+' · 00_Usertest')
  const feedback=el(definitions,'p','');feedback.setAttribute('role','status')
  const copy=button(head,t[5],async()=>{
   feedback.textContent=''
   const ok=await mswCopySelectedText(code)
   feedback.textContent=t[ok?7:13]
  })
  copy.style.cssText='background:var(--accent,#20673d);color:white;font-weight:600'
  el(definitions,'p',t[6]).style.cssText='margin:6px 0;font-size:13px'
  const code=el(definitions,'textarea');code.value=extracted.text;code.readOnly=true;code.rows=Math.min(22,Math.max(8,extracted.text.split('\n').length));code.wrap='off'
  code.setAttribute('aria-label',t[22]);code.style.cssText='display:block;width:100%;min-height:180px;max-height:60vh;resize:vertical;font:13px/1.55 monospace;white-space:pre;overflow:auto'
  el(definitions,'small',t[18]+' '+t[19])
  
 }
 return logs
}
async function openPanel(panel){
 const g=await featureAccess()
 if(!+g?.panelAllowed){setAccess(panel,false);return}
 const signature=[g.manager,g.allowed,g.importAllowed,g.importPublic,g.viewerPublic].join('-')
 if(panel.dataset.accessKey!==signature){delete panel.dataset.ready;panel.dataset.accessKey=signature}
 if(!panel.open||panel.dataset.ready)return
 setAccess(panel,true)
 const labels=panel.querySelector('[data-labels]').textContent.split('~')
 const flowLabels=panel.querySelector('[data-flow-labels]')?.textContent.split('~')||[]
 const developerWarning=panel.querySelector('[data-restriction-label]')?.textContent||''
 const root=panel.lastElementChild
 root.replaceChildren()
 root.classList.add('mv-ui')
 const host=supportPane(root,panel,g)
 const style=el(root,'style')
 style.textContent=logStyle
 if(!+g.allowed){panel.dataset.ready='1';return}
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
  mswMarkControl(launch,developerWarning)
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

async function openReport(text,strings,ready){
 if(!await viewerAccess())throw Error('developer-access')
 const rows=parse(text)
 if(!rows.some(r=>r.time))throw Error()
 return displayReport(rows,text,strings.log.split('~'),strings.flow.split('~'),ready,strings.restriction)
}
async function displayReport(rows,text,labels,flowLabels,ready,warning){
 const access=await featureAccess()
 if(!+access?.allowed)throw Error('developer-access')
 const m=await Promise.resolve(__mswAblauf)
 if(ready())m.openFlow(rows,flowLabels,null,mountLog,labels,text,warning)
  function mountLog(wrapper,openFlow){
  wrapper.dataset.mswViewer='';wrapper.dataset.mswTouch='1'
  el(wrapper,'style',logStyle)
  const body=el(wrapper,'div');body.className='mv-ui'
  const filterBox=el(body,'details');filterBox.open=true;el(filterBox,'summary',labels[46]).dataset.mswFilterToggle='1'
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
  const extra=el(filterBox,'details');const advanced=el(extra,'summary',labels[51]);advanced.dataset.mswFilterToggle='1'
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


return {parse,viewerAccess,featureAccess,bindAccess,openPanel,openReport};
})();

// ---- DiagnoseUI ----
const __mswDiagnoseUI=(()=>{
// Local export. Never insert report values as HTML or send the report to a server.
function download({data,names,rows,analysis,first,hits,summary,states},t){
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
 try{return await (await Promise.resolve(__mswViewer)).viewerAccess('live')}
 catch{return false}
}
function bindLive(toolbar,area,liveBox,strings){
 const words=strings.flow.split('~'),button=document.createElement('button'),host=document.createElement('div')
 const group=document.createElement('span')
 group.style.cssText='display:inline-flex;align-items:center;gap:3px;min-width:0;max-width:100%'
 button.type='button';button.className='msw-modern-control msw-live-tree'
 button.innerHTML='<svg aria-hidden="true" focusable="false" width="15" height="15" viewBox="0 0 18 18" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linejoin="round"><path d="M7 2h4v4H7zM9 6v3M4 12V9h10v3M2 12h4v4H2zM12 12h4v4h-4z"/></svg>'
 const label=document.createElement('span')
 label.textContent=words[137]
 button.append(label);button.setAttribute('aria-expanded','false');group.append(button);mswRestrictionMark(group,strings.restriction,'live')
 let active=false,permission=null,pending=false,epoch=0,opening=false,mountEpoch=0,disposeTree
 const eligible=()=>area.isConnected&&area.dataset.mswLevel==='8'&&area.dataset.mswTreeEligible==='1'
 const paint=()=>{
  button.disabled=permission!==true||opening
  button.setAttribute('aria-disabled',button.disabled?'true':'false')
  button.title=window.MSwitchRestricted?.live?strings.restriction:''
 }
 const closeTree=()=>{
  mountEpoch++;opening=false
  const stop=disposeTree;disposeTree=null
  try{stop?.()}finally{host.remove();button.setAttribute('aria-expanded','false');paint()}
 }
 const revoke=()=>{permission=false;closeTree()}
 async function check(){
  const stamp=epoch;pending=true;paint()
  const gate=await __mswViewer.featureAccess(),ok=!!+gate?.liveAllowed
  if(stamp!==epoch||!eligible())return
  pending=false;permission=ok
  if(!ok)closeTree()
  paint()
 }
 function sync(){
  if(!eligible()){
   if(active){active=false;epoch++;permission=null;pending=false;closeTree()}
   group.remove();return
  }
  if(!active){active=true;permission=null}
  if(!group.isConnected)toolbar.append(group)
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
async function live(host,area,liveBox,strings,onRevoked){
 if(!await liveAccess())throw Error('developer-access')
 if(!host.isConnected||area.dataset.mswLevel!=='8'||area.dataset.mswTreeEligible!=='1')throw Error('viewer-closed')
 const [{parse},{groupCalls},{mount}]=await Promise.all([Promise.resolve(__mswViewer),Promise.resolve(__mswAblauf),Promise.resolve(__mswBaum)])
 if(!host.isConnected||area.dataset.mswLevel!=='8'||area.dataset.mswTreeEligible!=='1')throw Error('viewer-closed')
 const t=strings.flow.split('~'),u=t.slice(128)
 const root=host.shadowRoot||host.attachShadow({mode:'open'});root.replaceChildren()
 const el=(p,k,v,cls='')=>{const x=document.createElement(k);x.className=cls;x.textContent=v??'';p.append(x);return x}
 el(root,'style','select,select option,select optgroup{font-family:system-ui,sans-serif!important;font-size:16px!important;font-weight:400!important;font-style:normal!important;text-size-adjust:100%;-webkit-text-size-adjust:100%}:host{display:block;color:#203a30;background:#fffffa;padding:12px;border:1px solid #bccbb1;border-radius:8px;margin:10px 0;font:14px/1.5 system-ui}*{box-sizing:border-box}button,select{cursor:pointer;color:inherit;background:#fffffa;border:1px solid #adc1a6;border-radius:6px;padding:7px}button:hover{background:#edf6e3}.main{background:#22663c;color:white}label{margin-right:15px;display:inline-block}small{color:#526751}input{accent-color:#21683d}summary{cursor:pointer}')
 el(root,'style',":is(button,input[type=button],input[type=submit],input[type=reset]){box-sizing:border-box!important;min-height:44px!important;height:auto!important;max-width:100%!important;\n font-family:system-ui,sans-serif!important;font-weight:500!important;font-size:14px!important;font-style:normal!important;\n line-height:1.25!important;letter-spacing:normal!important;white-space:normal!important;overflow-wrap:break-word!important;\n padding:6px 9px!important;text-align:center!important;align-items:center!important;justify-content:center!important}\n@media(max-width:720px),(pointer:coarse){:is(button,input[type=button],input[type=submit],input[type=reset]){padding:5px 6px!important}}\n:is(.tools,.bar,.flex,.rail,.th-nav,div[style*=\"flex\"]):has(>button+button){align-items:stretch!important;flex-wrap:wrap}\n:is(.tools,.bar,.flex,.rail,.th-nav,div[style*=\"flex\"])>button{align-self:stretch!important;min-width:0;flex:1 1 132px}\n");
 const check=(name,on)=>{const label=el(root,'label','');const x=el(label,'input','');x.type='checkbox';x.checked=on;label.append(name);return x}
 const trigger=area.closest('details')?.querySelector('.msw-live-tree')
 const toolbar=el(root,'div','')
 toolbar.style.cssText='display:flex;flex-wrap:wrap;gap:8px;align-items:center;margin-bottom:10px'
 mswRestrictionMark(toolbar,strings.restriction,'live')
 let refresh
 const view=__mswBaum.viewControls(toolbar,el,()=>refresh?.())
 const control=(name,fn)=>{const b=el(toolbar,'button',name);b.type='button';b.onclick=fn;return b}
 const full=control(t[3],async()=>{try{if(document.fullscreenElement===host)await document.exitFullscreen();else await host.requestFullscreen()}catch{full.textContent='Vollbild nicht verfügbar'}})
 full.hidden=!host.requestFullscreen
 host.onfullscreenchange=()=>{full.textContent=document.fullscreenElement===host?t[4]:t[3]}
 const close=control(t[4],()=>trigger.click())
 close.style.marginLeft='auto'
 el(root,'style',':host(:fullscreen){overflow:auto;margin:0}button[aria-pressed=true]{background:#24653c;color:white}')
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
   dispose=mount(body,calls,calls.find(c=>c.id===key)||selected,t,el,c=>{key=c.id;follow.checked=false;if(view.modern)pause.checked=true},state,view)
  }
  refresh(previous)
 }
 follow.onchange=()=>{if(follow.checked)pause.checked=false;last=null;draw()};pause.onchange=()=>{last=null;draw()}
 body.addEventListener('click',e=>{if(e.target.closest('.main')||e.target.closest('.bt .pane details'))pause.checked=true},true)
 const timer=setInterval(draw,2500);
 area.addEventListener('msw-log-update',draw);
 document.addEventListener('visibilitychange',draw);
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
  area.removeEventListener('msw-log-update',draw);
  document.removeEventListener('visibilitychange',draw);
  try{dispose?.();root.replaceChildren()}finally{both.checked=true;monitor();style.remove()}
 }
 try{draw()}catch(e){stop();throw e}
 return stop
}

return {download,bindLive,live};
})();

// ---- Learning ----
const __mswLearning=(()=>{
// MSwitch_AssetBuild='20270102b8035'
// Optional MSwitch_Config panel. Use textContent even for locally learned values.
function attach(root) {
 if(root.learningReady)return;
 root.learningReady=true;
 const make=(p,tag,text,css)=>{
   const n=document.createElement(tag);if(text!=null)n.textContent=text;
   if(css)n.style.cssText=css;p.append(n);return n;
 };
 const host=make(root,'div',null,'min-width:0;overflow-wrap:anywhere;margin-top:12px');
 root.insertBefore(host,root.querySelector('section'));
 const status=make(host,'p','…');status.setAttribute('role','status');
 const actions=make(host,'div',null,'display:flex;flex-wrap:wrap;gap:8px');
 const result=make(host,'div'), cards=make(host,'div');
 const old=root.querySelector('section');
 const base=make(root,'details',null,'margin-top:12px');
 const caption=make(base,'summary','…','cursor:pointer;font-weight:bold');
 base.append(old);
 const panel='padding:12px;margin:10px 0;border:1px solid var(--msw-border,#a8ac94);border-radius:8px;min-width:0';
 const grid='display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,215px),1fr));gap:8px;margin:10px 0';
 const pre='white-space:pre-wrap;overflow-wrap:anywhere;word-break:break-word;margin:5px 0;padding:9px;border-radius:5px;background:rgba(120,130,110,.11);max-height:42vh;overflow:auto';
 let busy=false,t=[],state;
 async function call(command){
   let x=await request(command);
   if(!x.pending)return x;
   const l=state.perlLabels;
   const stop=make(host,'button',l[22]);
   stop.type='button';host.insertBefore(stop,status);
   let cancel=false;
   stop.onclick=()=>{cancel=true;stop.disabled=true;status.textContent=l[23]};
   try{
     while(x.pending){
       status.textContent=cancel?l[23]:x.state==='waiting'?l[20]:l[21];
       await new Promise(resolve=>setTimeout(resolve,200));
       x=await request((cancel?'perlcancel ':'perlpoll ')+x.pending);
     }
     status.textContent=state.perlLabels[x.test?.ok===0||x.test?.ok==='0'?28:27];
     return x;
   }finally{stop.remove()}
 }
 async function request(command){
   return root.c2Request(command);
 }
 async function run(fn){
   if(busy)return;
   busy=true;status.textContent='…';host.setAttribute('aria-busy','true');
   try{status.textContent='';await fn();if(status.textContent==='…')status.textContent=''}
   catch(e){
     const l=state?.perlLabels||[];
     status.textContent=({cancelled:l[24],timeout:l[25],stale:l[26],expired:l[26],worker:l[28]})[e.reason]||(e.reason==='collision'?t[28]:e.reason==='cleanup'?t[29]+' '+e.left.join(', '):t[30])||'MSwitch · ⚠';
     if(!t.length){base.open=true;caption.textContent=root.querySelector('summary').textContent;actions.replaceChildren();button(actions,'↻',reload)}
   }finally{busy=false;host.removeAttribute('aria-busy')}
 }
 function button(p,label,fn){
   const b=make(p,'button',label,'padding:8px 12px;min-height:38px;white-space:normal;margin:0;max-width:100%;font-weight:normal');
   b.type='button';b.onclick=()=>run(fn);return b;
 }
 function pair(p,x,y){
   const g=make(p,'div',null,grid);
   for(const [k,v] of [[12,x],[13,y]]){
     const d=make(g,'div',null,'min-width:0');make(d,'strong',t[k]);make(d,'pre',v,pre);
   }
 }
 async function demo(){
   if(!await MSwitch_Dialog.ask(t[5]+(+state.perlMode?" "+state.perlLabels[19]:"")))return;
   result.replaceChildren();status.textContent=t[39];
   const x=await call('lab run');
   const block=make(result,'details',null,panel);block.open=true;
   make(block,'summary',t[6],'cursor:pointer;font-weight:bold');
   x.steps.forEach((s,i)=>{
     make(block,'p',(i+1)+'. '+t[7+i]+' · '+s.name+' · '+t[15]+' '+s.count+' · '+s.score+' %','font-weight:bold');
     pair(block,s.before,s.after);
   });
   make(block,'strong','✓ '+x.replay+' · '+t[10]);
   make(block,'p',x.pattern+' · '+t[11]);
   if(x.perlDemo?.replay){
     make(block,'p','✓ '+x.perlDemo.replay+' · '+state.perlLabels[9]+' '+x.perlDemo.passed+' / '+x.perlDemo.total);
     make(block,'p',state.perlLabels[19]);
   }
   button(block,t[21],async()=>{
     const ex=x.perlDemo?.source?x.perlDemo:await call('labsource');
     text.textContent=ex.source;code.hidden=false;code.open=true;
   });
   const code=make(block,'details');code.hidden=true;make(code,'summary',x.perlDemo?.source?state.perlLabels[5]:t[22]);const text=make(code,'pre','',pre);
 }
 const guide=make(host,'details',null,panel);
 host.insertBefore(guide,result);
 guide.hidden=true;
 let counter=0;
 function describe(card,id,field){
   if(!state?.helpKeys || card.querySelector('[data-rule-help]'))return;
   const title=card.querySelector('summary')||card.querySelector('strong');
   if(!title)return;
   const k=state.helpKeys.indexOf(id);
   const msg=card.dataset.ruleInfo||(k>=0?t[40+k]:t[60]);
   if(!msg)return;
   const toggle=make(title,'button','ⓘ','margin:0 0 0 7px;vertical-align:middle;min-width:32px;min-height:32px;padding:0;cursor:pointer;font:22px sans-serif;background:transparent!important;color:var(--msw-accent,#22673b)!important;border:0!important;box-shadow:none');
   toggle.type='button';toggle.dataset.ruleHelp=id;
   toggle.title=t[56]+' · '+id;
   toggle.setAttribute('aria-label',toggle.title);
   const note=make(card,'div',msg,'margin:8px 0;padding:10px;border-inline-start:3px solid #38834b;background:rgba(95,150,90,.1);font-weight:normal;line-height:1.55');
   title.after(note);note.hidden=true;note.id='msw-rulehelp-'+(++counter);
   toggle.setAttribute('aria-controls',note.id);
   toggle.setAttribute('aria-expanded','false');
   toggle.onclick=e=>{
     e.preventDefault();e.stopPropagation();
     if(card.tagName==='DETAILS'&&!card.open){card.open=true;note.hidden=true}
     note.hidden=!note.hidden;
     toggle.setAttribute('aria-expanded',String(!note.hidden));
   };
 }
 function decorate(){
   if(!state?.helpKeys)return;
   for(const card of old.querySelectorAll('article')){
     const id=card.dataset.ruleKey||card.querySelector('strong')?.textContent.split(/[ /·]/)[0];
     if(id)describe(card,id);
   }
 }
 new MutationObserver(decorate).observe(old,{subtree:true,childList:true});
 function refreshHelp(){
   if(!t[57])return;
   guide.hidden=false;guide.replaceChildren();
   make(guide,'summary','ⓘ '+t[57],'font-weight:bold;cursor:pointer');
   make(guide,'p',t[58]);make(guide,'p',t[59]);
   decorate();
 }


 function perlCard(card,r,tools){
   const l=state.perlLabels;
   if(!+state.perlMode||+r.base||+r.testLiteral)return;
   const box=make(card,'div',null,panel);
   const summary=make(box,'strong',l[0]+' · '+(+r.perlActive?l[6]:+r.perlEligible?l[7]:l[8]));
   if(+r.perlTotal)make(box,'p',l[9]+' '+r.perlPassed+' / '+r.perlTotal);
   if(+r.perlStored)button(box,l[10],async()=>{
       if(!await MSwitch_Dialog.ask(l[11]))return;
       await call('perlrevoke '+r.id+' '+state.revision);await reload(r.id);
   });
   if(!+r.perlEligible)return;
   const output=make(box,'div');
   const review=button(box,l[12],async()=>{
     output.replaceChildren();
     const reply=await call('perltest '+r.id+' '+state.revision);
     state.revision=reply.revision;
     const test=reply.test;
     const line=make(output,'p',(+test.ok?'✓ ':'⚠ ')+l[9]+' '+test.passed+' / '+test.total);
     line.style.fontWeight='bold';
     if(!+test.ok){summary.textContent=l[13];make(output,'p',l[14]);}
     if(test.checks)for(const [i,v] of test.checks.entries()){
       make(output,'div',(+v?'✓ ':'✗ ')+(i<test.checks.length-3?t[15]+' '+(i+1):l[15]+' '+(i-test.checks.length+4)));
     }
     make(output,'pre',reply.source,pre);
     if(!+test.ok||+reply.active)return;
     make(output,'p',l[16]);
     button(output,l[17],async()=>{
       if(!await MSwitch_Dialog.ask(l[18]+' '+r.id))return;
       const ok=await call('perlapprove '+r.id+' '+reply.revision);
       await reload(r.id);
       if(!+ok.active)throw Error();
     });
   });
   box.insertBefore(review,output);
 }
 const dl=(i,fallback)=>state?.devLabels?.[i]||fallback;
 function perlControl(){
   const l=state.perlLabels;
   const section=make(actions,'div',null,panel+';flex-basis:100%');
   const label=make(section,'label',null,'display:flex;align-items:center;gap:10px;font-weight:bold;cursor:pointer');
   const toggle=make(label,'input',null,'width:21px;height:21px;accent-color:var(--msw-accent,#22673b)');
   toggle.type='checkbox';toggle.checked=!!+state.perlMode;toggle.disabled=!+state.devPerlAvailable;
   label.append(l[0]);mswRestrictionMark(label,dl(0,'Gesperrter Bereich'),'perl');
   if((+state.perlPublic||+state.devHardware)&&!+state.devPerlAvailable)make(section,'small',dl(3,'Optionale Dateien fehlen – Funktion nicht verfügbar.'),'display:block;margin-top:5px');
   make(section,'div',toggle.checked?l[1]:l[2],'margin-top:8px;line-height:1.45');
   toggle.onchange=()=>{
     const on=toggle.checked;toggle.checked=!on;
     run(async()=>{
       if(!await MSwitch_Dialog.ask(on?l[3]:l[4]))return;
       await call('perlmode '+(on?'on':'off'));result.replaceChildren();
       await reload();
     });
   };
 }


 // BEGIN TEMPORARY TESTREGEL_DEMO – independent from productive rule cards.
 const demoWrap=make(host,'details',null,panel);
 const demoTitle=make(demoWrap,'summary','Testregeln · Simulation','cursor:pointer;font-weight:bold');
 const demoHost=make(demoWrap,'div');
 const intelDemoHost=make(demoWrap,'div');
 host.insertBefore(demoWrap,cards);
 const intelWrap=make(host,'details',null,panel);
 const intelTitle=make(intelWrap,'summary','Perl-Intelligenz','cursor:pointer;font-weight:bold');
 const intelHost=make(intelWrap,'div');
 host.insertBefore(intelWrap,cards);
 function lockSection(w,title,body,available,label){
   title.textContent=label;
   mswRestrictionMark(title,dl(0,'Gesperrter Bereich'),w===demoWrap?'demo':'perl');
   title.style.opacity=available?'1':'.65';
   title.style.cursor=available?'pointer':'not-allowed';
   title.setAttribute('aria-disabled',available?'false':'true');
   title.onclick=e=>{if(!available)e.preventDefault()};
   title.onkeydown=e=>{if(!available&&(e.key===' '||e.key==='Enter'))e.preventDefault()};
   if(!available){w.open=false;body.replaceChildren()}
 }
 demoWrap.ontoggle=()=>{if(demoWrap.open){if(!+state?.devDemoAvailable){demoWrap.open=false;return}run(async()=>{await demoRules();if(+state.devPerlAvailable)await intelRules(true)})}};
 intelWrap.ontoggle=()=>{if(intelWrap.open){if(!+state?.perlMode){intelWrap.open=false;return}run(()=>intelRules(false))}};
 async function intelRules(sim){
   const h=sim?intelDemoHost:intelHost, op=sim?'inteldemo':'intelligence';
   const data=await call(op+' panel');
   const live=sim&&+state.perlMode?(await call('intelligence panel')).cards:[];
   h.replaceChildren();
   make(h,'h3',sim?dl(6,'Intelligente Testregeln (simulierte Belege)'):dl(5,'Intelligente Perl-Regeln'));
   make(h,'p',dl(7,'Neue Varianten aus mehreren belegten Korrekturen. Keine automatische Geräteänderung; Gegenproben und Freigabe erforderlich.'));
   button(h,dl(8,'Nach neuen Regeln suchen'),async()=>{
     await call(op+' scan');await intelRules(sim);
   });
   if(!data.cards.length)make(h,'p',dl(9,'Noch keine Regeln erkannt. Suche starten.'));
   const stages={recognized:'Erkannt · Prüfung ausstehend',verified:'Geprüft · Freigabe ausstehend',approved:'Freigegeben',failed:'Prüfung fehlgeschlagen',disabled:'Gesperrt',withdrawn:'Belege entfallen'};
   for(const r of data.cards){
     const c=make(h,'details',null,panel+';border-inline-start:4px solid '+(r.testLabel?'#b78a24':'#487746'));c.open=true;
     make(c,'summary',(r.number?r.number+' · ':'')+(r.testLabel|| (r.spec.family==='comparison'?'Text-/Zahlenvergleich':'Kombinierte Zeitkorrektur'))+' · '+(stages[r.stage]||r.stage),'cursor:pointer;font-weight:bold');
     make(c,'p',r.id+' · Revision '+r.revisionCount+' · '+r.version.slice(0,12));
     if(r.testLabel)make(c,'p','TESTREGEL · Nur simulierte Belege. Einzeln löschbar.');
     make(c,'p',r.spec.family==='comparison'?'Kontext: '+r.spec.context.type+' · '+r.spec.context.reading+' · '+r.spec.types.join(' / '):'Gelernte Zeitfelder: '+r.spec.positions.map(x=>['Stunden','Minuten','Sekunden'][x]).join(', '));
     make(c,'p','Belege: '+r.examples.length+' · Akzeptiert: '+r.accepted+' · Abgelehnt: '+r.rejected);
     if(!+r.eligible)make(c,'p','⚠ Quellregeln nicht verfügbar oder gesperrt. Kein Vorschlag.');
     const ex=make(c,'details');make(ex,'summary','Belege · Vorher / Nachher');
     for(const a of r.examples){make(ex,'small',a.device+' · '+a.branch+' · '+a.source);pair(ex,a.input,a.output)}
     if(r.except.length)make(c,'p','Ausnahmen durch Rückmeldungen: '+r.except.join(' · '));
     if(r.source){const src=make(c,'details');make(src,'summary','Erzeugter Perl-Code');make(src,'pre',r.source,pre)}
     if(r.test){
       make(c,'strong',(+r.test.ok?'✓ ':'⚠ ')+r.test.passed+' / '+r.test.total+' Prüfungen bestanden');
       const tests=make(c,'details');make(tests,'summary','Prüfungen und Gegenproben');
       (r.test.labels||[]).forEach((a,i)=>make(tests,'div',(+r.test.checks?.[i]?'✓ ':'✗ ')+a));
     }
     const bar=make(c,'div',null,'display:flex;flex-wrap:wrap;gap:8px;margin-top:10px');
     const token=r.id+'.'+r.version;
     async function act(action,confirm){
       if(confirm&&!await MSwitch_Dialog.ask(confirm))return;
       await call(op+' '+action+' '+token);
       await intelRules(sim);
       if(sim&&+state.perlMode&&intelWrap.open)await intelRules(false);
     }
     button(bar,'Regel prüfen',()=>act('test')).disabled=!+r.eligible;
     if(r.stage==='verified')button(bar,'Regel freigeben',()=>act('approve','Geprüfte Kombination freigeben? Jede Gerätekorrektur muss weiterhin bestätigt werden.'));
     const active=live.find(a=>a.id===r.id);
     if(sim&&active){
       make(c,'p','Im Aktiv-System vorhanden · '+(stages[active.stage]||active.stage),'font-weight:bold');
       button(bar,'Aus Aktiv-System entfernen',async()=>{
         if(!await MSwitch_Dialog.ask('Markierte Testregel aus dem aktiven Bestand entfernen?'))return;
         await call('intelligence delete '+active.id+'.'+active.version);await intelRules(true);
         if(intelWrap.open)await intelRules(false);
       });
     }else if(sim&&r.stage==='approved')button(bar,'Ins Aktiv-System übernehmen',()=>act('promote','MARKIERTE TESTREGEL in den aktiven Bestand übernehmen?')).disabled=!+state.perlMode;
     if(!sim&&r.stage==='approved')button(bar,'Sperren',()=>act('disable','Künftige Vorschläge dieser Regel sperren?'));
     button(bar,'Löschen',()=>act('delete','Regel entfernen? Bereits bestätigte Gerätekorrekturen bleiben erhalten.'));
   }
 }

 async function demoRules(keep){
   const data=await call('testdemo panel');
   demoHost.replaceChildren();
   if(!data.cards.length)return;
   make(demoHost,'h3','Testregeln · Simulation ('+data.cards.length+')');
   make(demoHost,'p','Diese Regeln beruhen auf simulierten Belegen. Erst „Ins Aktiv-System übernehmen“ überträgt die ausgewählte Testregel in die reguläre Regelverwaltung. Jede konkrete Gerätekorrektur bleibt bestätigungspflichtig.');
   for(const r of data.cards){
     const isPerl=r.key==='perl';
     if(isPerl&&!+state.devPerlAvailable)continue;
     const live=state.cards.find(x=>x.testLabel===r.id);
     const states={recognized:'Regel erkannt · Prüfung ausstehend',verified:'Prüfung bestanden · Freigabe ausstehend',failed:'Prüfung fehlgeschlagen',approved:'Für Simulation freigegeben',applied:'Testbeispiel korrigiert'};
     const card=make(demoHost,'details',null,panel+';border-inline-start:4px solid #b78a24;background:rgba(195,155,50,.08)');
     card.open=keep===r.key||(!keep&&data.cards[0]===r);
     make(card,'summary','TESTREGEL · '+(isPerl?'Neue Perl-Regel':'Bedingung')+' · '+(states[r.stage]||r.stage),'cursor:pointer;font-weight:bold');
     make(card,'p',(live?.number?live.number+' · ':'')+r.id+' · Simulierte Erkennung');
     make(card,'p',isPerl?'Zwei angenommene, manuell korrigierte Beispiele bilden das Muster. Der echte Perl-Generator erzeugt aus ihnen den Quelltext; die Prüfung läuft im isolierten Worker.':'Beispiel einer frei angenommenen Regel. Beide Ausdrücke sind wahr. Die Ausgangsbedingung ist gültig; hier wird absichtlich eine gewünschte Umformung demonstriert.');
     if(isPerl){
        for(const h of r.history){make(card,'strong',h.device+' · CMD'+h.cmd+' · simuliert');pair(card,h.input,h.output)}
        if(r.source){const code=make(card,'details');make(code,'summary','Erzeugter Perl-Code · '+r.generatorId,'cursor:pointer;font-weight:bold');make(code,'pre',r.source,pre)}
     }else pair(card,r.before,r.after);
     if(r.test){
        const passed=+r.test.ok===1;
        make(card,'p',(passed?'✓ ':'⚠ ')+(isPerl?'Isolierte Perl-Prüfung':'Exakter Vergleich im Testlabor')+' · '+r.test.passed+' / '+r.test.total+' Prüfungen'+(passed?' bestanden':' – fehlgeschlagen'+(r.test.reason?' ('+r.test.reason+')':'')),'font-weight:bold');
     }
     make(card,'strong','Nächstes unabhängiges Testbeispiel');
     pair(card,r.sample,r.result??r.wanted);
     if(r.stage==='applied')make(card,'p','✓ Ergebnis der Anwendung auf das Testbeispiel gespeichert.','font-weight:bold');
     const bar=make(card,'div',null,'display:flex;flex-wrap:wrap;gap:8px');
     async function op(action,message){
       if(message&&!await MSwitch_Dialog.ask(message))return;
       await call('testdemo '+action+' '+r.key+'.'+data.revision);
       await demoRules(r.key);
       status.textContent='';
     }
     button(bar,'Regel prüfen',()=>op('test'));
     if(r.stage==='verified')button(bar,'Testregel freigeben',()=>op('approve','Nur diese Testregel für die Simulation freigeben?'));
     if(['approved','applied'].includes(r.stage))button(bar,'Auf Testbeispiel anwenden',()=>op('apply','Vorschlag für das Testbeispiel bestätigen? Es wird kein echtes Gerät verändert.'));
     if(live){
       make(card,'p','Im Aktiv-System vorhanden · '+( +live.disabled?'gesperrt':isPerl&&(!+state.perlMode||!+live.perlActive)?'Perl-Freigabe inaktiv':'freigegeben')+' · '+live.id,'font-weight:bold');
       button(bar,'Aus Aktiv-System entfernen',async()=>{
         if(!await MSwitch_Dialog.ask('Aktive '+r.id+' aus dem Regelbestand entfernen? Bereits bestätigte Gerätekorrekturen bleiben bestehen.'))return;
         const current=await call('panel');
         const entry=current.cards.find(x=>x.testLabel===r.id);
         if(entry)await call('delete '+entry.id+' '+current.revision);
         await reload();
       });
     }else if(['approved','applied'].includes(r.stage)){
       const promote=button(bar,'Ins Aktiv-System übernehmen',async()=>{
         if(!await MSwitch_Dialog.ask('TESTREGEL '+r.id+' in den aktiven Regelbestand übernehmen? Die Diagnose bietet passende Korrekturen an. Jede Änderung muss einzeln bestätigt werden.'))return;
         await call('testdemo promote '+r.key+'.'+data.revision);
         await reload();
       });
       promote.disabled=isPerl&&!+state.perlMode;
       if(promote.disabled)make(card,'small','Für die Übernahme dieser Perl-Regel den optionalen Perl-Lernmodus einschalten.');
     }
     const del=button(bar,'Testregel vollständig löschen',async()=>{
       if(!await MSwitch_Dialog.ask('TESTREGEL '+r.id+' vollständig entfernen? Bereits bestätigte Gerätekorrekturen bleiben bestehen.'))return;
       const current=await call('panel');
       const entry=current.cards.find(x=>x.testLabel===r.id);
       if(entry)await call('delete '+entry.id+' '+current.revision);
       await call('testdemo delete '+r.key+'.'+data.revision);
       await reload();
     });
     del.style.setProperty('background','#fff1ed','important');del.style.setProperty('color','#862516','important');
   }
 }
 // END TEMPORARY TESTREGEL_DEMO
 async function reload(keep){
   state=await call('panel');t=state.labels;
   lockSection(demoWrap,demoTitle,demoHost,!!+state.devDemoAvailable,dl(4,'Testregeln · Simulation'));
   intelDemoHost.replaceChildren();
   lockSection(intelWrap,intelTitle,intelHost,!!+state.perlMode,dl(5,'Intelligente Perl-Regeln'));
   if(+state.devPerlAvailable&&!+state.perlMode){
     intelTitle.textContent=dl(5,'Intelligente Perl-Regeln')+' · Perl-Lernmodus ausgeschaltet';
     mswRestrictionMark(intelTitle,dl(0,'Gesperrter Bereich'),'perl');
   }
   if(demoWrap.open&&+state.devDemoAvailable)try{await demoRules();if(+state.devPerlAvailable)await intelRules(true)}catch(e){demoHost.replaceChildren();make(demoHost,'p','Testregel-Simulation nicht verfügbar.')}
   if(intelWrap.open&&+state.perlMode)await intelRules(false);
   refreshHelp();caption.textContent=t[1];actions.replaceChildren();cards.replaceChildren();
   button(actions,t[3],()=>reload());button(actions,t[4],demo);perlControl();
   make(cards,'h3',t[0]+' ('+state.cards.length+')');
   if(!state.cards.length)make(cards,'p',t[2]);
   for(const r of state.cards){
     const card=make(cards,'details',null,panel);card.open=r.id===keep;
     const desc=+r.disabled?36:+r.parent?37:+r.count<2?32:+r.base?34:r.score>=95?35:r.score>=75?34:r.score>=50?33:32;
     make(card,'summary',(r.number?r.number+' · ':'')+(r.testLabel?r.testLabel+' · Simulierte Belege · ':r.code+' · ')+r.score+' % · '+t[desc],'cursor:pointer;font-weight:bold');
     make(card,'p',r.id+' · '+t[15]+' '+r.count);
     if(r.testLabel)make(card,'p','TESTREGEL – Belege simuliert. Produktiver Vorschlag nach Freigabe und Diagnose. Löschen stoppt künftige Vorschläge; bereits bestätigte Gerätekorrekturen bleiben bestehen.');
     describe(card,r.id,r.field);
     const stats=make(card,'div',null,grid);
     ['accepted','rejected','returned','checked','errors'].forEach((key,i)=>{
        const cell=make(stats,'div',null,'padding:7px;border-bottom:1px solid var(--msw-border,#aaa)');
        make(cell,'span',t[16+i]+'  ');make(cell,'b',r[key]??'–');
     });
     for(const h of r.history){
        make(card,'strong',h.device+' · '+h.branch+' CMD'+h.cmd);
        make(card,'div',new Date(Number(h.at)*1000).toLocaleString());
        pair(card,h.input,h.output);
     }
     if(r.history.length<Number(r.count)){
       make(card,'p',t[27]);if(r.input!=null && !r.history.length)pair(card,r.input,r.output);
     }
     const tools=make(card,'div',null,'display:flex;flex-wrap:wrap;gap:8px');
     perlCard(card,r,tools);
     const code=make(card,'details',null,'margin-top:8px');code.hidden=true;
     make(code,'summary',t[22]);const text=make(code,'pre','',pre);
     if(+r.preview&&!+r.testLiteral&&(!+state.perlMode||+r.base))button(tools,t[21],async()=>{
       const x=await call('source '+r.id+' '+state.revision);
       text.textContent=x.source;code.hidden=false;code.open=true;
     });
     async function change(op){
        if(op==='delete'&&!await MSwitch_Dialog.ask(r.id+' · '+t[26]))return;
        await call(op+' '+r.id+' '+state.revision);
        await reload(r.id);
        root.dispatchEvent(new Event('toggle'));
     }
     button(tools,+r.disabled?t[23]:t[24],()=>change(+r.disabled?'enable':'disable'));
     const del=button(tools,t[25],()=>change('delete'));
     del.style.setProperty('background','#fff1ed','important');del.style.setProperty('color','#862516','important');
   }
 }
 root.addEventListener('toggle',e=>{if(root.open&&e.isTrusted)run(()=>reload())});
 base.addEventListener('toggle',()=>{if(!base.open&&root.open)run(()=>reload())});
 run(()=>reload());
}


return {attach};
})();

// ---- Regression ----
const __mswRegression=(()=>{
// MSwitch_AssetBuild='20270102b8035'
// Loaded on the first expansion of the regression panel.
function openPanel(panel) {
  if (!panel.isConnected || !panel.open) return;
  if (panel.refreshRegression) return panel.refreshRegression();
  const root=panel.lastElementChild;
  const L=panel.c2Labels||window.MSwitch_ConfigLabels;
  const esc=v=>String(v).replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('"','&quot;');
  root.innerHTML=`

<p><b>${esc(L.c132)}</b> ${esc(L.c133)}</p>
<div class="rg-bar">
<label>${esc(L.c134)}<input type="search" data-find placeholder="${esc(L.c44)}" autocomplete="off"></label>
<label>${esc(L.c135)}<select data-scope></select></label>
</div>
<div data-estimate></div>
<div class="rg-bar">
<button type="button" data-start disabled>${esc(L.c61)}</button>
<button type="button" data-stop hidden>${esc(L.c136)}</button>
<button type="button" data-support disabled>${esc(L.c852)}</button>
<button type="button" data-delete-report disabled>Testbericht löschen</button>
<button type="button" data-refresh>${esc(L.c70)}</button>
</div>
<div role="alert" data-error></div>
<div role="status" data-info></div>
<progress hidden></progress>
<div class="rg-bar"><label><input type="checkbox" data-only> ${esc(L.c137)}</label></div>
<div data-environment role="status">Browser · …</div>
<div data-webcheck hidden role="status"></div>
<div data-list></div>`;
  const el=k=>root.querySelector('[data-'+k+']');
  const find=el('find'),scope=el('scope'),list=el('list'),info=el('info'),err=el('error'),bar=root.querySelector('progress');
  let reportRows=[],browserReport='',browserTime='',snapshot=null;
  el('support').onclick=()=>{
    if(!run||active||busy||!ready||!browserReport)return;
    const saved=snapshot?.id===run?snapshot:null;
    const lines=['# MSwitch Regression + Browser v2','Run: '+run,'Export UTC: '+new Date().toISOString(),
      info.textContent,'', '[Regression]',...reportRows,'','[Browser]',
      saved?'Browser @ start':'Browser @ current session',
      'UTC: '+(saved?.time||browserTime),saved?.text||browserReport];
    if(!el('webcheck').hidden)lines.push(el('webcheck').textContent);
    const link=document.createElement('a');
    link.download='MSwitch_'+run.replace(/[^a-zA-Z0-9._-]/g,'_')+'.txt';
    link.href=URL.createObjectURL(new Blob(['\uFEFF',window.MSwitchTransport.scrub(lines.join('\r\n')),'\r\n'],{type:'text/plain;charset=utf-8'}));
    link.click();setTimeout(()=>URL.revokeObjectURL(link.href),30000);
  };
  async function checkEnvironment(){
    const out=el('environment');
    if(!out||out.dataset.running)return;
    out.dataset.running='1';
    const de=window.MSwitch_UI_Texts?.js_save_copy==='Details kopieren';
    const tr=(d,e)=>de?d:e;
    const lines=[];
    function add(ok,label,optional=false){
      lines.push([ok===null?'SKIP':ok?'PASS':optional?'WARN':'FAIL',label]);
    }
    const build='20270102b8035';
    try{
      add(true,'JavaScript · '+navigator.userAgent);
      try{
        let attempts=0;
        const read=fn=>window.MSwitch_Help_Read('','Lab','DE','topic','attr',fn);
        const ok=await read(async()=>{if(!attempts++)throw TypeError('Test');return {ok:true,json:async()=>({device:'Lab',language:'DE',kind:'topic',key:'attr',found:'1',text:'Test'})}});
        add(attempts===2&&ok==='Test','Hilfe · erneuter Abruf nach Verbindungsfehler');
        attempts=0;
        const denied=await read(async()=>{attempts++;return {ok:false,status:403}}).catch(e=>e.helpCode);
        add(attempts===1&&denied==='HTTP_403','Hilfe · Zugriffssperre respektieren');
      }catch{add(false,'Hilfe · Abrufprüfung')}

      // Nur ein separates DOM und Testwerte verwenden. Kein Schreibzugriff auf FHEM.
      try{
        const doc=document.implementation.createHTMLDocument('Test'), root=doc.createElement('div');
        const box=doc.createElement('div');box.id='msw-save-diagnostic';box.dataset.refreshScope='trigger';doc.body.append(box);
        window.MSwitch_EditRefreshOK('section',doc);
        const kept=box.isConnected;
        window.MSwitch_EditRefreshOK('trigger',doc);
        add(kept&&!box.isConnected,'Speichern · nur erledigte Aktualisierungswarnung entfernen');
        root.dataset.mswEditState=JSON.stringify({layout:'v1',rows:{A:'alt',B:'fremd'},trigger:'t1'});
        const a={id:'A-SAVE',mswIdProof:{entry:['A']},mswLiveBaseline:'1',mswLiveSnapshot:()=>'2'};
        const b={id:'B-SAVE',mswIdProof:{entry:['B']},mswLiveBaseline:'1',mswLiveSnapshot:()=>'1'};
        const selection=[a,b].filter(x=>window.MSwitch_EditBranchSelected(x)).map(x=>[x]);
        const request=JSON.parse(window.MSwitch_EditBase('set Probe detailsrawall',selection,root));
        add(request.rows.A==='alt'&&!('B' in request.rows)&&selection.length===1,'Speichern · nur geänderte Zweige senden');
        const receipt='MSW_SAVED '+JSON.stringify({id:'r',state:{rows:{A:'neu'}},result:'MSW_SAVE_OK'});
        let refused=false;
        try{window.MSwitch_EditReceipt(receipt,'falsch',root)}catch(e){refused=true}
        add(refused&&window.MSwitch_EditRead(root).rows.A==='alt','Speichern · falsche Quittung abweisen');
        window.MSwitch_EditReceipt(receipt,'r',root);
        const state=window.MSwitch_EditRead(root);
        add(state.rows.A==='neu'&&state.rows.B==='fremd'&&state.trigger==='t1','Speichern · fremde Ausgangswerte erhalten');
        a.mswLiveBaseline='2';
        add(!window.MSwitch_EditBranchSelected(a)&&window.MSwitch_EditBranchSelected(b,'B'),'Speichern · Einzelwahl und leere Gesamtauswahl');
      }catch(e){add(false,'Speichern · Browserprüfung '+e.name)}
      add(window.MSwitch_ClientBuild===build && window.MSwitch_ServerBuild===build && window.MSwitch_SaveProtocol===2,
        'Web.js / Perl / Regression.js · '+[window.MSwitch_ClientBuild||'?',window.MSwitch_ServerBuild||'?',build].join(' / '));
      for(const key of ['fetch','URLSearchParams','AbortController','TextEncoder','DOMParser','Promise','MutationObserver']){
        add(typeof window[key]==='function',key);
      }
      add(typeof window.AbortSignal?.timeout==='function','AbortSignal.timeout',true);
      add(typeof ''.replaceAll==='function','String.replaceAll');
      add(typeof File.prototype.text==='function','File.text');
      add(typeof Blob==='function' && typeof URL.createObjectURL==='function','Blob / URL');
      add(typeof HTMLDialogElement!=='undefined' && typeof HTMLDialogElement.prototype.showModal==='function','Dialog');
      add(navigator.cookieEnabled,'Cookies',true);
      add(window.isSecureContext && typeof navigator.clipboard?.writeText==='function',tr('Direktes Kopieren (HTTPS)','Clipboard (HTTPS)'),true);
      for(const key of ['localStorage','sessionStorage']){
        const k='msw_probe_'+Date.now()+Math.random();
        let storage;
        try{storage=window[key];storage.setItem(k,'1');add(storage.getItem(k)==='1',key,true)}
        catch(e){add(false,key+' · '+e.name,true)}
        finally{try{storage?.removeItem(k)}catch(e){}}
      }
      const body=new URLSearchParams({cmd:panel.c2Environment,XHR:'1',mswProbe:'a+b&=42'});
      const token=window.MSwitchTransport.token();
      const controller=new AbortController(),timer=setTimeout(()=>controller.abort(),12000);
      try{
        const r=await window.MSwitchTransport.request(location.pathname,{method:'POST',body,signal:controller.signal,cache:'no-store',credentials:'same-origin'});
        if(!r.ok)throw Error('HTTP '+r.status);
        const env=await r.json();
        add(env.echo==='a+b&=42','FHEMWEB POST · '+(token?'CSRF':tr('ohne Token','no token')));
        add(env.build===build&&+env.protocol===2,'Perl '+env.perl+' · MSwitch '+env.module+' · '+env.build);
        const guard=window.MSwitchTransport,probe=new URLSearchParams('fwcsrf=old&fwcsrf=old');
        guard.apply(probe,guard.raw('&fwcsrf=sample+42'));
        add(probe.getAll('fwcsrf').length===1&&new URLSearchParams(probe.toString()).get('fwcsrf')==='sample+42','CSRF · GET / POST encoding');
        guard.apply(probe,'');
        add(!probe.has('fwcsrf'),'CSRF · optional');
        add(!guard.scrub('fwcsrf=privateExample').includes('privateExample'),'CSRF · redaction');
        const read=new URL(location.pathname,location.href);
        read.search=new URLSearchParams({cmd:panel.c2Environment,XHR:'1',mswProbe:'read+42'});
        const check=await guard.request(read,{signal:controller.signal});
        add(check.ok&&(await check.json()).echo==='read+42','FHEMWEB GET · '+(token?'CSRF':'–'));
        if(!token)add(null,tr('CSRF ohne Token nicht geprüft','CSRF not checked without token'));
      }finally{clearTimeout(timer)}
    }catch(e){add(false,'POST / JS · '+String(e.message).slice(0,100))}
    finally{delete out.dataset.running}
    const details=document.createElement('details'),head=document.createElement('summary'),text=document.createElement('textarea');
    const count=k=>lines.filter(([v])=>v===k).length;
    head.textContent='Umgebung · '+tr('Browserprüfung','Browser check')+' · '+['PASS','WARN','FAIL','SKIP'].map(k=>k+' '+count(k)).join(' · ');
    text.readOnly=true;text.rows=10;text.style.width='100%';
    text.value=window.MSwitchTransport.scrub(lines.map(r=>r.join(' · ')).join('\n'));
    const copy=document.createElement('button');copy.type='button';copy.textContent=window.MSwitch_UI_Texts?.js_save_copy||'Copy';
    copy.onclick=()=>{text.select();if(navigator.clipboard)navigator.clipboard.writeText(text.value).catch(()=>text.select());else document.execCommand('copy')};
    browserTime=new Date().toISOString();
    browserReport=head.textContent+'\n'+text.value;
    controls();
    details.open=!!count('FAIL');details.append(head,text,copy);out.replaceChildren(details);
  }

  function checkView(){
    const report=el('webcheck');
    const seen=new Set(),duplicates=new Set();
    const scope=panel.closest('#msw-modern-root')||panel.closest('#msw-config-ui')||panel.closest('#msw-all-debug');
    if(!scope)return;
    for(const node of [scope,...scope.querySelectorAll('[id]')]){
      if(!node.id || node.closest('svg'))continue;
      if(seen.has(node.id))duplicates.add(node.id);
      seen.add(node.id);
    }
    report.hidden=!duplicates.size;
    report.textContent=duplicates.size?(L.c438+' ')+[...duplicates].join(', '):'';
  }
  const visible=()=>panel.isConnected && panel.open && !document.hidden && panel.getClientRects().length;
  let groupsById=new Map(),names=new Map(),plan=[],items=[],run='',busy=false,active=false,timer,ready=false,missing=false,hasFailures=false;
  const target='MSwitch_Test';
  const labels={PASS:(L.c439),WARN:(L.c440),FAIL:(L.c323),SKIP:(L.c441)};
  const controls=()=>{
    scope.disabled=!ready||active||busy;
    find.disabled=scope.disabled;
    el('start').disabled=scope.disabled||!scope.value;
    el('start').hidden=active;
    el('stop').hidden=!active;
    el('stop').disabled=busy;
    el('refresh').disabled=busy;
    el('delete-report').disabled=busy||active||!ready||!run;
    el('support').disabled=!ready||!run||active||busy||!browserReport||!reportRows.length;
  };
  const selected=choice=>plan.filter(([id,g])=>choice==='all'||(choice==='standard'&&g!=='FreeCmd')||choice==='group_'+g||choice==='T'+id);
  function estimate(){
    if(!scope.value){el('estimate').textContent=(L.c442);return}
    const match=selected(scope.value);
    el('estimate').textContent=scope.value==='failed'?(L.c443):
      match.length ? match.length+(' '+L.c444+' ')+Math.ceil(match.reduce((sum,c)=>sum+Number(c[3])+0.12,0))+(' '+L.c445):'';
  }
  function options(rows){
    const old=scope.value;
    if(plan!==rows)names=new Map(rows.map(([id,,name])=>[String(id),name]));
    groupsById=new Map(rows.map(([id,g])=>[String(id),g]));
    plan=rows;
    const terms=find.value.trim().toLowerCase().split(/\s+/).filter(Boolean);
    if(terms.length){
      const matches=rows.filter(([id,g,name])=>{
        const text=('T'+id+' '+g+' '+name).toLowerCase().replace(/safe[ -]?mode/g,'safe mode safemode');
        return terms.every(t=>text.includes(t));
      });
      scope.replaceChildren(...matches.map(([id,g,name])=>new Option('T'+id+' · '+g+' · '+name,'T'+id)));
      if(matches.some(([id])=>'T'+id===old))scope.value=old;
      else if(matches.length)scope.value='T'+matches[0][0];
      estimate();return;
    }
    const labels=window.MSwitch_UI_Texts||{};
    scope.replaceChildren();
    function section(key,title){
      const group=document.createElement('optgroup');group.label=labels[key]||title;scope.append(group);return group;
    }
    const presets=section('reg_presets',(L.c447));
    presets.append(new Option((L.c448)+rows.length+')','all'));
    const free=selected('group_FreeCmd').length;
    presets.append(new Option((L.c449)+(rows.length-free)+')','standard'));
    presets.append(new Option((L.c450)+free+')','group_FreeCmd'));
    if(!missing||hasFailures)presets.append(new Option((L.c451),'failed'));
    const groups=section('reg_groups',(L.c452));
    for(const g of new Set(rows.map(c=>c[1])))if(g!=='FreeCmd')groups.append(new Option(g+(g==='Umgebung'?' + Browser':'')+' ('+rows.filter(c=>c[1]===g).length+')','group_'+g));
    const singles=section('reg_singles',(L.c453));
    for(const [id,,name] of rows)singles.append(new Option('T'+id+' · '+name,'T'+id));
    if([...scope.options].some(o=>o.value===old))scope.value=old;
    estimate();
  }
  let deletedId='';
  function forgetReport(id){
    if(!id||id!==run||active)return;
    deletedId=id;snapshot=null;run='';items=[];reportRows=[];hasFailures=false;
    list.replaceChildren();bar.hidden=true;bar.value=0;
    info.dataset.alert='no';info.textContent='Testbericht gelöscht.';
    el('only').checked=false;err.textContent='';
    options(plan);controls();
  }
  const onDelete=e=>forgetReport(e.detail);
  window.addEventListener('mswRegressionDeleted',onDelete);
  el('delete-report').onclick=async()=>{
    if(active||busy||!ready||!run)return;
    const id=run;
    busy=true;controls();
    try{
      const message='Letzten Regressionstestbericht endgültig aus FHEM und der Berichtsdatei löschen?';
      if(!(panel.c2Ask?await panel.c2Ask(message):window.confirm(message))||run!==id||!panel.isConnected)return;
      const reply=await panel.c2DeleteReport(id);
      if(!Number(reply.ok)||reply.id!==id)throw Error();
      forgetReport(id);
    }catch{err.textContent='Löschen nicht bestätigt. Bitte aktualisieren.'}
    finally{busy=false;controls()}
  };
  function show(data){
    if(data.id&&data.id===deletedId)return;
    missing=Number(data.missing)===1;hasFailures=!!data.failed;
    if(data.plan)options(data.plan);
    if(run!==data.id || !Number(data.offset)){items=[];reportRows=[];list.replaceChildren()}
    run=data.id;
    active=Number(data.running)===1;
    for(const [id,result,detail] of data.items){
      reportRows.push(result+' | T'+id+' | '+(groupsById.get(String(id))||'')+' | '+(names.get(String(id))||'')+'\n  '+detail);
      items.push(result);
      const row=document.createElement('details'),head=document.createElement('summary');
      row.dataset.result=result;
      const timing=String(detail).split(' | ',1)[0];
      const tone=new Map([['MSwitch-Zeitabweichung','#984200'],['FHEM-Systemverzögerung','#134f85'],['Einmalige Zeitabweichung','#206232'],['Zeitabweichung ungeklärt','#664500']]).get(timing);
      head.textContent=labels[result]+(tone?' · '+timing:'')+' · T'+id+' '+(names.get(String(id))||'');
      if(tone && result==='WARN'){
        row.style.background=timing.startsWith('FHEM')?'#e4f2ff':timing.startsWith('Einmalige')?'#e6f5e8':'#fff0ca';
        row.style.color=tone;
        row.style.borderLeft='4px solid '+tone;
      }
      row.append(head,document.createTextNode(detail));
      row.hidden=el('only').checked && result==='PASS';
      const before=result==='FAIL'?list.querySelector('details:not([data-result=FAIL])'):
        result==='WARN'?list.querySelector('[data-result=SKIP],[data-result=PASS]'):result==='SKIP'?list.querySelector('[data-result=PASS]'):null;
      list.insertBefore(row,before);
    }
    const count=k=>items.filter(s=>s===k).length;
    bar.hidden=!Number(data.total);bar.max=Number(data.total)||1;bar.value=items.length;
    info.dataset.alert=(!active && run && data.status!=='bestanden')?'yes':'no';
    const state=({'Bereit':L.c65,'abgebrochen':L.c526,'bestanden':L.c527,'fehlgeschlagen':L.c528,'mit Zeitwarnung':L.c529,'unvollstaendig (SKIP)':L.c530,'Erst nach Bestätigung wird das Testgerät angelegt.':L.c525})[data.status]||data.status;
    info.textContent=(active?(L.c455+' ')+data.current:state)+(run?' · '+items.length+'/'+data.total+
      ' · '+count('PASS')+(' '+L.c456+' ')+count('FAIL')+(' '+L.c457+' ')+count('WARN')+(' '+L.c458+' ')+count('SKIP')+(' '+L.c459):'');
    ready=true;
  }
  async function send(command){
    if(panel.c2Send)return panel.c2Send(command);
    const u=new URL(location.pathname,location.href);
    u.searchParams.set('XHR','1');u.searchParams.set('cmd',command);
    const ctrl=new AbortController(),limit=setTimeout(()=>ctrl.abort(),15000);
    try{
    const r=await window.MSwitchTransport.request(u,{cache:'no-store',credentials:'same-origin',signal:ctrl.signal});
    if(!r.ok)throw Error((L.c460+' ')+r.status);
    return (await r.text()).trim();}finally{clearTimeout(limit)}
  }
  async function update(action=''){
    if(busy||!visible())return;
    busy=true;controls();err.textContent='';
    clearTimeout(timer);
    try {
    const starting=action&&!action.startsWith('testStop ');
    if(starting||(!active&&!action))await checkEnvironment();
    const name=target,prefix='set '+name+' ';
      if(action){
        const cmd=action.startsWith('testStop ')?prefix+action:
          'regressionStart '+action+' '+(missing?'create':'existing');
        const reply=await send(cmd);
        if(reply)throw Error(reply);
      }
      const cursor=/^test-\d+\.\d+-\d+$/.test(run)?' '+run+' '+items.length:'';
      let raw=await send(active && !action ? prefix+'testList status'+cursor :
        'regressionPlan');
      if(active && !action && !raw.startsWith('{'))raw=await send('regressionPlan');
      if(!raw.startsWith('{'))throw Error(raw||(L.c462));
      const data=JSON.parse(raw);
      if(starting&&data.id&&data.id!==run)snapshot={id:data.id,time:browserTime,text:browserReport};
      show(data);
      if(!active){checkView();}
    }catch(e){
      ready=false;
      err.textContent=e.message.slice(0,300);
    }finally{
      busy=false;controls();
      if(active && visible() && !err.textContent)timer=setTimeout(()=>update(),2000);
    }
  }
  find.onkeydown=e=>{if(e.key==='Enter')e.preventDefault()};
  find.oninput=()=>{options(plan);controls()};
  scope.onchange=estimate;
  el('only').onchange=()=>list.querySelectorAll('[data-result=PASS]').forEach(r=>r.hidden=el('only').checked);
  el('start').onclick=()=>{
    const choice=scope.value;
    const validGroup=/^group_[\p{L}\d_\/-]+(?: +[\p{L}\d_\/-]+)*$/u.test(choice)&&plan.some(([,g])=>choice==='group_'+g);
    if(!validGroup&&!/^(?:all|standard|failed|T\d+)$/.test(choice))return;
    const setup=missing?(' '+L.c464):'';
    const extra=choice==='failed'?(' '+L.c465):
      selected(choice).some(([,g])=>g==='FreeCmd')?(' '+L.c466):'';
    if(confirm(target+setup+' · '+scope.selectedOptions[0].text+(' '+L.c467)+extra))update(choice);

  };
  el('stop').onclick=()=>{if(/^test-\d+\.\d+-\d+$/.test(run))update('testStop '+run)};
  el('refresh').onclick=()=>update();
  el('refresh').title=(L.c468);
  panel.refreshRegression=()=>update();
  const resume=()=>{clearTimeout(timer);if(visible())update()};
  const observer=new IntersectionObserver(resume);
  observer.observe(panel);
  const removed=new MutationObserver(()=>{
    if(panel.isConnected)return;
    window.removeEventListener('mswRegressionDeleted',onDelete);
    removed.disconnect();observer.disconnect();clearTimeout(timer);
    document.removeEventListener('visibilitychange',onVisibility);
  });
  removed.observe(document.body,{childList:true,subtree:true});
  const onVisibility=()=>{if(!panel.isConnected){observer.disconnect();document.removeEventListener('visibilitychange',onVisibility)}else resume()};
  document.addEventListener('visibilitychange',onVisibility);
  update();
}

return {openPanel};
})();

export const groupCalls=__mswAblauf.groupCalls;
export const openFlow=__mswAblauf.openFlow;
export const mount=__mswBaum.mount;
export const parse=__mswViewer.parse;
export const viewerAccess=__mswViewer.viewerAccess;

export const featureAccess=__mswViewer.featureAccess;
export const bindAccess=__mswViewer.bindAccess;
export const openViewerPanel=__mswViewer.openPanel;
export const openReport=__mswViewer.openReport;
export const download=__mswDiagnoseUI.download;
export const bindLive=__mswDiagnoseUI.bindLive;
export const live=__mswDiagnoseUI.live;
export const attach=__mswLearning.attach;
export const openRegressionPanel=__mswRegression.openPanel;

// Tatsächliche Skriptauswertung auf dieser Browserseite; kein Nachladen für Dateistatus.
if(typeof window!=="undefined"){
    window.MSwitch_LoadedAssets=window.MSwitch_LoadedAssets||Object.create(null);
    window.MSwitch_LoadedAssets['MSwitch_Diagnose.js']=Date.now();
}

// Support wizard shares the one-shot observer and its polling lifecycle.
export function mountSupport({root,start,device,request,begin,stopTest,labels:t}){
 if(!start.isConnected||root.querySelector('[data-msw-support]'))return;
 const el=(p,tag,text,css)=>{const a=document.createElement(tag);if(css)a.style.cssText=css;if(text!=null)a.textContent=text;p.append(a);return a};
 const btn=(p,label,fn)=>{const b=el(p,'button',label,'padding:8px 12px;cursor:pointer;border:1px solid var(--msw-border,#abb29e);border-radius:6px;color:var(--msw-accent,#246539);background:var(--msw-card,#ffffee)');b.type='button';b.onclick=fn;return b};
 const wrap=start.closest('.msw-diag-pair')||start;
 const link=btn(wrap.parentNode,t[0],open);link.dataset.mswSupport='1';wrap.after(link);
 const group=mswMarkControl(link,t[51],'support');group.style.flexWrap='wrap'
 const note=el(wrap.parentNode,'span','','font-size:13px;flex-basis:100%;overflow-wrap:anywhere');note.setAttribute('role','status');
 const dl=el(root,'dialog',null,'box-sizing:border-box;width:min(680px,94vw);max-height:90dvh;overflow:auto;padding:20px;border:1px solid #abb29e;border-radius:12px;background:var(--msw-card,#ffffee);color:inherit;box-shadow:0 12px 48px #0003');
 let draft='',event='',id='',result=null,loading=false,seconds=101;
 const normal=dl.style.cssText;
 let interrupted=null,watching=false,ui=null;
 function title(txt){if(dl.open)dl.close();dl.style.cssText=normal;dl.replaceChildren();const heading=el(dl,'h2',txt+' · '+device,'font-size:19px;color:var(--msw-accent,#246539);margin:0 0 14px');mswRestrictionMark(heading,t[51],'support');if(!dl.open)dl.showModal()}
 function field(label,val,rows,limit){
   const l=el(dl,'label',label,'display:block;font-weight:600;margin:12px 0');
   const a=el(l,'textarea',null,'display:block;width:100%;box-sizing:border-box;margin-top:6px;padding:9px;resize:vertical;font:inherit;font-weight:normal');
   a.value=val;a.rows=rows;a.maxLength=limit;a.required=true;return a;
 }
 let discarding=false;
 function resetSupport(){
   draft=event=id='';seconds=101;interrupted=result=ui=null;watching=discarding=false;
   dl.close();dl.replaceChildren();dl.style.cssText=normal;
   link.disabled=false;link.textContent=t[0];note.textContent='';
 }
 function discard(){
   if(discarding||!confirm(t[watching?57:56]))return;
   if(!watching){resetSupport();return}
   if(!id||!ui)return;
   discarding=true;ui.stop.disabled=ui.finish.disabled=ui.discard.disabled=true;ui.line.textContent=t[50];
   if(stopTest(id,'abort')===false){discarding=false;ui.discard.disabled=ui.stop.disabled=false;ui.finish.disabled=ui.shown<1;ui.line.textContent=t[47]}
 }
 function endSupport(mode){
   if(!watching||!id||!ui||ui.stop.disabled||discarding||(mode==='complete'&&ui.finish.disabled))return false;
   if(!confirm(t[mode==='complete'?78:40]))return false;
   ui.stop.disabled=ui.finish.disabled=ui.discard.disabled=true;
   ui.line.textContent=t[mode==='complete'?79:50];
   if(stopTest(id,mode)===false){
     ui.stop.disabled=ui.discard.disabled=false;ui.finish.disabled=ui.shown<1;ui.line.textContent=t[47];return false
   }
   return true;
 }
 const bar=()=>{
   const row=el(dl,'div',null,'display:flex;flex-wrap:wrap;justify-content:flex-end;gap:8px;margin-top:14px');
   const del=btn(row,t[55],discard);del.style.cssText+=';margin-right:auto;color:#992e28;border-color:#bc756c';del.disabled=watching;
   return row;
 };
 function open(){
   if(watching){if(!dl.open)dl.show();return}
   if(interrupted)return stopped(interrupted);
   if(result)return preview();
   if(id)return fetchReport();
   title(t[1]);const problem=field(t[2],draft,4,3000),trigger=field(t[3],event,2,1000);
   problem.oninput=()=>draft=problem.value;trigger.oninput=()=>event=trigger.value;
   const durationLabel=el(dl,'label',t[74],'display:block;font-weight:600;margin:12px 0 4px');
   const durationInput=el(durationLabel,'input',null,'display:block;width:140px;max-width:100%;margin-top:5px;padding:8px;box-sizing:border-box;font:inherit');
   durationInput.type='number';durationInput.min='100';durationInput.max='3600';durationInput.step='1';durationInput.required=true;durationInput.value=String(seconds);
   const range=el(dl,'small',t[75],'display:block;color:inherit;margin-bottom:8px');
   el(dl,'p',t[4]);el(dl,'p',t[5],'font-size:13px;line-height:1.45');
   const row=bar();btn(row,t[6],()=>dl.close());
   const durationText=()=>durationInput.checkValidity()?' · '+durationInput.valueAsNumber+' s':'';
   const go=btn(row,t[7]+durationText(),async()=>{
     for(const a of [problem,trigger]){a.value=a.value.trim();if(!a.reportValidity())return}
     if(!durationInput.reportValidity())return;
     seconds=durationInput.valueAsNumber;draft=problem.value;event=trigger.value;await launch();
   });
   durationInput.oninput=()=>{if(durationInput.checkValidity())seconds=durationInput.valueAsNumber;go.textContent=t[7]+durationText()};
   
 }
 function format(d){
   const section=(name,body)=>'\n'+name+'\n'+'─'.repeat(60)+'\n'+body+'\n';
   return [t[0]+' | '+device+' | MSwitch '+d.version+' | '+d.run,section(t[2],draft),section(t[3],event),
     section(t[19],t[20]+' '+d.events+'\n'+(d.index.join('\n')||t[21])),
     section(t[22],[t[23],...d.warnings,t[24]+' '+d.copy].join('\n')),
     ...d.blocks.map(b=>section('>>> '+b.file,b.text+'\n<<< '+b.file)),
     section(t[25],d.config),
     '[[MSW_DEVICE_V1]]'+section(t[58],d.snapshot)+'[[/MSW_DEVICE_V1]]',
     '[[MSW_LEVEL8_V1]]'+section(t[26],d.report)].join('\n');
 }
 function supportNotice(){
   const info=el(dl,'aside',null,'border:1px solid #b5bc9b;border-left:3px solid #7e945d;border-radius:6px;padding:9px 10px;margin-top:12px;background:var(--msw-card,#f5f5e4);font-size:12px;line-height:1.45');
   el(info,'strong',t[88],'display:block;margin-bottom:4px;color:var(--msw-accent,#246539)');
   el(info,'div',t[89]);
 }
 function preview(){
   title(t[10]);supportNotice();el(dl,'p',t[11]);if(+result.events===0)el(dl,'p',t[27],'color:#965500');
   for(const w of result.warnings)el(dl,'p',w,'color:#965500');
   const a=field(t[28],format(result),12,5000000);a.readOnly=true;
   const box=el(dl,'label',null,'display:flex;align-items:center;gap:8px');const check=el(box,'input');check.type='checkbox';el(box,'span',t[12]);
   const row=bar();btn(row,t[6],()=>dl.close());btn(row,t[33],()=>{result=null;id='';link.textContent=t[0];note.textContent='';open()});
   const feedback=el(dl,'small','','display:block;margin-top:6px;text-align:right');feedback.setAttribute('role','status');
   const copy=btn(row,t[52],async()=>{
     feedback.textContent='';
     const ok=await mswCopySelectedText(a);
     feedback.textContent=t[ok?53:54];
   });
   const save=btn(row,t[29],()=>{
     if(!check.checked)return;
     const url=URL.createObjectURL(new Blob(['\uFEFF',a.value],{type:'text/plain;charset=utf-8'}));
     const anchor=el(dl,'a');anchor.download='MSwitch_Support_'+device+'_'+result.run+'.txt';anchor.href=url;anchor.click();anchor.remove();setTimeout(()=>URL.revokeObjectURL(url),2000);
   });save.disabled=true;check.onchange=()=>{save.disabled=!check.checked;feedback.textContent=""};
 }
 async function fetchReport(){
   if(loading||!id)return;loading=true;link.disabled=true;note.textContent=t[34];
   try{
     const d=await request('get '+device+' diag8Support '+id);
     if(+d.ok!==1||d.run!==id||d.device!==device){id='';link.textContent=t[0];note.textContent=d.error||t[13];return}
     result=d;note.textContent='';link.textContent=t[10];preview();
   }catch(e){note.textContent=t[35];link.textContent=t[10]}
   finally{loading=false;link.disabled=false}
 }
 async function launch(){
   interrupted=null;link.disabled=true;note.textContent='';
   try{if(!await begin(seconds))stopped({error:t[9]})}
   catch(e){stopped({error:t[9]})}
 }
 function stopped(d){
   watching=discarding=false;ui=null;interrupted=d;id='';link.disabled=false;link.textContent=t[46];note.textContent='';
   title(d.error?t[48]:t[41]);el(dl,'p',d.error||t[42]);
   el(dl,'strong',t[49]+' · '+event,'overflow-wrap:anywhere');
   if(d.report){const details=el(dl,'details',null,'margin-top:12px');el(details,'summary',t[45]);el(details,'pre',d.report,'max-height:30vh;overflow:auto;white-space:pre-wrap;overflow-wrap:anywhere')}
   const row=bar();btn(row,t[6],()=>dl.close());
   btn(row,t[43],()=>{interrupted=null;open()});btn(row,t[44]+' · '+seconds+' s',launch);
 }
 function running(){
   title(t[36]);
   const grip=dl.firstElementChild;
   grip.style.cssText+=';cursor:move;touch-action:none;user-select:none;overflow-wrap:anywhere;font-size:16px';
   const line=el(dl,'div',t[37],'line-height:1.45;font-weight:600');line.setAttribute('role','status');
   const time=el(dl,'div','','margin-top:10px;font-size:19px;font-weight:600;font-variant-numeric:tabular-nums');
   const progress=el(dl,'progress',null,'width:100%;height:14px;accent-color:#246539');progress.max=seconds;progress.setAttribute('aria-label',t[38]);
   el(dl,'div',t[49]+' · '+event,'margin-top:8px;overflow-wrap:anywhere;max-height:10vh;overflow:auto;font-size:12px');
   const received=el(dl,'section',null,'border-top:1px solid var(--msw-border,#abb29e);margin-top:12px;padding-top:10px');
   const count=el(received,'strong',t[82]+' · 0','display:block;font-size:14px');
   const list=el(received,'div',null,'max-height:min(230px,30vh);overflow:auto;margin-top:6px;overscroll-behavior:contain');
   const older=el(received,'small','','display:block;margin-top:4px;color:inherit');
   el(received,'small',t[85],'display:block;margin-top:5px;color:inherit');
   supportNotice();
   const row=bar();
   const stop=btn(row,t[39],()=>endSupport('abort'));
   const finish=btn(row,t[77],()=>endSupport('complete'));
   finish.style.cssText+=';background:var(--msw-accent,#246539);color:white;white-space:normal';
   stop.disabled=finish.disabled=true;
   ui={line,time,progress,stop,finish,count,list,older,shown:-1,discard:row.firstElementChild,floating:false};
   let drag;
   grip.onpointerdown=e=>{if(!ui?.floating)return;const b=dl.getBoundingClientRect();drag=[e.clientX-b.left,e.clientY-b.top];grip.setPointerCapture(e.pointerId)};
   grip.onlostpointercapture=()=>drag=null;
   grip.onpointermove=e=>{if(!drag)return;
    dl.style.inset='auto';dl.style.left=Math.max(0,Math.min(innerWidth-dl.offsetWidth,e.clientX-drag[0]))+'px';
    dl.style.top=Math.max(0,Math.min(innerHeight-dl.offsetHeight,e.clientY-drag[1]))+'px'};
 }
 dl.addEventListener('cancel',e=>{if(watching)e.preventDefault()});
 return {
  active:()=>watching,
  complete:()=>endSupport('complete'),
  disconnected(){if(ui){ui.line.textContent=t[47];ui.time.textContent='';ui.progress.removeAttribute('value')}},
  arm(){watching=true;id='';running()},
  update(d){
    if(!watching)return;
    if(d.status==='running'){
     if(id&&id!==d.runId)return stopped({error:t[13]});
     id=d.runId;
     if(discarding){ui.line.textContent=t[50];return}
     ui.discard.disabled=!id;
     if(d.phase==='observe'){
      if(!ui.floating){
       dl.close();dl.style.cssText+=';position:fixed;inset:auto 12px 12px auto;margin:0;width:min(410px,calc(100vw - 24px));padding:15px;z-index:10001';
       dl.show();ui.floating=true;link.disabled=false;link.textContent=t[36];
      }
      const total=Number(d.duration);
      if(Number.isInteger(total)&&total>=100&&total<=3600)seconds=total;
      const left=Math.max(0,Math.min(seconds,Math.ceil(Number(d.remaining)||0)));
      const waiting=+d.supportWaiting===1, totalTriggers=Number(d.triggerCount)||0;
      ui.line.textContent=waiting?t[80]:t[8];
      ui.line.style.color=waiting?'#805500':'var(--msw-accent,#246539)';
      ui.time.textContent=waiting?t[81]+' · '+seconds+' s':t[38]+' · '+left+' / '+seconds+' s';
      ui.progress.max=seconds;ui.progress.value=waiting?0:seconds-left;
      ui.stop.disabled=false;ui.finish.disabled=waiting||!totalTriggers;
      ui.finish.style.opacity=ui.finish.disabled?'.5':'1';
      ui.finish.title=ui.finish.disabled?t[86]:'';
      if(ui.shown!==totalTriggers){
       ui.shown=totalTriggers;ui.count.textContent=t[82]+' · '+totalTriggers;
       ui.list.replaceChildren();
       const entries=Array.isArray(d.triggers)?d.triggers:[];
       if(!entries.length)el(ui.list,'p',t[83],'margin:6px 0;color:inherit;font-size:12px');
       for(const entry of entries.slice().reverse()){
        const item=el(ui.list,'div',null,'display:grid;grid-template-columns:70px minmax(0,1fr);gap:3px 8px;padding:7px 5px;border-bottom:1px solid var(--msw-border,#abb29e);font-size:12px');
        el(item,'span',entry.time,'font-variant-numeric:tabular-nums;white-space:nowrap;font-weight:600');
        const detail=el(item,'div',null,'min-width:0;overflow-wrap:anywhere');
        el(detail,'strong',entry.type+' · '+entry.source,'display:block;color:var(--msw-accent,#246539);font-size:12px');
        el(detail,'div',entry.text,'margin-top:2px;white-space:pre-wrap');
       }
       ui.older.textContent=totalTriggers>entries.length?t[84]+' '+(totalTriggers-entries.length):'';
      }
     }
     return
    }
    if(discarding){
      if((!d.runId||id===d.runId)&&['idle','done','aborted'].includes(d.status)){resetSupport();return}
      discarding=false;
    }
    watching=false;link.disabled=false;
    if(d.status==='done'&&+d.supportOK===1&&(!id||id===d.runId)){
      id=d.runId;ui=null;dl.close();fetchReport()
    }else stopped(d);
  }
 };
}

export function reviewSave(data){
 return new Promise(resolve=>{
  const l=data.labels,d=document.createElement('dialog');
  d.style.cssText='box-sizing:border-box;width:min(560px,94vw);max-height:85vh;overflow:auto;background:var(--msw-bg,#ffffed);color:var(--msw-fg,#24251c);border:1px solid #979b84;border-radius:10px;padding:18px;box-shadow:0 12px 50px #0003;font:14px/1.45 system-ui;overflow-wrap:anywhere';
  function add(host,tag,text,css=''){const e=document.createElement(tag);e.textContent=text;e.style.cssText=css;host.append(e);return e}
  d.setAttribute('aria-label',l[0]);add(d,'strong',l[0],'font-size:17px');
  function badge(parent,id,color){
   if(/^R\d{3,}$/.test(id))add(parent,'span',id,'display:inline-block;white-space:nowrap;letter-spacing:.03em;font:700 13px/1.5 system-ui;font-variant-numeric:tabular-nums;padding:1px 7px;border-radius:4px;background:'+color+';color:white');
  }
  const numbers=new Map();
  for(const line of data.lines){
   const [level,code,where,...msg]=line.split(' | ');
   const color=level==='HINWEIS'?'#346885':level==='FEHLER'?'#a42222':'#865400';
   const card=add(d,'div','','margin:12px 0;padding:8px 12px;border-left:3px solid '+color+';background:#00000006');
   const head=add(card,'div','','display:flex;align-items:center;gap:7px;margin-bottom:4px');
   const body=msg.join(' | '),match=/^(R\d{3,})\s*·\s*/.exec(body);
   if(match){
    badge(head,match[1],color);
    if(!numbers.has(code))numbers.set(code,new Set());
    numbers.get(code).add(match[1]);
   }
   add(head,'strong',level+' · '+where,'min-width:0;color:'+color);
   add(card,'div',match?body.slice(match[0].length):body);
  }
  const boxes=data.fixes.map(f=>{
   const label=add(d,'label','','display:block;margin:10px 0;padding:10px;background:#35763210;border:1px solid #779b67;border-radius:5px');
   const head=add(label,'div','','display:flex;align-items:center;gap:7px;margin-bottom:4px');
   const box=add(head,'input','','flex:none;margin:0');box.type='checkbox';box.checked=true;
   const ids=numbers.get(f.code);
   badge(head,f.number||(ids?.size===1?[...ids][0]:''),'#205d23');
   add(head,'strong',f.branch+' · '+f.code,'min-width:0');
   const show=v=>String(v).replaceAll('#[sp]',' ').replaceAll('#[dp]',':').replaceAll('#[EK1]','(').replaceAll('#[EK2]',')');
   add(label,'div',l[1]+' '+show(f.before));add(label,'div',l[2]+' '+show(f.after),'font-weight:bold;color:#205d23');return box
  });
  const bar=add(d,'div','','display:flex;flex-wrap:wrap;gap:8px;margin-top:16px');
  let result=null;
  function button(text,fn,primary){const b=add(bar,'button',text,'border:1px solid #979b84;border-radius:5px;padding:8px;cursor:pointer;'+(primary?'background:#20642c;color:white':'background:inherit;color:inherit'));b.type='button';b.onclick=()=>{result=fn();d.close()};return b}
  const back=button(l[3],()=>null);button(l[4],()=>[]);
  if(boxes.length){const apply=button(l[5],()=>boxes.flatMap((b,i)=>b.checked?[i]:[]),true);for(const box of boxes)box.onchange=()=>apply.disabled=!boxes.some(b=>b.checked)}
  d.onclose=()=>{d.remove();resolve(result)};document.body.append(d);d.showModal();back.focus();
 });
}
