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
   label.append(l[0]);
   make(section,'strong','⚗ '+dl(0,'Entwicklermodus · Hochexperimentell. Allgemeine Freigabe erst zu gegebener Zeit und nach gewährleisteter Funktions- und Betriebssicherheit.'),'display:block;margin-top:8px;color:#865b11');
   make(section,'p',+state.devHardware?(+state.devPerlAvailable?'✓ '+dl(1,'Dieser Rechner ist für Entwicklerfunktionen freigegeben.'):'⚠ '+dl(3,'Optionale Dateien fehlen – Funktion nicht verfügbar.')):'🔒 '+dl(2,'Dieser Rechner ist nicht freigegeben.'),'margin:7px 0;font-weight:bold');
   make(section,'div',toggle.checked?l[1]:l[2],'margin-top:8px;line-height:1.45');
   toggle.onchange=()=>{
     const on=toggle.checked;toggle.checked=!on;
     run(async()=>{
       if(!await MSwitch_Dialog.ask(on?dl(0,'Entwicklermodus · Hochexperimentell. Allgemeine Freigabe erst zu gegebener Zeit und nach gewährleisteter Funktions- und Betriebssicherheit.')+'\n'+l[3]:l[4]))return;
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
   title.textContent=(available?'⚗ ':'🔒 ')+label+(available?' · '+dl(1,'freigegeben'):' · '+dl(2,'nicht freigegeben'));
   make(title,'small',dl(0,'Hochexperimentell. Allgemeine Freigabe erst nach gewährleisteter Funktions- und Betriebssicherheit.'),'display:block;color:#987023;font-weight:400;margin-top:3px');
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
     make(c,'summary',(r.testLabel|| (r.spec.family==='comparison'?'Text-/Zahlenvergleich':'Kombinierte Zeitkorrektur'))+' · '+(stages[r.stage]||r.stage),'cursor:pointer;font-weight:bold');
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
     make(card,'p',r.id+' · Simulierte Erkennung');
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
     intelTitle.textContent='⚗ '+dl(5,'Intelligente Perl-Regeln')+' · Perl-Lernmodus ausgeschaltet';
     make(intelTitle,'small',dl(0,'Hochexperimentell. Allgemeine Freigabe erst nach gewährleisteter Funktions- und Betriebssicherheit.'),'display:block;color:#987023;font-weight:400;margin-top:3px');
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
     make(card,'summary',(r.testLabel?r.testLabel+' · Simulierte Belege · ':r.code+' · ')+r.score+' % · '+t[desc],'cursor:pointer;font-weight:bold');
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

