// Read-only log grouping. No commands or external dependencies.
export function groupCalls(rows,t){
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
export function openFlow(rows,t,focus,mountLog,labels,text,warning){
 const calls=groupCalls(rows.filter(r=>r.call),t)
 const holder=document.createElement('div'),root=holder.attachShadow({mode:'open'})
 const css=document.createElement('style');css.textContent="\n*{box-sizing:border-box}:host{margin:0;background:#e8ebde;color:#203a30;font:15px/1.45 system-ui,sans-serif;--line:#d7dfd1;--green:#196240;--soft:#eef5e9;--muted:#596b61}button,input,select{font:inherit;color:inherit;min-height:36px;border:1px solid #becdbc;background:#fffffa;border-radius:6px;padding:6px 11px}button{cursor:pointer;font-weight:550;white-space:nowrap}button:hover:not(:disabled){background:#e2efd9;border-color:#629379}button:disabled{opacity:.42;cursor:default}:focus-visible{outline:3px solid #439c83;outline-offset:1px}button.main,button.main:hover:not(:disabled){background:var(--green);color:white;border-color:var(--green)}small,.muted,label{color:var(--muted);font-size:13px}h1,h2,p{margin:0}h2{font-size:21px}.flex,header,footer,.tools,.heading{display:flex;align-items:center;gap:8px}.spread,header,footer,.heading{justify-content:space-between}#launch{margin:24vh auto;text-align:center}#launch p{margin:14px}#win{position:fixed;inset:3vh 2vw auto;width:96vw;height:94vh;resize:both;min-width:min(760px,100vw);min-height:min(480px,100dvh);max-width:100vw;max-height:100dvh;overflow:hidden;display:flex;flex-direction:column;background:#fffffa;border:1px solid #aebdaa;border-radius:12px;box-shadow:0 12px 50px #19342326;font-size:14px}#win.full{inset:0!important;width:100vw!important;height:100dvh!important;resize:none;border-radius:0}header{background:#154f38;color:white;padding:11px 18px;cursor:move;touch-action:none;user-select:none}header strong{font-size:17px}header button{background:transparent;color:white;border:1px solid #ffffff50}header button:hover:not(:disabled){background:#ffffff20}header small{color:#d0e9cb}.tag{padding:4px 9px;border-radius:5px;font-weight:600;font-size:12px;display:inline-block;background:var(--bg,#fff2cc);color:var(--fg,#754b09)}.tools{padding:12px 18px;gap:12px;background:#f4f6ed;border-bottom:1px solid var(--line);align-items:end;flex-wrap:wrap}.tools label{flex:1;min-width:100px}.tools label:last-of-type{flex:1.55}.tools select,.tools input{display:block;width:100%;margin-top:4px;font-size:14px;color:#234635}.tools .err{color:#a03930;border-color:#d6afa5}.split{display:grid;grid-template-columns:clamp(265px,25%,350px) minmax(0,1fr);flex:1;min-height:0}aside,main{display:flex;flex-direction:column;min-height:0;min-width:0}aside{background:#f7f8f2;border-right:1px solid var(--line)}.heading{padding:13px 17px;border-bottom:1px solid var(--line)}#list,#flow{overflow:auto;min-height:0;scrollbar-color:#b3c5b7 transparent}#list{padding:8px}.row{display:block;text-align:left;width:100%;border:1px solid transparent;border-bottom-color:var(--line);padding:11px 10px;background:transparent;white-space:normal;font-weight:400}.row[aria-current=true]{background:#e4f1df;border-color:#8fb495;box-shadow:inset 4px 0 var(--green)}.row strong{display:block;margin:4px 0 2px}.row small{display:block;overflow-wrap:anywhere}time,code,pre{font:13px/1.55 ui-monospace,Consolas,monospace}time{font-weight:600}.ok{--bg:#e0f1df;--fg:#17623c}.error{--bg:#fce5de;--fg:#a02f26}.warn{--bg:#fff0cd;--fg:#805108}.info{--bg:#e5eff9;--fg:#215d88}.neutral{--bg:#edf0e9;--fg:#526456}.intro{padding:17px 22px 12px}.intro .flex{flex-wrap:wrap}.intro p{margin:9px 0 3px}.intro code{color:var(--muted)}.tabs{display:flex;flex-wrap:wrap;align-items:center;gap:8px;padding:0 22px 10px;border-bottom:1px solid var(--line)}.tabs button{border:0;background:none;color:var(--muted)}.tabs button[aria-pressed=true]{color:var(--green);background:#e2efde}.tabs label{margin-left:auto;display:flex;align-items:center;gap:6px}input[type=checkbox]{accent-color:var(--green);width:17px;height:17px;min-height:0}#flow{padding:10px 22px 24px;flex:1}details{position:relative}summary{cursor:pointer;list-style:none;display:grid;grid-template-columns:68px 28px minmax(140px, .85fr) minmax(100px,1.4fr) 16px;align-items:center;gap:10px;min-height:60px;border-bottom:1px solid #e8ebdf;padding:8px 0}summary::-webkit-details-marker{display:none}summary:hover{background:#f5f8ee}summary:after{content:'›';font-size:21px;color:#6b816e}details[open] summary:after{transform:rotate(90deg)}.dot{width:26px;height:26px;background:var(--bg);color:var(--fg);border-radius:50%;display:grid;place-items:center;position:relative;font-weight:bold}.dot:before,.dot:after{content:'';position:absolute;left:12px;width:2px;height:18px;background:#dfe7d9}.dot:before{bottom:100%}.dot:after{top:100%}details:first-child .dot:before,details:last-child .dot:after{display:none}.value{overflow-wrap:anywhere;color:var(--fg)}.tech,pre{background:#f4f6ed;border-radius:6px;padding:14px;overflow-wrap:anywhere;white-space:pre-wrap}.tech{margin:4px 0 8px 105px}.tech code{display:block;margin-top:8px;color:#3b5f50}.tech small{display:block;margin-bottom:6px}details.error{background:#fff6f0}footer{padding:9px 17px;background:#f4f6ed;border-top:1px solid var(--line);flex-wrap:wrap}#mobile{display:none}[hidden]{display:none!important}.empty{padding:28px 20px}.empty button{margin-top:15px}\n@media(max-width:980px){.tools{gap:6px;padding:8px}.tools label{min-width:90px}.tools button{font-size:13px}.intro,#flow,.tabs{padding-left:12px;padding-right:12px}summary{grid-template-columns:64px 26px 1fr 15px;gap:5px}.value{grid-column:3;grid-row:2}.dot,summary time,summary:after{grid-row:1/3}.tech{margin-left:10px}}\n@media(max-width:780px),(max-height:550px){#win{inset:0!important;width:100vw!important;height:100dvh!important;resize:none;border-radius:0;min-width:0;overflow:auto}header{cursor:default;padding:8px}header strong{font-size:14px}header small,#max,footer small{display:none}#mobile{display:block}.tools label,.tools label:last-of-type{flex:1 1 43%;min-width:0}.tools button{flex:1}.split{display:flex;min-height:325px}aside{width:100%}main{width:100%}#win:not(.listing) aside,#win.listing main{display:none}.intro{padding-top:10px}.intro h2{font-size:17px}.intro code{font-size:11px}.tabs{gap:3px}.tabs button{font-size:13px;padding:4px 7px}.tabs label{margin-left:0}footer{padding:6px;gap:4px}footer button{padding:6px 8px;font-size:12px}summary{font-size:13px}.tech{margin:0}.intro p{font-size:13px}}\ndialog{padding:0;border:0;background:transparent;color:#203a30;font:15px/1.45 system-ui,sans-serif;overflow:visible}dialog::backdrop{background:#122c2190}#win{overflow-wrap:anywhere;--green:#196240;--line:#d7dfd1;--soft:#eef5e9;--muted:#596b61}.intro{max-height:24vh;overflow:auto}#flow{min-height:110px}.tools label{min-width:0}#list{scroll-behavior:auto}";root.append(css)
 const modal=document.createElement('dialog');root.append(modal)
 modal.innerHTML="<section id=\"win\" aria-label=\"%1%\">\n<header><div class=\"flex\"><strong>MSwitch · %1%</strong><small>Level 8</small><span class=\"tag\">%2%</span></div><div class=\"flex\"><button id=\"max\">⛶ %3%</button><button id=\"close\" aria-label=\"%4%\">✕</button></div></header>\n<div class=\"tools\">\n<label>%5%<select id=\"device\"></select></label><label>%6%<select id=\"branch\"></select></label><label>%7%<select id=\"cmd\"></select></label><label>%8%<select id=\"state\"></select></label><label>%78%<input id=\"query\" type=\"search\" placeholder=\"%10%\"></label>\n<button id=\"reset\">%11%</button><button id=\"error\" class=\"err\">↓ %12%</button>\n</div>\n<div class=\"split\">\n<aside><div class=\"heading\"><b>%13%</b><small id=\"count\"></small></div><div id=\"list\"></div></aside>\n<main><div class=\"intro\" id=\"intro\"></div>\n<div class=\"tabs\"><button id=\"timeline\" aria-pressed=\"true\">%14%</button><button id=\"raw\" aria-pressed=\"false\">%15%</button><label><input id=\"linked\" type=\"checkbox\" checked>%16%</label></div>\n<div id=\"flow\"></div></main></div>\n<footer><div class=\"flex\"><button id=\"mobile\">%13%</button><button id=\"prev\" aria-label=\"%17%\">←</button><span id=\"pos\"></span><button id=\"next\" aria-label=\"%18%\">→</button></div><small>%19%</small><button class=\"main\" id=\"download\">%20% ↓</button></footer>\n</section>\n"
 const trans=v=>v.replace(/%(\d+)%/g,(_,n)=>t[n])
 for(const node of modal.querySelectorAll('*')){
  for(const part of node.childNodes)if(part.nodeType===3)part.nodeValue=trans(part.nodeValue)
  for(const attr of ['aria-label','placeholder'])if(node.hasAttribute(attr))node.setAttribute(attr,trans(node.getAttribute(attr)))
 }
 if(warning){const notice=document.createElement('p');notice.textContent=warning;notice.style.cssText='padding:7px 16px;background:#fff2cd;color:#754b09;font-weight:600;line-height:1.35';modal.querySelector('header').after(notice)}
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
 const tree=el(win,'div','','report');let stopTree,epoch=0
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
  stopTree?.();stopTree=null;tree.hidden=key!=='tree';tree.replaceChildren()
  if(key==='tree')import('./MSwitch_Baum.js?v=3').then(m=>{
   if(token!==epoch||!modal.open)return
   stopTree=m.mount(tree,calls,selected,t,el,c=>{if(!visible.includes(c))reset();pick(c)})
  }).catch(()=>{if(token===epoch)tree.textContent=t[79]})
  for(const [k,b] of modeButtons){b.classList.toggle('main',k===key);b.setAttribute('aria-pressed',String(k===key))}
  views.forEach(e=>e.hidden=key!=='calls')
  config.hidden=key!=='config';log.hidden=key!=='log'
  if(key==='log'&&!log.firstChild)mountLog(log,r=>{
   const c=calls.find(c=>c.device===r.device&&c.steps.some(s=>s.cid===r.call&&s.raw===r.raw))
   if(c){switchMode('calls');reset();raw=false;$('linked').checked=true;pick(c)}
  })
 }
 switchMode(calls.length?'calls':scans.length?'config':'log')
 try{modal.showModal();render();window.addEventListener('resize',resize)}catch(e){holder.remove();throw e}
}
