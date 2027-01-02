package main;
use strict;
use warnings;
use Digest::SHA ();
use File::Temp ();
use IO::Handle ();
my %options=(
 MSwitch_SelectTouch=>[qw(guard normal double hold off)],
 MSwitch_TouchSensitivity=>[qw(high low normal max)],
 MSwitch_ActiveCorrection=>[qw(off on)]
);
my $json=JSON->new->canonical->ascii;
my $valid=sub {
 my ($v,$optional)=@_;
 die "Werte fehlen\n" unless ref($v) eq 'HASH' && keys(%$v)==keys(%options);
 for my $k(keys %options){
  die "Feld fehlt\n" unless exists $v->{$k};
  next if $optional && !defined $v->{$k};
  die "Wert ungueltig\n" unless defined $v->{$k} && !ref($v->{$k}) && grep {$_ eq $v->{$k}} @{$options{$k}};
 }
};
my $read=sub {
 my ($p)=@_;
 die "Dateifehler\n" unless -f $p && !-l $p && -s $p < 65536;
 open my $f,'<:raw',$p or die "Lesefehler\n";
 local $/;my $s=<$f>;close $f or die "Lesefehler\n";
 return $s;
};
my $write=sub {
 my ($p,$s)=@_;
 my $tmp=File::Temp->new(TEMPLATE=>$p.'.XXXXXXXX',UNLINK=>1);
 print {$tmp} $s or die "Schreibfehler\n";
 $tmp->flush && $tmp->sync && close($tmp) or die "Schreibfehler\n";
 die "Pruefung fehlgeschlagen\n" unless $read->($tmp->filename) eq $s;
 rename($tmp->filename,$p) or die "Umbenennung fehlgeschlagen\n";
};
my $check=sub {
 my ($v)=@_;
 die unless ref($v) eq 'HASH';
 my %copy=%$v;
 if(exists $copy{auto}){
  my ($on,$time,$days)=delete @copy{qw(auto time days)};
  die unless ($on//'')=~/\A(?:on|off)\z/ && ($time//'')=~/\A(?:[01][0-9]|2[0-3]):[0-5][0-9]\z/ && ($days//'')=~/\A[1-7]{1,7}\z/;
 }
 if(exists $copy{learning}){
  my $a=delete $copy{learning};
  die unless ref($a) eq 'HASH' && keys(%$a)==3 && ($a->{mode}//'')=~/\A(on|off)\z/ && ($a->{profile}//'')=~/\A(standard|aggressive)\z/ && ($a->{perl}//'')=~/\A(on|off)\z/;
 }
 if(exists $copy{logMB}){
  my $mb=delete $copy{logMB};die unless defined($mb) && !ref($mb) && $mb=~/\A(?:0|1|2|5|10|20|50)\z/;
 }
 my $defaults=delete $copy{defaults};
 for my $key(qw(MSwitch_Undo MSwitch_UndoLimit MSwitch_Komment MSwitch_rename)){
  next unless exists $copy{$key};
  my $val=delete $copy{$key};
  die if ref($val) || !defined($val) || ($key ne 'MSwitch_UndoLimit' ? $val!~/\A(?:on|off)\z/ : $val!~/\A(?:[1-9]|[1-4][0-9]|50)\z/);
 }
 $valid->(\%copy,0);
 if(exists $v->{defaults}){
  die unless ref($defaults) eq 'HASH' && ($defaults->{enabled}//'')=~/\A(?:on|off)\z/ && ref($defaults->{attrs}) eq 'HASH';
  my $map=MSwitch_ConfigAttr_CatalogMap();
  for my $key(keys %{$defaults->{attrs}}){
   my $x=$defaults->{attrs}{$key};
   die if !exists($map->{$key}) || exists($map->{$key}{internal}) || !MSwitch_ConfigAttr_Defaultable($key) || MSwitch_ConfigAttr_Risky($key) || !defined($x) || ref($x) || length($x)>1024 || $x=~/[;\x00-\x1f{}]/;
   die unless grep {MSwitch_ConfigAttr_ValueError($key,$map->{$key}{$_},$x) eq ''} keys %{$map->{$key}};
  }
  die if $defaults->{enabled} eq 'on' && !keys %{$defaults->{attrs}};
 }
};
return sub {
 my ($state,$path,$locked,$op,@args)=@_;
 my ($doc,$raw);
 if(-e $path || -l $path){
  $raw=$read->($path); $doc=$json->decode($raw);
  die unless ref($doc) eq 'HASH' && ($doc->{schema}//'')=~/\A[12]\z/;
  delete $doc->{values}{MSwitch_inforoom} if ref($doc->{values}) eq 'HASH'; # alte MSw Global-Sicherungen
  MSwitch_LegacyCmdDefaults($doc->{values}); # MSW_TEMP_CMDATTR
  $check->($doc->{values});$valid->($doc->{before},1);
 }
 my $old={map {$_=>undef} keys %options};
 my $seed=sub {return {
  (map {$_=>$options{$_}[0]} keys %options),
  learning=>{mode=>'off',profile=>'standard',perl=>'off'},logMB=>'5',
  MSwitch_Komment=>'off',MSwitch_rename=>'off',auto=>'off',time=>'22:00',days=>'7',
  defaults=>{enabled=>'off',attrs=>{}},MSwitch_Undo=>'off',MSwitch_UndoLimit=>'5'}};
 if($op eq 'start' && !$doc && $main::init_done && ReadingsVal('MSwitch_Config','.msconfig','0') eq '1'){
  my $v=$seed->();
  my $get=sub { ReadingsVal('MSwitch_Config',$_[0],$_[1]) };
  my $clock=$get->('zeit','22:00');
  $clock=~s/^(\d):/0$1:/;
  $clock=~s/:00$// if $clock=~/^\d\d:\d\d:00$/;
  my $days=$get->('daysformat','7');
  $days=~s/[, ]//g;
  @$v{qw(auto time days)}=($get->('Autobackup','off'),$clock,$days);
  $check->($v);
  for my $key(keys %options,qw(MSwitch_Undo MSwitch_UndoLimit MSwitch_Komment MSwitch_rename logMB)){
   my $x=$key eq 'logMB'?AttrVal('MSwitch_Config','MSwitch_LogMaxMB','5'):$get->($key,undef);
   next unless defined $x;
   $v->{$key}=$x if eval { $check->({%$v,$key=>$x});1 };
  }
  $doc={schema=>'2',before=>$old,values=>$v};
  $write->($path,$json->encode($doc));
  Log3('global',3,'MSw Global: bisherige Einstellungen und Sicherungsplan einmalig übernommen');
 }
 if($op eq 'start' && $main::init_done && $doc && defined &main::MSwitchCompat_Mirror){
  my $marker="$path.legacy";
  my $n='MSwitch_Config';
  if(-e $marker && ReadingsVal($n,'.msconfig',0) eq '1'){
   my $m=$json->decode($read->($marker));
   die "Versionswechsel nicht zuordenbar" unless ($m->{stamp}//'') eq ReadingsVal($n,'MSwitchCompatStamp','-');
   my %map=main::MSwitchCompat_Map();
   $map{logMB}='MSwitch_LogMaxMB' if $m->{version}=~/^8/;
   my $v={%{$doc->{values}}};
   my @changed;
   for my $k(sort keys %map){
    my $old=$m->{values}{$k};
    my $new=$k eq 'logMB'?AttrVal($n,$map{$k},undef):ReadingsVal($n,$map{$k},undef);
    next unless defined $old && defined $new;
    if($k eq 'time'){$new=~s/^(\d):/0$1:/;$new=~s/^(\d\d:\d\d):00$/$1/}
    $new=~s/[, ]//g if $k eq 'days';
    next if $old eq $new || ($v->{$k}//'') eq $new;
    if(($v->{$k}//'') ne $old){Log3('global',2,"MSw Global: Konflikt $k, JSON hat Vorrang");next}
    unless(eval {$check->({%$v,$k=>$new});1}){Log3('global',2,"MSw Global: ungültiger Altwert $k");next}
    $v->{$k}=$new;push @changed,$k;
   }
   if(@changed){
    $write->("$path.prev",$raw);
    $doc->{values}=$v;
    $write->($path,$json->encode($doc));
    Log3('global',3,'MSw Global: aus Vorgängerversion übernommen '.join(', ',@changed));
   }
   unlink $marker or die $!;
  }
  main::MSwitchCompat_Mirror($doc->{values});
 }
 if($op eq 'start' && !$doc && $main::init_done && defined &main::MSwitchCompat_Mirror && !exists $main::defs{MSwitch_Config}){
  $doc={schema=>'2',before=>$old,values=>$seed->()};
  $write->($path,$json->encode($doc));
 }
 if($op eq 'start'){ $state->{C2}=$doc?$doc->{values}:$seed->();return }
 my $rev=sub { Digest::SHA::sha256_hex($json->encode($doc||$seed->())) };
 if($op eq 'exportGlobal'){
  my $v=$doc?$doc->{values}:($state->{C2}||$seed->());
  $check->($v);
  return unpack('H*',$json->encode($v));
 }
 my $import=$op eq 'importGlobal' || $op eq 'validateGlobal';
 if($import){
  die if -e "$path.legacy" || $locked->{config_help} || $locked->{autofix};
  die if $op eq 'importGlobal' && $args[0] ne $rev->();
  $args[0]=$rev->();
 }
 if($op eq 'set' || $import){
  return '{"error":"Konflikt. Bitte neu laden."}' unless @args==2 && $args[0] eq $rev->();
  {
   die if !$import && length($args[1])>48000;
   die unless $args[1]=~/\A(?:[a-f0-9]{2}){1,64000}\z/;
   my $v=JSON->new->utf8->decode(pack('H*',$args[1]));
   $check->($v);
   if($v->{learning}){
    die if $locked->{learning} && $v->{learning}{mode} eq 'on';
    if($v->{learning}{perl} eq 'on'){
     my $api=MSwitch_Diag_Load();
     die unless $api && $api->{C2PerlAllowed}->();
    }
   }
   die if ($locked->{config_defaults} && exists $v->{defaults}) || ($locked->{backup_full} && exists $v->{auto}) || ($locked->{undo_redo} && exists $v->{MSwitch_Undo});
   $valid->($old,1) unless $doc;
   my $next={schema=>'2',before=>$doc?$doc->{before}:$old,values=>$v};
   die if length($json->encode($next))>64000;
   return $rev->() if $op eq 'validateGlobal';
   if(!$doc || $json->encode($next) ne $json->encode($doc)){
    $write->("$path.prev",$raw) if $doc;
    my $out=$json->encode($next);die if length($out)>64000;
    $write->($path,$out);
   }
   $doc=$next;$state->{C2}=$v;
   main::MSwitchCompat_Mirror($v) if defined &main::MSwitchCompat_Mirror;
  }
 }
 my $values=$doc?$doc->{values}:$seed->();
 return $json->encode({active=>1,developer=>(defined &main::MSwitch_C2Developer && main::MSwitch_C2Developer()?1:0),rev=>$rev->(),values=>$values,drift=>0});
};
