// Loaded on the first expansion of the regression panel.
export function openPanel(panel) {
  if (!panel.isConnected || !panel.open) return;
  if (panel.refreshRegression) return panel.refreshRegression();
  const root=panel.lastElementChild;
  root.innerHTML=`
<style>
.msw-reg {overflow-wrap:anywhere}
.msw-reg .rg-bar {display:flex;flex-wrap:wrap;gap:8px;margin:9px 0}
.msw-reg .rg-bar label {flex:1 1 200px;min-width:0}
.msw-reg select,.msw-reg input[type=search] {box-sizing:border-box;width:100%;min-width:0;max-width:100%;font:inherit;padding:5px}
#msw-all-debug .msw-reg button {margin:0;font:inherit;min-height:40px;border:1px solid var(--msw-border,#aaa);border-radius:5px}
.msw-reg [data-webcheck]{border-left:3px solid #ad2431;padding:6px;overflow-wrap:anywhere}
@media (max-width:720px){
 #msw-all-debug .msw-reg .rg-bar{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:7px}
 #msw-all-debug .msw-reg .rg-bar label{grid-column:1/-1}
 #msw-all-debug .msw-reg .rg-bar button{width:100%;min-width:0;min-height:44px;margin:0;padding:6px 3px;font-size:14px;white-space:normal}
 #msw-all-debug .msw-reg .rg-bar :is(select,input[type=search]){width:100%;min-height:44px;font-size:16px;margin-top:4px}
}
.msw-reg [hidden]{display:none!important}
.msw-reg [data-start]:enabled {background:#206837;color:white}
.msw-reg [data-stop] {background:#93262a;color:white}
.msw-reg progress {display:block;width:100%;accent-color:#206837;margin:8px 0}
.msw-reg [data-list] {max-height:62vh;overflow:auto;overscroll-behavior:contain}
.msw-reg [data-list] details {padding:8px;border-left:3px solid #498154;margin:5px 0}
.msw-reg [data-list] summary {cursor:pointer}
.msw-reg [data-list] [data-result=FAIL],.msw-reg [data-error] {background:#ffe5e5;color:#761520;border-color:#ad2431}
.msw-reg [data-list] [data-result=WARN],.msw-reg [data-list] [data-result=SKIP],.msw-reg [data-alert=yes] {background:#fff0ca;color:#664500;border-color:#b56b00}
.msw-reg [data-error]:not(:empty),.msw-reg [data-alert=yes] {padding:8px}
</style>
<p><b>Für Entwickler.</b> Der Test erzeugt echte FHEM-Events und schaltet Test-Dummys in 00_Testlauf. Andere Automationen können darauf reagieren. FreeCmd prüft zusätzlich Perl und absichtliche Fehler. Bei Zeitabweichungen wird der betroffene Test einmal automatisch wiederholt. Dadurch können zusätzliche Events entstehen.</p>
<div class="rg-bar">
<label>Test suchen<input type="search" data-find placeholder="z. B. T800, Safe Mode, Delay" autocomplete="off"></label>
<label>Umfang<select data-scope></select></label>
</div>
<div data-estimate></div>
<div class="rg-bar">
<button type="button" data-start disabled>Test starten</button>
<button type="button" data-stop hidden>Abbrechen</button>
<button type="button" data-refresh>Aktualisieren</button>
</div>
<div role="alert" data-error></div>
<div role="status" data-info></div>
<progress hidden></progress>
<div class="rg-bar"><label><input type="checkbox" data-only> Nur Fehler, Zeitwarnungen und übersprungene Tests</label></div>
<div data-webcheck hidden role="status"></div>
<div data-list></div>`;
  const el=k=>root.querySelector('[data-'+k+']');
  const find=el('find'),scope=el('scope'),list=el('list'),info=el('info'),err=el('error'),bar=root.querySelector('progress');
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
    report.textContent=duplicates.size?'Doppelte HTML-IDs in dieser Ansicht · '+[...duplicates].join(', '):'';
  }
  const visible=()=>panel.isConnected && panel.open && !document.hidden && panel.getClientRects().length;
  let names=new Map(),plan=[],items=[],run='',busy=false,active=false,timer,ready=false,missing=false;
  const target='MSwitch_Test';
  const labels={PASS:'Bestanden',WARN:'Zeitwarnung',FAIL:'Fehler',SKIP:'Übersprungen'};
  const controls=()=>{
    scope.disabled=!ready||active||busy;
    find.disabled=scope.disabled;
    el('start').disabled=scope.disabled||!scope.value;
    el('start').hidden=active;
    el('stop').hidden=!active;
    el('stop').disabled=busy;
    el('refresh').disabled=busy;
  };
  const selected=choice=>plan.filter(([id,g])=>choice==='all'||(choice==='standard'&&g!=='FreeCmd')||choice==='group_'+g||choice==='T'+id);
  function estimate(){
    if(!scope.value){el('estimate').textContent='Kein passender Test gefunden.';return}
    const match=selected(scope.value);
    el('estimate').textContent=scope.value==='failed'?'Alle zuletzt fehlgeschlagenen Fälle dieses Geräts':
      match.length ? match.length+' Fälle · ca. '+Math.ceil(match.reduce((sum,c)=>sum+Number(c[3])+0.12,0))+' s zzgl. Systemlaufzeit':'';
  }
  function options(rows){
    const old=scope.value;
    if(plan!==rows)names=new Map(rows.map(([id,,name])=>[String(id),name]));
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
    scope.replaceChildren(new Option('Alle Tests ('+rows.length+')','all'));
    const free=selected('group_FreeCmd').length;
    scope.add(new Option('Alle Tests ohne FreeCmd ('+(rows.length-free)+')','standard'));
    scope.add(new Option('Nur FreeCmd ('+free+')','group_FreeCmd'));
    if(!missing)scope.add(new Option('Nur fehlgeschlagene Tests','failed'));
    for(const g of new Set(rows.map(c=>c[1])))if(g!=='FreeCmd')scope.add(new Option(g+' ('+rows.filter(c=>c[1]===g).length+')','group_'+g));
    for(const [id,,name] of rows)scope.add(new Option('T'+id+' · '+name,'T'+id));
    if([...scope.options].some(o=>o.value===old))scope.value=old;
    estimate();
  }
  function show(data){
    missing=Number(data.missing)===1;
    if(data.plan)options(data.plan);
    if(run!==data.id || !Number(data.offset)){items=[];list.replaceChildren()}
    run=data.id;
    active=Number(data.running)===1;
    for(const [id,result,detail] of data.items){
      items.push(result);
      const row=document.createElement('details'),head=document.createElement('summary');
      row.dataset.result=result;
      head.textContent=labels[result]+' · T'+id+' '+(names.get(String(id))||'');
      row.append(head,document.createTextNode(detail));
      row.hidden=el('only').checked && result==='PASS';
      const before=result==='FAIL'?list.querySelector('details:not([data-result=FAIL])'):
        result==='WARN'?list.querySelector('[data-result=SKIP],[data-result=PASS]'):result==='SKIP'?list.querySelector('[data-result=PASS]'):null;
      list.insertBefore(row,before);
    }
    const count=k=>items.filter(s=>s===k).length;
    bar.hidden=!Number(data.total);bar.max=Number(data.total)||1;bar.value=items.length;
    info.dataset.alert=(!active && run && data.status!=='bestanden')?'yes':'no';
    info.textContent=(active?'Läuft · '+data.current:data.status)+(run?' · '+items.length+'/'+data.total+
      ' · '+count('PASS')+' bestanden · '+count('FAIL')+' Fehler · '+count('WARN')+' Zeitwarnungen · '+count('SKIP')+' übersprungen':'');
    ready=true;
  }
  async function send(command){
    const u=new URL(location.pathname,location.href);
    u.searchParams.set('XHR','1');u.searchParams.set('cmd',command);
    const csrf=typeof CSRF!=='undefined' && CSRF || document.body.getAttribute('fwcsrf');
    if(csrf)u.searchParams.set('fwcsrf',csrf);
    const r=await fetch(u,{cache:'no-store',credentials:'same-origin',signal:AbortSignal.timeout(15000)});
    if(!r.ok)throw Error('FHEM meldet HTTP '+r.status);
    return (await r.text()).trim();
  }
  async function update(action=''){
    if(busy||!visible())return;
    clearTimeout(timer);
    busy=true;controls();err.textContent='';
    const name=target,prefix='set '+name+' ';
    try {
      if(action){
        const cmd=action.startsWith('testStop ')?prefix+action:
          'set MSwitch_Config regressionStart '+action+' '+(missing?'create':'existing');
        const reply=await send(cmd);
        if(reply)throw Error(reply);
      }
      const cursor=/^test-\d+\.\d+-\d+$/.test(run)?' '+run+' '+items.length:'';
      const raw=await send(active && !action ? prefix+'testList status'+cursor :
        'get MSwitch_Config regressionPlan');
      if(!raw.startsWith('{'))throw Error(raw||'Keine Statusdaten verfügbar.');
      const data=JSON.parse(raw);
      show(data);
      if(!active)checkView();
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
    if(!/^(?:all|standard|failed|group_[A-Za-z]+|T\d+)$/.test(choice))return;
    const setup=missing?' und fünf Dummys in 00_Testlauf anlegen und anschließend':'';
    const extra=choice==='failed'?' Fehlgeschlagene FreeCmd-Fälle können Perl-Code und absichtliche Fehler ausführen.':
      selected(choice).some(([,g])=>g==='FreeCmd')?' FreeCmd enthält Perl-Code und absichtliche Fehler.':'';
    if(confirm(target+setup+' · '+scope.selectedOptions[0].text+' starten? Testevents können andere Automationen auslösen.'+extra))update(choice);

  };
  el('stop').onclick=()=>{if(/^test-\d+\.\d+-\d+$/.test(run))update('testStop '+run)};
  el('refresh').onclick=()=>update();
  el('refresh').title='Letzten Lauf auf diesem Gerät anzeigen';
  panel.refreshRegression=()=>update();
  const resume=()=>{clearTimeout(timer);if(visible())update()};
  const observer=new IntersectionObserver(resume);
  observer.observe(panel);
  const removed=new MutationObserver(()=>{
    if(panel.isConnected)return;
    removed.disconnect();observer.disconnect();clearTimeout(timer);
    document.removeEventListener('visibilitychange',onVisibility);
  });
  removed.observe(document.body,{childList:true,subtree:true});
  const onVisibility=()=>{if(!panel.isConnected){observer.disconnect();document.removeEventListener('visibilitychange',onVisibility)}else resume()};
  document.addEventListener('visibilitychange',onVisibility);
  update();
}
