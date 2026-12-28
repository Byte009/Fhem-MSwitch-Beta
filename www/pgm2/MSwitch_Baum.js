// Read-only rendering of recorded calls. Log strings are always text.
export function mount(host,calls,current,t,el,select,prior,view={}){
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
.bt .pane summary{color:#246237}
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

