// MSwitch_AssetBuild='20261227b'
// Loaded on the first expansion of the regression panel.
export function openPanel(panel) {
  if (!panel.isConnected || !panel.open) return;
  if (panel.refreshRegression) return panel.refreshRegression();
  const root=panel.lastElementChild;
  const L=window.MSwitch_ConfigLabels;
  const esc=v=>String(v).replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('"','&quot;');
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
    const build='20261227b';
    try{
      add(true,'JavaScript · '+navigator.userAgent);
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
      const body=new URLSearchParams({cmd:'get MSwitch_Config regressionEnvironment',XHR:'1',mswProbe:'a+b&=42'});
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
        read.search=new URLSearchParams({cmd:'get MSwitch_Config regressionEnvironment',XHR:'1',mswProbe:'read+42'});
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
  function show(data){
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
    const state=({'Bereit':L.c65,'abgebrochen':L.c526,'bestanden':L.c527,'fehlgeschlagen':L.c528,'mit Zeitwarnung':L.c529,'unvollstaendig (SKIP)':L.c530,'Erst nach Bestätigung wird das Testgerät angelegt.':L.c525})[data.status]||data.status;
    info.textContent=(active?(L.c455+' ')+data.current:state)+(run?' · '+items.length+'/'+data.total+
      ' · '+count('PASS')+(' '+L.c456+' ')+count('FAIL')+(' '+L.c457+' ')+count('WARN')+(' '+L.c458+' ')+count('SKIP')+(' '+L.c459):'');
    ready=true;
  }
  async function send(command){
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
          'set MSwitch_Config regressionStart '+action+' '+(missing?'create':'existing');
        const reply=await send(cmd);
        if(reply)throw Error(reply);
      }
      const cursor=/^test-\d+\.\d+-\d+$/.test(run)?' '+run+' '+items.length:'';
      let raw=await send(active && !action ? prefix+'testList status'+cursor :
        'get MSwitch_Config regressionPlan');
      if(active && !action && !raw.startsWith('{'))raw=await send('get MSwitch_Config regressionPlan');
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
    const validGroup=/^group_[\p{L}\d_-]+(?: +[\p{L}\d_-]+)*$/u.test(choice)&&plan.some(([,g])=>choice==='group_'+g);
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
    removed.disconnect();observer.disconnect();clearTimeout(timer);
    document.removeEventListener('visibilitychange',onVisibility);
  });
  removed.observe(document.body,{childList:true,subtree:true});
  const onVisibility=()=>{if(!panel.isConnected){observer.disconnect();document.removeEventListener('visibilitychange',onVisibility)}else resume()};
  document.addEventListener('visibilitychange',onVisibility);
  update();
}
