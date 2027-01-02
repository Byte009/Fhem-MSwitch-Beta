package main;
use strict;
use warnings;
use Digest::SHA ();
use Fcntl qw(O_WRONLY O_CREAT O_EXCL);
our (%defs,%attr,%data,%MSwitch_Blocked,$MSwitch_C2Regression);
my $fail=sub {die "C2: $_[0]\n"};
my $decode=sub {
 my ($x)=@_;
 return $x if ref($x);
 return eval {JSON->new->decode($x)} || {message=>($x//'')};
};
my $digest=sub { Digest::SHA::sha256_hex(JSON->new->ascii->canonical->encode([@_])) };
my $targets=sub {return sort grep {ReadingsVal($_,'.msconfig',0) ne '1' && $_ ne 'MSwitch_Config' && !MSwitch_Test_IsDevice($defs{$_})} devspec2array('TYPE=MSwitch')};
my $filename=qr{\A(?:MSwitch_(?:Full_[1-9][0-9]{6}|(?:Full|Upload)_[0-9]{8})_[0-9]{6}(?:_[0-9a-f]{8})?|(?:Level8/)?MSwitch_Device_[a-zA-Z0-9_.-]+(?:~[0-9]{4}-[0-9]{2}-[0-9]{2}_[0-9]{2}-[0-9]{2}-[0-9]{2}(?:_[0-9]{4})?)?)\.txt\z};
# Entfernen erfordert eine unveränderte reguläre Datei, keinen gültigen Import.
my $eraseProof=sub {
 my ($dir,$file)=@_;
 return '' unless $file=~$filename && !($file=~m{^Level8/} && -l "$dir/Level8");
 my @st=lstat "$dir/$file";
 return '' unless @st && -f _;
 return $digest->('erase',$file,@st[0,1,7,9,10]);
};
my $fileInfo=sub {
 my ($dir,$file,$member)=@_;
 $fail->('Dateiname ungueltig') unless ($file//'')=~$filename && !($file=~m{^Level8/} && -l "$dir/Level8");
 my $path="$dir/$file";
 $fail->('Sicherung fehlt oder ist zu gross') if -l $path || !-f $path || -s $path>8388608;
 open my $fh,'<:raw',$path or $fail->('Lesefehler');
 my $hex=do {local $/;<$fh>}; close($fh) or die;
 $fail->('Ungueltige Sicherung') unless $hex && length($hex)==-s $path && $hex=~/\A[0-9a-fA-F]+\s*\z/;
 my $raw=MSwitch_Structure_Decode($hex);
 $fail->('Sicherungsstruktur fehlerhaft') if MSwitch_Structure_RawError($raw,1);
 my @names=($raw=~/^#N -> ([a-zA-Z0-9_.-]+)\r?$/mg);
 my %seen;
 $fail->('Leere oder mehrdeutige Sicherung') unless @names && @names==(()=$raw=~/^#N -> /mg) && !grep {$seen{$_}++} @names;
 if(length($member//'')){
  $fail->('Eintrag fehlt') unless $seen{$member};
  my ($block)=$raw=~/^(#N -> \Q$member\E\r?\n.*?)(?=^#N -> |\z)/ms;
  die unless $block;
  $raw="#T -> Einzelrestore\n".$block;
  @names=($member);
 }
 $fail->('Konfigurations- und Fremdgeraete bleiben geschuetzt') if $raw=~/^#S \.msconfig -> 1/m || grep {$_ eq 'MSwitch_Config' || $_ eq 'global' || (exists $defs{$_} && (($defs{$_}{TYPE}//'') ne 'MSwitch' || ReadingsVal($_,'.msconfig',0) eq '1' || MSwitch_Test_IsDevice($defs{$_})))} @names;
 $fail->('Fehler im Datensatz') if MSwitch_Structure_RawError($raw,1);
 return ($raw,\@names,$digest->($file,$raw));
};
return sub {
 my ($h,$cl,$verb,$req,$dir,$state)=@_;
 my ($a,$id,$arg,$file,$proof)=map {$req->{$_}//''} qw(action id arg file proof);
 die if grep {ref($_)} ($a,$id,$arg,$file,$proof);
 my $read=$a=~/\A(?:triggerList|timer|inspect|inventory|plan|rules|policy|overview|preview|uploads|environment|permissions|report|extract|logReceipt|readLog)\z/;
 $fail->('Falscher Zugriff') unless $verb eq ($read?'get':'set');
 my $allow=sub {
  for my $cmd(@_){$fail->('Berechtigung fehlt') if $cl && !Authorized($cl,'cmd',$cmd)}
 };
 my $lock=sub { $fail->('Funktion gesperrt') if grep {$MSwitch_Blocked{$_}} @_ };
 my $confirm=sub {$fail->('Bestaetigung fehlt oder Stand geaendert') unless $proof eq $_[0] && length $proof};
 my $busy=MSwitch_Undo_Blocked();
 $fail->('Test oder Sicherung aktiv') if !$read && $busy && $a ne 'stop' && $a ne 'poll';
 if($a eq 'triggerList' || $a eq 'triggerPause'){
  my @names=sort { $main::a cmp $main::b } $targets->();
  my $list=sub {
   my @items=map {
    my $h=$defs{$_};
    +{name=>$_,paused=>($h->{helper}{mswTriggerPause}?1:0),
      disabled=>IsDisabled($_)?1:0,safe=>MSwitch_Safemode_Is1($h)?1:0}
   } @names;
   return {items=>\@items,proof=>$digest->('triggerPause',map {
     [$_,$defs{$_}{FUUID}//'',($defs{$_}{helper}{mswTriggerPause}||{})->{token}//'']
   } @names)};
  };
  return $list->() if $read;
  $allow->('set');
  $confirm->($list->()->{proof});
  my $scope=$req->{scope}//'';
  my $selected=$req->{selected};
  $fail->('Ungültige Auswahl') unless $scope=~/\A(?:all|only|except)\z/ && $arg=~/\A(?:pause|resume)\z/
      && ref($selected) eq 'ARRAY' && ($scope eq 'all' || @$selected);
  my %allowed=map {$_=>1} @names;
  $fail->('Geräteliste geändert') if grep {ref($_)||!defined($_)||!$allowed{$_}} @$selected;
  my %pick=map {$_=>1} @$selected;
  my @apply=grep {$scope eq 'all' || ($scope eq 'only' ? $pick{$_} : !$pick{$_})} @names;
  $fail->('Keine Geräte ausgewählt') unless @apply;
  my $changed=0;
  $changed+=MSwitch_TriggerPause($defs{$_},$arg eq 'pause') for @apply;
  return {%{$list->()},changed=>$changed};
 }
 if($a eq 'manage'){
  $lock->('learning');
  $fail->('Lernmodus in MSw Global aktivieren und speichern') unless $state->{C2} && ($state->{C2}{learning}{mode}//'off') eq 'on';
  my $api=MSwitch_Diag_Load() or die;
  my @args=split / /,$arg,3;
  $fail->('Aktion ungueltig') unless ($args[0]//'')=~/\A(?:panel|list|intelligence|inteldemo|testdemo|perlpoll|perlcancel|perltest|perlapprove|perlrevoke|lab|labsource|inspect|source|perl|enable|disable|delete|export|chunk|import)\z/;
  my $out=$api->{Manage}->(@args);
  return {body=>$out} if $args[0] eq 'export';
  return $decode->($out);
 }
 if($a eq 'update'){
  $lock->('version');
  $allow->('update','reload');
  my %urls=(beta=>'https://raw.githubusercontent.com/Byte009/Fhem-MSwitch-Beta/master/controls_mswitch.txt',
            normal=>'https://raw.githubusercontent.com/Byte009/FHEM-MSwitch/master/controls_mswitch.txt');
  $fail->('Kanal ungueltig') unless exists $urls{$id};
  my $url=$urls{$id};
  if(length $arg){
   die unless $id eq 'beta' && $arg=~/\A[0-9a-f]{40}\z/;
   $url=~s{/master/}{/$arg/};
  }
  $confirm->("update-$id");
  local $attr{global}{updateInBackground}=0;
  my $msg=AnalyzeCommand($cl,"update force $url")//'';
  return {error=>'Update nicht bestaetigt. Kein Reload.',detail=>substr($msg,0,1800)} if $msg!~/update finished/i || $msg=~/abort|cancel|failed|error|cannot|empty file received|wrong|not found|size mismatch/i;
  return {downloaded=>1,detail=>substr($msg,0,1600)};
 }
 if($a eq 'clearReports'){
  $lock->('test_reports');$confirm->('clear');
  return $decode->(MSwitch_Diag_ClearReports());
 }
 if($a eq 'clearLogs' || $a eq 'logReceipt'){
  $lock->('debug_log');
  die unless $id=~/\A[a-f0-9]{32}\z/;
  my $last=$state->{logReceipt};
  return $last if $last && $last->{id} eq $id;
  return {unknown=>1} if $a eq 'logReceipt';
  my $jobs=$req->{jobs};
  die unless $proof eq 'confirm' && ref($jobs) eq 'ARRAY' && @$jobs && @$jobs<=16;
  for my $item(@$jobs){
   die unless ref($item) eq 'ARRAY' && @$item==3 && !grep {ref($_)} @$item;
   my ($n,$slot,$key)=@$item;
   die unless $n=~/\A[\w.-]+\z/ && exists($defs{$n}) && ($defs{$n}{TYPE}//'') eq 'MSwitch' && $slot=~/\A[01]\z/ && $key=~/\A\d+-\d+-\d+-\d+\z/;
  }
  my @ok;
  for my $item(@$jobs){
   my ($n,$slot,$key)=@$item;
   my $done=eval {
    my $info=MSwitch_Log_Info($n);
    die unless grep {$_->{key} eq $key && $_->{slot}==$slot} @{$info->{files}};
    $decode->(MSwitch_Log_FileAction($n,'clear',$slot,$key,0))->{ok};
   };
   push @ok,$done?1:0;
  }
  return $state->{logReceipt}={id=>$id,results=>\@ok};
 }
 if($a eq 'clearLog'||$a eq 'readLog'){
  $lock->('debug_log');
  die unless exists $defs{$id} && ($defs{$id}{TYPE}//'') eq 'MSwitch' && $arg=~/\A[01]\z/ && $proof=~/\A\d+-\d+-\d+-\d+\z/;
  if($a eq 'clearLog'){
   my $state=MSwitch_Log_Info($id);
   $fail->('Datei geaendert. Bitte neu laden.') unless grep {$_->{key} eq $proof && $_->{slot}==$arg} @{$state->{files}};
   return $decode->(MSwitch_Log_FileAction($id,'clear',$arg,$proof,0));
  }
  return $decode->(MSwitch_Log_FileAction($id,'read',$arg,$proof,$req->{offset}//0));
 }
 if($a eq 'overview'){
  $lock->('config_defaults','config_transfer');
  my $catalog=MSwitch_ConfigAttr_Catalog($h);
  my $preset=MSwitch_ConfigAttr_Defaults(undef);
  if($id ne ''){
   $fail->('Quelle ungueltig') unless MSwitch_ConfigAttr_TargetOK($id) && !MSwitch_Test_IsDevice($defs{$id});
   $preset=$attr{$id}||{};
  }
  for my $field(@{$catalog->{attributes}}){
   $field->{value}=MSwitch_ConfigAttr_Text($preset->{$field->{name}}//'');
  }
  return $catalog;
 }
 if($a eq 'copy'){
  $lock->('config_transfer');
  $allow->('attr','deleteattr');$confirm->('copy');
  die unless ref($req->{fields}) eq 'ARRAY' && ref($req->{devices}) eq 'ARRAY';
  for my $item(@{$req->{fields}}){
   die unless ref($item) eq 'HASH' && defined($item->{name}) && !ref($item->{name}) && defined($item->{value}) && !ref($item->{value});
   die if $item->{value}=~/[\x00-\x1f;]/ || length($item->{value})>4000;
  }
  die if grep {ref($_) || !MSwitch_ConfigAttr_TargetOK($_) || MSwitch_Test_IsDevice($defs{$_})} @{$req->{devices}};
  return MSwitch_ConfigAttr_Transfer($h,{%$req,confirmed=>'yes'});
 }
 if($a eq 'erase'){
  $lock->('restore');$allow->('delete');
  my $rev=$eraseProof->($dir,$file) or $fail->('Datei fehlt oder Dateiname ungueltig');
  $confirm->($rev);
  unlink "$dir/$file" or $fail->('Datei konnte nicht entfernt werden');
  return {ok=>1};
 }
 if($a eq 'report'){
  my @n=$targets->();
  return {perl=>"$^V",module=>$data{MSwitch}{version},devices=>scalar @n,os=>$^O,
    active=>$state->{C2}?1:0,backupTimer=>($state->{next}?1:0),time=>TimeNow(),files=>[map {my $p=AttrVal('global','modpath','.').'/'.$_;{file=>$_,size=>(-s $p)||0}} qw(FHEM/98_MSwitch.pm FHEM/MSwitch/MSwitch_Config2.pm FHEM/MSwitch/MSwitch_Config2Tools.pm FHEM/MSwitch/MSwitch_Regression.pm FHEM/MSwitch/MSwitch_Diag8.pm www/pgm2/MSwitch_Config2.js www/pgm2/MSwitch_Diagnose.js)]};
 }
 if($a eq 'timer'){
  return {next=>$state->{next}?FmtDateTime($state->{next}):'-',last=>$state->{last}//'-',retry=>0+($state->{retry}//0),active=>$state->{C2}?1:0};
 }
 if($a eq 'inventory'){
  my @n=$targets->();
  return {devices=>\@n,proof=>$digest->(map {[$_,$defs{$_}{FUUID}]} @n),sources=>[sort grep {/\A[a-zA-Z0-9_.-]+\z/ && $_ ne 'global' && $_ ne 'MSwitch_Config' && (!$cl || Authorized($cl,'devicename',$_,1))} keys %defs]};
 }
 if($a eq 'plan' || $a eq 'test' || $a eq 'stop'){
  $lock->('regression');
  $fail->('Testmodul nicht verfuegbar') if defined MSwitch_Test_Load();
  local $MSwitch_C2Regression=1;
  if($a eq 'plan'){return $decode->(MSwitch_Test_Set_Impl($h,'regressionPlan'))}
  my $test=$defs{MSwitch_Test};
  if($a eq 'stop'){
   $fail->('Kein passender Testlauf') unless $test && MSwitch_Test_IsDevice($test) && $id && ($test->{helper}{mswTestRun}{id}//'') eq $id;
   my $err=MSwitch_Test_Set_Impl($test,'testStop',$id);
   return $err?{error=>$err}:{ok=>1};
  }
  $allow->(qw(define delete attr set setreading));
  $confirm->('test');
  $fail->('Testauswahl ungueltig') unless length($id)<=200 && $id=~/\A(?:standardBoot|allBoot|standard|all|failed|T\d+|group_[^\x00-\x1f;]+)\z/;
  $fail->('Testumgebung geaendert') unless $arg eq ($test?'existing':'create');
  my $err=MSwitch_Test_Set_Impl($h,'regressionStart',$id,$arg);
  return ($err//'') ne ''?{message=>$err}:{ok=>1};
 }
 if($a eq 'policy'||$a eq 'feature'){
  my $api=MSwitch_Diag_Load() or die;
  return $decode->($api->{ViewerAccess}->()) if $a eq 'policy';
  $confirm->('feature');
  return $api->{FeatureSet}->($id,$arg,$arg eq 'dev'?'local':'dev');
 }
 if($a eq 'rules'||$a eq 'rule'||$a eq 'poll'){
  $lock->('learning');
  my $api=MSwitch_Diag_Load() or die;
  my $manage=$api->{Manage};
  if($a eq 'rules'){
   $fail->('Lernen aktivieren und speichern') unless $state->{C2} && ($state->{C2}{learning}{mode}//'off') eq 'on';
   my $panel=$decode->($manage->('panel'));
   my $summary=$decode->($manage->('list'));
   return {panel=>$panel,summary=>$summary};
  }
  if($a eq 'poll'){return $decode->($manage->('perlpoll',$id))}
  $fail->('Aktion ungueltig') unless $arg=~/\A(?:disable|enable|delete|perltest|perlapprove|perlrevoke|inspect|source)\z/ && $proof && $id=~/\A[\w.-]{1,120}\z/;
  return $decode->($manage->($arg,$id,$proof));
 }
 if($a eq 'uploads'){
  $lock->('restore');
  my (@files,%proofs);
  for my $prefix('','Level8/'){
   next if $prefix && -l "$dir/Level8";
   opendir(my $dh,$dir.'/'.$prefix) or next;
   for my $n(readdir $dh){
    my $name=$prefix.$n;
    my $token=$eraseProof->($dir,$name) or next;
    push @files,$name;
    $proofs{$name}=$token;
   }
   closedir $dh;
  }
  return {files=>[sort @files],eraseProofs=>\%proofs};
 }
 if($a eq 'chunk'){
  $lock->('restore');require File::Temp;require POSIX;
  $fail->('Ungueltiger Block') unless $arg=~/\A[0-9a-fA-F]{2,16000}\z/ && length($arg)%2==0 && $id=~/\A[0-9a-f]{32}\z/ && $proof=~/\A[0-9]{1,7}\z/ && $proof+length($arg)<=8388608;
  mkdir($dir,0700) unless -d $dir;
  my $path="$dir/.c2-upload-$id";
  if(!$proof){
   opendir(my $dh,$dir) or die;
   my @existing=grep {/\A\.c2-upload-[0-9a-f]{32}\z/} readdir $dh;closedir $dh;
   for(@existing){my $p="$dir/$_";unlink $p if -f $p && !-l $p && time-(stat $p)[9]>3600}
   $fail->('Zu viele Uploads') if 4<=grep {-e "$dir/$_"} @existing;
   sysopen(my $init,$path,O_WRONLY|O_CREAT|O_EXCL,0600) or die;close $init;
  }
  die unless -f $path && !-l $path && -s $path==$proof;
  open my $out,'>>:raw',$path or die;print {$out} $arg or die;close $out or die;
  my $offset=-s $path;
  return {offset=>$offset} unless $req->{final};
  open my $in,'<:raw',$path or die;my $hex=do {local $/;<$in>};close $in;
  if(MSwitch_Structure_RawError(MSwitch_Structure_Decode($hex),1)){unlink $path;$fail->('Sicherungsstruktur fehlerhaft')}
  my $name=POSIX::strftime('MSwitch_Upload_%d%m%Y_%H%M%S_',localtime).substr($id,0,8).'.txt';
  link($path,"$dir/$name") or die;unlink $path;
  return {file=>$name,offset=>$offset};
 }
 my $secureBackup=sub {
  my @n=$targets->();
  return '' unless @n;
  $lock->('backup_full');
  my $ret=MSwitch_FullBackup($defs{global},'full')//'';
  $fail->('Sicherung fehlgeschlagen. Keine weiteren Aenderungen.') unless $ret=~/\AMSwitch_(\d{8}_\d{6})\.txt\z/;
  my $label="MSwitch_Full_$1.txt";
  my (undef,$members)=$fileInfo->($dir,$label,'');
  my %in=map {$_=>1} @$members;
  $fail->('Sicherung nicht vollstaendig') if grep {!$in{$_}} @n;
  return $label;
 };
 if($a eq 'inspect' || $a eq 'restore' || $a eq 'extract'){
  $lock->('restore');
  my ($raw,$members,$rev)=$fileInfo->($dir,$file,$id);
  return {hex=>MSwitch_Hex($raw)} if $a eq 'extract';
  my $token=$digest->($rev,map {[$_,exists($defs{$_})?($defs{$_}{FUUID}//''):'-']} @$members);
  my $section=MSwitch_GlobalSection($raw);
  my $status=!defined($section)?'invalid':length($section)?'available':'none';
  return {globalConfig=>$status,members=>$members,erase=>$eraseProof->($dir,$file),proof=>$token,format=>($raw=~/^#T -> Einzelrestore/?'single':'full')} if $a eq 'inspect';
  $confirm->($token);
  $allow->(qw(define delete attr set setreading));
  my $job;
  if($req->{withGlobal}){
   $fail->('Keine gültigen globalen Einstellungen in der Sicherung') unless $status eq 'available' && !length($id);
   my $revision=eval {MSwitch_GlobalArchive('validateGlobal','',$section)};
   $fail->('MSw Global nicht kompatibel oder gesperrt. Ohne globale Einstellungen erneut versuchen.') unless $revision;
   $job={rev=>$revision,hex=>$section};
  }
  my $safety=$secureBackup->();
  my $err=MSwitch_Backup_RestoreAll($defs{global},'extract',MSwitch_Hex($raw),$job);
  $fail->('Import konnte nicht gestartet werden') if defined $err && length $err;
  return {started=>1,before=>$safety,count=>scalar @$members};
 }
 if($a eq 'remove'){
  $lock->('backup_full','backup_delete');
  $allow->('delete');
  my @n=$targets->();
  $fail->('Keine Geraete oder Testumgebung aktiv') if !@n || grep {MSwitch_Test_IsDevice($defs{$_})} devspec2array('TYPE=MSwitch');
  $confirm->($digest->(map {[$_,$defs{$_}{FUUID}]} @n));
  $fail->('Bestaetigung fehlt') unless $arg eq 'LOESCHEN';
  my $ret=MSwitch_FullBackup($defs{global},'delete')//'';
  $fail->('Sicherung oder Pruefung fehlgeschlagen. Status pruefen.') unless $ret=~/\AMSwitch_(\d{8}_\d{6})\.txt\z/;
  my $saved="MSwitch_Full_$1.txt";
  return {file=>$saved,remaining=>[grep {exists $defs{$_}} @n],command=>"mswconfig2restore $saved"};
 }
 if($a eq 'preview' || $a eq 'swap'){
  $lock->('config_corrections');
  $allow->('setreading');
  $fail->('Geraeteauswahl ungueltig') if $arg eq $id || grep {!/\A[a-zA-Z0-9_.-]+\z/ || /^(?:global|MSwitch_Config|FreeCmd|MSwitch_Self|no_trigger)$/ || ($_ eq $arg && !exists $defs{$_}) || ($cl && !Authorized($cl,'devicename',$_,1))} ($id,$arg);
  my (%changes,@rows);
  for my $n($targets->()){
   my $h=$defs{$n};
   for my $key(sort keys %{$h->{READINGS}}){
    next unless $key=~/\A(?:\.Trigger_\w+|\.Device_Affected(?:_Details_new)?|\.Distributor|Trigger_device|Trigger_whitelist|\.Trigger)\z/;
    my $value=ReadingsVal($n,$key,'');next if !length $value;
    my $coded=$key eq '.Device_Affected_Details_new' || $key eq '.Trigger_condition';
    my $x=$coded?MSwitch_Asc($value):$value;
    next unless $x=~s{(?<![A-Za-z0-9_.-])\Q$id\E(?=-AbsCmd\d+\b|[^A-Za-z0-9_.-]|\z)}{$arg}g;
    $changes{$n}{$key}=[$value,$coded?MSwitch_Hex($x):$x];
    push @rows,[$n,$key];
   }
  }
  my $rev=$digest->($id,$arg,\%changes);
  return {changes=>\@rows,proof=>$rev} if $a eq 'preview';
  $confirm->($rev);
  $fail->('Keine Referenzen') unless @rows;
  my $safety=$secureBackup->();
  my $apply=sub {
   my ($k)=@_;
   for my $n(sort keys %changes){
    my $h=$defs{$n} or die;
    for my $key(keys %{$changes{$n}}){
     my $v=$changes{$n}{$key}[$k];
     readingsSingleUpdate($h,$key,$v,0);
     die unless ReadingsVal($n,$key,'') eq $v;
    }
    delete @{$data{MSwitch}{$n}}{qw(Device_Affected_Details TCond)};
    delete $h->{helper}{mswStructureError};
    MSwitch_LoadHelper($h);
    MSwitch_Timer_Create($h);
    MSwitch_Notify_Inspect($h,1);
   }
  };
  if(!eval {$apply->(1);1}){
   eval {$apply->(0);1} or $fail->('Abgleich fehlgeschlagen. Sicherung pruefen: '.$safety);
   $fail->('Aenderungen zurueckgenommen');
  }
  return {changed=>scalar @rows,devices=>[sort keys %changes],before=>$safety};
 }
 $fail->('Unbekannte Aktion');
};
