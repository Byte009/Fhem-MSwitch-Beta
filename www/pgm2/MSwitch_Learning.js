// MSwitch_AssetBuild='20261227b'
// Optional MSwitch_Config panel. Use textContent even for locally learned values.
export function attach(root) {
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
   if(/^(enable|disable|delete|perlmode|perlapprove|perlrevoke) /.test(command)){
     const x=await window.MSwitch_AjaxWrite('set MSwitch_Config diag8Learning '+command,'learning');
     if(+x.ok!==1)throw x;
     return x;
   }
   const u=new URL(location.pathname,location.href);
   u.searchParams.set('XHR','1');u.searchParams.set('cmd','set MSwitch_Config diag8Learning '+command);
   const res=await window.MSwitchTransport.request(u,{cache:'no-store',credentials:'same-origin'});
   if(!res.ok)throw Error();
   const x=await res.json();if(+x.ok!==1){status.textContent='';throw x;}
   return x;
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
   const msg=k>=0?t[40+k]:t[60];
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
     const id=card.querySelector('strong')?.textContent.split(/[ /·]/)[0];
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
   if(!+state.perlMode||+r.base)return;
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
 function perlControl(){
   const l=state.perlLabels;
   const section=make(actions,'div',null,panel+';flex-basis:100%');
   const label=make(section,'label',null,'display:flex;align-items:center;gap:10px;font-weight:bold;cursor:pointer');
   const toggle=make(label,'input',null,'width:21px;height:21px;accent-color:var(--msw-accent,#22673b)');
   toggle.type='checkbox';toggle.checked=!!+state.perlMode;
   label.append(l[0]);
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


 async function reload(keep){
   state=await call('panel');t=state.labels;
   refreshHelp();caption.textContent=t[1];actions.replaceChildren();cards.replaceChildren();
   button(actions,t[3],()=>reload());button(actions,t[4],demo);perlControl();
   make(cards,'h3',t[0]+' ('+state.cards.length+')');
   if(!state.cards.length)make(cards,'p',t[2]);
   for(const r of state.cards){
     const card=make(cards,'details',null,panel);card.open=r.id===keep;
     const desc=+r.disabled?36:+r.parent?37:+r.count<2?32:+r.base?34:r.score>=95?35:r.score>=75?34:r.score>=50?33:32;
     make(card,'summary',r.code+' · '+r.score+' % · '+t[desc],'cursor:pointer;font-weight:bold');
     make(card,'p',r.id+' · '+t[15]+' '+r.count);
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
     if(+r.preview&&(!+state.perlMode||+r.base))button(tools,t[21],async()=>{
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

