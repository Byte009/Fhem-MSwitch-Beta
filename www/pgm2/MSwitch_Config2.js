export async function openConfig(){
 const dev=document.querySelector('#msw-modern-root')?.dataset.mswDevice||new URL(location.href).searchParams.get('detail');
 if(!dev||!/^[a-zA-Z0-9._-]+$/.test(dev))return;
 const get='get '+dev+' config2',set='set '+dev+' config2 ';
 const hex=obj=>Array.from(new TextEncoder().encode(JSON.stringify(obj)),x=>x.toString(16).padStart(2,'0')).join('');
 const root=document.querySelector('#msw-modern-root'),anchor=document.getElementById('msw-header-config2');
 if(!root)return;
 const existing=document.getElementById('msw-config2');
 if(existing){existing.scrollIntoView({block:'start'});return}
 const d=document.createElement('dialog');d.id='msw-config2';d.setAttribute('aria-label','MSw Global');
 d.lang='de';
 const theme=getComputedStyle(root);
 for(const key of ['--msw-bg','--msw-ink','--msw-card','--msw-text','--msw-accent','--msw-border','--msw-soft']){
  const value=theme.getPropertyValue(key);if(value)d.style.setProperty(key,value);
 }
 document.body.append(d);
 if(anchor)anchor.setAttribute('aria-expanded','true');
 d.innerHTML=`<div class="c2bar"><div><strong>MSw Global</strong><small>MSwitch</small></div><button type="button" class="c2ref" disabled aria-label="Gesamthilfe zur Konfiguration">Hilfe</button><button type="button" aria-pressed="false">Vollbild</button><button type="button" aria-label="MSw Global schließen">✕</button></div><dialog class="c2ask" aria-labelledby="c2question" aria-describedby="c2message"></dialog><div class="c2body"><div role="status">Lade Einstellungen …</div><div class="c2cards"></div></div>`;
 const status=d.querySelector('[role=status]'),section=d.querySelector('.c2cards'),askBox=d.querySelector('.c2ask');
 const [reference,expand,dismiss]=d.querySelectorAll('.c2bar button');
 const priorOverflow=document.documentElement.style.overflow;
 const priorX=window.scrollX,priorY=window.scrollY;
 const viewKey='msw.c2.full';
 let initialFull=false;
 try{initialFull=localStorage.getItem(viewKey)==='1'}catch{}
 resize(initialFull,false);
 d.showModal();document.documentElement.style.overflow='hidden';
 d.addEventListener('cancel',e=>{e.preventDefault();if(pending)pending(false);else if(d.classList.contains('c2full'))resize(false);else close()});
 let pending=null;
 function resize(full,remember=true){
  const pos=d.scrollTop;

  d.classList.toggle('c2full',full);expand.textContent=full?'Verkleinern':'Vollbild';expand.setAttribute('aria-pressed',String(full));
  d.scrollTop=pos;

  if(remember){
   try{localStorage.setItem(viewKey,full?'1':'0')}catch{}
   expand.focus({preventScroll:true});
  }
 }
 expand.addEventListener('click',()=>resize(!d.classList.contains('c2full')));
 const note=msg=>{status.textContent=msg;status.className='c2conflict';d.scrollTop=0};
 askBox.addEventListener('cancel',e=>{e.preventDefault();e.stopPropagation();pending?.(false)});
 askBox.addEventListener('click',e=>{if(e.target===askBox){
  const r=askBox.getBoundingClientRect();
  if(e.clientX<r.left||e.clientX>r.right||e.clientY<r.top||e.clientY>r.bottom)pending?.(false);
 }});
 const ask=(message,choice)=>new Promise(resolve=>{
  if(pending)return resolve(false);
  const pos=d.scrollTop,previous=document.activeElement;
  const title=document.createElement('h3');title.id='c2question';title.textContent='Bestätigung';
  const body=document.createElement('div');body.id='c2message';body.textContent=message;body.tabIndex=0;
  const pair=document.createElement('div');pair.className='c2pair';
  askBox.replaceChildren(title,body,pair);
  if(choice){
   const label=document.createElement('label'),cb=document.createElement('input');
   cb.type='checkbox';cb.checked=false;cb.onchange=()=>{choice.checked=cb.checked};
   label.style.cssText='display:flex;align-items:center;gap:8px;margin:12px 0';
   label.append(cb,'MSw Global mit wiederherstellen (ersetzt auch den Sicherungsplan)');
   pair.before(label);
  }
  pending=ok=>{
   pending=null;askBox.close();
   if(previous?.isConnected)previous.focus({preventScroll:true});
   d.scrollTop=pos;resolve(ok);
  };
  for(const [text,ok] of [['Bestätigen',true],['Abbrechen',false]]){
   const b=document.createElement('button');b.type='button';b.textContent=text;
   b.autofocus=!ok;b.onclick=()=>pending?.(ok);pair.append(b);
  }
  askBox.showModal();pair.lastChild.focus({preventScroll:true});d.scrollTop=pos;
 });
 d.addEventListener('keydown',e=>{if(e.key==='Escape'){e.preventDefault();e.stopPropagation();if(pending)pending(false);else if(d.classList.contains('c2full'))resize(false);else close()}});
 for(const event of ['input','change'])d.addEventListener(event,e=>{
  if(e.target.matches('[data-c2-setting]:not([name=inherit]),[data-day],[data-clock],input[type=time]')){
   const card=e.target.closest('.panel,#c2-original');if(card)mark(card);
  }
 });

 let page='backups';
 try{page=localStorage.getItem('msw.c2.page')||page}catch{}
 let busy=false,dirty=false,state;
 const edited=new Set();
 const mark=card=>{edited.add(card);dirty=true};
 const clean=card=>{edited.delete(card);dirty=edited.size>0};
 const reloadAll=async()=>{
  if(busy||pending)return;
  if(!dirty||await ask('Alle ungespeicherten Eingaben verwerfen und MSw Global neu laden?'))load();
 };
 const close=async()=>{
  if(pending){pending(false);return}
  if(busy||(dirty)&&!await ask('Ungespeicherte Eingaben verwerfen?'))return;
  d.close();d.remove();document.documentElement.style.overflow=priorOverflow;window.scrollTo(priorX,priorY);if(anchor){anchor.setAttribute('aria-expanded','false');anchor.focus({preventScroll:true})}
 };
 dismiss.onclick=close;
 const fields={
 MSwitch_SelectTouch:['Auswahlfelder öffnen',{off:'Aus',normal:'Normal',guard:'Scrollschutz',double:'Doppeltippen',hold:'Gedrückt halten'}],
 MSwitch_TouchSensitivity:['Empfindlichkeit des Scrollschutzes',{low:'Niedrig',normal:'Normal',high:'Hoch',max:'Sehr hoch'}],
 MSwitch_ActiveCorrection:['Korrekturvorschläge vor dem Speichern',{off:'Aus',on:'Ein'}]};
 async function load(action,card,saveNote){
  if(busy||pending)return;
  let requestCommand=get;
  if(action){
   const obj={...state.values};
   const read=name=>card.querySelector('[name="'+name+'"]').value;
   if(card.id==='c2-original'){
    obj.auto=read('auto');obj.time=card.querySelector('[data-clock]').value;
    obj.days=[...card.querySelectorAll('[data-day]:checked')].map(e=>e.value).join('');
    if(!/^([01][0-9]|2[0-3]):[0-5][0-9]$/.test(obj.time)||!obj.days)return note('Bitte eine gültige Uhrzeit und mindestens einen Wochentag auswählen.');
   }else if(card.querySelector('[name=inherit]')){
    obj.defaults={enabled:read('inherit'),attrs:card.currentDefaults()};
    if(obj.defaults.enabled==='on'&&!Object.keys(obj.defaults.attrs).length)return note('Bitte zuerst Vorgaben festlegen.');
   }else if(card.querySelector('[name=learn]')){
    obj.learning={mode:read('learn'),profile:read('profile'),perl:read('learn')==='off'?'off':read('perl')};
    if(obj.learning.perl==='on'&&state.values.learning?.perl!=='on'&&!await ask('Experimentellen Perl-Lernmodus einschalten? Neue Regeln werden erst nach deiner Freigabe eingesetzt.'))return;
   }else for(const field of card.querySelectorAll('select[data-c2-setting]'))obj[field.name]=field.value;
   const payload=Array.from(new TextEncoder().encode(JSON.stringify(obj)),x=>x.toString(16).padStart(2,'0')).join('');
   requestCommand=set+state.rev+' '+payload;
  }
  busy=true;section.inert=true;status.textContent=action?'Speichere …':'Lade …';
  const ctrl=new AbortController(),timer=setTimeout(()=>ctrl.abort(),15000);
  try{
   const r=await window.MSwitchTransport.request(location.pathname,{method:'POST',credentials:'same-origin',cache:'no-store',body:new URLSearchParams({cmd:requestCommand,XHR:'1'}),signal:ctrl.signal});
   if(!r.ok)throw Error();
   const v=JSON.parse(await r.text());
   if(v.error){note(v.error+(v.error.includes('Konflikt')?' Deine Eingaben sind erhalten. Neu laden übernimmt den gespeicherten Stand nach Bestätigung.':''));return}
   status.className='';
   v.active=Number(v.active);v.drift=Number(v.drift);
   if(!/^[a-f0-9]{64}$/.test(v.rev)||!Object.keys(fields).every(k=>Object.hasOwn(fields[k][1],v.values[k])))throw Error();
   if(action){
    state.rev=v.rev;state.values=v.values;clean(card);
    card.saved?.();
    status.textContent=dirty?'Weitere Kacheln enthalten ungespeicherte Änderungen.':'Einstellungen gelten für alle MSwitch-Geräte.';
    saveNote.textContent='✓ Gespeichert';
    if(!card.querySelector('[name=learn]')||dirty||section.querySelector('.c2items input:checked')){
     if(card.querySelector('[name=learn]'))saveNote.textContent+=' · Bitte neu laden, um die Regeln zu aktualisieren.';
     return;
    }
   }
   d.scrollTop=0;edited.clear();state=v;dirty=false;section.replaceChildren();
   status.textContent=(action?'Gespeichert. Offene MSwitch-Seiten neu laden. ':'')+'Einstellungen gelten für alle MSwitch-Geräte.';
   const group=title=>{const g=document.createElement('details'),h=document.createElement('summary');h.textContent=title;g.append(h);section.append(g);return g};
   const touch=group('Handy · Auswahlfelder und Scrollschutz'),review=group('Trigger und Aktionen prüfen');
   for(const [key,[title,opts]] of Object.entries(fields)){
    const label=document.createElement('label'),s=document.createElement('select');
    label.textContent=title;s.setAttribute('aria-label',title);s.name=key;s.dataset.c2Setting='1';s.style.cssText='display:block;width:100%;box-sizing:border-box;min-height:46px;margin:4px 0 16px;font:inherit';
    for(const [value,text] of Object.entries(opts))s.add(new Option(text,value));
    const owner=key==='MSwitch_ActiveCorrection'?review:touch;
    s.value=v.values[key];s.onchange=()=>mark(owner);label.append(s);owner.append(label);
   }
   const el=(parent,tag,text='')=>{const e=document.createElement(tag);e.textContent=text;parent.append(e);return e};
   const mode=touch.querySelector('[name=MSwitch_SelectTouch]');
   const sensitivity=touch.querySelector('[name=MSwitch_TouchSensitivity]');
   const tip=el(touch,'p');tip.className='intro';
   function syncTouch(){
    const active=['guard','double','hold'].includes(mode.value);
    sensitivity.disabled=!active;
    sensitivity.closest('label').hidden=!active;
    tip.textContent=({off:'Der zusätzliche Berührungsschutz ist ausgeschaltet.',normal:'Einmal tippen öffnet die Auswahl ohne Scrollschutz.',guard:'Wischen scrollt die Seite. Zum Öffnen kurz auf das Feld tippen.',double:'Zum Öffnen zweimal kurz auf dasselbe Feld tippen.',hold:'Zum Öffnen das Feld mindestens eine halbe Sekunde gedrückt halten.'})[mode.value];
   }
   mode.addEventListener('change',syncTouch);syncTouch();
   touch.saved=()=>window.MSwitchSelectGuard?.set(mode.value,sensitivity.value);
   const input=(g,title,key,opts,value)=>{
    const l=el(g,'label',title);l.style.cssText='display:block;margin-top:12px';
    const e=el(l,opts?'select':'input');e.style.cssText='display:block;width:100%;margin-top:5px;min-height:44px;box-sizing:border-box;font:inherit';
    if(opts)e.setAttribute('aria-label',title);if(key){e.name=key;e.dataset.c2Setting='1'}
    if(opts)for(const [k,t] of Object.entries(opts))e.add(new Option(t,k));
    e.value=value;if(key&&key!=='inherit')e.onchange=()=>mark(g);return e;
   };
   const cmd=async command=>{
    const ctrl=new AbortController(),t=setTimeout(()=>ctrl.abort(),30000);
    try{
     const r=await window.MSwitchTransport.request(location.pathname,{method:'POST',credentials:'same-origin',cache:'no-store',body:new URLSearchParams({cmd:command,XHR:'1'}),signal:ctrl.signal});
     if(!r.ok)throw Error();const text=await r.text();if(!text.trim())throw Error();
     try{return JSON.parse(text)}catch{return text.slice(0,2000)}
    }finally{clearTimeout(t)}
   };
   const tool=(g,label,fn)=>{
    const b=el(g,'button',label);b.type='button';b.style.cssText='width:100%;min-height:46px;margin:6px 0;white-space:normal;font:inherit';
    const out=el(g,'div');out.style.cssText='overflow-wrap:anywhere;white-space:pre-wrap;max-height:48vh;overflow:auto';
    b.onclick=async()=>{
     if(busy||pending)return;busy=true;out.textContent='Bitte warten …';b.disabled=true;
     try{const x=await fn();out.textContent=typeof x==='string'?x:JSON.stringify(x,null,2)}
     catch{out.textContent='Keine Bestätigung. Zustand vor erneutem Versuch prüfen.'}
     finally{busy=false;b.disabled=false;b.syncAvailability?.()}
    };
    return b;
   };
   const onoff={off:'Aus',on:'Ein'};
   const help=group('Raumansicht und Unterstützung');
   input(help,'Kommentare anzeigen','MSwitch_Komment',onoff,v.values.MSwitch_Komment||'off');
   input(help,'Umbenennen erlauben','MSwitch_rename',onoff,v.values.MSwitch_rename||'off');
   const undo=group('Änderungsverlauf und Undo');
   input(undo,'Historie','MSwitch_Undo',onoff,v.values.MSwitch_Undo||'off');
   input(undo,'Anzahl der Sicherungen','MSwitch_UndoLimit',Object.fromEntries(Array.from({length:50},(_,i)=>[i+1,i+1])),v.values.MSwitch_UndoLimit||5);
   el(undo,'p','Vorhandene Dateien bleiben beim Abschalten erhalten. Das Limit greift bei der nächsten Änderung.');
   
   const backupPage=el(section,'div');backupPage.id='c2-original';
   backupPage.innerHTML="<div id=\"c2-backups\" class=\"msw-service-page\">\n  <h2 class=\"msw-service-title\">Backup/Restore</h2>\n  <section class=\"msw-service-panel msw-service-auto\" aria-label=\"Automatische Sicherung\">\n    <header class=\"msw-service-head\"><h3>Automatische Sicherung</h3></header>\n    <div class=\"msw-service-body msw-service-setup\">\n      <div class=\"msw-service-field\">\n        <span class=\"msw-service-label\">Autobackup</span>\n        <div class=\"fhemWidget\" data-field=\"Autobackup\"></div>\n      </div>\n      <div class=\"msw-service-field\">\n        <span class=\"msw-service-label\">Uhrzeit</span>\n        <div id=\"c2-msw-backup-time\"><div class=\"fhemWidget\" data-field=\"zeit\"></div></div>\n      </div>\n      <div class=\"msw-service-field\">\n        <span class=\"msw-service-label\">Wochentage</span>\n        <div class=\"fhemWidget\" data-field=\"days\"></div>\n      </div>\n    </div>\n  </section>\n  <div class=\"msw-service-grid msw-service-backup-grid\">\n    <section class=\"msw-service-panel\" aria-label=\"Backup erstellen\">\n      <header class=\"msw-service-head\">\n        <h3>Backup erstellen</h3>\n        <p>Vollständige Sicherung der MSwitch-Devices.</p>\n      </header>\n      <div class=\"msw-service-body\">\n        <div class=\"msw-service-field\">\n          <span class=\"msw-service-label\">Vollständige Sicherung</span>\n          <input class=\"textField_widget msw-service-primary\" type=\"button\" value=\"Backup starten\"/>\n        </div>\n        <div class=\"msw-service-subgroup\">\n          <span class=\"msw-service-label\">Sichern und Devices löschen</span>\n          <div class=\"msw-service-notice msw-service-compact\">Entfernt anschließend die MSwitch-Devices.</div>\n          <input class=\"textField_widget msw-service-danger\" type=\"button\" value=\"Backup starten und Devices löschen\"/>\n        </div>\n      </div>\n    </section>\n    <section class=\"msw-service-panel\" aria-label=\"Backup wiederherstellen\">\n      <header class=\"msw-service-head\">\n        <h3>Backup wiederherstellen</h3>\n        <p>Wähle ein vorhandenes Backup aus.</p>\n      </header>\n      <div class=\"msw-service-body\">\n        <div class=\"msw-service-field\">\n          <label for=\"c2-bselect\">Backupdatei</label>\n          <span id=\"c2-selhtml\" class=\"msw-service-select\"><select id=\"c2-bselect\" name=\"\"></select></span>\n          <div class=\"msw-service-actions\">\n            <input id=\"c2-loadbackup\" class=\"textField_widget msw-service-primary\" type=\"button\" value=\"Restore starten\"/>\n            <input id=\"c2-loadbackup1\" class=\"textField_widget\" type=\"button\" value=\"Datei herunterladen\"/>\n          </div>\n        </div>\n        <div class=\"msw-service-subgroup\">\n          <label for=\"c2-extractbselect\">Einzelnes Device extrahieren</label>\n          <span id=\"c2-xxxselhtml\" class=\"msw-service-select\"><select id=\"c2-extractbselect\" name=\"\"></select></span>\n          <div class=\"msw-service-actions\">\n            <input id=\"c2-xxxloadbackup\" class=\"textField_widget\" type=\"button\" value=\"Device extrahieren\"/>\n          </div>\n        </div>\n      </div>\n    </section>\n    <section class=\"msw-service-panel\" aria-label=\"Lokale Backupdatei\">\n      <header class=\"msw-service-head\">\n        <h3>Lokale Backupdatei</h3>\n        <p>Eine Datei vom eigenen Rechner wiederherstellen oder auf den Server laden.</p>\n      </header>\n      <div class=\"msw-service-body\">\n        <label for=\"c2-file\">Datei auswählen</label>\n        <input class=\"textField_widget\" type=\"file\" id=\"c2-file\" name=\"files[]\"/>\n        <div class=\"msw-service-actions\">\n          <input class=\"textField_widget msw-service-primary\" id=\"c2-msw-loadbackup-local\" type=\"button\" value=\"Datei wiederherstellen\"/>\n          <input class=\"textField_widget\" id=\"c2-uploadbackup\" type=\"button\" value=\"Datei hochladen\"/>\n        </div>\n      </div>\n    </section>\n    <section class=\"msw-service-panel\" aria-label=\"Backupdateien löschen\">\n      <header class=\"msw-service-head\">\n        <h3>Backupdateien löschen</h3>\n        <p>Markiere die Sicherungen, die gelöscht werden sollen.</p>\n      </header>\n      <div class=\"msw-service-body\">\n        <label for=\"c2-delfiles\">Vorhandene Backups</label>\n        <span id=\"c2-selhtml1\" class=\"msw-service-select\"><select name=\"\" id=\"c2-delfiles\" multiple size=\"5\"></select></span>\n        <label class=\"msw-service-confirm\" for=\"c2-secdel\"><input id=\"c2-secdel\" name=\"secdel\" type=\"checkbox\" value=\"confirm delete\"> Ich bestätige, dass die ausgewählten Backupdateien unwiderruflich gelöscht werden sollen.</label>\n        <div class=\"msw-service-actions\">\n          <input id=\"c2-delbutton\" class=\"textField_widget msw-service-danger\" type=\"button\" value=\"Ausgewählte Dateien löschen\" disabled/>\n        </div>\n      </div>\n    </section>\n  </div>\n</div>";
   const node=id=>backupPage.querySelector('#c2-'+id);
   const slot=k=>backupPage.querySelector('[data-field="'+k+'"]');
   const auto=el(slot('Autobackup'),'select');auto.name='auto';auto.dataset.c2Setting='1';auto.setAttribute('aria-label','Autobackup');
   for(const x of ['on','off'])auto.add(new Option(x,x));
   auto.value=v.values.auto||'off';
   const tv=v.values.time||'22:00',timeSlot=slot('zeit');
   let clock;
   if(typeof window.FW_createTime==='function'){
    const widget=window.FW_createTime(undefined,'mswC2',['time'],tv,undefined,[],()=>mark(backupPage));
    widget.classList.add('time_widget');timeSlot.append(widget);clock=widget.querySelector('input[type=text]');
    widget.addEventListener('click',()=>{if(clock.value!==tv)mark(backupPage)});
   }else{
    const widget=el(timeSlot,'div');widget.className='time_widget';
    clock=el(widget,'input');clock.type='text';clock.value=tv;
    const plus=el(widget,'input');plus.type='button';plus.value='+';
    const picker=el(widget,'input');picker.type='time';picker.style.display='none';
    plus.onclick=()=>{picker.value=clock.value;picker.style.display=picker.style.display?'':'none'};
    picker.oninput=()=>{clock.value=picker.value;mark(backupPage)};
   }
   clock.dataset.clock='1';clock.setAttribute('aria-label','Uhrzeit');clock.oninput=()=>mark(backupPage);
   const daysText=el(slot('days'),'input');daysText.type='text';daysText.readOnly=true;daysText.setAttribute('aria-label','Wochentage');
   const days=el(slot('days'),'div');days.hidden=true;
   const showDays=()=>{daysText.value=Array.from(days.querySelectorAll('input:checked'),x=>x.parentNode.textContent).join(',');daysText.setAttribute('aria-expanded',String(!days.hidden))};
   daysText.onclick=()=>{days.hidden=!days.hidden;showDays()};
   daysText.onkeydown=e=>{if(['Enter',' '].includes(e.key)){e.preventDefault();daysText.click()}};
   ['Montag','Dienstag','Mittwoch','Donnerstag','Freitag','Samstag','Sonntag'].forEach((day,i)=>{
    const l=el(days,'label'),c=el(l,'input');c.type='checkbox';c.dataset.day='1';c.value=i+1;c.checked=(v.values.days||'7').includes(c.value);
    c.onchange=()=>{mark(backupPage);showDays()};l.append(day);
   });
   showDays();
   const [startBackup,removeDevices]=backupPage.querySelectorAll('.msw-service-backup-grid section:first-child input[type=button]');
   const bind=(button,fn)=>{
    const out=el(button.closest('.msw-service-body'),'div');out.setAttribute('role','status');
    button.onclick=async()=>{
     if(busy||pending||button.disabled)return;
     busy=true;button.disabled=true;out.textContent='Bitte warten …';
     try{const msg=await fn();out.textContent=msg||''}
     catch(e){out.textContent=showError(e)}
     finally{busy=false;button.disabled=false;updateDelete()}
    };
   };
   function actionBtn(parent,text,fn,primary=false){
    const btn=el(parent,'button',text);btn.type='button';btn.onclick=fn;
    if(primary)btn.className='c2primary';return btn;
   }
   function localActions(card,host,caption,reset){
    const bar=el(host,'div');bar.className='c2local';
    const feedback=el(host,'small');feedback.setAttribute('role','status');
    const save=actionBtn(bar,caption,()=>load('save',card,feedback),true);
    actionBtn(bar,reset?'Zurücksetzen':'Neu laden',reset||reloadAll);
    for(const ev of ['input','change'])card.addEventListener(ev,()=>feedback.textContent='');
    return save;
   }
   function listView(parent,caption,selectable=false){
    const wrap=el(parent,'div');wrap.className='c2list';
    const filter=el(wrap,'input');filter.type='search';filter.placeholder=caption;filter.setAttribute('aria-label',caption);
    const tools=el(wrap,'div');tools.className='c2local';
    const counter=el(wrap,'small');counter.setAttribute('aria-live','polite');
    const list=el(wrap,'div');list.className='c2items';
    const pager=el(wrap,'div');pager.className='c2pager';
    let index=0,all=[],matches=[];
    const back=actionBtn(pager,'Zurück',()=>{index--;render()});
    const label=el(pager,'span');
    const next=actionBtn(pager,'Weiter',()=>{index++;render()});
    function render(){
     all=Array.from(list.children);
     const query=filter.value.trim().toLowerCase();
     matches=all.filter(row=>row.dataset.key.toLowerCase().includes(query));
     const pages=Math.max(1,Math.ceil(matches.length/8));
     index=Math.max(0,Math.min(index,pages-1));
     const visible=new Set(matches.slice(index*8,index*8+8));
     for(const row of all)row.hidden=!visible.has(row);
     counter.textContent=(selectable?all.filter(row=>row.pick.checked).length+' ausgewählt · ':'')+matches.length+' von '+all.length+' Treffern';
     pager.hidden=pages<=1;label.textContent=(index+1)+' / '+pages;back.disabled=!index;next.disabled=index>=pages-1;
     for(const btn of tools.children)btn.disabled=!matches.length;
    }
    if(selectable)for(const [text,checked] of [['Alle markieren',true],['Auswahl aufheben',false]]){
     actionBtn(tools,text,()=>{for(const row of matches)row.pick.checked=checked;list.dispatchEvent(new Event('change',{bubbles:true}))});
    }else tools.hidden=true;
    filter.oninput=()=>{index=0;render()};
    list.addEventListener('change',render);
    return {list,render,reset(){filter.value='';index=0;render()}};
   }
   const defs=group('Vorgaben für neue Geräte');
   el(defs,'p','Diese Werte gelten für künftig angelegte Geräte. Bestehende Geräte bleiben beim Speichern unverändert.');
   const inherit=input(defs,'Vorgaben automatisch anwenden','inherit',onoff,v.values.defaults?.enabled||'off');
   const prefs=listView(defs,'Attribut suchen');
   const list=prefs.list;
   const presets=el(defs,'div');presets.className='c2presets';
   const prefNote=el(presets,'small');
   const savedAttrs=()=>state.values.defaults?.attrs||{};
   defs.currentDefaults=()=>{
    const result={...savedAttrs()};
    for(const field of list.querySelectorAll('[data-attr]')){
     if(field.value!=='')result[field.dataset.attr]=field.value;else delete result[field.dataset.attr];
    }
    return result;
   };
   function paintDefaults(){
    let changed=inherit.value!==(state.values.defaults?.enabled||'off');
    inherit.parentElement.classList.toggle('c2changed',changed);
    for(const e of list.querySelectorAll('[data-attr]')){
     const diff=e.value!==String(savedAttrs()[e.dataset.attr]??'');
     e.parentElement.classList.toggle('c2changed',diff);if(diff)changed=true;
    }
    if(changed)mark(defs);else clean(defs);
    prefNote.textContent=changed?'Markierte Werte sind noch nicht gespeichert.':'';
   }
   function resetFields(values){
    for(const e of list.querySelectorAll('[data-attr]'))e.value=values[e.dataset.attr]??'';
    prefs.reset();paintDefaults();invalidateDraft();prefSave.parentElement.nextElementSibling.textContent='';
   }
   const prefSave=localActions(defs,defs,'Vorgaben speichern',async()=>{
    if(edited.has(defs)&&!await ask('Änderungen an den Vorgaben verwerfen und die zuletzt gespeicherten Werte wiederherstellen?'))return;
    inherit.value=state.values.defaults?.enabled||'off';resetFields(savedAttrs());
   });
   defs.saved=()=>{paintDefaults();if(src.value==='saved')loadSource()};
   prefSave.disabled=true;
   let catalogTask;
   async function loadSettings(){
    if(!catalogTask)catalogTask=(async()=>{
     const data=await cmd(get+' catalog');
     if(!Array.isArray(data.attributes))throw Error('Attributliste nicht verfügbar.');
     for(const a of data.attributes.filter(a=>+a.defaultable&&!+a.risky&&!+a.readonly)){
      const opts=a.options.length?Object.fromEntries([['','Keine Vorgabe'],...a.options.map(x=>[x,x])]):null;
      const val=savedAttrs()[a.name]??'';
      const field=input(list,a.name,'',opts,val);field.dataset.attr=a.name;
      field.parentElement.dataset.key=a.name;
      if(opts&&val!==''&&field.value!==String(val)){field.add(new Option(val,val));field.value=val}
      if(!opts)field.placeholder='Keine Vorgabe';
     }
     prefs.render();prefSave.disabled=false;return data;
    })().catch(e=>{catalogTask=null;throw e});
    return catalogTask;
   }
   defs.addEventListener('toggle',()=>{if(defs.open&&defs.isConnected)loadSettings().catch(()=>note('Vorgaben konnten nicht geladen werden. Bitte neu laden.'))});
   for(const event of ['input','change'])defs.addEventListener(event,e=>{
    if(e.target.matches('[data-attr],[name=inherit]')){paintDefaults();invalidateDraft()}
   });
   const more=el(defs,'details');el(more,'summary','Weitere Optionen');
   tool(more,'Modulvorgaben laden',async()=>{
    if(edited.has(defs)&&!await ask('Vorgabefelder durch Modulwerte ersetzen? Die Änderung bleibt bis zum Speichern ein Entwurf.'))return 'Abgebrochen';
    await loadSettings();const preset=await cmd(get+' presets');
    if(!preset||!Object.hasOwn(preset,'MSwitch_Help'))return 'Modulvorgaben nicht verfügbar.';
    resetFields(preset);return 'Modulwerte geladen.';
   });
   actionBtn(more,'MSw Global neu laden',reloadAll);
   const diag=group('NOTIFYDEV');
   el(diag,'p','Gleicht die Eventquellen aktiver MSwitch-Geräte mit ihrer Konfiguration ab. Gespeicherte Trigger bleiben unverändert.');
   const audit=async repair=>{
    if(repair&&!await ask('Triggerregistrierungen prüfen und bei Bedarf reparieren?'))return 'Abgebrochen';
    const r=await cmd(repair?set+'repairJson confirm':get+' checkJson');
    if(!r.count||!r.groups)return r.error||String(r);
    const c=r.count,n=+c.ok + +c.fixed + +c.diff + +c.warn;
    report.replaceChildren();el(report,'small','Prüfung abgeschlossen · '+r.stamp);
    el(report,'div',(n+Number(c.skip))+' MSwitch-Geräte · '+n+' geprüft');
    el(report,'div',c.ok+' korrekt · Korrigiert '+c.fixed+' · Abweichungen '+c.diff+' · Hinweise '+c.warn);
    if(n&&!+c.diff&&!+c.warn&&!+c.fixed)el(report,'p','Keine Reparatur erforderlich.');
    for(const [key,name] of Object.entries({fixed:'Korrigiert',diff:'Abweichungen',warn:'Hinweise',direct:'Mit fester Eventquelle',all:'Modus all_events',none:'Ohne Ereignistrigger',disabled:'Deaktiviert',dummy:'Dummy',config:'Konfigurationsgerät',safe:'Schutzmodus',pause:'Diagnosepause',wizard:'Assistent'})){
     if(key==='disabled'&&+c.skip)el(report,'strong','Ausgenommen ('+c.skip+')');
     const entries=r.groups[key];if(!entries?.length)continue;
     const item=el(report,'details');el(item,'summary',name+' ('+entries.length+')');item.open=['fixed','diff','warn'].includes(key);
     const ul=el(item,'ul');
     entries.forEach((text,i)=>{const li=el(ul,'li',text),src=r.sources?.[key]?.[i];if(src)el(li,'div','Eventquelle · '+(src.registered||'keine')+(+src.all?' · Filter '+(src.whitelist||'unbegrenzt'):''))});
    }
    return '';
   };
   tool(diag,'Triggerregistrierungen prüfen und reparieren',()=>audit(true));
   tool(diag,'Nur prüfen',()=>audit(false));
   const report=el(diag,'div');

   const level=group('Level 8 · Gesamttest');
   const setup=el(level,'div');setup.className='msw-test-setup';
   const scanLabel=el(setup,'label');scanLabel.className='msw-scan-toggle';
   const scanOnly=el(scanLabel,'input');scanOnly.type='checkbox';scanLabel.append('Nur Geräteprüfung');
   const runtime=el(setup,'label');runtime.className='msw-runtime-field';
   el(runtime,'span','Anschließende Laufzeitprüfung');
   const sec=el(runtime,'input');sec.type='number';sec.inputMode='numeric';sec.required=true;
   sec.min=100;sec.max=86400;sec.step=1;sec.value='100';sec.title='100 – 86400 s';
   el(runtime,'span','Sekunden');
   scanOnly.onchange=()=>{sec.disabled=scanOnly.checked||scanOnly.disabled};
   level.classList.add('c2batch');
   const panel=el(level,'div');
   panel.style.cssText='margin:10px 0;padding:12px;border:1px solid currentColor;border-radius:8px;overflow-wrap:anywhere;line-height:1.45';
   const headline=el(panel,'strong','Status wird geladen …');
   headline.setAttribute('role','status');
   const detail=el(panel,'div'),meter=el(panel,'progress'),stats=el(panel,'div');
   meter.style.cssText='display:none;width:100%;height:13px;margin:6px 0;accent-color:currentColor';
   stats.style.fontSize='0.92em';
   function actionButton(label,action){
    const b=el(level,'button',label);b.type='button';b.disabled=true;b.onclick=action;
    b.style.cssText='width:100%;min-height:44px;margin:5px 0;white-space:normal;font:inherit';
    return b;
   }
   const cancelTest=actionButton('Gesamttest abbrechen',()=>requestTest(true,false));
   cancelTest.style.cssText+=';display:none;background:#922d23;color:white;font-weight:600';
   const startTest=actionButton('Gesamttest starten',()=>requestTest(false,scanOnly.checked));
   startTest.style.cssText+=';background:#216a25;color:white;font-weight:600';
   setup.append(startTest);
   const result=el(level,'div');
   result.className='c2results';result.id='c2levelResults';
   let refreshTimer,refreshId=0;
   let rowBusy=false;
   const feedback=el(level,'div');feedback.setAttribute('role','status');
   async function rowAction(r,name,action,b){
    if(rowBusy||busy||pending||!b.isConnected||b.disabled)return;
    rowBusy=true;b.disabled=true;feedback.textContent='';

    try{
     const current=await cmd(get+' status');
     if(!b.isConnected||current.status!=='done'||current.runId!==r.runId)throw Error();
     if(action==='Fix'){
      const request=arg=>cmd('set '+name+' diag8BatchFix '+arg);
      const preview=async pick=>{
       const x=await request((pick?pick+'-':'')+'preview');
       if(x.status!=='preview'||x.device!==name)throw Error();
       return x;
      };
      const first=await preview(),menu=first.menu?.length?first.menu:[first.plan];
      menu.initial=first;
      const answer=await window.MSwitch_CompactFix(name,menu,x=>x.pick===first.plan.pick?first:preview(x.pick),true);
      if(!answer||!b.isConnected)return;
      const data=answer.data;
      const x=await request(data.plan.pick+'-'+(answer.reject?'reject '+data.proof:answer.op));
      if(answer.reject?x.status!=='rejected':x.status!=='applied'||x.device!==name)throw Error();
      feedback.textContent=name+(answer.reject?' · Vorschlag abgelehnt':' · Korrektur übernommen');
     }else{
      let command=set+'diag8Batch'+action+' '+name+' '+r.runId;
      if(action==='Delete'){
       const prep=await cmd(command+' prepare');
       if(!/^[a-f0-9]{64}$/.test(prep.proof))throw Error();
       if(!b.isConnected||!await ask('Das Gerät „'+name+'“ vollständig aus FHEM löschen? Dadurch geht seine Konfiguration verloren.')||!b.isConnected)return;
       command+=' confirm '+prep.proof+' '+name;
      }
      const x=await cmd(command);
      if(!Number(x.ok)||x.device!==name)throw Error();
      feedback.textContent=name+' · '+({Delete:'gelöscht',Enable:'aktiviert',Disable:'deaktiviert'})[action];
     }

    }catch{feedback.textContent=name+' · Aktion nicht bestätigt. Bitte Gerätestatus prüfen.'}
    finally{
     try{if(result.isConnected)await refreshLevel()}catch{feedback.textContent+=' Status konnte nicht aktualisiert werden.'}
     rowBusy=false;b.disabled=false;
     if(feedback.textContent&&feedback.isConnected)feedback.scrollIntoView({block:'nearest'});
    }
   }
   function renderLevel(r){
    const same=result.dataset.run===(r.runId||'');
    const expanded=new Set(same?Array.from(result.querySelectorAll('details[open]'),e=>e.dataset.key):[]);
    result.dataset.run=r.runId||'';
    const rows=Object.entries(r.rows);
    const order=['error','warning','notice','ok'];
    const titles={error:'Fehler',warning:'Warnungen',notice:'Hinweise',pending:'Noch zu prüfen',ok:'OK'};
    const groups=new Map();
    for(const [name,state] of rows){
     const key=+r.safeHits?.[name]?'error':state==='warn'?'warning':state;
     if(!groups.has(key))groups.set(key,[]);
     groups.get(key).push(name);
    }
    const root=document.createDocumentFragment();

    function branch(parent,key,title,build){
     const box=el(parent,'details');box.dataset.key=key;el(box,'summary',title);
     let ready=false;
     const fill=()=>{if(box.open&&!ready){ready=true;build(box)}};
     box.ontoggle=fill;
     if(expanded.has(key)){box.open=true;fill()}
     return box;
    }
    const rank=k=>order.includes(k)?order.indexOf(k):2;
    for(const key of [...groups.keys()].sort((a,b)=>rank(a)-rank(b))){
     const names=groups.get(key);
     const group=branch(root,'g:'+key,(titles[key]||key)+' ('+names.length+')',g=>{
      for(const name of names.sort((a,b)=>a.localeCompare(b,'de',{numeric:true}))){
       const meta=r.analysis?.[name]||{};
       const hit=Number(r.safeHits?.[name]||0);
       const label=hit?' · Safemode '+(hit===3?'1 und 2':hit):'';
       const line=branch(g,'d:'+name,name+label+(+meta.disabled?' · deaktiviert':''),item=>{
        const body=el(item,'div');body.className='c2detail';
        const link=el(body,'a','Gerät öffnen ↗');link.target='_blank';link.rel='noopener';link.href=location.pathname+'?detail='+encodeURIComponent(name);
        for(const issue of meta.issues||[]){
         const block=el(body,'div');
         el(block,'strong',[issue.severity,issue.code,issue.where].filter(Boolean).join(' · '));
         if(issue.cause)el(block,'div',issue.cause);
         if(issue.tip)el(block,'div',issue.tip);
        }
        for(const kind of ['errors','warnings'])for(const x of meta[kind]||[])el(body,'div',String(x));
        if(meta.notes?.length)branch(body,'n:'+name,'Hinweise ('+meta.notes.length+')',part=>{
         const list=el(part,'ul');for(const text of meta.notes)el(list,'li',text);
        });
       });
       line.className='c2device';
       if(+meta.repairs>0&&meta.options?.length){
        const opts=meta.options,first=opts[0],limited=+meta.limited||opts.length<+meta.repairs;
        const group=!limited&&first.field==='group'&&opts.every(x=>x.field==='group'&&x.branch===first.branch);
        branch(g,'options:'+name,'Korrekturvorschläge ('+meta.repairs+(+meta.limited?'+':'')+')'+(group?' · '+first.branch:''),box=>{
         const list=el(box,'div');list.className='c2detail';list.style.overflowWrap='anywhere';
         const labels={GRUPPE_UNGENUTZT:'Ungenutzte Gruppe',ZWEIG_ID_FEHLT:'Fehlende Zweig-ID',DEVICE_FEHLT:'Fehlendes Gerät'};
         for(const x of opts){
          const p=el(list,'p');
          if(x.number)el(p,'strong',x.number+' ');
          el(p,'span',[group?'':x.branch,x.member,x.cmd?'CMD'+x.cmd:'',labels[x.code]||x.code||(x.field==='target'?'Zielgerät':x.field)].filter(Boolean).join(' · '));
          if(!['target','group'].includes(x.field)&&(x.before||x.after))el(p,'div',[x.before,x.after].filter(Boolean).join(' → '));
         }
         if(limited)el(list,'small','Die Vorschau enthält nur einen Teil der Vorschläge.');
        });
       }
       if(r.status==='done'&&r.runId&&name!=='MSwitch_Config'&&/^[\w.-]+$/.test(name)){
        const bar=el(g,'div');bar.className='c2reportActions';bar.style.margin='0 0 7px';
        const add=(label,action)=>{
         const b=el(bar,'button',label);b.type='button';
         b.style.cssText='width:auto;min-width:0;flex:0 1 auto;padding:5px 9px;min-height:40px;font-size:14px;line-height:1.25;margin:0';
         if(action==='Delete')b.style.color='#982c22';
         b.setAttribute('aria-label',label+' · '+name);
         b.onclick=()=>rowAction(r,name,action,b);
        };
        add(+meta.disabled?'Aktivieren':'Deaktivieren',+meta.disabled?'Enable':'Disable');
        if(['error','warning'].includes(key)||+meta.disabled)add('Löschen','Delete');
        if(['error','warning'].includes(key)||+meta.disabled||+meta.repairs>0){
         const a=el(bar,'a','Öffnen ↗');a.target='_blank';a.rel='noopener';a.style.cssText='align-self:center;font-size:14px';a.href=location.pathname+'?detail='+encodeURIComponent(name)+'&mswDiag7=1';
        }
        if(+meta.repairs>0)add('Autokorrektur ('+meta.repairs+(+meta.limited?'+':'')+')','Fix');
       }
      }
     });
     group.dataset.state=key;
    }
    result.replaceChildren(root);
   }
   let activeRun='',changing=false;
   const visible=()=>level.isConnected&&level.open&&!level.hidden;
   function batchClock(seconds){
    const v=Math.max(0,Math.round(Number(seconds)||0));
    return [ ...(v>=3600?[Math.floor(v/3600)]:[]),Math.floor(v/60)%60,v%60 ].map(x=>String(x).padStart(2,'0')).join(':');
   }
   function batchStamp(ts){return new Date(+ts*1000).toLocaleString('de-DE',{day:'2-digit',month:'2-digit',hour:'2-digit',minute:'2-digit',second:'2-digit'})}
   function controls(blocked){
    startTest.disabled=scanOnly.disabled=blocked||!!activeRun;
    sec.disabled=scanOnly.disabled||scanOnly.checked;
    cancelTest.style.display=activeRun?'block':'none';
    cancelTest.disabled=changing||!activeRun;
    checkTest.disabled=changing;
   }
   function show(title,description='',info='',color='inherit',value=null,max=1){
    headline.textContent=title;detail.textContent=description;stats.textContent=info;
    panel.style.color=color;
    meter.style.display=value===null?'none':'block';
    meter.max=Math.max(1,+max||1);meter.value=Math.max(0,+value||0);
    meter.setAttribute('aria-label',title);
   }
   function displayBatch(r){
    if(!r||!['running','done','aborted','idle','locked'].includes(r.status))throw Error();
    const running=r.status==='running',scan=+r.scanOnly===1;
    activeRun=running?r.runId:'';
    if(running)scanOnly.checked=scan;
    controls(r.status==='locked'||changing);
    eraseBatch.disabled=!r.runId||!['done','aborted'].includes(r.status);
    if(result.dataset.run!==r.runId||running)result.replaceChildren();
    if(r.runId)result.dataset.run=r.runId;else delete result.dataset.run;
    if(r.status==='idle'){show('Bereit für einen Test');return}
    if(r.status==='locked'){show('Andere Diagnose aktiv','Status nach deren Ende aktualisieren.');return}
    const total=+r.total||Object.keys(r.rows||{}).length;
    const start=+r.started?'Start '+batchStamp(r.started):'';
    const count=r.events==null?'':Number(r.events)+' verarbeitete Ereignisse';
    if(running){
     feedback.textContent='';
     if(!scan&&+r.duration)sec.value=String(r.duration);
     if(r.phase==='observe'){
      const left=Math.max(0,+r.remaining||0);
      show(left?'Laufzeitüberwachung aktiv':'Auswertung läuft','Restzeit '+batchClock(left)+' von '+batchClock(r.duration),
       [total+' Geräte',count,start].filter(Boolean).join(' · '),'#186331',+r.duration-left,r.duration);
     }else{
      const checked=+r.checked||0;
      show('Geräteprüfung läuft',checked+' von '+total+' geprüft',
       r.current?'Nächstes Gerät · '+r.current:'Geräteprüfung wird abgeschlossen','#895000',checked,total);
     }
     return;
    }
    const safeCount=Object.keys(r.safeHits||{}).length;
    const stopped=r.status==='aborted';
    const title=scan?'Geräteprüfung':'Gesamttest';
    const timing=[start,+r.finished?'Ende '+batchStamp(r.finished):'',r.elapsed!=null?'Gesamtdauer '+batchClock(r.elapsed):''];
    if(!scan&&r.observed!=null)timing.push('Beobachtung '+batchClock(r.observed),count);
    show(title+(stopped?' abgebrochen':' abgeschlossen'),(stopped&&r.checked!=null?r.checked+' von '+total+' geprüft':total+' Geräte')+
      (safeCount?' · Safemode ausgelöst bei '+safeCount+(safeCount===1?' Gerät':' Geräten'):''),
     timing.filter(Boolean).join(' · '),stopped?'#895000':'#186331');
    if(r.rows)renderLevel(r);
   }
   async function refreshLevel(compact=false){
    clearTimeout(refreshTimer);
    const seq=++refreshId;
    try{
     const r=await cmd(get+(compact?' progress':' status'));
     if(seq!==refreshId||!visible())return;
     displayBatch(r);
     if(activeRun)refreshTimer=setTimeout(()=>{if(visible())refreshLevel(true)},r.phase==='observe'?1000:450);
    }catch{
     if(seq!==refreshId||!visible())return;
     controls(true);eraseBatch.disabled=true;
     show('Status nicht bestätigt','Bitte Teststatus aktualisieren.','','#922d23');
    }
   }
   async function requestTest(abort,scan){
    if(busy||pending||changing||rowBusy||abort!==!!activeRun)return;
    if(!abort&&!scan&&!sec.reportValidity())return;
    const id=activeRun;
    if(!scan&&!await ask(abort?'Laufenden Test abbrechen?':'Der Test kann die Bedienung und Konfiguration vorübergehend sperren. Starten?'))return;
    if(!visible()||id!==activeRun||changing)return;
    changing=true;busy=true;clearTimeout(refreshTimer);++refreshId;controls(true);
    eraseBatch.disabled=true;feedback.textContent='';result.replaceChildren();
    show(abort?'Abbruch wird bestätigt …':'Test wird gestartet …');
    let reply;
    try{reply=await cmd(set+(abort?'abort '+id:'diag '+(scan?'scan':sec.value)))}
    catch{reply={error:'Keine Bestätigung erhalten.'}}
    finally{busy=false;changing=false}
    if(!visible())return;
    if(reply?.status==='running'&&reply.runId){
     displayBatch(reply);
    }
    await refreshLevel(true);
    if(reply?.error&&!activeRun)feedback.textContent=String(reply.error);
   }
   const checkTest=actionButton('Teststatus und Ergebnisse',()=>{feedback.textContent='';refreshLevel()});
   level.addEventListener('toggle',()=>{
    if(visible()){if(!changing)refreshLevel()}
    else {clearTimeout(refreshTimer);++refreshId}
   });
   function emptyBatch(){
    ++refreshId;clearTimeout(refreshTimer);feedback.textContent='';displayBatch({status:'idle'});
   }
   const eraseBatch=el(level,'button','Alle Ergebnisse des Gesamttests löschen');
   eraseBatch.type='button';eraseBatch.disabled=true;
   eraseBatch.style.cssText='width:100%;min-height:46px;margin:6px 0;white-space:normal;font:inherit;color:#982c22';
   eraseBatch.onclick=async()=>{
    const id=result.dataset.run;
    if(!id||busy||pending||rowBusy||eraseBatch.disabled)return;
    busy=true;eraseBatch.disabled=true;
    try{
     if(!await ask('Alle Geräteergebnisse des angezeigten Level-8-Gesamttests aus Speicher und Ansicht löschen? Einzeltests und Regressionstest bleiben erhalten.'))return;
     if(!level.isConnected||result.dataset.run!==id)return;
     const reply=await cmd(set+'clearBatch '+id+' confirm');
     if(!Number(reply.ok)||reply.runId!==id)throw Error();
     if(result.dataset.run===id){emptyBatch();feedback.textContent='Ergebnisse des Gesamttests gelöscht.'}
    }catch{feedback.textContent='Löschen nicht bestätigt. Bitte Teststatus aktualisieren.'}
    finally{busy=false;if(result.dataset.run===id)eraseBatch.disabled=false}
   };

   const api=async(action,values={},read=false)=>{
    const x=await cmd((read?get+' ':set)+'tools_'+hex({action,...values}));
    if(!x||typeof x!=='object'||x.error)throw new Error(x?.error||'Anfrage nicht bestätigt');
    return x;
   };
   const showError=e=>e.message==='Failed to fetch'?'Antwort fehlt. Bitte Zustand prüfen.':e.message.slice(0,200);
   const op=(g,label,fn)=>tool(g,label,async()=>{try{return await fn()}catch(e){return showError(e)}});
   const fileSelect=(g,accept)=>{const f=el(g,'input');f.type='file';f.accept=accept;f.style.cssText='width:100%;margin:10px 0';return f};
   const download=(name,text)=>{const a=el(d,'a');a.download=name;a.href=URL.createObjectURL(new Blob([text],{type:'text/plain'}));a.click();a.remove();setTimeout(()=>URL.revokeObjectURL(a.href),10000)};
   const random=()=>Array.from(crypto.getRandomValues(new Uint8Array(16)),b=>b.toString(16).padStart(2,'0')).join('');
   const choose=(s,items)=>{s.replaceChildren(new Option('Bitte auswählen',''));for(const n of items)s.add(new Option(n,n))};
   const access=()=>import(location.pathname.replace(/\/$/,'')+'/pgm2/MSwitch_Diagnose.js?v=20270102b8036&c2='+encodeURIComponent(dev));
   const pauseCard=group('Trigger vorübergehend pausieren');
   pauseCard.classList.add('c2pause');
   {
   el(pauseCard,'p','Pausiert den Ereignisempfang bis zur Freigabe oder zum nächsten FHEM-Neustart. Timer, Verzögerungen und direkte Schaltbefehle bleiben aktiv.');
   const area=el(pauseCard,'div');area.className='pauseArea';
   const scopeLabel=el(area,'label','Geltungsbereich');
   const scope=el(scopeLabel,'select');
   for(const [key,text] of [['only','Ausgewählte Geräte'],['except','Alle außer den ausgewählten Geräten'],['all','Alle Geräte']])scope.add(new Option(text,key));
   const pickLabel=el(area,'label','Gerät hinzufügen');
   const picker=el(pickLabel,'select');
   const tags=el(pauseCard,'div');tags.className='pauseTags';
   const preview=el(pauseCard,'div');preview.setAttribute('aria-live','polite');
   const actions=el(pauseCard,'div');actions.className='pauseActions';
   const pause=el(actions,'button','Trigger deaktivieren'),resume=el(actions,'button','Trigger aktivieren'),refresh=el(actions,'button','Aktualisieren');
   for(const b of [pause,resume,refresh])b.type='button';
   const notePause=el(pauseCard,'div');notePause.setAttribute('role','status');
   const pausedList=el(pauseCard,'details'),summary=el(pausedList,'summary'),pausedNames=el(pausedList,'div');
   const picked=new Set();
   let inventory=null,working=false;
   const targets=()=>!inventory||scope.value!=='all'&&!picked.size?[]:inventory.items.filter(x=>scope.value==='all'||(scope.value==='only')===picked.has(x.name));
   function renderPause(){
    const items=inventory?.items||[],paused=items.filter(x=>+x.paused);
    const all=scope.value==='all';
    pickLabel.hidden=tags.hidden=all;
    picker.replaceChildren(new Option('Gerät auswählen …',''));
    tags.replaceChildren();pausedNames.replaceChildren();
    for(const x of items){
     const opt=new Option(x.name+(+x.paused?' · pausiert':'')+(+x.safe?' · Safemode':'')+(+x.disabled?' · deaktiviert':''),x.name);
     opt.disabled=picked.has(x.name);picker.add(opt);
     if(picked.has(x.name)){
      const tag=el(tags,'button',x.name+' ×');tag.type='button';tag.disabled=working;
      tag.setAttribute('aria-label',x.name+' aus Auswahl entfernen');
      tag.onclick=()=>{picked.delete(x.name);renderPause()};
     }
    }
    for(const x of paused){
     const a=el(pausedNames,'a',x.name);a.href=location.pathname+'?detail='+encodeURIComponent(x.name);a.target='_blank';a.rel='noopener';
    }
    summary.textContent='Manuell pausiert · '+paused.length+' von '+items.length;
    pausedList.hidden=!paused.length;
    const batch=targets(),count=batch.filter(x=>+x.paused).length;
    preview.textContent=!inventory?'Geräteliste wird geladen …':!all&&!picked.size?
     (scope.value==='except'?'Wähle die Geräte, die weiter Ereignisse empfangen sollen.':'Wähle ein oder mehrere Geräte aus.'):
     batch.length+' von '+items.length+' Geräten im Bereich · davon '+count+' manuell pausiert';
    pause.disabled=working||batch.length===count;
    resume.disabled=working||count===0;
    scope.disabled=picker.disabled=working||!inventory;
    refresh.disabled=working;
   }
   scope.onchange=()=>{notePause.textContent='';renderPause()};
   picker.onchange=()=>{if(picker.value)picked.add(picker.value);notePause.textContent='';renderPause()};
   async function changePause(arg){
    if(working||pending)return;
    const names=scope.value==='all'?[]:[...picked];
    const change=arg==='pause',batch=targets().filter(x=>!!+x.paused!==change);
    if(arg){
     if(!batch.length||busy)return;
     const text=(change?'Trigger deaktivieren':'Diagnosepause aufheben')+' für '+batch.length+' Gerät(e)? '+
      (scope.value==='except'?'Ausgenommen: '+names.join(', '):scope.value==='all'?'Bereich: alle MSwitch-Geräte.':names.join(', '))+
      ' Safe-Mode und disable bleiben unverändert.';
     if(!await ask(text))return;
    }
    working=true;renderPause();notePause.textContent='';
    try{
     const reply=arg?await api('triggerPause',{arg,scope:scope.value,selected:names,proof:inventory.proof}):await api('triggerList',{},true);
     inventory=reply;
     for(const name of picked)if(!reply.items.some(x=>x.name===name))picked.delete(name);
     if(arg)notePause.textContent='Geändert: '+reply.changed+' · '+(change?'Diagnosepause aktiv.':'Manuelle Pause aufgehoben. Andere Sperren bleiben bestehen.');
    }catch(e){inventory=null;notePause.textContent=showError(e)+' Bitte aktualisieren.'}
    finally{working=false;renderPause();if(!inventory)preview.textContent='Geräteliste nicht verfügbar.'}
   }
   pause.onclick=()=>changePause('pause');resume.onclick=()=>changePause('resume');refresh.onclick=()=>changePause();
   pauseCard.addEventListener('toggle',()=>{if(pauseCard.open&&!pauseCard.hidden)changePause()});
   renderPause();
   }
   const labels=()=>cmd(get+' labels');
   const once=(g,fn)=>{
    let ready=false;
    const err=el(g,'div');g.querySelector('summary').after(err);
    g.addEventListener('toggle',async()=>{
     if(ready||!g.open||!g.isConnected)return;ready=true;err.textContent='Lade …';
     try{await fn();err.textContent=''}catch(e){ready=false;err.textContent=showError(e)}
    });
   };
   const upload=node('file'),files=node('bselect'),members=node('extractbselect'),delList=node('delfiles'),agree=node('secdel');
   upload.accept='.txt';
   const updateDelete=()=>{node('delbutton').disabled=busy||!agree.checked||!delList.selectedOptions.length};
   agree.onchange=updateDelete;delList.onchange=()=>{agree.checked=false;updateDelete()};
   const fileNote=el(files.closest('.msw-service-field'),'div');fileNote.setAttribute('role','status');
   let revision=0,loaded=false,listRevision=0;
function mswBackupInfo(name) {
    var m = /^MSwitch_Full_(\d{1,2})(\d{2})(\d{4})_(\d{2})(\d{2})(\d{2})\.txt$/.exec(name);
    if (!m) {
        const upload=/^MSwitch_Upload_(\d{2})(\d{2})(\d{4})_(\d{2})(\d{2})(\d{2})(?:_([0-9a-f]{8}))?\.txt$/i.exec(name);
        if(upload){
            const [,d,mo,y,h,mi,sec,tag]=upload;
            return {key:y+mo+d+h+mi+sec,label:d+'.'+mo+'.'+y+' - '+h+':'+mi+':'+sec+' | Upload'+(tag?' '+tag:'')};
        }
        const item=/^(Level8\/)?MSwitch_Device_(.+?)(?:~(\d{4})-(\d{2})-(\d{2})_(\d{2})-(\d{2})-(\d{2})(?:_(\d+))?)?\.txt$/.exec(name);
        if(!item)return {key:'',label:name};
        const [,level,device,y,mo,d,h,mi,sec,seq]=item;
        const stamp=y?d+'.'+mo+'.'+y+' - '+h+':'+mi+':'+sec+(seq?' #'+seq:'')+' | ':'';
        return {key:y?y+mo+d+h+mi+sec:'',label:stamp+(level?'Level 8 · ':'Device · ')+device};
    }
    var day = ('0'+m[1]).slice(-2);
    return {key:m[3]+m[2]+day+m[4]+m[5]+m[6],
        label:day+'.'+m[2]+'.'+m[3]+' - '+m[4]+':'+m[5]+':'+m[6]+' | Full Backup'};
}
function mswBackupCompare(a,b) {
    var x=mswBackupInfo(a).key, y=mswBackupInfo(b).key;
    return x===y ? a.localeCompare(b) : (x>y ? -1 : 1);
}

   const deviceSort=new Intl.Collator('de',{numeric:true,sensitivity:'base'});
   const backupOption=file=>{
    const opt=new Option(mswBackupInfo(file).label,file);opt.title=file;return opt;
   };
   const forgetFile=file=>{
    ++listRevision;
    if(files.value===file){
     files.value='';++revision;members.replaceChildren();edit.hidden=true;editor.value='';fileNote.textContent='';
    }
    for(const select of [files,delList]){
     for(const option of Array.from(select.options))if(option.value===file)option.remove();
    }
    for(const group of files.querySelectorAll('optgroup'))if(!group.children.length)group.remove();
    updateDelete();
   };
   const populate=async(removed=[])=>{
    const seq=++listRevision;
    const r=await api('uploads',{},true);
    if(seq!==listRevision)return;
    const sorted=r.files.filter(file=>!removed.includes(file)).sort((a,b)=>Number(a.includes('MSwitch_Device_'))-Number(b.includes('MSwitch_Device_'))||mswBackupCompare(a,b));
    ++revision;edit.hidden=true;editor.value='';fileNote.textContent='';choose(files,[]);delList.replaceChildren();agree.checked=false;members.replaceChildren();
    const groups=new Map();
    for(const file of sorted){
     const key=file.includes('MSwitch_Device_')?'Devicebackups':file.startsWith('MSwitch_Upload_')?'Hochgeladene Sicherungen':'Fullbackups';
     if(!groups.has(key)){const group=el(files,'optgroup');group.label=key;groups.set(key,group)}
     groups.get(key).append(backupOption(file));const entry=backupOption(file);
     entry.dataset.proof=r.eraseProofs?.[file]||'';delList.add(entry);
    }
    updateDelete();loaded=true;
   };
   const showMembers=async()=>{
    const rev=++revision,file=files.value;
    members.replaceChildren();edit.hidden=true;editor.value='';fileNote.textContent='';
    if(!file)return;
    try{
     const r=await api('inspect',{file},true);
     if(rev===revision&&file===files.value){
      choose(members,r.members.slice().sort(deviceSort.compare));
      if(r.format==='full')fileNote.textContent=r.globalConfig==='available'?'MSw Global enthalten · Übernahme beim Restore optional.':r.globalConfig==='invalid'?'Globale Einstellungen beschädigt. Nur Geräte wiederherstellbar.':'Nur Geräte · keine globalen Einstellungen enthalten.';
     }
    }catch(e){if(rev===revision)fileNote.textContent=showError(e)}
   };
   files.onchange=showMembers;
   bind(startBackup,async()=>{
    const msg=await cmd(set+'backup confirm');
    await populate();return typeof msg==='string'?msg:msg.error;
   });
   const uploadBackup=async(file,restoreNow=false)=>{
    if(!file||file.size>8388608)return 'Bitte eine Sicherung bis 8 MiB auswählen.';
    const content=(await file.text()).trim();
    if(!/^[a-f0-9]+$/i.test(content)||content.length%2)return 'Kein gültiges HEX-Format.';
    const id=random();let offset=0,result;
    while(offset<content.length){
     const arg=content.slice(offset,offset+16000);result=await api('chunk',{id,arg,proof:String(offset),final:offset+arg.length===content.length?1:0});
     offset+=arg.length;if(+result.offset!==offset)throw Error('Block nicht bestätigt.');
    }
    await populate();files.value=result.file;await showMembers();
    if(restoreNow){
     const x=await api('inspect',{file:result.file},true);
     if(!x.members.length)throw Error('Keine Geräte gefunden');
     return restoreBackup(result.file,'');
    }
    return 'Hochgeladen · '+result.file;
   };
   bind(node('msw-loadbackup-local'),()=>uploadBackup(upload.files[0],true));
   bind(node('uploadbackup'),()=>uploadBackup(upload.files[0]));
   const restoreBackup=async(file,id)=>{
    const r=await api('inspect',{file,id},true);
    const choice=!id&&r.globalConfig==='available'?{checked:false}:null;
    if(!await ask('Nur vertrauenswürdige Sicherungen verwenden. '+file+' · '+(id||r.members.length+' Geräte')+' jetzt wiederherstellen? Gleichnamige Geräte werden überschrieben. Bei einer kompletten Wiederherstellung kann bis zum Speichern und Neustart von FHEM die Automatisierung ausfallen. '+(r.globalConfig==='invalid'?'Globale Einstellungen beschädigt. Nur Geräte werden übernommen.':'Ohne Auswahl bleibt MSw Global unverändert.'),choice))return 'Abgebrochen';
    const z=await api('restore',{file,id,proof:r.proof,withGlobal:choice?.checked?1:0});
    return 'Import gestartet · '+z.count+' Geräte. Fortschritt und Fehler im FHEM-Protokoll prüfen.'+(z.before?' Sicherung vorher · '+z.before:'');
   };
   bind(node('loadbackup'),()=>files.value?restoreBackup(files.value,''):'Bitte eine Datei auswählen.');
   bind(node('loadbackup1'),async()=>{
    const file=files.value;if(!file)return 'Bitte eine Datei auswählen.';
    const x=await api('extract',{file},true);download(file.split('/').pop(),x.hex);return 'Download gestartet';
   });
   const deletion=el(removeDevices.closest('.msw-service-body'),'div');deletion.hidden=true;
   let removalPlan;
   const removeInfo=el(deletion,'p');
   removeDevices.onclick=async()=>{
    if(busy||pending)return;
    deletion.hidden=!deletion.hidden;typed.value='';removalPlan=null;
    if(deletion.hidden)return;
    removeInfo.textContent='Geräte werden ermittelt …';typed.disabled=true;removeDevices.disabled=true;
    try{
     const plan=await api('inventory',{},true);
     removeInfo.textContent=plan.devices.length+' Geräte werden nach erfolgreicher Sicherung gelöscht.';
     removalPlan=plan;typed.disabled=false;typed.focus({preventScroll:true});
    }catch(e){removeInfo.textContent=showError(e)}
    finally{removeDevices.disabled=false}
   };
   el(deletion,'p','Entfernt alle regulären MSwitch-Geräte. Das alte Config-Device bleibt bestehen. Zur Wiederherstellung ohne Geräte den ausgegebenen FHEM-Befehl verwenden.');
   const typed=input(deletion,'Zur Bestätigung LOESCHEN eingeben','',null,'');
   op(deletion,'Sicherung prüfen und anschließend Geräte löschen',async()=>{
    if(!removalPlan||typed.value!=='LOESCHEN')return 'Bestätigung fehlt.';
    const plan=removalPlan;typed.value='';removalPlan=null;typed.disabled=true;removeInfo.textContent='Für eine weitere Prüfung den Bereich erneut öffnen.';
    const x=await api('remove',{proof:plan.proof,arg:'LOESCHEN'});
    return 'Sicherung · '+x.file+'\nVerblieben · '+x.remaining.length+'\nFHEM-Befehl zur Prüfung vor einer Wiederherstellung\n'+x.command;
   });
   const swap=group('Devicetausch');
   const orig=input(swap,'Bisheriges Gerät','',{},''),dest=input(swap,'Neues Gerät','',{},'');
   once(swap,async()=>{const i=await api('inventory',{},true);choose(orig,i.sources);choose(dest,i.sources)});
   const missing=input(swap,'Alternativ bisheriger Name eines entfernten Geräts','',null,'');
   missing.oninput=()=>{preview=null;orig.disabled=!!missing.value.trim()};
   el(swap,'p','Diese systemlastige Funktion kann einige Zeit in Anspruch nehmen.');
   let preview=null;
   orig.onchange=dest.onchange=()=>{preview=null};
   op(swap,'Betroffene Verweise anzeigen',async()=>{
    const id=missing.value.trim()||orig.value,arg=dest.value;
    if(!id||!arg||id===arg)return 'Zwei unterschiedliche Geräte auswählen.';
    const r=await api('preview',{id,arg},true);preview={id,arg,proof:r.proof,count:r.changes.length};
    return r.changes.map(x=>x.join(' · ')).join('\n')||'Keine Verweise gefunden.';
   });
   op(swap,'Device austauschen',async()=>{
    const p=preview;
    if(!p?.count||p.id!==(missing.value.trim()||orig.value)||p.arg!==dest.value)return 'Bitte die Vorschau prüfen.';
    if(!await ask(p.id+' durch '+p.arg+' ersetzen? '+p.count+' Felder betroffen.'))return 'Abgebrochen';
    preview=null;const r=await api('swap',p);return r.changed+' Felder geändert · Sicherung '+r.before;
   });
   const learn=group('Lernen und Korrekturregeln');
   input(learn,'Lernen für Level 8','learn',onoff,v.values.learning?.mode||'off');
   input(learn,'Lernintensität','profile',{standard:'Standard',aggressive:'Aggressiv'},v.values.learning?.profile||'standard');
   input(learn,'Experimenteller Perl-Lernmodus','perl',onoff,v.values.learning?.perl||'off');
   el(learn,'p','Die drei Einstellungen gelten nach dem Speichern. Änderungen an einzelnen Regeln werden direkt übernommen.');
   const manage=async arg=>{
    if(arg.startsWith('perlmode '))throw Error('Perl-Lernmodus oben einstellen und speichern.');
    const r=await api('manage',{arg});if(+r.ok!==1)throw r;return r;
   };
   if(v.values.learning?.mode==='on'){
    const rules=el(learn,'details');el(rules,'summary','Regeln, Lernstatistik und Perl-Prüfung');const base=el(rules,'section');
    rules.c2Request=manage;
    const names={argument:'Befehlsargument',command:'Schaltbefehl',condition:'Bedingung',delay:'Verzögerung',reading:'Reading',reference:'Referenz',storage:'Speicherung',target:'Zielgerät',timer:'Zeitsteuerung'};
    const search=el(base,'input');search.type='search';search.placeholder='Regelnummer oder Name suchen';search.setAttribute('aria-label',search.placeholder);
    const count=el(base,'small'),grid=el(base,'div');
    const filterRules=()=>{
     const term=search.value.toLowerCase().trim();
     const key=/^r?\d+$/.test(term)?'r'+term.replace(/^r/,'').padStart(3,'0'):'';
     let shown=0;
     for(const g of grid.children){
      g.hidden=key?g.dataset.number!==key:!g.dataset.search.includes(term);
      if(!g.hidden)shown++;
     }
     count.textContent=shown+' von '+grid.childElementCount+' Regeln';
    };
    search.oninput=filterRules;
    const stats=async()=>{
      const x=await api('rules',{},true);
      const expanded=new Set(Array.from(grid.children).filter(g=>g.open).map(g=>g.dataset.id));
      grid.replaceChildren();
      for(const row of x.summary.rows){
       const g=el(grid,'details'),name=names[row.id]||row.label||row.id;
       const title=[row.number,name].filter(Boolean).join(' · ');
       const k=x.panel.helpKeys?.indexOf(row.id)??-1;
       const help=row.help?.trim()||x.panel.labels?.[k>=0?40+k:60]||'Keine Beschreibung hinterlegt.';
       g.dataset.id=row.id;g.dataset.number=(row.number||'').toLowerCase();
       g.dataset.search=(title+' '+row.id+' '+row.label).toLowerCase();
       const h=el(g,'summary',title+(+row.disabled?' · deaktiviert':''));
       const info=el(h,'button','ⓘ');info.type='button';info.setAttribute('aria-label','Informationen zu '+title);
       info.style.cssText='min-height:34px;min-width:34px;margin-left:6px;padding:0;vertical-align:middle;border:0;background:transparent;font-size:21px';
       const note=el(g,'div',help);note.style.cssText='padding:10px;border-inline-start:3px solid var(--msw-accent);background:var(--msw-soft);white-space:pre-wrap;line-height:1.5';
       info.onclick=e=>{e.preventDefault();e.stopPropagation();g.open=!g.open};
       g.open=expanded.has(row.id);
       info.setAttribute('aria-expanded',String(g.open));
       g.ontoggle=()=>info.setAttribute('aria-expanded',String(g.open));
       const status=+row.disabled?'Deaktiviert':+row.learnable&&+row.examples<2?'Lernphase':'Aktiv';
       el(g,'p',status+' · '+row.id+(+row.learnable?' · Bestätigte Beispiele '+row.examples+' / 2 · Ausstehend '+row.pending:''));
       el(g,'p','Angenommen '+row.accepted+' · Abgelehnt '+row.rejected+' · Erneut aufgetreten '+row.returned);
       for(const action of [+row.disabled?'enable':'disable','delete'])op(g,({enable:'Aktivieren',disable:'Deaktivieren',delete:'Lerndaten löschen'})[action],async()=>{
        if(!await ask(title+' · '+({enable:'Regel aktivieren?',disable:'Regel deaktivieren?',delete:'Lerndaten dieser Regel löschen?'})[action]))return 'Abgebrochen';
        const reply=await api('rule',{arg:action,id:row.id,proof:x.summary.revision});
        if(+reply.ok!==1)return 'Änderung nicht bestätigt.';
        await stats();return 'Übernommen';
       });
      }
      filterRules();
    };
    once(rules,async()=>{await stats();(await access()).attach(rules)});
    op(learn,'Lernregeln exportieren',async()=>{const x=await api('manage',{arg:'export'});download('MSwitch_Lernen.json',x.body);return 'Export bereit'});
    const ruleFile=fileSelect(learn,'.json');
    op(learn,'Lernregeln importieren',async()=>{
     const f=ruleFile.files[0];if(!f||f.size>80000)return 'JSON-Datei bis 80 kB wählen.';
     const x=JSON.parse(await f.text());if(!await ask('Geprüfte Lernregeln importieren?'))return 'Abgebrochen';
     const buf=hex(x),id=random().slice(0,24),rev=(await api('rules',{},true)).panel.revision;
     for(let i=0;i<buf.length;i+=1600)await api('manage',{arg:'chunk '+id+' '+buf.slice(i,i+1600)});
     const res=await api('manage',{arg:'import '+id+' '+rev});await stats();return res;
    });
   }
   const regression=group('Regressionstest und Testberichte');
   regression.classList.add('msw-reg');
   el(regression,'p','Die Verwaltung benötigt kein Hilfsgerät. Nur ein ausdrücklich gestarteter Regressionstest legt bei Bedarf seine temporären Prüfgeräte an.');
   const regHost=el(regression,'div');
   regression.c2Environment=get+' env';
   regression.c2DeleteReport=id=>cmd(set+'clearRegression '+id+' confirm');
   regression.c2Ask=ask;
   regression.c2Send=async command=>{
    if(command==='regressionPlan')return JSON.stringify(await api('plan',{},true));
    if(command.startsWith('set MSwitch_Test testList status')){
     const x=await cmd(command);return typeof x==='string'?x:JSON.stringify(x);
    }
    const start=command.match(/^regressionStart (.+) (existing|create)$/);
    if(start){const x=await api('test',{id:start[1],arg:start[2],proof:'test'});return x.message||''}
    const stop=command.match(/^set MSwitch_Test testStop (.+)$/);
    if(stop){await api('stop',{id:stop[1]});return ''}
    throw Error('Unbekannter Testbefehl');
   };
   once(regression,async()=>{
    regression.c2Labels=await labels();
    const ui=await access();
    const show=()=>{if(regression.open&&regression.isConnected)ui.openRegressionPanel(regression)};
    regression.addEventListener('toggle',show);show();
   });
   const viewer=group('Ablauf-Viewer und Supportberichte');
   viewer.dataset.mswViewer='1';
   once(viewer,async()=>{
    const l=await labels();
    for(const [k,i] of Object.entries({'viewer-state':972,'restriction-label':960,'public-label':1147,'public-import':1148,'support-import':1102,'support-error':1125,'support-log':1076,'viewer-allowed':972,'viewer-locked':971,labels:851,'flow-labels':927})){
     const span=el(viewer,'span',l['c'+i]);span.hidden=true;span.setAttribute('data-'+k,'');
    }
    el(viewer,'div');const ui=await access();
    viewer.addEventListener('toggle',()=>{if(viewer.open)ui.openViewerPanel(viewer)});
    await ui.openViewerPanel(viewer);
   });
   const isDeveloper=Number(v.developer)===1;
   const features=isDeveloper?group('Funktionsstatus · Nur für Entwickler'):document.createElement('details');
   if(isDeveloper)once(features,async()=>{
    const p=await api('policy',{},true);
    if(!+p.manager){
     const installed=await cmd(get+' features');
     if(installed.error)throw Error(installed.error);
     el(features,'p','Nur Ansicht. Zum Bearbeiten ist die private Verwaltungsfreigabe erforderlich.');
     for(const [name,value] of Object.entries(installed))el(features,'p',name+' · '+value);
     return;
    }
    el(features,'p','Änderungen werden als lokaler Entwurf gespeichert. Die installierte Version bleibt unverändert.');
    for(const row of p.features||[]){
     const g=el(features,'details'),[title,help]=(row.label||row.key).split('~');el(g,'summary',title);if(help)el(g,'p',help);
     const cb=el(g,'input');cb.type='checkbox';cb.checked=row.mode==='dev';cb.setAttribute('aria-label',title);
     g.append(' Nur für Entwickler · Installiert: '+(row.installedMode==='dev'?'Entwicklung':'freigegeben'));
     cb.onchange=async()=>{
      const next=cb.checked?'dev':'local';cb.disabled=true;
      try{
       if(!await ask(title+' · Entwurf ändern?')){cb.checked=row.mode==='dev';return}
       const out=await api('feature',{id:row.key,arg:row.mode,proof:'feature'});
       if(!+out.ok)throw Error('Stand geändert oder Zugriff gesperrt. Bitte neu laden.');
       row.mode=next;
      }catch(e){cb.checked=row.mode==='dev';note(showError(e))}
      finally{cb.disabled=false}
     };
    }
   });
   const version=group('Modulversion prüfen');
   const normal=group('Offizielle Version'),beta=group('Beta-Versionen');
   const updateKey='msw-c2-update:'+location.pathname;
   let current='',stable='',checking=false;
   const versionText=el(version,'p','Installierte Version wird ermittelt …');
   const stableText=el(normal,'strong','Offizielle Version wird ermittelt …');
   const stableNotes=el(normal,'p');
   const readVersion=async()=>{
    const r=await cmd(get+' info');
    if(!r.version)throw Error('Modulversion fehlt');
    current=r.version;versionText.textContent='Installiert · '+current;
   };
   const checkButton=el(version,'button','Version prüfen');checkButton.type='button';
   const updateNotice=el(version,'p');
   updateNotice.setAttribute('role','status');
   const pendingNotice=()=>{updateNotice.textContent='Aktualisierung noch nicht bestätigt. Bitte „Version prüfen“ wählen.'};
   if(localStorage.getItem(updateKey))pendingNotice();
   const verifyInstalled=(record,manual)=>{
    if(localStorage.getItem(updateKey)!==record)return false;
    let target='';
    if(record){
     if(record.startsWith('{')){
      try{target=JSON.parse(record).target}catch{}
      if(!target){pendingNotice();return false}
     }else{
      // Ältere Browserstände speicherten nur Kanal, ggf. Commit und Zeit.
      const hash=record.match(/\b[a-f0-9]{40}\b/i)?.[0];
      if(hash)target=releases.get(hash)?.number;
      if(!target&&!manual){pendingNotice();return false}
      if(!target&&hash){updateNotice.textContent='Installiert · '+current+' · Gewählter Beta-Stand nicht mehr in der Liste.';return false}
     }
     if(target&&current!==target){
      updateNotice.textContent='Erwartet · '+target+' · Aktiv · '+current+' · Bitte FHEM-Log und Neustart prüfen.';
      return false;
     }
     localStorage.removeItem(updateKey);
    }
    updateNotice.textContent=manual||record?'✓ Aktive Version '+current+' geprüft.':'';
    return true;
   };
   const installUpdate=async id=>{
    if(dirty)return 'Zuerst die Eingaben speichern oder verwerfen.';
    const arg=id==='beta'?history.value:'';
    if(checking || (id==='beta' ? !/^[0-9a-f]{40}$/.test(arg) : !stable))return 'Bitte zuerst die Version prüfen.';
    if(!await ask('Moduldateien über den Kanal '+(id==='beta'?history.selectedOptions[0].textContent:'Offiziell '+stable)+' aktualisieren und anschließend 98_MSwitch neu laden? Vorher einen vollständigen Rücksetzungspunkt anlegen.'))return 'Abgebrochen';
    const target=id==='beta'?releases.get(arg)?.number:stable;
    if(!target)return 'Zielversion unbekannt. Bitte erneut prüfen.';
    const record=JSON.stringify({target,id,time:Date.now()});
    localStorage.setItem(updateKey,record);pendingNotice();
    const x=await api('update',{id,arg,proof:'update-'+id});
    if(!x.downloaded)return 'Download nicht bestätigt. Kein Reload.';

    const r=await window.MSwitchTransport.request(location.pathname,{method:'POST',credentials:'same-origin',cache:'no-store',body:new URLSearchParams({cmd:'reload 98_MSwitch',XHR:'1'})});
    if(!r.ok||(await r.text()).trim())return 'Reload nicht bestätigt. Bitte Modulstatus prüfen.';
    await readVersion();if(!current)throw Error('Version nicht bestätigt.');
    if(!verifyInstalled(record,true))return 'Zielversion noch nicht bestätigt.';
    return 'Update geladen · '+current+' · Bitte die Geräteseite neu laden.';
   };
   const stableInstall=op(normal,'Normale Version installieren',()=>installUpdate('normal'));
   const advanced=group('Einstellungen übertragen');
   const src=input(advanced,'1. Quelle auswählen','',{'':'Bitte auswählen',saved:'Gespeicherte Vorgaben',draft:'Aktuell bearbeitete Vorgaben'},'');
   const sourceNote=el(advanced,'p');
   const pickAttrs=el(advanced,'section');el(pickAttrs,'h3','2. Attribute auswählen');
   const transferHint=el(pickAttrs,'p');
   const attrView=listView(pickAttrs,'Attribute suchen',true);
   const pickTargets=el(advanced,'section');el(pickTargets,'h3','3. Zielgeräte auswählen');
   const targetView=listView(pickTargets,'Zielgeräte suchen',true);
   const selectedFields=()=>Array.from(attrView.list.children).filter(row=>row.pick.checked).map(row=>row.selection());
   const selectedDevices=()=>Array.from(targetView.list.children).filter(row=>row.pick.checked).map(row=>row.dataset.key);
   const transfer=op(advanced,'Einstellungen übertragen',async()=>{
    const fields=selectedFields(),devices=selectedDevices();
    if(!fields.length||!devices.length)return 'Bitte Attribute und Zielgeräte auswählen.';
    const removing=fields.filter(x=>x.value==='');
    const question=['Quelle · '+src.selectedOptions[0].text,fields.length+' Attribute für '+devices.length+' Geräte',
     ...fields.map(x=>x.name+(x.value===''?' · LÖSCHEN':' = '+x.value)), 'Ziele · '+devices.join(', '),
     removing.length?'Leere Werte entfernen die markierten Attribute.':'',src.value.startsWith('device:')?'Betriebsart und Sicherheitsoptionen können sich ändern.':''].filter(Boolean).join('\n');
    if(!await ask(question))return 'Abgebrochen';
    const reply=await api('copy',{proof:'copy',devices,fields});
    if(!Array.isArray(reply.results))return reply;
    const counts=reply.counts||{};
    const details=reply.results.filter(x=>!['applied','unchanged'].includes(x.status)).map(x=>[x.device,x.attribute,x.message||x.error||x.status].join(' · '));
    return (counts.applied||0)+' Änderungen übernommen. '+(counts.unchanged||0)+' unverändert.'+(details.length?'\n'+details.join('\n'):'');
   });
   transfer.classList.add('c2primary');transfer.nextElementSibling.style.maxHeight='none';transfer.nextElementSibling.style.overflow='visible';
   let sourceRun=0;
   function updateTransfer(){
    pickAttrs.hidden=!attrView.list.childElementCount;
    pickTargets.hidden=pickAttrs.hidden||!selectedFields().length;
    transfer.hidden=pickTargets.hidden;
    transfer.disabled=transfer.hidden||!selectedDevices().length;
   }
   transfer.syncAvailability=updateTransfer;
   attrView.list.addEventListener('change',updateTransfer);
   targetView.list.addEventListener('change',updateTransfer);
   updateTransfer();
   once(advanced,async()=>{
    const catalog=await loadSettings();
    const group=el(src,'optgroup');group.label='Bestehendes MSwitch-Gerät';
    for(const name of catalog.devices)group.append(new Option(name,'device:'+name));
   });
   function invalidateDraft(){
    if(src.value==='draft'){
     ++sourceRun;attrView.list.replaceChildren();targetView.list.replaceChildren();updateTransfer();
     sourceNote.textContent='Entwurf geändert. Bitte die Quelle erneut laden.';
     reloadSource.hidden=false;
    }
   }
   async function loadSource(){
    const seq=++sourceRun,key=src.value;
    attrView.list.replaceChildren();targetView.list.replaceChildren();updateTransfer();
    transfer.nextElementSibling.textContent='';reloadSource.hidden=true;
    sourceNote.textContent=key?'Lade Quelle …':'';
    if(!key)return;
    try{
     const fromDevice=key.startsWith('device:'),id=fromDevice?key.slice(7):'';
     const data=fromDevice?await api('overview',{id},true):await loadSettings();
     if(seq!==sourceRun||!advanced.isConnected)return;
     const values=key==='draft'?defs.currentDefaults():savedAttrs();
     for(const a of data.attributes){
      if(+a.readonly)continue;
      if(!fromDevice&&(!+a.defaultable||+a.risky||!Object.hasOwn(values,a.name)||values[a.name]===''))continue;
      const row=el(attrView.list,'div');row.dataset.key=a.name;
      const label=el(row,'label'),cb=el(label,'input');row.pick=cb;cb.type='checkbox';
      label.append(' '+a.name+(+a.risky?' · prüfen':''));
      const value=String((fromDevice?a.value:values[a.name])??'');
      if(fromDevice){
       const opts=a.options.length?Object.fromEntries(['',...a.options].map(k=>[k,k||'Entfernen'])):null;
       const field=input(row,'Wert','',opts,value);
       if(value&&field.options&&field.value!==value){field.add(new Option(value,value));field.value=value}
       if(!opts)field.placeholder='Leer = entfernen';
       if(a.note)label.title=a.note;
       row.selection=()=>({name:a.name,value:field.value});
      }else{
       el(row,'span',value);row.selection=()=>({name:a.name,value});
      }
     }
     if(!attrView.list.childElementCount){sourceNote.textContent='Keine übertragbaren Vorgaben vorhanden.';return}
     transferHint.textContent=fromDevice?'Nur markierte Attribute werden geändert. Ein leerer Wert entfernt das Attribut.':'Nur markierte Vorgaben werden übertragen. Leere Felder bleiben unberührt.';
     for(const name of data.devices){
      if(name===id)continue;
      const row=el(targetView.list,'label');row.dataset.key=name;
      const cb=el(row,'input');row.pick=cb;cb.type='checkbox';row.append(' '+name);
     }
     reloadSource.hidden=!fromDevice;sourceNote.textContent='Die Auswahl gilt für alle Suchtreffer, auch auf weiteren Seiten.';
     attrView.reset();targetView.reset();updateTransfer();
    }catch(e){if(seq===sourceRun){sourceNote.textContent=showError(e);reloadSource.hidden=false}}
   }
   const reloadSource=actionBtn(advanced,'Quelle neu laden',loadSource);reloadSource.hidden=true;
   sourceNote.after(reloadSource);src.onchange=loadSource;
   bind(node('delbutton'),async()=>{
    const names=Array.from(delList.selectedOptions,o=>o.value);
    if(!names.length||!agree.checked)return 'Dateien auswählen und Löschung bestätigen.';
    agree.checked=false;updateDelete();
    const proofs=Array.from(delList.selectedOptions,o=>[o.value,o.dataset.proof]);
    if(proofs.some(([,proof])=>!proof)){await populate();return 'Liste aktualisiert. Bitte erneut auswählen.'}
    const removed=[];
    let note='';
    try{
     for(const [file,proof] of proofs){
      const answer=await api('erase',{file,proof});
      if(!answer.ok)throw Error('Keine Bestätigung');
      removed.push(file);forgetFile(file);
     }
     note=removed.length+' Dateien gelöscht.';
    }catch(e){note=removed.length+' von '+names.length+' gelöscht. '+names[removed.length]+' · '+showError(e)}
    agree.checked=false;
    try{await populate(removed)}
    catch(e){loaded=false;note+=' Liste nicht neu geladen. '+showError(e)}
    return note;
   });
   const logs=group('Protokolle und Speichergrenzen');logs.dataset.logPanel='1';
   input(logs,'Maximale Protokollgröße pro Gerät','logMB',Object.fromEntries([0,1,2,5,10,20,50].map(n=>[n,n?n+' MiB':'Ohne Begrenzung'])),v.values.logMB??5);
   const bulk=el(logs,'div');
   const archiveLabel=el(bulk,'label');
   const includeArchive=el(archiveLabel,'input');includeArchive.type='checkbox';
   archiveLabel.append(' Archive ebenfalls löschen');
   const bulkButtons=el(bulk,'div');bulkButtons.className='c2logactions';
   const clearFiles=async jobs=>{
    const id=random();
    let reply;
    try{reply=await api('clearLogs',{id,proof:'confirm',jobs:jobs.map(x=>[x.id,x.arg,x.proof])})}
    catch(e){
     for(const delay of [0,1500]){
      if(delay)await new Promise(resolve=>setTimeout(resolve,delay));
      try{reply=await api('logReceipt',{id},true);if(reply.id===id)break}catch{}
     }
    }
    if(reply?.id!==id||reply.results?.length!==jobs.length)throw Error('Keine Bestätigung. Liste aktualisieren und Größen prüfen.');
    return reply.results.map(Number);
   };
   const logList=el(logs,'div'),logNote=el(logs,'div');
   let logData,logSeq=0;
   const loadLogs=async()=>{
    const seq=++logSeq;
    logData=null;syncLogButtons();
    const r=await cmd(get+' logs');
    if(seq!==logSeq||!logs.isConnected)return '';
    if(!Array.isArray(r.logs))throw Error('Protokollliste nicht verfügbar.');
    logData=r;renderLogs();return '';
   };

   const renderLogs=()=>{
    syncLogButtons();
    const [none,current,archive]=logData.logLabels;

    logList.replaceChildren();logNote.textContent='';
    const sizeText=x=>+x.size<1024?x.size+' Byte':(+x.size/(+x.size<1048576?1024:1048576)).toLocaleString('de-DE',{maximumFractionDigits:2})+(+x.size<1048576?' KiB':' MiB');
    let count=0;
    for(const row of logData.logs){
     const visible=row.files.filter(x=>!Number(x.empty));
     if(!visible.length&&!row.problem)continue;
     count+=visible.length;
     const brief=visible.map(x=>(+x.slot?archive+' ':'')+sizeText(x)).join(' · ');
     const g=el(logList,'details');el(g,'summary',[row.name,brief].filter(Boolean).join(' · '));
     if(row.problem)el(g,'p',row.problem);
     for(const file of visible){
      const params={id:row.name,arg:String(file.slot),proof:file.key};
      const block=el(g,'div');block.className='c2logfile';
      el(block,'small',(+file.slot?archive:current)+' · '+file.size+' Byte');
      const actions=el(block,'div');actions.className='c2logactions';
      const view=el(block,'div');view.hidden=true;
      const read=async offset=>{
       const x=await api('readLog',{...params,offset},true);
       return Uint8Array.from(atob(x.data),c=>c.charCodeAt(0));
      };
      const size=Number(file.size),step=98304;
      let start=0,version=0;
      const closeView=()=>{
       ++version;view.hidden=true;view.replaceChildren();toggle.textContent='Ansehen';
      };
      async function page(offset){
       const seq=++version;
       view.hidden=false;view.textContent='Protokoll wird geladen …';toggle.textContent='Schließen';
       try{
        const data=size?await read(offset):new Uint8Array();
        if(seq!==version||!view.isConnected)return;
        if(data.length!==Math.min(step,size-offset))throw Error('Datei unvollständig');
        start=offset;view.replaceChildren();
        const end=start+(start===0&&size>step?(size%step||step):data.length);
        if(size>step){
         const nav=el(view,'div');nav.className='c2logactions';
         for(const [text,next] of [['Älter',Math.max(0,start-step)],['Neuer',start===0?(size%step||step):Math.min(size-step,start+step)]]){
          const b=el(nav,'button',text);b.type='button';b.disabled=next===start;b.onclick=()=>page(next);
         }
         el(view,'small','Byte '+(start+1)+'–'+end+' von '+size);
        }
        const pre=el(view,'pre',size?new TextDecoder().decode(data.subarray(0,end-start)):'Protokoll ist leer.');
        pre.tabIndex=0;
        if(end===size)pre.scrollTop=pre.scrollHeight;
       }catch(e){if(seq===version)view.textContent=showError(e)}
      }
      const toggle=el(actions,'button','Ansehen');toggle.type='button';
      toggle.onclick=()=>view.hidden?page(Math.max(0,size-step)):closeView();
      g.addEventListener('toggle',()=>{if(!g.open)closeView()});
      op(actions,'Download',async()=>{
       const chunks=[];let offset=0;
       while(offset<+file.size){
        const x=await api('readLog',{...params,offset},true);
        const data=Uint8Array.from(atob(x.data),c=>c.charCodeAt(0));
        if(!data.length)throw Error('Datei unvollständig');chunks.push(data);offset+=data.length;
       }
       download(row.name+'-'+file.slot+'.log',new Blob(chunks));return 'Download bereit';
      });
      op(actions,+file.slot?'Löschen':'Leeren',async()=>{
       if(!await ask(row.name+' · Protokolldaten endgültig entfernen?'))return 'Abgebrochen';
       if(!(await clearFiles([params]))[0])return 'Datei geändert oder gesperrt. Bitte Liste neu laden.';closeView();logData=null;logList.replaceChildren();try{await loadLogs()}catch{logNote.textContent='Erledigt. Dateiliste bitte neu laden.'}return '';
      });
     }
    }
    if(!count)logNote.textContent=none;
   };
   const reloadLogs=op(logs,'Protokolldateien laden',loadLogs);
   const clearAll=op(bulkButtons,'Alle Protokolle leeren',async()=>{
    let r;
    try{r=await cmd(get+' logs')}catch{return 'Liste nicht erreichbar. Es wurde kein Löschauftrag gesendet.'}
    if(!Array.isArray(r.logs))throw Error('Protokollliste nicht verfügbar.');
    const archives=includeArchive.checked;
    const jobs=[];
    for(const row of r.logs)for(const file of row.files||[]){
     if((+file.slot===0&&!Number(file.empty))||(archives&&+file.slot===1&&!Number(file.empty)))jobs.push({id:row.name,arg:String(file.slot),proof:file.key});
    }
    const n=jobs.filter(x=>x.arg==='0').length;
    if(!jobs.length){logData=r;renderLogs();return 'Keine passenden Protokolle vorhanden.'}
    const scope=archives?' und '+(jobs.length-n)+' Archive löschen':' (Archive bleiben erhalten)';
    if(!await ask(n+' aktuelle MSwitch-Protokolle endgültig leeren'+scope+'?'))return 'Abgebrochen';
    includeArchive.checked=false;logData=null;logNote.textContent="";
    logList.replaceChildren();
    let done=0,stopped=false;const failed=[];
    for(let i=0;i<jobs.length;i+=16){
     if(!bulk.isConnected){stopped=true;break}
     const chunk=jobs.slice(i,i+16);
     let results;
     try{results=await clearFiles(chunk)}catch{stopped=true;break}
     chunk.forEach((job,k)=>{if(results[k])done++;else failed.push(job.id+(job.arg==='1'?' (Archiv)':''))});
    }
    let msg=done+' von '+jobs.length+' bestätigt.';
    if(failed.length)msg+=' Geändert oder gesperrt: '+failed.join(', ')+'.';
    if(stopped)msg+=' Verbindung oder Bestätigung fehlt. Bitte Dateigrößen prüfen. Kein automatischer Neuversuch.';
    if(bulk.isConnected)try{await loadLogs()}catch{msg+=' Dateiliste bitte neu laden.'}
    return msg;
   });
   const clearReports=op(logs,'Testberichte löschen',async()=>{
    if(!await ask('Gespeicherte Testberichte und Ergebnisse löschen? Lerndaten und Protokolle bleiben erhalten.'))return 'Abgebrochen';
    const reply=await api('clearReports',{proof:'clear'});
    if(!Number(reply.ok))throw Error('Löschen nicht bestätigt.');
    emptyBatch();feedback.textContent='';
    if(logData)logData.canClearReports=0;
    syncLogButtons();
    return 'Testberichte gelöscht.';
   });
   function syncLogButtons(){
    const files=(logData?.logs||[]).flatMap(row=>row.files||[]).filter(file=>!Number(file.empty));
    const current=files.some(x=>+x.slot===0),archive=files.some(x=>+x.slot===1);
    if(!archive)includeArchive.checked=false;
    includeArchive.disabled=!archive;
    clearAll.disabled=!(current||(archive&&includeArchive.checked));
    reloadLogs.disabled=!files.length;
    clearReports.disabled=!Number(logData?.canClearReports);
   }
   for(const button of [clearAll,reloadLogs,clearReports])button.syncAvailability=syncLogButtons;
   includeArchive.onchange=syncLogButtons;
   syncLogButtons();
   logs.addEventListener('toggle',()=>{
    if(logs.open&&logs.isConnected&&!logs.hidden)loadLogs().catch(()=>{logNote.textContent='Liste nicht verfügbar. Kachel erneut öffnen.'});
   });
   const help2=group('Gesamthilfe · MSwitch Config');
   const doc=el(help2,'div');doc.className='c2doc';
   let loading=false,readyHelp=false;
   async function loadHelp(){
    if(loading||readyHelp)return;
    loading=true;doc.textContent='Hilfe wird geladen …';
    try{
     const r=await cmd(get+' help');
     if(!r.help||!r.sections?.length)throw Error();
     const fragment=document.createDocumentFragment();
     el(fragment,'h3','MSw Global');
     for(const t of r.help.split(/\n\n/))el(fragment,'p',t);
     for(const [tag,text] of r.sections)el(fragment,['h3','code'].includes(tag)?tag:'p',text);
     doc.replaceChildren(fragment);readyHelp=true;
    }catch{
     doc.textContent='Gesamthilfe konnte nicht geladen werden. ';
     const retry=el(doc,'button','Erneut laden');retry.type='button';retry.onclick=loadHelp;
    }finally{loading=false}
   }
   op(help2,'Systembericht herunterladen',async()=>{
    const r=await api('report',{},true);download('MSwitch_Systembericht.json',JSON.stringify(r,null,2));return 'Bericht erstellt. Es wurden keine Daten versendet.';
   });
   const edit=el(members.closest('.msw-service-body'),'div');edit.hidden=true;el(edit,'h3','Extrahierter Device-Code');
   const editor=el(edit,'textarea');editor.style.cssText='width:100%;height:220px;font:14px monospace';editor.spellcheck=false;
   let encoded=true;
   bind(node('xxxloadbackup'),async()=>{
    if(!members.value)return 'Zuerst ein Gerät in der Sicherung auswählen.';
    const x=await api('extract',{file:files.value,id:members.value},true);editor.value=x.hex;encoded=true;edit.hidden=false;editor.focus();return 'HEX · '+members.value;
   });
   op(edit,'HEX ⇄ Text',async()=>{
    if(encoded){
     const x=editor.value.trim();if(!/^[a-f0-9]+$/i.test(x)||x.length%2)throw Error('Ungültiger HEX-Datensatz.');
     editor.value=new TextDecoder('utf-8',{fatal:true}).decode(Uint8Array.from(x.match(/../g),b=>parseInt(b,16)));
    }else editor.value=Array.from(new TextEncoder().encode(editor.value),x=>x.toString(16).padStart(2,'0')).join('');
    encoded=!encoded;return encoded?'HEX':'Text';
   });
   op(edit,'Datensatz lokal speichern',async()=>{
    if(!encoded||!editor.value.trim())return 'Zuerst in HEX umwandeln.';
    download('MSwitch_Einzel.txt',editor.value);return 'Zum Wiederherstellen die Datei oben hochladen und prüfen.';
   });
   op(edit,'Device wiederherstellen',async()=>{
    if(!encoded||!editor.value.trim())return 'Zuerst in HEX umwandeln.';
    return uploadBackup(new File([editor.value.trim()],'MSwitch_Einzel.txt'),true);
   });
   const history=input(beta,'Verfügbare Beta-Stände','',{},'');
   const noteTitle=el(beta,'strong'),notes=el(beta,'div'),releases=new Map();
   noteTitle.id='c2-release-title';
   notes.tabIndex=0;notes.setAttribute('role','region');notes.setAttribute('aria-labelledby',noteTitle.id);
   notes.hidden=true;
   notes.style.cssText='box-sizing:border-box;max-width:100%;max-height:min(30vh,260px);max-height:min(30dvh,260px);overflow-y:auto;overflow-wrap:anywhere;line-height:1.5;margin:8px 0 12px;padding:4px 10px;border:1px solid var(--msw-border,#aaa);border-radius:7px;scrollbar-gutter:stable';
   let changes=new Map();
   function parseChanges(raw){
    const text=raw.replace(/\r/g,'');
    const headers=[...text.matchAll(/^MSwitch[ \t]+v?(\d+(?:\.\d+)+)\b(.*)$/gmi)];
    const entries=new Map();
    headers.forEach((m,i)=>{
     const body=text.slice(m.index+m[0].length,headers[i+1]?.index??text.length).trim();
     const date=(m[2]+'\n'+body.split('\n')[0]).match(/\b\d{2}\.\d{2}\.\d{4}\b/)?.[0]||'';
     const points=body.replace(/^\d{2}\.\d{2}\.\d{4}\s*/,'').split(/^\s*[-*•]\s+/m).map(t=>t.trim()).filter(Boolean);
     if(points.length&&!entries.has(m[1]))entries.set(m[1],{date,points});
    });
    return entries;
   }
   history.onchange=()=>{
    notes.replaceChildren();notes.scrollTop=0;
    const x=releases.get(history.value);if(!x)return;
    const entry=changes.get(x.number);
    noteTitle.textContent='Änderungen in Beta '+x.number+(entry?.date?' · '+entry.date:'');notes.hidden=false;
    if(entry){
     const ul=el(notes,'ul');ul.style.cssText='padding-left:1.3em;margin:10px 0';
     for(const point of entry.points)el(ul,'li',point).style.marginBottom='9px';
    }else el(notes,'p',x.message||'Kein ausführlicher Eintrag verfügbar.');
    if(x.text){
     const more=el(notes,'details');more.open=!entry;
     el(more,'summary','Hinweise zum Update');
     el(more,'p',x.text).style.whiteSpace='pre-line';
    }
   };
   const releaseText=async url=>{
    const ctrl=new AbortController(),timer=setTimeout(()=>ctrl.abort(),10000);
    try{const x=await fetch(url,{credentials:'omit',cache:'no-cache',referrerPolicy:'no-referrer',signal:ctrl.signal});if(!x.ok)throw Error('Versionsquelle nicht erreichbar');return await x.text()}finally{clearTimeout(timer)}
   };
   const betaStatus=el(beta,'p');
   const betaInstall=op(beta,'Beta installieren',()=>installUpdate('beta'));
   const parseRelease=txt=>{
    const m=txt.match(/^\s*Version\s*:?\s*v?(\d+(?:\.\d+)+)\s*$/im);
    if(!m)throw Error('Versionsnummer fehlt');
    return {number:m[1],text:txt.slice(m.index+m[0].length).trim()};
   };
   const fetchStable=async()=>{
    const x=parseRelease(await releaseText('https://raw.githubusercontent.com/Byte009/FHEM-MSwitch/master/updatenfo.txt'));
    stable=x.number;stableText.textContent='Offizielle Version · '+stable;
    stableNotes.textContent=x.text;stableInstall.textContent='Version '+stable+' installieren';
   };
   const fetchBeta=async prior=>{
    const list=JSON.parse(await releaseText('https://api.github.com/repos/Byte009/Fhem-MSwitch-Beta/commits?sha=master&path=controls_mswitch.txt&per_page=15'));
    const seen=new Set();
    for(const r of list){
     if(!d.isConnected)return;
     if(!/^[0-9a-f]{40}$/.test(r.sha))continue;
     try{
      const root='https://raw.githubusercontent.com/Byte009/Fhem-MSwitch-Beta/'+r.sha+'/';
      const x=parseRelease(await releaseText(root+'updatenfo.txt'));
      if(!/^8\./.test(x.number)||seen.has(x.number))continue;
      if(!/^UPD\s+\S+\s+\d+\s+FHEM\/98_MSwitch\.pm\s*$/m.test(await releaseText(root+'controls_mswitch.txt')))continue;
      const opt=new Option('Beta '+x.number,r.sha);
      releases.set(r.sha,{...x,message:String(r.commit?.message||'')});
      if(!seen.size){
       const first=r.sha;
       releaseText(root+'CHANGED').then(raw=>{
        if(!notes.isConnected||history.options[0]?.value!==first)return;
        changes=parseChanges(raw);history.onchange();
       }).catch(()=>{ /* Versionshinweise bleiben auch offline lesbar. */ });
      }
      history.add(opt);seen.add(x.number);if(r.sha===prior)history.value=prior;
      if(history.value===r.sha)history.onchange();if(seen.size===5)break;
     }catch{continue}
    }
    if(!seen.size)throw Error('Keine Beta-Version bestätigt');
    betaStatus.textContent=seen.size===1?'Eine Beta-Version verfügbar':seen.size+' Beta-Versionen verfügbar';
   };
   const syncVersions=()=>{
    checkButton.disabled=checking;history.disabled=checking||!history.value;
    stableInstall.disabled=checking||!stable;betaInstall.disabled=checking||!history.value;
   };
   const checkVersions=async(manual=false)=>{
    if(checking)return;
    const record=localStorage.getItem(updateKey);
    current='';checkButton.textContent='Prüfe …';
    if(manual)updateNotice.textContent='Installierte Version wird geprüft …';
    const prior=history.value;checking=true;stable='';history.replaceChildren();notes.hidden=true;noteTitle.textContent='';notes.textContent='';releases.clear();changes=new Map();
    stableInstall.textContent='Offizielle Version installieren';stableText.textContent='Offizielle Version wird ermittelt …';stableNotes.textContent='';
    betaStatus.textContent='Beta-Versionen werden geladen …';syncVersions();
    await Promise.all([
     readVersion().then(()=>{
      if(!record?.match(/\b[a-f0-9]{40}\b/i))verifyInstalled(record,manual);
     }).catch(()=>{current='';versionText.textContent='Installierte Version nicht ermittelbar.';updateNotice.textContent='Keine Bestätigung von FHEM. Bitte erneut prüfen.'}),
     fetchStable().catch(()=>{stableText.textContent='Offizielle Version nicht abrufbar. Bitte erneut prüfen.'}),
     fetchBeta(prior).catch(()=>{betaStatus.textContent='Beta-Versionen nicht abrufbar. Bitte erneut prüfen.'})
    ]);
    if(current&&record?.match(/\b[a-f0-9]{40}\b/i))verifyInstalled(record,manual);
    checkButton.textContent='Version prüfen';checking=false;syncVersions();
   };
   checkButton.onclick=()=>{if(!busy&&!pending)checkVersions(true)};
   syncVersions();once(version,checkVersions);
   const info=group('System, Dateien und Protokolle');
   op(info,'Aktiven Sicherungstimer prüfen',async()=>{
    const r=await api('timer',{},true);
    return '\nNächste Ausführung durch MSw Global · '+r.next+'\nLetztes Ergebnis seit Modulstart · '+r.last+(r.retry?'\nVerschoben · Versuch '+r.retry:'');
   });
   const fileView=el(info,'div');
   async function fileStatus(){
    const r=await cmd(get+' files');if(!r.files)return r.error||'Dateistatus nicht verfügbar';
    const ext=await cmd(get+' extensions');
    fileView.replaceChildren();
    for(const [k,label] of Object.entries({diag:'Diagnose',test:'Regressionstest',undo:'Undo'}))el(fileView,'div',label+' · '+(ext[k]==='off'?'nicht geladen':ext[k]??'–'));
    el(fileView,'p','Undo · '+r.undoFiles+' Dateien · '+r.undoBytes+' Byte');
    for(const file of r.files){
     const row=el(fileView,'div');row.className='fileRow';el(row,'span',file.path);
     el(row,'strong',+file.present?({permanent:'Dauerhaft geladen',ondemand:'Bei Bedarf',loaded:'Geladen',disk:'Vorhanden'}[file.state]||file.state||'Vorhanden'):'Fehlt');
    }
    return '';
   }
   once(info,fileStatus);tool(info,'Dateistatus aktualisieren',fileStatus);
   for(const [k,title] of Object.entries({resources:'Ressourcenverbrauch',logs:'Protokollübersicht',tests:'Aktive Tests'}))tool(info,title,()=>cmd(get+' '+k));
   const desc=(card,text)=>{const x=document.createElement('p');x.className='intro';x.textContent=text;card.querySelector('summary').after(x)};
   desc(touch,'Verhindert, dass sich Auswahlfelder beim Scrollen versehentlich öffnen.');
   desc(review,'Prüft beim Speichern im Web unter anderem Trigger und Aktionen und schlägt bei erkannten Fehlern Korrekturen vor.');
   desc(swap,'Ersetzt Referenzen auf ein bisheriges Device durch ein anderes Device in den MSwitch-Geräten.');
   desc(normal,'Bei einem Wechsel auf eine ältere Version FHEM anschließend neu starten.');
   desc(beta,'Aktuelle Beta oder einen früheren Beta-Stand auswählen.');
   for(const [card,caption] of [[touch,'Handy-Bedienung speichern'],[review,'Prüfung speichern'],[help,'Raumansicht speichern'],[undo,'Undo-Einstellungen speichern'],[logs,'Speichergrenze speichern'],[learn,'Lernoptionen speichern'],[backupPage,'Sicherungsplan speichern']]){
    const host=card===backupPage?card.querySelector('.msw-service-setup'):card;
    const toolbar=el(host,'div');
    if(card===logs)card.querySelector('select[data-c2-setting]:last-of-type')?.closest('label')?.after(toolbar);
    if(card===learn)card.querySelector('[name=perl]').closest('label').after(toolbar);
    localActions(card,toolbar,caption);
   }
   const pages=[
    ['backups','Backup/Restore',[backupPage]],
    ['sets','Allgemeine Einstellungen',[defs,advanced]],
    ['renames','Systemkorrekturen',[diag,swap]],
    ['helps','Hilfseinstellungen',[touch,review,help,undo]],
    ['version','Modulversion',[version,normal,beta]],
    ['debug','Debug',[pauseCard,level,logs,learn]],
    ['files','Dateistatus',[info]],
    ['dev','Entwicklerfunktion',[regression,viewer]],
    ...(isDeveloper?[[ 'features','Funktionsstatus',[features] ]]:[]),
    ['reference','Hilfe',[help2]]
   ];
   const nav=document.createElement('nav');nav.className='c2nav';nav.setAttribute('aria-label','MSw Global');
   const head=document.createElement('div');head.className='c2heading';
   const title=el(head,'h2');
   reference.disabled=false;
   let returnPos=0;
   section.prepend(nav,head);
   let previous='backups';
   const buttons=new Map();
   function showPage(key,manual=false){
    const [target,label,items]=pages.find(row=>row[0]===key)||pages[0];
    if(target==='reference'&&page!=='reference')previous=page;
    page=target;section.dataset.page=page;title.textContent=label;d.classList.toggle('c2settings',page==='sets');
    for(const [id,b] of buttons)b.setAttribute('aria-pressed',String(id===page));
    const reading=page==='reference';
    d.classList.toggle('c2reading',reading);
    reference.textContent=reading?'Zurück':'Hilfe';
    reference.setAttribute('aria-label',reading?'Zurück zur Konfiguration':'Gesamthilfe zur Konfiguration');
    if(reading)loadHelp();
    for(const [id,,groups] of pages)for(const card of groups){
     card.hidden=id!==page;
     if(card===backupPage){
      if(!card.hidden&&!loaded){loaded=true;populate().catch(e=>{loaded=false;fileNote.textContent=showError(e)})}
      continue;
     }
     if(card.hidden)card.open=false;
     else if(![regression,viewer].includes(card))card.open=true;
    }
    if(page!=='reference')try{localStorage.setItem('msw.c2.page',page)}catch{}
    if(manual)d.scrollTop=0;
   }
   for(const [id,label,groups] of pages){
    for(const card of groups){if(card!==backupPage)card.classList.add('panel');section.append(card)}
    if(id==='reference')continue;
    const b=el(nav,'button',label);b.type='button';b.dataset.screen=id;
    if(id==='features'){
     b.classList.add('c2devOnly');el(b,'small','Nur für Entwickler');
    }
    b.onclick=()=>showPage(id,true);buttons.set(id,b);
   }
   for(const wide of [version,diag,swap,info,features,pauseCard,level,help2])wide.classList.add('wide');
   reference.onclick=()=>{
    if(busy||pending)return;
    if(page==='reference'){showPage(previous);d.scrollTop=returnPos}
    else{returnPos=d.scrollTop;showPage('reference',true)}
   };
   for(const b of section.querySelectorAll('details>button')){
    if(['Normale Version installieren','Beta installieren','Backup starten','Triggerregistrierungen prüfen und reparieren','Device austauschen','Restore starten','Datei wiederherstellen','Gesamttest starten','Gerät austauschen'].includes(b.textContent))b.classList.add('c2primary');
   }
   showPage(page);
  }catch{note(action?'Speichern nicht bestätigt. Bitte Stand neu laden.':'MSw Global konnte nicht geladen werden.')}
  finally{
   clearTimeout(timer);busy=false;section.inert=false;
   if(!section.childElementCount)buttonRetry();
  }
 }
 function buttonRetry(){
  const retry=document.createElement('button');retry.type='button';retry.textContent='Erneut laden';retry.onclick=reloadAll;status.append(retry);
 }
 await load();
}
