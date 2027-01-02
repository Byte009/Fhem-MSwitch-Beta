"""Isolierte MSwitch-Versionswechsel. Keine produktiven Definitionen oder Netzlistener."""
import json, os, shutil, subprocess, sys
from pathlib import Path
base,source,versions,work=map(Path,sys.argv[1:5])
v=sys.argv[5]
old=versions/('v'+v)
assert v in ('7','8') and (old/'FHEM/98_MSwitch.pm').is_file(), 'Historische Testversion fehlt'
cfg='''attr global modpath .
attr global logfile -
attr global nofork 1
attr global verbose 2
attr global backupdir ./backup
attr global sendStatistics never
attr global statefile ./log/fhem.save
{LoadModule("FHEMWEB");; undef}
define LabSrc dummy
define LabOut dummy
define LabProbe MSwitch
attr LabProbe MSwitch_Mode Full
attr LabProbe MSwitch_INIT save
attr LabProbe MSwitch_Startdelay 0
define LabOff MSwitch
attr LabOff MSwitch_Mode Full
attr LabOff disable 1
'''
probe=r'''package main;
sub checkDown {
 my $step=$ENV{MSWSTEP};
 my $ok=eval{
 my $n='MSwitch_Config';
 my $h=$defs{LabProbe};
 my $v=$data{MSwitch}{version};
 my $legacy=$step==2 || $step==3;
 die "Version $v" if $legacy ? $v ne $ENV{MSWOLD} : !defined &MSwitch_Config2;
 die "Trigger fehlt" unless ($h->{NOTIFYDEV}//'') eq 'LabSrc' && ReadingsVal('LabProbe','.Trigger_device','') eq 'LabSrc';
 die "disable" unless IsDisabled('LabOff') && !IsDisabled('LabProbe');
 CommandSet(undef,'LabSrc off');CommandSet(undef,'LabOut off');CommandSet(undef,'LabSrc on');
 die "Schaltung $v" unless ReadingsVal('LabOut','state','') eq 'on' && ReadingsVal('LabProbe','EVTFULL','') eq 'LabSrc:state:on';
 if($step==1){
  die "Pause" unless MSwitch_TriggerPause($h,1);
 }else{
  die "Config fehlt" unless ReadingsVal($n,'.msconfig',0) eq '1' && length ReadingsVal($n,'.sysconf','');
  my $want=$step==2?'22:00':'19:42';
  my $time=ReadingsVal($n,'zeit','-');
  die "Zeit $time statt $want" unless $time eq $want;
  die "Plan" unless ReadingsVal($n,'daysformat','-') eq '17' && ReadingsVal($n,'Autobackup','-') eq 'off';
  if($step==2){readingsSingleUpdate($defs{$n},'zeit','19:42',0)}
  if($step==4){die "Rückimport" unless MSwitch_C2Value('time','-') eq '19:42' && MSwitch_C2Value('MSwitch_SelectTouch','-') eq 'double'}
 }
 1};
 open my $out,'>','verdict' or die;print $out ($ok?"OK":"FAIL $@");close $out;
 CommandShutdown(undef,'')
}
InternalTimer(gettimeofday()+8,'checkDown',1,0);
1;
'''
def test(existing):
 p=work/('bestand' if existing else 'neu')
 p.mkdir()
 for sub in ('FHEM/MSwitch','log','backup','www/MSwitch','www/pgm2'):
  (p/sub).mkdir(parents=True,exist_ok=True)
 for f in ('99_Utils.pm','98_dummy.pm','01_FHEMWEB.pm'):shutil.copy(base/'FHEM'/f,p/'FHEM')
 shutil.copy(source/'FHEM/99_MSwitchCompat.pm',p/'FHEM')
 for f in ('Config-v7.txt','Config-v8.txt','MSwitch_Config2.pm'):
  shutil.copy(source/'FHEM/MSwitch'/f,p/'FHEM/MSwitch')
 for f in ('MSwitch_Undo.pm','MSwitch_Features.json'):
  if (base/'FHEM/MSwitch'/f).exists():shutil.copy(base/'FHEM/MSwitch'/f,p/'FHEM/MSwitch')
 opts=dict(MSwitch_SelectTouch='double',MSwitch_TouchSensitivity='high',MSwitch_ActiveCorrection='on')
 values=dict(opts,auto='off',time='22:00',days='17',MSwitch_Undo='off',MSwitch_UndoLimit='5',MSwitch_rename='off',MSwitch_Komment='on',logMB='5')
 settings=p/'log/MSwitch_Config.json'
 settings.write_text(json.dumps(dict(schema='2',values=values,before=opts)))
 row='#[NF]'.join('LabOut-AbsCmd1|on|off|||delay0|delay0|00:00:00|00:00:00|||0|0|1|0||0|0|1|0|0||'.split('|')).encode().hex()
 state=''
 for n in ('LabProbe','LabOff'):
  for k,x in zip('.First_init .V_Check .Trigger_device .Trigger_on .Trigger_off .Device_Affected .Device_Events .Device_Affected_Details_new state'.split(),['done','V6.3','LabSrc','LabSrc:state:on','no_trigger','LabOut-AbsCmd1','LabSrc:state:on',row,'off']):
   state+=f'setstate {n} 2027-01-01 10:00:00 {k} {x}\n'
 if existing:
  for k,x in [('.msconfig','1'),('.First_init','done'),('.V_Check','V6.3'),('.sysconf','74657374'),('zeit','17:55'),('daysformat','7')]:
   state+=f'setstate MSwitch_Config 2027-01-01 10:00:00 {k} {x}\n'
 (p/'log/fhem.save').write_text(state)
 (p/'probe.pl').write_text(probe)
 # Ohne Netzwerkzugriff auch bei der alten automatischen Versionsabfrage.
 (p/'offline.pl').write_text('package main; no warnings; *HttpUtils_BlockingGet=sub{return ("offline","")}; *HttpUtils_NonblockingGet=sub{return}; 1;')
 for i in range(1,5):
  tree=old if i in (2,3) else source
  shutil.copy(tree/'FHEM/98_MSwitch.pm',p/'FHEM')
  if i==2 and existing:shutil.copy(old/'www/MSwitch/MSwitch_Conf.txt',p/'www/MSwitch')
  if i==1:body=cfg+('define MSwitch_Config MSwitch\nattr MSwitch_Config MSwitch_INIT save\n' if existing else '')
  else:body=(p/'lab.cfg').read_bytes().decode('latin1')
  body='\n'.join(l for l in body.split('\n') if not l.startswith('{do ') and 'LoadModule("FHEMWEB")' not in l)
  body=body.replace('define LabSrc dummy','{LoadModule("FHEMWEB");; do "./offline.pl";; undef}\ndefine LabSrc dummy')
  (p/'lab.cfg').write_bytes((body+'\n{do "./probe.pl" or die $@;; undef}\n').encode('latin1'))
  out=p/'verdict'
  if out.exists():out.unlink()
  with (p/f'run{i}').open('wb') as log:
   rc=subprocess.call(['perl','-I'+str(base/'FHEM'),'-I'+str(base/'lib'),str(base/'fhem.pl'),'lab.cfg'],cwd=p,env=dict(os.environ,MSWSTEP=str(i),MSWOLD='7.8' if v=='7' else '8.0.33'),stdout=log,stderr=log,timeout=30)
  verdict=out.read_text() if out.exists() else 'kein Prüfergebnis'
  print(p.name,i,rc,verdict,flush=True)
  if rc or verdict!='OK':raise RuntimeError(f'{p.name} Schritt {i}: {verdict}')
 result=json.loads(settings.read_text())['values']
 assert result==dict(values,time='19:42'),'Weitere Einstellungen geändert'
try:
 for existing in (False,True):test(existing)
 (work/'result').write_text('PASS')
except Exception as e:
 (work/'result').write_text('FAIL '+str(e)[:240])
 raise

