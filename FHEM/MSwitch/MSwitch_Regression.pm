# MSW_TESTLAUF_20261225 -- regression harness, package main.
# Only the explicitly installed, marked device may use these commands.
package main;
use strict;
use warnings;
our (%defs,%attr,%data,$readingFnAttributes);

my $api={version=>2};
# API version must match the small loader in 98_MSwitch.pm.
$api->{External_Version}=sub {
    # Vorher: MSwitch_Test_External_Version
    return '2';
};
my $MSW_TEST_MARK = 'MSwitchRegressionV1';
my $mswTestSerial = 0;
# Optionaler FHEM-Starttest. Zwei Prozesse nacheinander, private Konfiguration ohne Listener.
my $bootScript=<<'MSW_LAB';
package main;
my %seen;
sub mswLabReceive {
    my ($h,$src)=@_;
    ++$seen{$h->{NAME}} if $src->{NAME} eq 'LabSrc' && MSwitch_Notify_SourceAllowed($h,'LabSrc',0);
    return MSwitch_Notify($h,$src);
}
sub mswLabStep {
    my ($step)=@_;
    my ($a,$b)=@defs{qw(LabA LabB)};
    my $manual=$defs{LabManual};
    my $checkManual=sub {
        my ($paused,$event)=@_;
        die "Diagnosepause: Status" unless !!$manual->{helper}{mswTriggerPause} == $paused;
        die "Diagnosepause: disable" if exists $attr{LabManual}{disable};
        die "Diagnosepause: Trigger" unless ReadingsVal('LabManual','.Trigger_device','') eq 'LabSafeSrc';
        die "Diagnosepause: Registrierung" unless ($manual->{NOTIFYDEV}//'') eq ($paused?'no_trigger':'LabSafeSrc');
        die "Diagnosepause: Event erwartet $event" unless ReadingsVal('LabManual','EVENT','') eq $event;
    };
    my $safe=$defs{LabSafe};
    my $checkSafe=sub {
        my ($paused)=@_;
        my %status=MSwitch_Safemode_Status($safe);
        die "Safemode: Stufe $status{safeStage} statt $paused" unless $status{safeStage} eq "$paused";
        die "Safemode: disable gesetzt" if exists $attr{LabSafe}{disable};
        die "Safemode: Trigger verloren" unless ReadingsVal('LabSafe','.Trigger_device','') eq 'LabSafeSrc';
        die "Safemode: falsche Registrierung" unless ($safe->{NOTIFYDEV}//'') eq ($paused?'no_trigger':'LabSafeSrc');
        die "Safemode: Sperre gespeichert" if exists $safe->{READINGS}{'.mswSafeTrip'} || exists $safe->{READINGS}{Safemode};
    };
    my $ok=eval {
        if ($step==0) {
            for my $n(qw(LabToggle LabPaused LabLegacy)){
                my $h=$defs{$n};
                my %r=('.First_init'=>'done','.V_Check'=>'V6.3','.Trigger_device'=>'LabToggleSrc','.Trigger_on'=>'LabToggleSrc:state:on',
                    state=>($n eq 'LabPaused'?'inactive':$n eq 'LabLegacy'?'active':'on'));
                my @row=('LabToggleOut-AbsCmd1','on','off','','','delay0','delay0','00:00:00','00:00:00','','',0,0,1,0,'',0,0,1,0,0,'','');
                $r{'.Device_Affected'}=$row[0];
                $r{'.Device_Affected_Details_new'}=MSwitch_Hex(join('#[NF]',@row));
                $r{'.Device_Events'}='LabToggleSrc:state:on';
                $r{'.Toggle_before_inactive'}='on' if $n eq 'LabPaused';
                readingsSingleUpdate($h,$_,$r{$_},0) for keys %r;
            }
            for my $h ($a,$b) {
                my %r=('.First_init'=>'done','.V_Check'=>'V6.3','.Trigger_on'=>'no_trigger',
                    '.Trigger_device'=>($h==$a?'LabSrc':'all_events'),'.Trigger_Whitelist'=>($h==$a?'':'[LabSrc:list]'));
                readingsSingleUpdate($h,$_, $r{$_},0) for keys %r;
            }
            # Vor dem Shutdown die echte Schutzroutine auslösen. Keine Freigabe aufrufen.
            my %cfg=('.First_init'=>'done','.V_Check'=>'V6.3','.Trigger_device'=>'LabSafeSrc',
                '.Trigger_on'=>'no_trigger','.Trigger_off'=>'no_trigger','.Device_Affected'=>'no_device',state=>'off');
            readingsSingleUpdate($safe,$_,$cfg{$_},0) for keys %cfg;
            MSwitch_Notify_SetDevice($safe);
            $checkSafe->(0);
            MSwitch_Safemode_Track($safe,'Notify: LabSafeSrc',['probe: trip']) for 1..62;
            $checkSafe->(1);
            readingsSingleUpdate($manual,$_,$cfg{$_},0) for keys %cfg;
            MSwitch_Notify_SetDevice($manual);
            readingsSingleUpdate($manual,'EVENT','vorher',0);
            $checkManual->(0,'vorher');
            MSwitch_TriggerPause($manual,1);
            $checkManual->(1,'vorher');
            readingsSingleUpdate($safe,'EVENT','vorher',0);
            DoTrigger('LabSafeSrc','probe: gesperrt');
            $checkManual->(1,'vorher');
            die "Safemode: Ereignis vor Neustart verarbeitet" unless ReadingsVal('LabSafe','EVENT','') eq 'vorher';
            $checkSafe->(1);
        } elsif ($step==1) {
            $checkSafe->(0);
            $checkManual->(0,'vorher');
            die "Safemode: Zustandsdatei nicht eingelesen" unless ReadingsVal('LabSafe','EVENT','') eq 'vorher';
            my $states=sub {join('/',map {ReadingsVal($_,'state','-')} qw(LabToggle LabPaused LabLegacy))};
            die "Toggle Start ".$states->() unless $states->() eq 'on/inactive/off';
            die "Readings" unless ReadingsVal('LabA','.Trigger_device','') eq 'LabSrc'
                && ReadingsVal('LabB','.Trigger_Whitelist','') eq '[LabSrc:list]'
                && ReadingsVal('LabB','.Trigger_device','') eq 'all_events'
                && ReadingsVal('LabA','.First_init','') eq 'done' && ReadingsVal('LabB','.First_init','') eq 'done';
            die "INITIALIZED" unless ($a->{NOTIFYDEV}//'') eq 'LabSrc' && ($data{MSwitch}{notifyStartup}{phase}//'') eq 'global';
            $modules{MSwitch}{NotifyFn}='mswLabReceive';
            MSwitch_NotifyDev_Set($a,'global');
            DoTrigger('LabSrc','state: off');
            die "Vorzeitiges Event" if keys %seen;
        } elsif ($step==7) {
            die "5s" unless ($a->{NOTIFYDEV}//'') eq 'LabSrc' && ($b->{NOTIFYDEV}//'') eq 'no_trigger';
            DoTrigger('LabSrc','state: on');
            die "Event A" unless $seen{LabA}==1 && !$seen{LabB};
            readingsSingleUpdate($defs{LabSrc},'list','LabSrc',0);
        } else {
            my $states=sub {join('/',map {ReadingsVal($_,'state','-')} qw(LabToggle LabPaused LabLegacy))};
            die "Toggle vor Impuls" unless $states->() eq 'on/inactive/off';
            CommandSet(undef,'LabToggleSrc on');
            die "Toggle Impuls ".$states->() unless $states->() eq 'off/inactive/on';
            CommandSet(undef,'LabPaused active');
            die "Toggle Reaktivierung ".$states->() unless $states->() eq 'off/on/on';
            $checkSafe->(0);
            DoTrigger('LabSafeSrc','probe: freigegeben');
            $checkManual->(0,'probe:freigegeben');
            my $got=ReadingsVal('LabSafe','EVENT','-');
            die "Safemode: Ereignis nach Neustart fehlt ($got)" unless $got eq 'probe:freigegeben';
            $checkSafe->(0);
            die "30s" unless ($b->{NOTIFYDEV}//'') eq 'LabSrc' && !$data{MSwitch}{notifyStartup};
            DoTrigger('LabSrc','state: off');
            die "Event B" unless $seen{LabA}==2 && $seen{LabB}==1;
        }
        1;
    };
    my $why=$@; $why=~s/ at .*//s;
    open my $out,'>>','result' or die $!;
    print $out ($ok?"OK $step\n":"FAIL $why\n"); close $out;
    CommandShutdown(undef,'') if !$ok || !$step || $step==32;
}
my @steps= -e 'state.save' ? (1,7,32) : (0);
InternalTimer(gettimeofday()+($_||1),'mswLabStep',$_,0) for @steps;
1;
MSW_LAB
my $bootSpawn=sub {
    my ($j)=@_;
    my $pid=fork();
    die "fork: $!" unless defined $pid;
    if (!$pid) {
        eval {
            chdir $j->{dir} or die;
            open STDIN,'<','/dev/null' or die;
            open STDOUT,'>>','lab.log' or die;
            open STDERR,'>&',\*STDOUT or die;
            for (glob('/proc/self/fd/*')) { POSIX::close($1) if m{/(\d+)$} && $1>2 }
            if(my $v=$j->{versions}){
                $SIG{CHLD}='DEFAULT';
                POSIX::setpgid(0,0);
                exec '/usr/bin/python3',"$j->{base}/FHEM/MSwitch/MSwitch_Versions.py",$j->{base},$j->{base},"$j->{base}/backup/MSwitch-Versionstests",$j->{dir},$v;
                die "Versionsprüfung: $!";
            }
            exec {$^X} $^X,"-I$j->{base}/FHEM","-I$j->{base}/lib","$j->{base}/fhem.pl",'lab.cfg';
        };
        POSIX::_exit(127);
    }
    $j->{pid}=$pid;
};
my $bootPoll;
$bootPoll=sub {
    my ($j)=@_;
    my $pid=$j->{pid};
    my $wait=$pid ? waitpid($pid,1) : -1;
    my $autoReaped=$wait<0 && $!{ECHILD} && ($SIG{CHLD}//'') eq 'IGNORE';
    my $code=$?;
    my $err=$j->{error};
    if (!$wait) {
        if ($j->{cancel} || time>$j->{deadline}) {
            kill 9,-$pid if $j->{versions};
            kill 9,$pid;
            $j->{error}='Zeitlimit überschritten';
        }
        InternalTimer(gettimeofday()+0.3,$j->{poll},$j,0);
        return;
    }
    delete $j->{pid};
    my $result='';
    if ($j->{dir} && open(my $fh,'<',"$j->{dir}/result")) {local $/; $result=<$fh>//'';close $fh}
    $err||=$1 if $result=~/FAIL ([^\n]+)/;
    if($j->{versions}){
        $err||='Versionsprüfung unvollständig' unless $result eq 'PASS' && ($autoReaped || ($wait>0 && !$code));
        File::Path::remove_tree($j->{dir}) if $j->{dir};
        my $done=delete $j->{done};
        $done->($err?'FAIL':'PASS',$err||'Versionswechsel mit und ohne Config-Device, Schaltung und Rückimport geprüft') if $done && !$j->{cancel};
        return;
    }
    # FHEM verwendet SIGCHLD=IGNORE. Dann sind Protokoll und Shutdown-Meldung erforderlich.
    if ($autoReaped && $j->{dir} && open(my $log,'<',"$j->{dir}/lab.log")) {
        my $ends=grep {/Server shutdown/} <$log>; close $log;
        $err||='Abschluss der Testinstanz fehlt' if $ends!=($j->{second}?2:1);
    } elsif ($wait<0 || $code) { $err||='Testinstanz nicht regulär beendet' }
    if (!$j->{cancel} && !$err && !$j->{second} && $result eq "OK 0\n" && -s "$j->{dir}/state.save") {
        $j->{second}=1;
        if (eval { $bootSpawn->($j); 1 }) {
            InternalTimer(gettimeofday()+0.3,$j->{poll},$j,0);
            return;
        }
        $err='Zweiter Start fehlgeschlagen';
    }
    $err||='Zustandsdatei oder Prüfprotokoll unvollständig' unless $result eq "OK 0\nOK 1\nOK 7\nOK 32\n";
    if ($j->{dir}) {
        File::Path::remove_tree($j->{dir},{error=>\my $errors});
        $err||='Testverzeichnis nicht entfernt' if @$errors;
    }
    my $done=delete $j->{done};
    $done->($err?'FAIL':'PASS',$err||'Readings, INITIALIZED, 5/30 s, Whitelist, Eventzustellung und automatische Triggerfreigabe nach Safemode 1 und Diagnosepause geprüft') if $done && !$j->{cancel};
};
$api->{Boot}=sub {
    my ($done,$version)=@_;
    my $j={poll=>$bootPoll,done=>$done,deadline=>time+($version?260:75),versions=>$version};
    eval {
        require File::Temp; require File::Path; require Cwd; require POSIX;
        my $base=$j->{base}=Cwd::abs_path(AttrVal('global','modpath','.'));
        die unless -f "$base/fhem.pl" && -d '/proc/self/fd';
        my $dir=$j->{dir}=File::Temp::tempdir('mswboot-XXXXXXXX',TMPDIR=>1,CLEANUP=>0);
        if($version){
            die unless $version=~/^[78]$/ && -f "$base/backup/MSwitch-Versionstests/v$version/FHEM/98_MSwitch.pm";
        }else{
        mkdir "$dir/FHEM" or die;
        mkdir "$dir/log" or die;
        for my $file (qw(98_MSwitch.pm 98_dummy.pm 01_FHEMWEB.pm 99_Utils.pm)) {
            symlink "$base/FHEM/$file","$dir/FHEM/$file" or die;
        }
        open my $script,'>',"$dir/lab.pl" or die;
        print $script $bootScript;close $script or die;
        open my $cfg,'>',"$dir/lab.cfg" or die;
        print $cfg <<'MSW_CFG';
attr global modpath .
attr global logfile -
attr global nofork 1
attr global verbose 2
attr global sendStatistics never
attr global statefile ./state.save
{LoadModule("FHEMWEB");; undef}
define LabSrc dummy
define LabSafeSrc dummy
define LabSafe MSwitch
attr LabSafe MSwitch_Mode Full
define LabManual MSwitch
attr LabManual MSwitch_Mode Full
attr LabSafe MSwitch_Safemode 1
define LabA MSwitch
define LabB MSwitch
define LabToggleSrc dummy
define LabToggleOut dummy
define LabToggle MSwitch
attr LabToggle MSwitch_Mode Toggle
define LabPaused MSwitch
attr LabPaused MSwitch_Mode Toggle
define LabLegacy MSwitch
attr LabLegacy MSwitch_Mode Toggle
{do "./lab.pl";; undef}
MSW_CFG
        close $cfg or die;
        }
        $bootSpawn->($j);
        1;
    } or $j->{error}='Start der isolierten Testinstanz fehlgeschlagen';
    InternalTimer(gettimeofday()+0.3,$j->{poll},$j,0);
    return $j;
};


$api->{Names}=sub {
    # Vorher: MSwitch_Test_Names
    my ($n)=@_; return map { $n.'_'.$_ } qw(In Gate A B Other);
};
$api->{CheckIsolation}=sub {
    # Vorher: MSwitch_Test_CheckIsolation
    my ($h)=@_;
    die "Testgeraet nicht autorisiert" unless MSwitch_Test_IsDevice($h);
    die 'Testname fuer fehlendes Ziel ist belegt' if exists $defs{$h->{NAME}.'_Missing'};
    for my $n (MSwitch_Test_Names($h->{NAME})) {
        die "Testdummy fehlt oder ist nicht eindeutig: $n" unless
            ref($defs{$n}) eq 'HASH' && ($defs{$n}{TYPE}//'') eq 'dummy' && AttrVal($n,'room','') eq '00_Testlauf'
            && ReadingsVal($n,'.MSwitch_TestOwner','') eq $MSW_TEST_MARK;
    }
};
$api->{Cmd}=sub {
    # Vorher: MSwitch_Test_Cmd
    my ($cmd)=@_; my $answer=AnalyzeCommandChain(undef,$cmd);
    die "$cmd -> $answer" if defined($answer) && $answer ne '' && $answer ne 'OK';
    return;
};
$api->{Attr}=sub {
    # Vorher: MSwitch_Test_Attr
    my ($h,$key,$val)=@_;
    return if AttrVal($h->{NAME},$key,'__MSW_UNSET__') eq "$val";
    MSwitch_Test_Cmd("attr ".$h->{NAME}." $key $val");
    die "Attribut $key nicht uebernommen" unless AttrVal($h->{NAME},$key,'') eq "$val";
};
$api->{Reading}=sub {
    # Vorher: MSwitch_Test_Reading
    my ($n,$r,$v,$ev)=@_; readingsSingleUpdate($defs{$n},$r,$v,$ev//0);
    $defs{$n}{STATE}=$v if $r eq 'state' && ($defs{$n}{TYPE}//'') eq 'dummy';
};
# Native V6.3 field order: exactly 23 entries, no runtime-only fields.
$api->{Row}=sub {
    # Vorher: MSwitch_Test_Row
    my ($target,$i,$id,$o)=@_;
    return [ "$target-AbsCmd".$i, $o->{on}//'on', $o->{off}//'off',
      $o->{arg}//'', $o->{offarg}//'', $o->{dm}//'delay0', $o->{dm2}//'delay0',
      $o->{delay}//'00:00:00', $o->{delay2}//'00:00:00', $o->{cond}//'', $o->{cond2}//'',
      $o->{repeat}//0, $o->{interval}//0, $o->{prio}//1, $id, $o->{comment}//'',
      $o->{exit}//0,$o->{exit2}//0,$i,0,$o->{recheck}//0,$o->{countdown}//'',$o->{countdown2}//'' ];
};
# Each case specifies an independent expectation. The real FHEM target state and
# actual dispatch count are checked, not last_exec_cmd or a synthetic PASS.
$api->{Plan}=sub {
    # Vorher: MSwitch_Test_Plan
    my ($n)=@_; my ($in,$gate,$a,$b,$other)=MSwitch_Test_Names($n);
    my (@cases,@rows,%indices);
    my $next=100;
    my $case=sub {
        my ($label,$opts,@actions)=@_;
        my $id=++$next;
        my $group=$opts->{group}//($label=~/^FreeCmd/?'FreeCmd':$label=~/^Event/?'Events':
            $label=~/^Zeittimer/?'Timer':$label=~/Delay/?'Delay':$label=~/Wiederholung/?'Repeat':'Basis');
        my $rowid=$opts->{rowid}//$id;
        push @cases,{ id=>$id,group=>$group,label=>$label, action=>'cmd1', expected=>'on', count=>1, wait=>0.15,
          %$opts, rowid=>$rowid };
        for my $act (@actions) {
            my ($target,$arg)=@$act;
            if ($arg->{repeat}) {
                $cases[-1]{timing}={n=>$arg->{repeat},step=>$arg->{interval}};
                $cases[-1]{wait}=($opts->{delaySec}//0)+$arg->{repeat}*$arg->{interval}+0.75;
            }
            push @rows,MSwitch_Test_Row($target,++$indices{$target},$rowid,{%$arg,comment=>"T$id $label"});
        }
    };
    # ID 0 exclusively for normal on/off, Notify and fixed time event exercises.
    push @rows,MSwitch_Test_Row($a,++$indices{$a},0,{comment=>'Event/Timer Standard CMD1/CMD2'});
    $case->('CMD1 direkt',{},[$a,{}]);
    $case->('CMD2 direkt',{action=>'cmd2', initial=>'on', expected=>'off'},[$a,{}]);
    $case->('ID ohne Treffer',{rowid=>99999,expected=>'off',count=>0});
    $case->('Zwei Zielgeraete',{b=>'on',count=>2},[$a,{}],[$b,{prio=>2}]);
    $case->('Prioritaet: spaeterer Zweig gewinnt',{expected=>'off',count=>2},[$a,{on=>'off',prio=>2}],[$a,{on=>'on',prio=>1}]);
    $case->('Abbruch nach CMD1',{b=>'off'},[$a,{exit=>1,prio=>1}],[$b,{prio=>2}]);
    $case->('Abbruch nach CMD2',{action=>'cmd2',initial=>'on',expected=>'off',b=>'off'},[$a,{exit2=>1,prio=>1}],[$b,{off=>'on',prio=>2}]);
    $case->('Keine Aktion',{expected=>'off',count=>0},[$a,{on=>'no_action'}]);
    my $yes="[$gate:state] eq \"open\"";
    my $no="[$gate:state] eq \"closed\"";
    $case->('Bedingung wahr',{},[$a,{cond=>$yes}]);
    $case->('Bedingung falsch',{expected=>'off',count=>0},[$a,{cond=>$no}]);
    $case->('CMD2 Bedingung wahr',{action=>'cmd2',initial=>'on',expected=>'off'},[$a,{cond2=>$yes}]);
    $case->('CMD2 Bedingung falsch',{action=>'cmd2',initial=>'on',expected=>'on',count=>0},[$a,{cond2=>$no}]);
    $case->('Text ungleich',{},[$a,{cond=>"[$gate:state] ne \"closed\""}]);
    for my $cmp (['==',42,1],['!=',42,0],['>',41,1],['<',43,1],['>=',42,1],['<=',41,0]) {
        my ($op,$v,$pass)=@$cmp;
        $case->("Numerischer Vergleich $op $v",{expected=>$pass?'on':'off',count=>$pass},[$a,{cond=>"[$gate:number:d] $op $v"}]);
    }
    $case->('AND: beide wahr',{},[$a,{cond=>"$yes AND [$gate:number:d] == 42"}]);
    $case->('AND: ein Operand falsch',{expected=>'off',count=>0},[$a,{cond=>"$yes AND $no"}]);
    $case->('OR: ein Operand wahr',{},[$a,{cond=>"$no OR $yes"}]);
    $case->('Klammern verschachtelt',{},[$a,{cond=>"($no OR $yes) AND ([$gate:number:d] == 42)"}]);
    $case->('Fehlendes Reading',{expected=>'off',count=>0},[$a,{cond=>"[$gate:not_present] eq \"open\""}]);
    $case->('Fehlendes Zieldevice (Soll-Fehler)',{expected=>'off',diagnostic=>1},[$n.'_Missing',{}]);
    $case->('Ungueltige Bedingung (Soll-Fehler)',{expected=>'off',count=>0,diagnostic=>1},[$a,{cond=>'1 +'}]);
    $case->('Zeitfenster ganzer Tag',{},[$a,{cond=>'[00:00-23:59]'}]);
    $case->('Zeitfenster negiert',{expected=>'off',count=>0},[$a,{cond=>'[!00:00-23:59]'}]);
    $case->('Ungueltige Uhrzeit (Soll-Fehler)',{expected=>'off',count=>0,diagnostic=>1},[$a,{cond=>'[25:00-26:00]'}]);
    $case->('Readingersetzung',{expected=>'open'},[$a,{on=>"[$gate:state]"}]);
    $case->('Toggle off -> on',{},[$a,{on=>'MSwitchtoggle',arg=>'[on,off]:[on,off]:[state]'}]);
    $case->('Toggle on -> off',{initial=>'on',expected=>'off'},[$a,{on=>'MSwitchtoggle',arg=>'[on,off]:[on,off]:[state]'}]);
    $case->('Delay CMD1 Planung und Faelligkeit',{early=>'off',wait=>2.8,source=>'delay'},[$a,{delay=>'00:00:02'}]);
    $case->('Delay CMD2',{action=>'cmd2',initial=>'on',early=>'on',expected=>'off',wait=>2.8,source=>'delay'},[$a,{delay2=>'00:00:02'}]);
    $case->('Delay0: Bedingung nur Planung',{early=>'off',change=>'closed',wait=>2.8,source=>'delay'},[$a,{delay=>'00:00:02',cond=>$yes}]);
    $case->('Delay1: Bedingung bei Faelligkeit falsch',{early=>'off',change=>'closed',expected=>'off',count=>0,wait=>2.8},[$a,{delay=>'00:00:02',dm=>'delay1',cond=>$yes}]);
    $case->('Delay2: Bedingung erst bei Faelligkeit wahr',{gate=>'closed',change=>'open',early=>'off',wait=>2.8,source=>'delay'},[$a,{delay=>'00:00:02',dm=>'delay2',cond=>$yes}]);
    $case->('Delay0: Planung abgelehnt',{expected=>'off',count=>0,wait=>2.8},[$a,{delay=>'00:00:02',cond=>$no}]);
    $case->('Delay loeschen',{cancel=>'delay',early=>'off',expected=>'off',count=>0,wait=>2.8},[$a,{delay=>'00:00:02'}]);
    $case->('Mehrere Delays loeschen',{cancel=>'delay',early=>'off',expected=>'off',count=>0,wait=>3.8},[$a,{delay=>'00:00:02'}],[$b,{delay=>'00:00:03',prio=>2}]);
    $case->('Wiederholung einmal',{count=>2,source=>'repeat'},[$a,{repeat=>1,interval=>1}]);
    $case->('Wiederholung zweimal',{count=>3,source=>'repeat'},[$a,{repeat=>2,interval=>1}]);
    $case->('Wiederholung Bedingung sperrt',{change=>'closed',count=>1},[$a,{repeat=>1,interval=>1,cond=>$yes,recheck=>1}]);
    $case->('Wiederholung loeschen',{cancel=>'repeat',count=>1},[$a,{repeat=>1,interval=>1}]);
    $case->('Switching once',{once=>1,twice=>1},[$a,{}]);
    $case->('Debug 2 Simulation',{simulation=>1,expected=>'off',count=>0},[$a,{}]);
    $case->('Deaktiviertes Device',{disabled=>1,expected=>'off',count=>0},[$a,{}]);
    $case->('Event CMD1 exakt',{rowid=>0,action=>'eventOn',source=>'event'});
    $case->('Event CMD2 exakt',{rowid=>0,action=>'eventOff',initial=>'on',expected=>'off',source=>'event'});
    $case->('Event ohne Treffer',{rowid=>0,action=>'eventMiss',expected=>'off',count=>0});
    $case->('Event anderer Sender',{rowid=>0,action=>'eventOther',expected=>'off',count=>0});
    $case->('Event Regex',{rowid=>0,action=>'eventRegex',source=>'event'});
    $case->('Event globale Bedingung wahr',{rowid=>0,action=>'eventOn',triggercond=>$yes,source=>'event'});
    $case->('Event globale Bedingung falsch',{rowid=>0,action=>'eventOn',triggercond=>$no,expected=>'off',count=>0});
    $case->('Event all_events Whitelist erlaubt',{rowid=>0,action=>'eventWhite',source=>'event'});
    $case->('Event all_events Whitelist verweigert',{rowid=>0,action=>'eventWhiteOther',expected=>'off',count=>0});
    $case->('Eventverteiler CMD1 mit separater ID',{action=>'eventRoute',source=>'event',expected=>'route'},[$a,{on=>'route'}]);
    $case->('Eventverteiler CMD2 mit separater ID',{action=>'eventRouteOff',source=>'event',expected=>'routeoff'},[$a,{off=>'routeoff'}]);
    $case->('Eventvariable EVTPART3 im Standardzweig',{action=>'eventRoute',source=>'event',expected=>'go'},[$a,{on=>'$EVTPART3'}]);
    $case->('Eventhistorie speichert Originalevent',{rowid=>0,action=>'eventOn',source=>'event',history=>1});
    $case->('Full: Zustand on',{rowid=>0,action=>'stateOn',source=>'set',mode=>'Full',deviceState=>'on'});
    $case->('Full: Zustand off',{rowid=>0,action=>'stateOff',source=>'set',mode=>'Full',initial=>'on',expected=>'off',deviceState=>'off'});
    $case->('Zeittimer CMD1 real faellig',{rowid=>0,action=>'timer1',source=>'timer',wait=>5.3,early=>'off'});
    $case->('Zeittimer CMD2 real faellig',{rowid=>0,action=>'timer2',source=>'timer',wait=>5.3,initial=>'on',early=>'on',expected=>'off'});
    $case->('Zeittimer global gesperrt',{rowid=>0,action=>'timer1',timecond=>1,triggercond=>$no,wait=>5.3,expected=>'off',count=>0});
    {
        $case->('FreeCmd FHEM Block',{},['FreeCmd',{on=>'cmd',arg=>"set $a on"}]);
        $case->('FreeCmd Perl direkt',{},['FreeCmd',{on=>'cmd',arg=>"{fhem(\"set $a on\")}"}]);
        $case->('FreeCmd CMD2 Perl',{action=>'cmd2',initial=>'on',expected=>'off'},['FreeCmd',{off=>'cmd',offarg=>"{fhem(\"set $a off\")}"}]);
        $case->('FreeCmd mehrzeilig Block',{b=>'on'},['FreeCmd',{on=>'cmd',arg=>"set $a on;set $b on"}]);
        $case->('FreeCmd mehrzeilig Line',{line=>1,b=>'on',count=>2},['FreeCmd',{on=>'cmd',arg=>"set $a on;set $b on"}]);
        $case->('FreeCmd Perl Eventvariable',{action=>'eventRoute',source=>'event',expected=>'go'},['FreeCmd',{on=>'cmd',arg=>'{fhem("set '.$a.' ".$EVTPART3)}'}]);
        $case->('FreeCmd Perl Delay mit Eventvariable',{action=>'eventRoute',early=>'off',wait=>2.8,source=>'delay',expected=>'go'},['FreeCmd',{on=>'cmd',arg=>'{fhem("set '.$a.' ".$EVTPART3)}',delay=>'00:00:02'}]);
        $case->('FreeCmd Perl Delay',{early=>'off',wait=>2.8,source=>'delay'},['FreeCmd',{on=>'cmd',arg=>"{fhem(\"set $a on\")}",delay=>'00:00:02'}]);
        $case->('FreeCmd Perl Repeat',{count=>2,source=>'repeat'},['FreeCmd',{on=>'cmd',arg=>"{fhem(\"set $a on\")}",repeat=>1,interval=>1}]);
        $case->('FreeCmd Perl Ausnahme (Soll-Fehler)',{expected=>'off',diagnostic=>1},['FreeCmd',{on=>'cmd',arg=>'{die("MSW_TEST_INTENTIONAL_PERL") }'}]);
        $case->('FreeCmd Fehler im FHEM-Befehl (Soll-Fehler)',{expected=>'off',diagnostic=>1},['FreeCmd',{on=>'cmd',arg=>'MSW_TEST_INTENTIONAL_UNKNOWN_COMMAND'}]);
        $case->('FreeCmd Fehler im Delay (Soll-Fehler)',{expected=>'off',diagnostic=>1,wait=>2.8,source=>'delay'},['FreeCmd',{on=>'cmd',arg=>'{die("MSW_TEST_INTENTIONAL_DELAY")}',delay=>'00:00:02'}]);
        $case->('FreeCmd Fehler im Repeat (Soll-Fehler)',{expected=>'off',diagnostic=>1,count=>2,source=>'repeat'},['FreeCmd',{on=>'cmd',arg=>'{die("MSW_TEST_INTENTIONAL_REPEAT")}',repeat=>1,interval=>1}]);
    }
    # Keep historical IDs. New ranges are shared across both fixtures.
    $next=299;
    my @truth=($no,$yes);
    for my $side (1,2) {
        my $second=$side==2;
        my ($cmd,$cond,$delay,$dm,$exit)=$second ? qw(off cond2 delay2 dm2 exit2) : qw(on cond delay dm exit);
        my $act="cmd$side";
        my $check=sub {
            my ($label,$expr,$ok)=@_;
            $case->("CMD$side $label",{group=>'Logik',action=>$act,count=>$ok,expected=>$ok?'hit':'off'},
                [$a,{$cond=>$expr,$cmd=>'hit'}]);
        };
        for my $mask (0..7) {
            my ($x,$y,$z)=map { ($mask>>$_)&1 } 0..2;
            my ($p,$q,$s)=@truth[$x,$y,$z];
            $check->("(A OR B) AND C $x$y$z","($p OR $q) AND $s",($x||$y)&&$z);
            $check->("A OR (B AND C) $x$y$z","$p OR ($q AND $s)",$x||($y&&$z));
        }
        for my $pair (['==','010'],['!=','101'],['<','001'],['>','100'],['<=','011'],['>=','110']) {
            my ($op,$bits)=@$pair;
            for my $v (41..43) {
                $check->("Grenze $op $v","[$gate:number:d] $op $v",substr($bits,$v-41,1));
            }
        }
        for my $pass (0,1) {
            for my $stop (0,1) {
                for my $reverse (0,1) {
                    my $also=($pass && $stop)?0:1;
                    my @branches=([$a,{$cond=>$truth[$pass],$cmd=>'first',prio=>1,$exit=>$stop}],
                                  [$b,{$cmd=>'second',prio=>2}]);
                    @branches=reverse @branches if $reverse;
                    $case->("CMD$side Prioritaet Bedingung=$pass Exit=$stop umgekehrt=$reverse",
                      {action=>$act,group=>'Zweige',expected=>$pass?'first':'off',b=>$also?'second':'off',
                       count=>$pass+$also},@branches);
                }
            }
            $case->("CMD$side Verteiler mit Zweigbedingung $pass",
                {action=>$second?'eventRouteOff':'eventRoute',group=>'Events',expected=>$pass?'go':'off',
                 count=>$pass,($pass?(source=>'event'):())},[$a,{$cond=>$truth[$pass],$cmd=>'$EVTPART3'}]);
            $case->("CMD$side parallele Zweige mit Gegenbedingung $pass",
                {action=>$act,group=>'Zweige',expected=>$pass?'hit':'off',b=>$pass?'off':'hit'},
                [$a,{$cond=>$truth[$pass],$cmd=>'hit'}],[$b,{$cond=>$truth[1-$pass],$cmd=>'hit',prio=>2}]);
        }
        for my $type (0..2) {
            for my $before (0,1) {
                for my $after (0,1) {
                    my $pass=($type==0?$before:$type==1?($before&&$after):$after);
                    $case->("CMD$side Delay$type Planung=$before Faelligkeit=$after",
                        {action=>$act,group=>'Delay',gate=>$before?'open':'closed',change=>$after?'open':'closed',
                         early=>'off',wait=>1.65,expected=>$pass?'hit':'off',count=>$pass,($pass?(source=>'delay'):())},
                        [$a,{$cmd=>'hit',$cond=>$yes,$dm=>"delay$type",$delay=>'00:00:01'}]);
                }
            }
        }
        $case->("CMD$side sofort und verzoegert",{action=>$act,group=>'Delay',wait=>1.7,early=>'off',
            expected=>'later',b=>'now',count=>2,source=>'delay'},
            [$a,{$cmd=>'later',$delay=>'00:00:01'}],[$b,{$cmd=>'now',prio=>2}]);
        $case->("CMD$side Wiederholung mit Abbruch",{action=>$act,group=>'Repeat',
            expected=>'hit',cancel=>'repeat'},[$a,{$cmd=>'hit',repeat=>2,interval=>1}]);
        for my $recheck (0,1) {
            $case->("CMD$side Wiederholung erneute Bedingung=$recheck",
                {group=>'Repeat',action=>$act,expected=>'hit',change=>'closed',
                 count=>$recheck?1:3,(!$recheck?(source=>'repeat'):())},
                [$a,{$cmd=>'hit',$cond=>$yes,repeat=>2,interval=>1,recheck=>$recheck}]);
        }
        for my $block (qw(simulation disabled)) {
            $case->("CMD$side $block beide Ziele",{action=>$act,group=>'Schutz',$block=>1,expected=>'off',count=>0},
                [$a,{$cmd=>'hit'}],[$b,{$cmd=>'hit',prio=>2}]);
        }
    }
    $next=499;
    for my $ev (qw(eventOn eventOff eventRegex eventMiss eventOther eventWhite eventWhiteOther)) {
        for my $allow (0,1) {
            my $off=$ev eq 'eventOff';
            my $pass=$allow && $ev !~ /Miss|Other/ ? 1:0;
            $case->("$ev Triggerbedingung=$allow",{group=>'Events',rowid=>0,action=>$ev,
                triggercond=>$truth[$allow],initial=>$off?'on':'off',expected=>($off!=$pass)?'on':'off',
                count=>$pass,($pass?(source=>'event'):())});
        }
    }
    for my $side (1,2) {
        for my $filter (qw(heute andererTag monat andererMonat kalender konflikt separat)) {
            my $pass=$filter =~ /^(heute|monat|kalender|separat)$/ ? 1:0;
            my $off=$side==2;
            $case->("CMD$side Timer $filter",{action=>"timer$side",group=>'Timer',rowid=>0,filter=>$filter,
                initial=>$off?'on':'off',early=>$off?'on':'off',expected=>($off!=$pass)?'on':'off',
                wait=>4.65,count=>$pass,($pass?(source=>'timer'):())});
        }
    }
    for my $bad (qw(TIME=25:00 RANDOM=06:60-07:00 REPEAT=00:00*07:00-06:00)) {
        $case->("Parser verwirft $bad",{action=>'timer1',rowid=>0,group=>'Timer',invalid=>$bad,diagnostic=>1,
            expected=>'off',count=>0,wait=>0.25});
    }
    {
        $next=699;
        for my $side (1,2) {
            my ($cmd,$arg,$cond,$delay)=$side==1?qw(on arg cond delay):qw(off offarg cond2 delay2);
            for my $perl (0,1) {
                my $text=$perl ? qq({fhem("set $a hit")}) : "set $a hit";
                for my $mode (qw(direkt bedingt gesperrt simuliert delay geloescht repeat event)) {
                    my $del=$mode =~ /^(delay|geloescht)$/;
                    my $repeat=$mode eq 'repeat';
                    my $pass=$mode =~ /^(gesperrt|simuliert|geloescht)$/ ? 0:1;
                    my $event=$mode eq 'event';
                    $case->("FreeCmd CMD$side ".($perl?'Perl':'FHEM')." $mode",
                        {group=>'FreeCmd',action=>$event?($side==1?'eventRoute':'eventRouteOff'):"cmd$side",
                         count=>$repeat?2:$pass,expected=>$pass?'hit':'off',simulation=>$mode eq 'simuliert',
                         ($del?(early=>'off',wait=>1.7):()),($mode eq 'geloescht'?(cancel=>'delay'):()),
                         ($mode eq 'delay'?(source=>'delay'):()),($repeat?(source=>'repeat'):()),
                         ($event?(source=>'event'):())},
                        ['FreeCmd',{$cmd=>'cmd',$arg=>$text,$cond=>$mode eq 'bedingt'?$yes:$mode eq 'gesperrt'?$no:'',
                           ($del?($delay=>'00:00:01'):()),($repeat?(repeat=>1,interval=>1):())}]);
                }
            }
        }
    }

    # Eigener Nummernbereich, damit vorhandene Test-IDs stabil bleiben.
    $next=799;
    for my $side (1,2) {
        my ($cmd,$delay)=$side==1?qw(on delay):qw(off delay2);
        $case->("CMD$side Delay und Wiederholung",
            {group=>'Repeat',action=>"cmd$side",delaySec=>1,early=>'off',expected=>'hit',count=>3,source=>'repeat'},
            [$a,{$cmd=>'hit',$delay=>'00:00:01',repeat=>2,interval=>1}]);
    }
    for my $mode (qw(Abbruch Simulation)) {
        $case->("Delay und Wiederholung mit $mode",
            {group=>'Repeat',delaySec=>1,early=>'off',expected=>'off',count=>0,
             ($mode eq 'Abbruch'?(cancel=>'delay'):(simulation=>1))},
            [$a,{delay=>'00:00:01',repeat=>1,interval=>1}]);
    }
    {
        for my $side (1,2) {
            my ($cmd,$arg,$delay)=$side==1?qw(on arg delay):qw(off offarg delay2);
            for my $perl (0,1) {
                my $text=$perl ? qq({fhem("set $a hit")}) : "set $a hit";
                $case->("FreeCmd CMD$side ".($perl?'Perl':'FHEM')." Delay und Wiederholung",
                    {group=>'FreeCmd',action=>"cmd$side",delaySec=>1,early=>'off',expected=>'hit',count=>2,source=>'repeat'},
                    ['FreeCmd',{$cmd=>'cmd',$arg=>$text,$delay=>'00:00:01',repeat=>1,interval=>1}]);
            }
        }
    }
    # Relative Delays: direkte Dezimalwerte, Perl, Null, dynamische Readings
    # und absichtlich ungueltige Ausdruecke. Pruefung von Planung und Dispatch.
    $next=3299;
    for my $side (1,2) {
        my ($cmd,$delay,$dm)=$side==1?qw(on delay dm):qw(off delay2 dm2);
        for my $mode (qw(delay0 delay1 delay2)) {
            for my $pair (['0.2',0.2],['1.5',1.5],['{0.2}',0.2],['0.001',0.001]) {
                my ($raw,$seconds)=@$pair;
                $case->("CMD$side $mode Dezimalsekunden $raw",
                    {group=>'Delay',action=>"cmd$side",expected=>'hit',early=>'off',count=>1,
                      wait=>$seconds+0.8,delaySec=>$seconds,verifyDelayPlan=>1,source=>'delay'},
                    [$a,{$cmd=>'hit',$delay=>$raw,$dm=>$mode}]);
            }
            $case->("CMD$side $mode Null-Decimal",
                {group=>'Delay',action=>"cmd$side",expected=>'hit',count=>1,source=>'set'},
                [$a,{$cmd=>'hit',$delay=>'0.0',$dm=>$mode}]);
            for my $raw ('-0.2','abc','1:02:03') {
                $case->("CMD$side $mode Ungueltiger Delay $raw",
                    {group=>'Delay',action=>"cmd$side",expected=>'off',count=>0,diagnostic=>1,wait=>0.4},
                    [$a,{$cmd=>'hit',$delay=>$raw,$dm=>$mode}]);
            }
        }
        $case->("CMD$side Delay aus Reading 0.2",
            {group=>'Delay',action=>"cmd$side",expected=>'hit',early=>'off',count=>1,delayReading=>'0.2',
              wait=>1,delaySec=>0.2,verifyDelayPlan=>1,source=>'delay'},
            [$a,{$cmd=>'hit',$delay=>"[$gate:delay_ms]"}]);
        $case->("CMD$side Delay Perl-Ausnahme",
            {group=>'Delay',action=>"cmd$side",expected=>'off',count=>0,diagnostic=>1,wait=>0.4},
            [$a,{$cmd=>'hit',$delay=>'{die("MSW_TEST_DELAY_VALUE")}'}]);
        my $arg=$side==1?'arg':'offarg';
        $case->("FreeCmd CMD$side Dezimalsekunden 0.2",
            {group=>'FreeCmd',action=>"cmd$side",expected=>'hit',early=>'off',count=>1,
                wait=>1,delaySec=>0.2,verifyDelayPlan=>1,source=>'delay'},
            ['FreeCmd',{$cmd=>'cmd',$arg=>"set $a hit",$delay=>'0.2'}]);
    }
    # Synchron ausgefuehrte Modulpruefungen. Keine Referenz auf den Lauf im Plan.
    my $probe=sub {
        my ($group,$label,$want,$fn)=@_;
        $case->($label,{group=>$group,action=>'probe',count=>0,wait=>0,expected=>$want,probe=>$fn});
    };
    $next=899;
    # Sollkatalog je Modus, unabhaengig von der zur Laufzeit geladenen Attributliste.
    # Spalten: normal, Dummy, aktiver Dummy. "-" fehlt, "*" freies Feld.
    my $specs=<<'CATALOG';
MSwitch_Activate_MSwitchcmds - - -
MSwitch_CMD_processing block,line block,line block,line
MSwitch_Comment_to_Room 0,1 0,1 0,1
MSwitch_Comments 0,1 - -
MSwitch_Condition_Time 0,1 - -
MSwitch_Debug 0,1,2,3 0,1 0,1,2,3,4
MSwitch_Delay_Count 0,1,5,10,30,60 0,1,5,10,30,60 0,1,5,10,30,60
MSwitch_DeleteCMDs manually,automatic,nosave - manually,automatic,nosave
MSwitch_Delete_Delays 0,1,2,3,4 - 0,1,2,3
MSwitch_Device_Groups textField-long - textField-long
MSwitch_EventMap textField-long - textField-long
MSwitch_Event_Wait textField-long - -
MSwitch_Eventhistory 0,1,2,3,4,5,10,20,30,40,50,60,70,80,90,100,150,200 - 0,1,2,3,4,5,10,20,30,40,50,60,70,80,90,100,150,200
MSwitch_Eventhistory_realtime_to_Reading 0,1 - 0,1
MSwitch_Eventhistory_timestamp_to_Reading 0,1 - 0,1
MSwitch_Eventhistory_to_Reading 0,1 - 0,1
MSwitch_Expert 0,1 0,1 0,1
MSwitch_Extensions 0,1 - 0,1
MSwitch_ExtraktHTTPMapping textField-long - textField-long
MSwitch_ExtraktHTTP_max * - *
MSwitch_ExtraktfromHTTP textField-long - textField-long
MSwitch_Format_Lastdelay * * *
MSwitch_Func_AVG textField-long - -
MSwitch_Func_DIFF textField-long - -
MSwitch_Func_TEND textField-long - -
MSwitch_Help 0,1 0,1 0,1
MSwitch_INIT save,cfg save,cfg save,cfg
MSwitch_Ignore_Types textField-long - textField-long
MSwitch_Include_Devicecmds 0,1 - -
MSwitch_Include_MSwitchcmds - - -
MSwitch_Include_Webcmds - - -
MSwitch_Language * * *
MSwitch_Mode Full,Notify,Toggle,Dummy Full,Notify,Toggle,Dummy Full,Notify,Toggle,Dummy
MSwitch_Modul_Mode 0,1 - 0,1
MSwitch_RandomNumber * - -
MSwitch_RandomTime * - -
MSwitch_Read_Log 0,1 - -
MSwitch_Readings textField-long textField-long textField-long
MSwitch_Reset_EVT_CMD1_COUNT * - -
MSwitch_Reset_EVT_CMD2_COUNT * - -
MSwitch_Safemode 0,1,2 0,1,2 0,1,2
MSwitch_Selftrigger_always 0,1,2 0,1,2 0,1,2
MSwitch_Sequenz textField-long - -
MSwitch_Sequenz_time * - -
MSwitch_Snippet textField-long - textField-long
MSwitch_Startdelay 0,10,20,30,60,90,120 - -
MSwitch_State_Counter off,24_Hours,manuell,after_switch off,24_Hours,manuell,after_switch off,24_Hours,manuell,after_switch
MSwitch_Statistic 0,1 0,1 0,1
MSwitch_Switching_once 0,1 - 0,1
MSwitch_SysExtension 0,1,2 0,1,2 0,1,2
MSwitch_Wait * - -
MSwitch_generate_Events 0,1 0,1 0,1
MSwitch_generate_Events_selected textField-long textField-long textField-long
MSwitch_lastState textField-long textField-long textField-long
MSwitch_setList textField-long - textField-long
MSwitch_use_WebWidgets 0,1 0,1 0,1
disable 0,1 0,1 0,1
disabledForIntervals * * *
readingList textField-long textField-long textField-long
setList textField-long textField-long textField-long
stateFormat textField-long textField-long textField-long
useSetExtensions 0,1 0,1 0,1
CATALOG
    my %known;
    $specs.="MSwitch_EventLimit 100,500,1000,2000,5000,10000 - 100,500,1000,2000,5000,10000\nMSwitch_HistoryLimit 100,500,1000,2000,5000,10000 - 100,500,1000,2000,5000,10000\nMSwitch_EventCollect value,reading - value,reading\nMSwitch_LogMaxMB 0,1,2,5,10,20,50 0,1,2,5,10,20,50 0,1,2,5,10,20,50\n";
    for my $row (split /\n/,$specs) {
        my ($key,@spec)=split / /,$row;
        if(join(' ',@spec) eq '- - -'){
            $probe->('Attribute',"$key - Migration",'OK',sub {
                my $map=MSwitch_ConfigAttr_CatalogMap();
                return 'Migration fehlt' unless MSwitch_UI_RetiredAttr($key);
                my $v={defaults=>{enabled=>'on',attrs=>{$key=>1,MSwitch_Include_Devicecmds=>1}}};
                MSwitch_LegacyCmdDefaults($v);
                return 'Vorgaben' if exists $v->{defaults}{attrs}{$key} || !$v->{defaults}{attrs}{MSwitch_Include_Devicecmds};
                return exists($map->{$key}) || MSwitch_ConfigAttr_Defaultable($key) ? 'Altattribut aktiv' : 'OK';
            });
            next;
        }
        $known{$key}=1;
        $next=969 if $key eq 'MSwitch_EventLimit';
        $probe->('Attribute',"$key - Modi und Eingabewerte",'OK',sub {
            my $lists=MSwitch_ConfigAttr_Lists();
            my @mode=qw(normal dummy activeDummy);
            for my $i (0..2) {
                my $m=$mode[$i];
                my $actual=$lists->{$m}{$key};
                return "$m event-aggregator fehlt" if $key eq 'useSetExtensions' && $m ne 'dummy'
                    && ($readingFnAttributes//'')=~/\bevent-aggregator\b/ && !exists $lists->{$m}{'event-aggregator'};
                my $want=$spec[$i];
                if ($want eq '-') {return "$m unerwartet vorhanden" if defined $actual; next}
                return "$m fehlt" unless defined $actual;
                return "$m erwartet $want erhalten $actual" if $key ne 'MSwitch_Language' && ($actual||'*') ne $want;
                my @values=@{MSwitch_ConfigAttr_Options($key,$actual)};
                for my $val (@values) {
                    return "$m lehnt $val ab" if MSwitch_ConfigAttr_ValueError($key,$actual,$val);
                }
                return "$m unbekannte Option akzeptiert" if @values && !MSwitch_ConfigAttr_ValueError($key,$actual,'__invalid__');
                return "$m NUL akzeptiert" unless MSwitch_ConfigAttr_ValueError($key,$actual,"x\0y");
            }
            return 'OK';
        });
    }
    $next=962;
    $probe->('Attribute','Neue Modulattribute ohne Sollvorgabe','',sub {
        my $map=MSwitch_ConfigAttr_CatalogMap();
        return join ',',sort grep { /^MSwitch_/ && !$known{$_} } keys %$map;
    });
    $next=999;
    for my $key (qw(MSwitch_Readings MSwitch_Sequenz MSwitch_Device_Groups MSwitch_ExtraktfromHTTP MSwitch_Reset_EVT_CMD1_COUNT MSwitch_Reset_EVT_CMD2_COUNT MSwitchcmd MSwitch_Mode MSwitch_Debug MSwitch_Expert MSwitch_Help)) {
        if($key eq 'MSwitchcmd'){
            $probe->('Vorgaben','Alte Befehlserweiterung aus Katalog entfernt','0',sub {my $m=MSwitch_ConfigAttr_CatalogMap();return exists($m->{$key})?1:0});
            next;
        }
        my $want=$key=~/_(Expert|Help)$/?'1/0':$key=~/_(Mode|Debug)$/?'1/1':'0/1';
        $probe->('Vorgaben',"$key Vorgabe/Risiko",$want,sub {
            return MSwitch_ConfigAttr_Defaultable($key).'/'.MSwitch_ConfigAttr_Risky($key);
        });
    }
    for my $mode (qw(Notify Toggle Full Dummy)) {
        for my $self (0..2) {
            $probe->('Vorgaben',"$mode Selbsttrigger $self",$mode eq 'Dummy'?($self?'activeDummy':'dummy'):'normal',
                sub {MSwitch_ConfigAttr_ModeKey($mode,$self)});
        }
    }
    for my $key (qw(MSwitch_RandomNumber MSwitch_ExtraktHTTP_max MSwitch_RandomTime)) {
        my @v=$key eq 'MSwitch_RandomTime'?('00:00:00-23:59:59','08:00:00-08:00:00','23:59:59-00:00:00','00:00:00-24:00:00','x'):('0','-1','1.5','x','1 2');
        for my $i (0..$#v) {
            $probe->('Vorgaben',"$key $v[$i]",$i?0:1,sub {MSwitch_ConfigAttr_ValueError($key,'',$v[$i])?0:1});
        }
    }
    for my $old (qw(MSwitch_Style MSwitch_Futurelevel)) {
        $probe->('Vorgaben',"$old abgewiesen",1,sub {MSwitch_Attr('set',$n,$old,1)?1:0});
    }
    $next=1099;
    for my $debug (0..3) {
        for my $sel (qw(6 7 6+7 8 6+8)) {
            $probe->('Diagnose',"Debug $debug ignoriert Altwert $sel",$debug<2?'':'78',sub {
                $attr{$n}{MSwitch_Debug}=$debug; $attr{$n}{MSwitch_LogLevel}=$sel;
                local $data{MSwitch}{Log}=$n;
                return join '',grep {MSwitch_Log_Enabled($n,$_)} 6..8;
            });
        }
    }
    for my $v (qw(5 6+7+8 9 error)) {
        $probe->('Diagnose',"LogLevel $v ablehnen",1,sub {
            return 'akzeptiert' unless MSwitch_Attr('set',$n,'MSwitch_LogLevel',$v);
            return 1;
        });
    }
    for my $mask (0..15) {
        my ($off,$trip,$safe,$state)=map {($mask>>$_)&1} 0..3;
        my $stage=$mask==15?1:0;
        my $stale=($trip||$safe||$state)&&!$stage?1:0;
        $probe->('Safemode',"disable=$off Beleg=$trip Schutz=$safe Sperrstatus=$state","$stage/$stale/$off",sub {
            my ($h)=@_; $attr{$n}{disable}=$off;
            $h->{READINGS}{'.mswSafeTrip'}{VAL}='123' if $trip;
            $h->{READINGS}{Safemode}{VAL}='on' if $safe;
            $h->{READINGS}{state}{VAL}='disabled(safemode)' if $state;
            my %s=MSwitch_Safemode_Status($h);
            return join '/', $s{safeStage},(length(MSwitch_Safemode_CleanupKey($h))?1:0),$s{disabled};
        });
    }
    for my $delta (-61,61) {
        for my $match (0,1) {
            $probe->('Safemode',"Stufe 2 Restzeit $delta Wartezeit passt=$match",$delta>0&&$match?2:0,sub {
                my ($h)=@_; my $t=time+$delta;
                $h->{helper}{mswSafemodeUntil}=$t;
                $h->{READINGS}{waiting}{VAL}=$match?$t:$t+7;
                return MSwitch_Runtime_Snapshot($h)->{safeStage};
            });
        }
    }
    $next=1199;
    for my $how (qw(off manuell after_switch 24_Hours)) {
        for my $mode (qw(Notify Full Toggle)) {
            $probe->('Zaehler',"$mode State_Counter $how",$how eq 'off'||$mode eq 'Notify'?'0/0':'2/1',sub {
                $attr{$n}{MSwitch_State_Counter}=$how; $attr{$n}{MSwitch_Mode}=$mode;
                MSwitch_Set_StateCounter($n,'off','on'); MSwitch_Set_StateCounter($n,'on','off'); MSwitch_Set_StateCounter($n,'off','on');
                return join '/',map {ReadingsVal($n,$_.'_count',0)} qw(on off);
            });
        }
    }
    for my $side (1,2) {
        $probe->('Zaehler',"Reset CMD$side isoliert",$side==1?'0/7':'7/0',sub {
            my ($h)=@_; $h->{READINGS}{"EVT_CMD${_}_COUNT"}{VAL}=7 for 1,2;
            MSwitch_Attr('set',$n,"MSwitch_Reset_EVT_CMD${side}_COUNT",1);
            return join '/',map {ReadingsVal($n,"EVT_CMD${_}_COUNT",'-')} 1,2;
        });
    }
    for my $all (0,1) {
        for my $mask (0..7) {
            my ($out,$stamp,$real)=map {($mask>>$_)&1} 0..2;
            my $want=join '/', '33 22',($out?22:'-'),($out&&$stamp?1002:'-'),($out&&$real?1:0);
            $probe->('Historie',"Global=$all Reading=$out Zeit=$stamp Echtzeit=$real",$want,sub {
                my ($h)=@_; $h->{READINGS}{'.Trigger_device'}{VAL}=$all?'all_events':$in;
                @{$attr{$n}}{qw(MSwitch_Eventhistory_to_Reading MSwitch_Eventhistory_timestamp_to_Reading MSwitch_Eventhistory_realtime_to_Reading)}=($out,$stamp,$real);
                MSwitch_History($h,$n,0,$in,1000+$_,2,"$in:wert:".($_*11)) for 1..3;
                my $base=($all?$in.'_':'').'wert_h1';
                my $history=$h->{helper}{eventhistory};
                return join '/',($all?$history->{$in}{wert}:$history->{wert}),ReadingsVal($n,$base,'-'),
                   ReadingsVal($n,$base.'_time','-'),(ReadingsVal($n,$base.'_realtime','') eq FmtDateTime(1002)?1:0);
            });
        }
    }
    for my $set (['6 4 2 0',5,4,'up'],['0 2 4 6',1,-4,'down'],['5 5 5 5',5,0,'-'],['-2 -4 -6 -8',-3,4,'up'],['2 4',3,'-','-']) {
        for my $fn (qw(AVG DIFF TEND)) {
            my $want=$set->[{AVG=>1,DIFF=>2,TEND=>3}->{$fn}];
            $probe->('Messwerte',"$fn Historie $set->[0]",$want,sub {
                my ($h)=@_; $h->{helper}{evtparts}{evtpart2}='x'; $h->{helper}{eventhistory}{x}=$set->[0];
                $attr{$n}{"MSwitch_Func_$fn"}=$fn eq 'TEND'?'x->2->1->result':'x->2->result';
                MSwitch_Check_AVG($h,$n) if $fn eq 'AVG';
                MSwitch_Check_DIFF($h,$n) if $fn eq 'DIFF';
                MSwitch_Check_TEND($h,$n) if $fn eq 'TEND';
                return ReadingsVal($n,$fn eq 'TEND'?'result_direction_tendenz':'result','-');
            });
        }
    }
    $next=1299;
    for my $mode (qw(save cfg)) {
        $probe->('Konfiguration',"INIT $mode","fhem.$mode",sub {MSwitch_Attr('set',$n,'MSwitch_INIT',$mode); $_[0]{MSwitch_Init}});
    }
    for my $mode (qw(Notify Full Dummy Toggle)) {
        $probe->('Konfiguration',"Vererbung $mode","$mode/1/-/-",sub {
            my ($h)=@_;
            my %x=(MSwitch_Mode=>$mode,MSwitch_Help=>1,MSwitch_Expert=>9,MSwitch_Readings=>'x{1}');
            $h->{READINGS}{$_}{VAL}=$x{$_} for keys %x;
            my $r=MSwitch_ConfigAttr_Inherited(\%x);
            return join '/',map {$r->{$_}//'-'} qw(MSwitch_Mode MSwitch_Help MSwitch_Expert MSwitch_Readings);
        });
    }
    for my $flag (0,1) {
        $probe->('Konfiguration',"Statistik $flag",$flag?'0':'-',sub {
            $_[0]{helper}{statistics}{sortout_from_grep}=5;
            MSwitch_Attr('set',$n,'MSwitch_Statistic',$flag);
            return $_[0]{helper}{statistics}{sortout_from_grep}//'-';
        });
        $probe->('Ereignisse',"Ereignisauswahl alle=$flag",$flag?'111':'110',sub {
            $attr{$n}{MSwitch_generate_Events}=$flag;
            MSwitch_Attr('set',$n,'MSwitch_generate_Events_selected','temp,power');
            return join '',map {MSwitch_Event_IsSelected($_[0],$_)} qw(state temp humidity);
        });
    }
    for my $part (qw(EVTPART1 EVTPART2 EVTPART3 EVENT EVENTFULL)) {
        my %answer=(EVTPART1=>'y:x:x',EVTPART2=>'x:y:x',EVTPART3=>'x:x:y',EVENT=>'y:y:y',EVENTFULL=>'y:y:y');
        $probe->('Ereignisse',"EventMap $part",$answer{$part},sub {
            MSwitch_Attr('set',$n,'MSwitch_EventMap',"x:y:$part");
            return MSwitch_Eventmap($_[0],$n,'x:x:x');
        });
    }
    $probe->('Ereignisse','Verteiler speichern und neu einlesen','cmd1 ID 5/cmd2 ID 9',sub {
        my ($h)=@_; MSwitch_Bridge_Set($h,'a:b:c=>cmd1[SP]ID[SP]5[NL]d:e:f=>cmd2[SP]ID[SP]9');
        delete $h->{helper}{eventtoid}; MSwitch_LoadDistributor($h,$n);
        return join '/',@{$h->{helper}{eventtoid}}{'a:b:c','d:e:f'};
    });
    $probe->('Ereignisse','Event_Wait setzen und entfernen','15/-',sub {
        MSwitch_Attr('set',$n,'MSwitch_Event_Wait','src:probe:on->15');
        my $v=$data{MSwitch}{$n}{eventwait}{'src:probe:on'};
        MSwitch_Attr('del',$n,'MSwitch_Event_Wait');
        return $v.'/'.($data{MSwitch}{$n}{eventwait}{'src:probe:on'}//'-');
    });
    $probe->('Ereignisse','Sequenz und Zeit aus Aufnahme','a,b/10/0',sub {
        my ($h)=@_; $h->{helper}{tmp}={sequenz=>'a,b',sequenztime=>10};
        MSwitch_Sequence_Write($h);
        return join '/',AttrVal($n,'MSwitch_Sequenz',''),AttrVal($n,'MSwitch_Sequenz_time',''),(exists $h->{helper}{tmp}?1:0);
    });
    $probe->('Konfiguration','Mehrzeilige Snippets getrennt','one two three',sub {
        MSwitch_Attr('set',$n,'MSwitch_Snippet',"[Snippet:1]\none\ntwo\n[Snippet:x]\nthree");
        my $s=join '',@{$data{MSwitch}{$n}{snippet}}{1,'x'}; return join ' ',split /\s+/,$s;
    });
    $probe->('Konfiguration','Berechnete Readings trennen','1+1/3*4',sub {
        MSwitch_Attr('set',$n,'MSwitch_Readings','a{1+1},b{3*4}');
        return join '/',@{$data{MSwitch}{$n}{Readings}}{qw(a b)};
    });
    $probe->('Konfiguration','Gruppen getrennt einlesen',"$a,$b/$in",sub {
        MSwitch_Attr('set',$n,'MSwitch_Device_Groups',"alpha->$a,$b\nbeta->$in");
        return join '/',ReadingsVal($n,'MSGroup_alpha','-'),$data{MSwitch}{$n}{groups}{beta};
    });
    $probe->('Konfiguration','lastState mit und ohne Dynamik','noDyn/42',sub {
        MSwitch_Attr('set',$n,'MSwitch_lastState',"1:$a:state,2:$b:state:42");
        my $m=$data{MSwitch}{$n}{lastStates}; return "$m->{on}{$a}{state}/$m->{off}{$b}{state}";
    });
    for my $max (0,1,7,100) {
        $probe->('Zufall',"Beide RandomNumber-Readings 0 bis $max",'OK',sub {
            $attr{$n}{MSwitch_RandomNumber}=$max;
            for (1..5) {
                MSwitch_Random_CreateNumber($_[0]); MSwitch_Random_CreateNumber1($_[0]);
                for my $k (qw(RandomNr RandomNr1)) {
                    my $x=ReadingsVal($n,$k,'-'); return "$k=$x" unless $x=~/^\d+$/ && $x<=$max;
                }
            }
            return 'OK';
        });
    }
    for my $w (['00:00:00-23:59:59',1],['12:00:00-12:00:00',0],['20:00:00-12:00:00',0],['abc',0]) {
        $probe->('Zufall',"RandomTime $w->[0]",$w->[1],sub {MSwitch_Attr('set',$n,'MSwitch_RandomTime',$w->[0])?0:1});
    }
    $next=1399;
    for my $key (qw(global no_trigger no_device all_events FreeCmd HEX MSwitch_Self A-AbsCmd1 bad:name .bad good_A1 A.B-c)) {
        $probe->('Generator',"Name $key",$key eq 'good_A1'||$key eq 'A.B-c'?1:0,sub {MSwitch_Generator_Name_OK($key)?1:0});
    }
    for my $pair (['daily','1,2,3,4,5,6,7'],['weekdays','1,2,3,4,5'],['weekend','6,7'],['7,3,7','3,7'],['0','-'],['8','-'],['1,','-']) {
        $probe->('Generator',"Tage $pair->[0]",$pair->[1],sub {MSwitch_Generator_Days($pair->[0])//'-'});
    }
    for my $p (['06:30','TIME=06:30'],['00:00','errTime'],['24:00','errTime'],['23:59','TIME=23:59'],['11:60','errTime']) {
        $probe->('Generator',"Uhrzeit $p->[0]",$p->[1],sub {
            my $t=MSwitch_Generator_Trigger($n,{kind=>'time',days=>'daily',clock=>$p->[0]}); return $t->{error}//$t->{time};
        });
    }
    for my $p ([{schedule=>'random'},'RANDOM=06:00-09:00|WDAY=6,7'],[{schedule=>'interval',interval=>5},'REPEAT=00:05*06:00-09:00|WDAY=6,7'],
       [{schedule=>'interval',interval=>240},'REPEAT=04:00*06:00-09:00|WDAY=6,7'],[{schedule=>'interval',interval=>4},'errInterval'],
       [{schedule=>'interval',interval=>241},'errInterval'],[{schedule=>'random',to=>'05:00'},'errTimeWindow'],
       [{clocks=>['10:00','10:00']},'errDuplicateTime'],[{clocks=>[]},'errTimesCount'],
       [{clocks=>['10:00','12:00']},'TIME=10:00|WDAY=6,7[NEXTTIMER]TIME=12:00|WDAY=6,7']) {
        $probe->('Generator',"Zeitplan $p->[1] ".($p->[0]{interval}//''),$p->[1],sub {
            my $t=MSwitch_Generator_Trigger($n,{kind=>'time',days=>'weekend',from=>'06:00',to=>'09:00',%{$p->[0]}});
            return $t->{error}//$t->{time};
        });
    }
    for my $p (['state:on',1],['temperature:-1.5',1],['a:b:c',0],['a:.*',0],['a:',0],['a:{1}',0]) {
        $probe->('Generator',"Event $p->[0]",$p->[1],sub {MSwitch_Generator_Event_OK($p->[0])?1:0});
    }
    for my $p (['22:00','06:00','[22:00-06:00]'],['08:00','08:00','errWindow'],['08:00','25:00','errWindow']) {
        $probe->('Generator',"Fenster $p->[0] bis $p->[1]",$p->[2],sub {my ($s,$err)=MSwitch_Generator_Window(@$p[0,1]); return $err||$s});
    }
    $next=1499;
    for my $pair (['01:02:03',3723],['00:00:00',0],['23:59:59',86399],['(00:00:10+00:03:00)','(10+180)'],['120',120]) {
        $probe->('Zeitwerte',"Sekunden $pair->[0]",$pair->[1],sub {MSwitch_Time_ToSeconds($n,$pair->[0])});
    }
    for my $key (qw(on off cmd_1 cmd_2 1 2 unknown)) {
        $probe->('Laufzeit',"CMD-Zuordnung $key",$key=~/^(on|cmd_1|1)$/?1:$key eq 'unknown'?'':2,sub {MSwitch_Runtime_Cmd($key)});
    }
    for my $param (1..7,9,10,51) {
        my %expect=(1=>1,2=>2,3=>1,4=>2,6=>1,7=>2,9=>'both',10=>'both');
        $probe->('Laufzeit',"Naechster Timer Typ $param",$expect{$param}//'',sub {
            my ($h)=@_;$h->{helper}{timer}{x}=(time+90)."-$param".'ID12';
            return MSwitch_Runtime_Snapshot($h)->{nextCmd};
        });
    }
    for my $mode (qw(aktiv aus deaktiviert vergangen)) {
        $probe->('Laufzeit',"Reihenfolge Timer und Delay $mode",$mode eq 'aktiv'?'timer':$mode eq 'deaktiviert'?'':'delay',sub {
            my ($h)=@_; $attr{$n}{disable}=1 if $mode eq 'deaktiviert';
            $h->{READINGS}{timer}{VAL}='off' if $mode eq 'aus';
            $h->{helper}{timer}{x}=(time+($mode eq 'vergangen'?-60:60)).'-3ID12';
            $h->{helper}{delaydetails}{time()+120}={cmd=>'test',state=>'off',mswRuntimeId=>34};
            return MSwitch_Runtime_Snapshot($h)->{nextSource};
        });
    }
    $probe->('Daten','Repeat mit eingebettetem Trenner','a|b/S/123/z/on',sub {join '/',MSwitch_Repeat_Unpack('a|b|S|123|z|on')});
    $probe->('Daten','Timer mit Index','x_1/7/abc',sub {join '/',MSwitch_Delay_Unpack('[TIMER][NAME_x_1][NUMBER_7]abc')});
    $probe->('Daten','Defekten Timer verwerfen',0,sub {my @d=MSwitch_Delay_Unpack('[TIMER]abc');scalar @d});
    for my $mode (qw(rename cleanup support getraw)) {
        $probe->('Sicherung',"Speicherexport $mode",'OK',sub {
            my ($h)=@_;$h->{READINGS}{probe}{VAL}="eins\nzwei";$h->{READINGS}{last_exec_cmd}{VAL}='EXCLUDE';
            my $s=MSwitch_Backup_SaveDevice($h,$mode);
            $s=MSwitch_Asc((split /\n/,$s)[0]);
            return 'Inhalt fehlt' unless index($s,"#N -> $n\n")>=0 && index($s,'#S probe -> eins#[nl]zwei')>=0;
            return $s=~/EXCLUDE/?'Laufzeitdaten enthalten':'OK';
        });
    }
    for my $v ('alpha','a|b#[tr]c',"A\nB",'0','<a>&"') {
        $probe->('Daten','Hex-Rundlauf '.length($v).' Bytes',1,sub {MSwitch_Asc(MSwitch_Hex($v)) eq $v?1:0});
    }
    $probe->('Daten','HTML-Sonderzeichen','&lt;&gt;&amp;&quot;&#39;',sub {MSwitch_Modern_Escape(q{<>&"'})});
    $probe->('Daten','JSON Einbettung',1,sub {my $s=MSwitch_UI_JSON({x=>['</script>&']});return $s!~/[<>&]/ && JSON->new->decode($s)->{x}[0] eq '</script>&'?1:0});
    $probe->('HTTP','GET-Parameter ohne Netzaufruf','GET/5/1',sub {my $p=MSwitch_HttpParams($_[0],'http://example.invalid');return join '/',$p->{method},$p->{timeout},(ref $p->{callback} eq 'CODE'?1:0)});
    for my $p (['v=on','on'],['v=on v=off','on,off'],['leer','no match'],['v=HIGH','on']) {
        $probe->('HTTP',"Extraktion $p->[0]",$p->[1],sub {
            $attr{$n}{MSwitch_ExtraktfromHTTP}='probe->v=(\w+)';
            $attr{$n}{MSwitch_ExtraktHTTPMapping}='HIGH->on';
            MSwitch_PerformGetRequest($_[0],$p->[0]); return ReadingsVal($n,'probe','-');
        });
    }
    $next=1599;
    for my $phase (qw(scan observe)) {
        for my $cmd (qw(on off toggle ? exec_cmd_1 exec_cmd_2 detailsraw saveconfig configAttrStore generatorApply testRun fullrestorelocal del_history_data setbridge reset_device diag8Start)) {
            my $ok=$phase eq 'observe' && $cmd=~/^(?:on|off|toggle|\?|exec_cmd_[12])$/;
            $probe->('Sperren',"Level 8 Web $phase $cmd",$ok?'frei':'gesperrt',sub {
                my $diag=MSwitch_Diag_Load() or die 'Diag8 fehlt';
                local $main::MSwitch_Diag_OnceRun={phase=>$phase};
                return $diag->{SetBlocked}->({NAME=>$n,CL=>{}},$cmd)?'gesperrt':'frei';
            });
        }
    }
    for my $cmd (qw(on off exec_cmd_1)) {
        $probe->('Sperren',"Interne Automation in Pruefphase $cmd",0,sub {
            my $diag=MSwitch_Diag_Load() or die 'Diag8 fehlt';
            local $main::MSwitch_Diag_OnceRun={phase=>'scan'};
            return $diag->{SetBlocked}->({NAME=>$n},$cmd)?1:0;
        });
    }
    for my $key (qw(state last_ID eventCount .Trigger_device .Distributor .Trigger_time_3 .Device_Affected)) {
        $probe->('Diagnose',"Konfigurationsvergleich $key",substr($key,0,1) eq '.'?1:0,sub {
            my ($h)=@_; my (undef,undef,$before)=MSwitch_Diag_ConfigSnapshot($h);
            $h->{READINGS}{$key}{VAL}='changed';
            my (undef,undef,$after)=MSwitch_Diag_ConfigSnapshot($h);
            die 'Kein Snapshot' unless defined $after;
            return $before ne $after?1:0;
        });
    }
    for my $p (['TIME=25:00','TIMER_UHRZEIT'],['TIME=06:15|RANDOM=06:00-06:30','TIMER_KONFLIKT'],
        ['TIME=06:15[NEXTTIMER]RANDOM=06:00-06:30','!TIMER_KONFLIKT'],
        ['RANDOM=06:75-06:30','TIMER_RANDOM_FORMAT'],['REPEAT=00:00*06:00-06:30','TIMER_REPEAT_NULL'],
        ['REPEAT=00:10*10:00-09:00','TIMER_REPEAT_FENSTER'],['WDAY=1','TIMER_OHNE_ZEIT']) {
        $probe->('Diagnose',"Timer $p->[0]",$p->[1],sub {
            my ($h)=@_; $h->{READINGS}{'.Trigger_time_3'}{VAL}=$p->[0];
            my ($r,$attrs)=MSwitch_Diag_ConfigSnapshot($h);
            my (undef,$find)=MSwitch_Diag_ConfigScan($h,$r,$attrs);
            die 'Keine Befunde geliefert' unless ref($find) eq 'ARRAY';
            my $key=$p->[1];$key=~s/^!//;
            return (grep {/\b\Q$key\E\b/} @$find)?$key:"!$key";
        });
    }
    for my $p ([{cond=>'((1)'},'BEDINGUNG_KLAMMERN'],[{repeat=>2,interval=>0},'REPEAT_ABSTAND'],
        [{repeat=>-1},'REPEAT_ANZAHL'],[{delay=>'00:00:61'},'DELAY_ZEIT'],[{delay2=>'00:70:00'},'DELAY_ZEIT']) {
        $probe->('Diagnose',"Zweig $p->[1] ".join(',',keys %{$p->[0]}),1,sub {
            my ($h)=@_;my $row=MSwitch_Test_Row($a,1,1,$p->[0]);
            $h->{READINGS}{'.Device_Affected'}{VAL}=$row->[0];
            $h->{READINGS}{'.Device_Affected_Details_new'}{VAL}=MSwitch_Hex(join('#[NF]',@$row));
            my ($r,$attrs)=MSwitch_Diag_ConfigSnapshot($h);
            my (undef,$find)=MSwitch_Diag_ConfigScan($h,$r,$attrs);
            return (grep {index($_,$p->[1])>=0} @$find)?1:0;
        });
    }
    $next=1699;
    for my $p (['1','0/8'],['2','8/0'],['all','0/0']) {
        $probe->('Bedienung',"reset_cmd_count $p->[0]",$p->[1],sub {
            my ($h)=@_;$h->{READINGS}{"EVT_CMD${_}_COUNT"}{VAL}=8 for 1,2;
            MSwitch_Set_ResetCmdCount($h,$n,'reset_cmd_count',$p->[0]);
            return join '/',map {ReadingsVal($n,"EVT_CMD${_}_COUNT",'-')} 1,2;
        });
    }
    $probe->('Bedienung','Zeitsummen zuruecksetzen','0/0',sub {
        my ($h)=@_;$h->{READINGS}{$_}{VAL}=22 for qw(on_time off_time);
        MSwitch_DeleteStatusReset($h);return join '/',map {ReadingsVal($n,$_,'-')} qw(on_time off_time);
    });
    $probe->('Bedienung','Einmalschaltung freigeben',0,sub {
        my ($h)=@_;$h->{helper}{lastexecute}={x=>1};MSwitch_Set_Switching_Once($h);return exists $h->{helper}{lastexecute}?1:0;
    });
    $probe->('Bedienung','Historie leeren',0,sub {
        my ($h)=@_; $h->{helper}{eventhistory}={x=>1};MSwitch_Set_DelHistory($h,$n,'del_history_data');
        return exists $h->{helper}{eventhistory}?1:0;
    });
    $probe->('Bedienung','Live-Log starten und beenden','on/off',sub {
        my ($h)=@_;MSwitch_Set_WebLogging($h,1);my $s=$h->{helper}{aktivelog};
        MSwitch_Set_WebLogging($h,0);return $s.'/'.($h->{helper}{aktivelog}//'off');
    });
    for my $fn (qw(information writeevent writedebug setargument searchinformation mswitchDiag8Lock)) {
        my $encoded=$fn=~/^(?:information|writeevent|writedebug)$/;
        $probe->('Web',"Benachrichtigung $fn",1,sub {
            my $s=MSwitch_UI_Notify_JS($fn,'x +%<');
            return index($s,"typeof $fn")>=0 && index($s,$encoded?'x%20%2B%25%3C':'x +%\u003c')>=0?1:0;
        });
    }
    $probe->('Web','Unbekannte Benachrichtigung abweisen',1,sub {eval {MSwitch_UI_Notify_JS('unbekannt','x')};return $@?1:0});
    for my $mode (qw(Notify Toggle Full Dummy)) {
        for my $mod (0,1) {
            $probe->('Bedienung',"setList $mode Modulmodus=$mod",1,sub {
                my ($h)=@_; @{$attr{$n}}{qw(MSwitch_Mode MSwitch_Modul_Mode setList)}=($mode,$mod,'testwahl:rot,gruen');
                my $s=MSwitch_Set($h,$n,'?')//'';
                return index($s,'testwahl:rot,gruen')>=0 && (!$mod || index($s,'exec_cmd_1')<0)?1:0;
            });
        }
    }
    for my $day (qw(Mon Tue Wed Thu Fri Sat Sun)) {
        for my $shift (0,1) {
            $probe->('Kalender',"$day Werktage und Wochenende Tagesversatz $shift",
                ($shift?$day=~/^(Tue|Wed|Thu|Fri|Sat)$/:$day!~/^(Sat|Sun)$/)?'1/0':'0/1',sub {
                    my @res;
                    for my $pattern ('12345','!12345') {
                        my $s=MSwitch_Condition_CheckDay($pattern,$n,$shift,$day);
                        die 'Unerwarteter Tagesausdruck' unless $s=~/\A[\s0-9=!&|()]+\z/;
                        my $v=eval "1 $s";die $@ if $@;push @res,$v?1:0;
                    }
                    return join '/',@res;
                });
        }
    }
    $next=1799;
    for my $mode (qw(Notify Toggle Full Dummy)) {
        for my $arg ('','gruen','links rechts') {
            for my $use (0,1) {
                my $want=$use?$arg:'wahl'.(length($arg)?" $arg":'');
                $probe->('Setlisten',"$mode readingList=$use Argument [$arg]",$want,sub {
                    my ($h)=@_;
                    @{$attr{$n}}{qw(MSwitch_Mode setList readingList)}=($mode,'wahl:textField',$use?'wahl':'');
                    # Nur die lokale Kopie aktualisieren. Kein externes state-Event.
                    my $update=\&readingsSingleUpdate;
                    no warnings qw(redefine once prototype);
                    local *main::readingsSingleUpdate=sub { $update->($_[0],$_[1],$_[2],0) };
                    MSwitch_Set($h,$n,'wahl',split / /,$arg);
                    return ReadingsVal($n,$use?'wahl':'state','-');
                });
            }
        }
        $probe->('Setlisten',"$mode dynamische Zielauswahl",1,sub {
            my ($h)=@_; $attr{$n}{MSwitch_Mode}=$mode;$attr{$n}{MSwitch_setList}="ziel:[$a]";
            return index(MSwitch_Set($h,$n,'?')//'',"ziel:$a")>=0?1:0;
        });
    }
    for my $p (['probe','-12.75 C'],['probe:d','-12.75'],['probe:i','-12'],['probe:r1','-12.8'],['probe:t','2026-01-02 03:04:05'],['missing','undef'],['zero','0']) {
        $probe->('SetMagic',"Reading $p->[0]",$p->[1],sub {
            my ($h)=@_;$h->{READINGS}{probe}={VAL=>'-12.75 C',TIME=>'2026-01-02 03:04:05'};
            $h->{READINGS}{zero}{VAL}=0;return MSwitch_Command_ResolveSetMagic($h,"[$n:$p->[0]]");
        });
    }
    $probe->('SetMagic','Attribut, Internal und Reading','Notify/MSwitch/5',sub {
        my ($h)=@_;$attr{$n}{MSwitch_Mode}='Notify';$h->{READINGS}{probe}{VAL}=5;
        return MSwitch_Command_ResolveSetMagic($h,"[a:$n:MSwitch_Mode]/[i:$n:TYPE]/[r:$n:probe]");
    });
    for my $ids ('1','2','1,2','3') {
        for my $expert (0,1) {
            my %want=('1'=>'A','2'=>'B','1,2'=>'BA','3'=>'');
            $probe->('Prioritaet',"Experte=$expert IDs $ids",$expert?$want{$ids}:'AB',sub {
                my ($h)=@_; $attr{$n}{MSwitch_Expert}=$expert;
                my @rows=(MSwitch_Test_Row($a,1,1,{prio=>2}),MSwitch_Test_Row($b,1,2,{prio=>1}));
                $h->{READINGS}{'.Device_Affected_Details_new'}{VAL}=MSwitch_Hex(join('#[ND]',map {join('#[NF]',@$_)} @rows));
                my @out=MSwitch_Priority($h,$ids,map {$_->[0]} @rows);
                return join '',map {$_ eq $rows[0][0]?'A':$_ eq $rows[1][0]?'B':'?'} @out;
            });
        }
    }
    for my $format (['HH:MM:SS','00:00:00'],['ss Sekunden','0 Sekunden'],['MM:SS','00:00']) {
        $probe->('Zeitwerte',"Countdown nach Loeschen $format->[0]",$format->[1],sub {
            my ($h)=@_;$attr{$n}{MSwitch_Format_Lastdelay}=$format->[0];$h->{helper}{countdown}{testrest}=1;
            $h->{helper}{mswRuntime}{pending}=1;
            MSwitch_Delete_Delay($h,'x');return ReadingsVal($n,'testrest','-');
        });
    }
    for my $stage (0,1,2) {
        for my $off (0,1) {
            $probe->('Safemode',"Zugriff erfassen Stufe $stage disable=$off",$stage && !$off?'set':'-',sub {
                my ($h)=@_;$attr{$n}{MSwitch_Safemode}=$stage;$attr{$n}{disable}=$off;
                MSwitch_Safemode_Track($h,'set'); return (values %{$h->{helper}{savemode}//{}})[0]//'-';
            });
        }
    }
    for my $stale (0,1) {
        $probe->('Safemode',"Veraltete Sperre entfernen geaendert=$stale",$stale?'1/on':'1/-',sub {
            my ($h)=@_;$h->{helper}{mswRuntime}{pending}=1;
            $attr{$n}{disable}=1; $h->{READINGS}{Safemode}{VAL}='on';
            my $key=MSwitch_Safemode_CleanupKey($h); die 'Schluessel fehlt' unless length $key;
            $h->{READINGS}{state}{VAL}='manuell' if $stale;
            MSwitch_Safemode_Cleanup($h,$key);
            return AttrVal($n,'disable',0).'/'.ReadingsVal($n,'Safemode','-');
        });
    }
    $next=1899;
    for my $mode (0,1,2) {
        $probe->('Web',"SysExtension Widgets $mode",$mode?'on':'-',sub {
            my ($h)=@_;local $data{MSwitch}{Widget}={testwidget=>{}};
            $attr{$n}{MSwitch_SysExtension}=$mode;$h->{READINGS}{'.sysconf'}{VAL}=MSwitch_Hex('test');
            MSwitch_UI_DefineWidgets($h);return $data{MSwitch}{$n}{activeWidgets}{testwidget}//'-';
        });
    }
    for my $p (['.Trigger_device','no_trigger','000000'],['.Trigger_time_4','TIME=06:15','100000'],
        ['.Trigger_log','on','010000'],['.Device_Events','probe','010000'],['.Trigger_cmd_off','off','000100'],
        ['.Device_Affected','no_device','000000'],['.Device_Affected',$a,'000010']) {
        $probe->('Web',"Konfiguriert $p->[0] $p->[1]",$p->[2],sub {
            my ($h)=@_;$h->{READINGS}{$p->[0]}{VAL}=$p->[1]; return join '',MSwitch_Modern_Section_Configured($h);
        });
    }
    for my $self (0,1,2) {
        $probe->('Web',"Triggeranzeige Selbsttrigger $self",$self?1:0,sub {
            $attr{$n}{MSwitch_Selftrigger_always}=$self; return (MSwitch_Modern_Section_Configured($_[0]))[0];
        });
    }
    for my $level (qw(6 7 6+7 8 6+8)) {
        for my $help (0,1) {
            my $eligible=1;
            $probe->('Web',"Loganzeige $level Hilfe=$help","$help/$eligible/1",sub {
                @{$attr{$n}}{qw(MSwitch_Help MSwitch_Debug MSwitch_LogLevel)}=($help,3,$level);
                my $s=MSwitch_Modern_Debug_Log(3,'note','<test>','clear','empty','','live',MSwitch_UI_Language($n),$n);
                return join '/',($s=~/hilfe\('logdiagnose'\)/?1:0),($s=~/data-msw-duration/ && $s=~/data-msw-level="8" data-msw-tree-eligible="1"/?1:0),($s=~/&lt;test&gt;/?1:0);
            });
        }
    }
    for my $p (['7','ENTSCHEIDUNG'],['8','DIAGNOSE']) {
        $probe->('Diagnose',"Logformat $p->[0] mit Aufruf-ID",1,sub {
            my $s=MSwitch_Log_Format($n,$p->[0],'probe','main::MSwitch_Set_DiagImpl',123);
            return index($s,"[$p->[0]] $p->[1] | $n | ID 123 | Set | probe")>=0?1:0;
        });
    }
    for my $level (qw(6 7 8)) {
        $probe->('Diagnose',"Lernstatus $level",'ready',sub {
            @{$attr{$n}}{qw(MSwitch_Debug MSwitch_LogLevel)}=(3,$level);
            my $s=MSwitch_Learning_Status($_[0]);die 'Dateistatus fehlt' unless $s->{Learning}{status} && $s->{Rules}{status};
            return $s->{mode};
        });
    }
    for my $p (['probe','42','42'],['.Trigger_condition','1 == 1',MSwitch_Hex('1 == 1')],['.sysconf','a:b',MSwitch_Hex('a:b')],['waiting','123',''],['last_exec_cmd','set',''],['EVTPART1','in','']) {
        $probe->('Sicherung',"Restore-Puffer $p->[0]",$p->[2],sub {
            my ($h)=@_;my @issued;
            # Nur die erzeugten Kommandos pruefen. Keine FHEM-Wiederherstellung.
            no warnings qw(redefine once prototype);
            local *main::AnalyzeCommandChain=sub {push @issued,$_[1];return undef};
            $data{MSwitch}{$n}{backupdatei}=MSwitch_Hex("#S .V_Check -> V6.3\n#S $p->[0] -> $p->[1]\n");
            MSwitch_Backup_RestoreDevice($h,'configfile');
            @issued=grep {!/^setreading \Q$n\E \.V_Check /} @issued;
            return '' unless @issued;
            my $s=join '|',@issued;$s=~s/^setreading \Q$n\E \Q$p->[0]\E //;return $s;
        });
    }
    $next=1999;
    for my $mode (qw(Notify Toggle Full Dummy)) {
        for my $self (0,1,2) {
            $probe->('Befehle',"Angebot $mode Selbsttrigger=$self",'OK',sub {
                my ($h)=@_; $attr{$n}{MSwitch_Selftrigger_always}=$self;
                my ($line,%set)=MSwitch_CreateSet($h,$n,$mode);
                my %expected=(backup_MSwitch=>1,reset_status_counter=>1,reset_device=>1,
                    timer=>($mode ne 'Dummy'||$self?1:0),toggle=>($mode eq 'Full'?1:0),
                    on=>($mode eq 'Toggle'||$mode eq 'Full'?1:0),testRun=>0);
                for my $k (sort keys %expected) {
                    return "$k abweichend" if (exists $set{$k}?1:0)!=$expected{$k};
                }
                return 'OK';
            });
        }
    }
    for my $self (0,1,2) {
        for my $trigger ('no_trigger',$in,'all_events') {
            for my $sender ($in,$other,$n) {
                my $pass=$trigger ne 'no_trigger' && $sender eq $in?1:0;
                $probe->('Quellen',"Trigger $trigger Sender $sender Selbst=$self",$pass,sub {
                    my ($h)=@_;$attr{$n}{MSwitch_Selftrigger_always}=$self;
                    $h->{NOTIFYDEV}=$in;$h->{READINGS}{'.Trigger_device'}{VAL}=$trigger;
                    return MSwitch_Notify_SourceAllowed($h,$sender,0)?1:0;
                });
            }
            $probe->('Quellen',"Interner Selbsttrigger $self Trigger $trigger",$self||$trigger ne 'no_trigger'?1:0,sub {
                my ($h)=@_;$attr{$n}{MSwitch_Selftrigger_always}=$self;
                $h->{helper}{testevent_device}='MSwitch_Self';$h->{READINGS}{'.Trigger_device'}{VAL}=$trigger;
                return MSwitch_Notify_SourceAllowed($h,$n,1)?1:0;
            });
        }
    }
    for my $p (['kein',0,0,'1/0/0'],['Startdelay',60,0,'0/1/0'],['Wartezeit',0,60,'0/0/1'],['abgelaufen',0,-60,'1/0/0']) {
        $probe->('Quellen',"Ereignisfilter $p->[0]",$p->[3],sub {
            my ($h)=@_;
            no warnings 'once';
            local $main::fhem_started=time-5;
            $h->{READINGS}{'.First_init'}{VAL}='done';
            $h->{READINGS}{'.V_Check'}{VAL}=(MSwitch_Test_ModuleDefaults())[0];
            $h->{helper}{mswRuntime}{pending}=1;
            @{$attr{$n}}{qw(MSwitch_Mode MSwitch_Startdelay MSwitch_Statistic MSwitch_Safemode)}=('Notify',$p->[1],1,0);
            $h->{NOTIFYDEV}=$in;
            $h->{READINGS}{'.Trigger_device'}{VAL}=$in;
            $h->{READINGS}{waiting}{VAL}=time+$p->[2];
            $h->{READINGS}{'.Device_Affected'}{VAL}='no_device';
            $h->{READINGS}{'.Device_Events'}{VAL}="$in:probe:go";
            MSwitch_Notify_Dispatch($h,{TYPE=>'dummy',NAME=>$in,CHANGED=>['probe: go']},0);
            my $s=$h->{helper}{statistics};
            return join '/',map {$s->{'notifyloop_'.$_}//0} qw(firsttest_passed startdelay_blocked wait_blocked);
        });
    }
    for my $key (qw(no_trigger no_device undef all_events MSwitch_Self)) {
        $probe->('Quellen',"Leerer Trigger $key",$key eq 'all_events'||$key eq 'MSwitch_Self'?0:1,sub {MSwitch_Trigger_IsEmpty($key)?1:0});
    }
    for my $p (['x','x','1'],['x','y','0']) {
        $probe->('Quellen',"Dynamische Whitelist $p->[1]",$p->[2],sub {
            my ($h)=@_;
            $h->{READINGS}{'.Trigger_Whitelist'}{VAL}='[$SELF:x]';$h->{READINGS}{x}{VAL}=$a;
            my $set='';
            no warnings qw(redefine once prototype);
            local *main::MSwitch_NotifyDev_Set=sub {$set=$_[1]};
            MSwitch_Trigger_Correct($h,$p->[1]);return $set eq $a?1:0;
        });
    }
    $next=2099;
    for my $mode (0,1,2) {
        for my $cmd (qw(probe other)) {
            $probe->('Setlisten',"Selbsttrigger $mode $cmd",$mode && $cmd eq 'probe'?'MSwitch_Self:probe:42':'-',sub {
                my ($h)=@_; @{$attr{$n}}{qw(MSwitch_Mode MSwitch_Selftrigger_always setList readingList)}=('Notify',$mode,'probe:slider,0,1,100','probe');
                my $msg='-';
                no warnings qw(redefine once prototype);
                local *main::MSwitch_SelfTrigger_Restart=sub { $msg=$_[0]{helper}{restartseltrigger} };
                MSwitch_Set($h,$n,$cmd,42);
                return $msg;
            });
        }
    }
    for my $p (['on','cmd1'],['off','cmd2']) {
        $probe->('Daten',"Delay-Metadaten $p->[0]",1,sub {
            my ($h)=@_;my $block='{ my $x = "a|b"; }';
            my $payload=join '#[tr]',$block,$n,'nocheck','src:r:v','TIMECOND',"$a-AbsCmd2",$p->[0];
            my @parts=MSwitch_Delay_Decode($h,'probe_2',3,$payload,123);
            return @parts==8 && $parts[1] eq $block && $parts[2] eq $n && $parts[5]==123 && $parts[6] eq "$a-AbsCmd2" && $parts[7] eq $p->[0]?1:0;
        });
    }
    for my $name (qw(Style Futurelevel)) {
        for my $cfg (0,1) {
            $probe->('Konfiguration',"Altattribut $name Config=$cfg",'0/1',sub {
                my ($h)=@_;my $key="MSwitch_$name";
                $h->{READINGS}{'.msconfig'}{VAL}=$cfg;$attr{$n}{$key}=1;$attr{$n}{setList}="$key:0,1 test";
                MSwitch_UI_RemoveRetiredAttrs($n);
                return (exists $attr{$n}{$key}?1:0).'/'.(index($attr{$n}{setList},$key)>=0?1:0);
            });
        }
    }
    for my $p (['time','08:00','TIME=08:00'],['both','08:00','TIME=08:00'],['manual','',''],['event','','']) {
        $probe->('Generator',"Ausloeser $p->[0]",$p->[2],sub {
            my $g=MSwitch_Generator_Trigger($n,{kind=>$p->[0],event=>'probe:go',source=>$in,days=>'daily',clock=>$p->[1]});
            return $g->{error}//$g->{time};
        });
    }
    {
        for my $p (['probe','2+3',5],['miss','2+3','-'],['probe','6*7',42]) {
            $probe->('FreeCmd',"Berechnetes Reading $p->[0] $p->[1]",$p->[2],sub {
                MSwitch_Attr('set',$n,'MSwitch_Readings','result:probe{'.$p->[1].'}');
                MSwitch_Readings($_[0],$n,$p->[0]);return $data{MSwitch}{$n}{setdata}{result}//'-';
            });
        }
    }
    $next=2999;
    $probe->('Ressourcen','Diagnose nach Freigabe ohne Referenzkreis',0,sub {
        require Scalar::Util;require File::Spec;
        my $file=File::Spec->rel2abs(File::Spec->catfile(AttrVal('global','modpath','.'),'FHEM','MSwitch','MSwitch_Diag8.pm'));
        my $api=do $file;die ($@||$!||'API fehlt') unless ref($api) eq 'HASH' && ref($api->{BatchStep}) eq 'CODE';
        my $weak=$api;Scalar::Util::weaken($weak);undef $api;return defined($weak)?1:0;
    });
    $probe->('Ressourcen','Timerkennung mit ARG','MSwitch_Test 123 6ID4',sub {MSwitch_TimerArgument($n,'123-6ID4','123-6ID4-12')});
    $probe->('Ressourcen','Doppelte Timer und getrennte IDs',1,sub {
        my ($d)=MSwitch_ResourceTimers([map {+{FN=>'MSwitch_Execute_Timer',ARG=>"$n 123 $_"}} qw(6ID4 6ID4 6ID5)]);return $d->{$n};
    });
    for my $mode(qw(value reading)){
        $probe->('Ressourcen',"1000 Events, Modus $mode",$mode eq 'reading'?1:100,sub {
            my $h=shift;$attr{$n}{MSwitch_EventLimit}=100;$attr{$n}{MSwitch_EventCollect}=$mode;
            my $accepted=0;
            for(1..1000){++$accepted if defined MSwitch_EventRecord($h,"input:reading:$_")}
            return $accepted;
        });
    }
    $probe->('Ressourcen','Grosse Bestandsliste unveraendert',1,sub {
        my $h=shift;$attr{$n}{MSwitch_EventLimit}=100;
        my $raw=join('#[tr]',map {"input:t:$_"} 1..250);
        $h->{READINGS}{'.Device_Events'}{VAL}=$raw;
        return !defined(MSwitch_EventRecord($h,'input:t:new')) && ReadingsVal($n,'.Device_Events','') eq $raw?1:0;
    });
    $probe->('Ressourcen','Historie bei 1000 wechselnden Quellen','100/1',sub {
        my $h=shift;$attr{$n}{MSwitch_HistoryLimit}=100;
        for(1..1000){$h->{helper}{eventhistory}{"src$_"}{x}=1 if MSwitch_HistorySlot($h,"src$_",'x',1)}
        return scalar(keys %{$h->{helper}{eventhistory}}).'/'.MSwitch_HistorySlot($h,'src1','x',1);
    });
    # Dieselben Diagnoseroutinen wie im Einzel- und Gesamtlauf. Nur lokale Testdaten.
    for my $item ([99,100,'on',0],[100,100,'on',1],[999,2000,'on',0],[1000,2000,'on',1],[2237,2000,'on',1],[16208,2000,'off',1]) {
        my ($num,$limit,$record,$large)=@$item;
        $probe->('Ressourcen',"Level 8 Liste $num Grenze $limit Aufnahme $record",$large.'/'.($large && $record eq 'on'?1:0),sub {
            my $h=shift;
            $attr{$n}{MSwitch_EventLimit}=$limit;
            $h->{READINGS}{'.Trigger_log'}{VAL}=$record;
            my $orig=join('#[tr]',map {"src:value:$_"} 1..$num);
            $h->{READINGS}{'.Device_Events'}{VAL}=$orig;
            my ($r,$a,$sig)=MSwitch_Diag_ConfigSnapshot($h);
            my (@tips,%meta);
            my (undef,$lines)=MSwitch_Diag_ConfigScan($h,$r,$a,\@tips,\%meta);
            my ($found)=grep {$_->{code} eq 'EVENTLISTE_GROSS'} @{$meta{issues}//[]};
            my $single=grep {/EVENTLISTE_GROSS/} @$lines;
            return 'Einzel/Gesamt abweichend' if ($found?1:0)!=$single;
            return 'Hinweis fehlt' if $single && (!length($found->{tip}) || !grep {/EVENTLISTE_GROSS/} @tips);
            my $plan=MSwitch_Diag_RepairPlan($h,$r,$a,$sig);
            return 'unerlaubte Aenderung' if ReadingsVal($n,'.Device_Events','') ne $orig || ReadingsVal($n,'.Trigger_log','') ne $record;
            return "$single/".($plan && ($plan->{kind}//'') eq 'storage' && $plan->{hex} eq 'off'?1:0);
        });
    }
    for my $kind(qw(TIMER_MEHRFACH HISTORIE_LIMIT EVENTLISTE_GROSS)){
        $probe->('Ressourcen',"Level 8 $kind mit Vorschlag",1,sub {
            my $h=shift;
            MSwitch_Diag_Load() or die "Diag8 fehlt";
            local @main::intAtA=map {+{FN=>'MSwitch_Execute_Timer',ARG=>"$n 123 3"}} 1..2;
            $h->{helper}{mswHistCount}={full=>1,size=>1000};
            $h->{helper}{eventhistory}={test=>1};
            $h->{READINGS}{'.Device_Events'}{VAL}='a'x131072;
            my ($r,$a)=MSwitch_Diag_ConfigSnapshot($h);
            my (@tips,%meta);
            my (undef,$lines)=MSwitch_Diag_ConfigScan($h,$r,$a,\@tips,\%meta);
            return (grep {/\Q$kind\E/} @$lines) && (grep {/\Q$kind\E/} @tips) && (grep {$_->{code} eq $kind && length($_->{tip})} @{$meta{issues}//[]})?1:0;
        });
    }

    for my $delta(99,100){
        $probe->('Ressourcen',"Level 8 Wachstum um $delta Eintraege",$delta==100?1:0,sub {
            my $diag=MSwitch_Diag_Load() or die 'Diag8 fehlt';
            my $v={events=>10+$delta,limit=>2000,bytes=>900,mode=>'reading',record=>1};
            return scalar grep {$_->[0] eq 'EVENTLISTE_WACHSTUM'} $diag->{ResourceIssues}->($v,{events=>10});
        });
    }
    for my $mode (qw(limit rotate replace unlimited oversized)){
        $probe->('Ressourcen',"Debuglog Rotation $mode",1,sub {
            require File::Temp;
            my $dir=File::Temp::tempdir(CLEANUP=>1);
            my $file="$dir/probe.log";
            my $cap=$mode eq 'unlimited'?0:8;
            for my $entry ('12345',$mode eq 'limit'?'678':$mode eq 'oversized'?'a'x10:'6789',($mode eq 'replace'?'abcde':())){
                my ($out,$err)=MSwitch_Log_Open($file,$cap,length($entry));
                return 0 if !$out || $err;
                print $out $entry or return 0;
                close($out) or return 0;
            }
            my $read=sub {open my $f,'<',$_[0] or return ''; local $/;return scalar <$f>};
            my $expected={limit=>'12345678/',rotate=>'6789/12345',replace=>'abcde/6789',unlimited=>'123456789/',oversized=>('a'x10).'/12345'};
            return ($read->($file).'/'.$read->("$file.1")) eq $expected->{$mode} && !-e "$file.2" ? 1:0;
        });
    }
    $next=3099;
    my $unique=sub {
        my ($html,@required)=@_;
        my %seen;
        if(eval {require HTML::Parser;1}){
            my $p=HTML::Parser->new(api_version=>3,start_h=>[sub {
                my $id=shift->{id};++$seen{$id} if defined $id && length $id;
            },'attr']);
            $p->parse($html);$p->eof;
        }else{
            $html=~s{<!--.*?-->|<(script|style|textarea)\b([^>]*)>.*?</\1>}{defined($1)?"<$1$2>":""}gise;
            while($html=~m{<[a-z][^>]*?\sid\s*=\s*(?:"([^"]+)"|'([^']+)'|([^\s>]+))}gi){++$seen{$1//$2//$3}}
        }
        my @bad=sort grep {$seen{$_}>1} keys %seen;
        return 'Doppelt: '.join(', ',@bad) if @bad;
        for(@required){return "Fehlt: $_" unless $seen{$_}}
        return 'OK';
    };
    $probe->('Web','HTML-ID Kollision Log erkannt','Doppelt: log',sub {
        $unique->(q{<td id=log></td><textarea name="log" id="log"></textarea>});
    });
    $probe->('Web','Gleiche Zweig-ID erlaubt','OK',sub {
        $unique->(q{<div id="a" data-id="7"></div><div id="b" data-id="7"></div>},qw(a b));
    });
    $probe->('Web','MSw Global ohne Hilfsgerät aktiv','OK',sub {
        my $state=JSON->new->decode(main::MSwitch_Config2($defs{$n},'get'));die unless $state->{active} && ref($state->{values}) eq 'HASH';return 'OK';
    });
    $probe->('Web','Assistent HTML-IDs','OK',sub {
        $unique->(MSwitch_Generator_HTML($n,MSwitch_UI_Language($n),1),'msw-device-generator');
    });
    for my $level (3,6,7){
        $probe->('Web',"Eventmonitor und Log $level HTML-IDs",'OK',sub {
            my $log=MSwitch_Modern_Debug_Log($level,'note','test','clear','empty','','live',MSwitch_UI_Language($n),$n,0);
            my $event=MSwitch_Modern_Event_Template(q{<table border='0' cellpadding='2' class='block wide'></table><br>});
            $unique->($event.$log,'log');
        });
    }
    $probe->('Web','Logzugriff nur auf Textfeld','OK',sub {
        require File::Spec;
        open my $fh,'<',File::Spec->catfile(AttrVal('global','modpath','.'),'www','pgm2','MSwitch_Web.js') or die $!;
        local $/;my $js=<$fh>;
        return $js=~/getElementById\(\s*['"]log['"]/ || $js!~/textarea\[id="log"\]/?'Logzugriff pruefen':'OK';
    });
    $probe->('Web','Aktionsfelder und Tabellen ohne mehrfach vergebene IDs','OK',sub {
        require File::Spec;
        open my $fh,'<',File::Spec->catfile(AttrVal('global','modpath','.'),'FHEM','98_MSwitch.pm') or die $!;
        my %ids;
        while(<$fh>){
            next unless /\bid\s*=/i;
            while(/\sid\s*=\s*\\?(["'])(MSwitchWebTRDT|MSwitchWebTR|MSwitchDetails|repeatcount|repeattime|cmdonopt|cmdoffopt|TestCMD)\\?\1/gi){
                my $id=$2;return "ID pruefen: $id" if ++$ids{$id}>1 || $id=~/^(?:repeat|cmd|TestCMD)/i;
            }
        }
        return $ids{MSwitchWebTR}?'OK':'Trigger-ID fehlt';
    });
    $next=3199;
    for my $mode (qw(fehlend gleicheID Gruppe doppelt inaktiv)){
        $probe->('Diagnose',"Zielzweig $mode",$mode eq 'fehlend'?1:$mode eq 'gleicheID'?2:0,sub {
            my $h=shift;my $missing=$n.'_Missing';
            my @rows=(MSwitch_Test_Row($missing,1,7,$mode eq 'inaktiv'?{on=>'no_action',off=>'no_action'}:{}));
            push @rows,MSwitch_Test_Row($missing,2,7,{}) if $mode eq 'gleicheID';
            push @rows,$rows[0] if $mode eq 'doppelt';
            $attr{$n}{MSwitch_Device_Groups}="$missing->$a" if $mode eq 'Gruppe';
            $h->{READINGS}{'.Device_Affected'}{VAL}=join(',',map {$_->[0]} @rows);
            $h->{READINGS}{'.Device_Affected_Details_new'}{VAL}=MSwitch_Hex(join('#[ND]',map {join('#[NF]',@$_)} @rows));
            my ($rr,$aa,$sig)=MSwitch_Diag_ConfigSnapshot($h);
            my $plan=MSwitch_Diag_RepairPlan($h,$rr,$aa,$sig);
            return $plan && ($plan->{kind}//'') eq 'target'?$plan->{preview}{remaining}:0;
        });
    }
    $next=3399;
    for my $pair (['0.2','0.2'],['1.5','1.5'],['0.001','0.001'],['0.0','0'],
        ['00:01:75','135'],['[random]','[random]'],['-0.2','<undef>'],['abc','<undef>'],
        ['1:02:03','<undef>'],['123:45:56','<undef>'],['1,5','<undef>']) {
        $probe->('Delay',"Nativer Delayparser $pair->[0]",$pair->[1],sub {
            return MSwitch_Delay_Duration($pair->[0])//'<undef>';
        });
    }
    for my $side (1,2) {
        my $field=$side==1?'delay':'delay2';
        for my $pair (['0.2','OK'],['1.5','OK'],['0.0','OK'],['[random]','OK'],
            ['-0.2','FEHLER|DELAY_NEGATIV'],['abc','FEHLER|DELAY_FORMAT'],
            ['1:02:03','FEHLER|DELAY_FORMAT'],['00:01:75','WARNUNG|DELAY_ZEIT']) {
            $probe->('Diagnose',"Delay CMD$side $pair->[0]",$pair->[1],sub {
                my $h=shift;
                my $row=MSwitch_Test_Row($a,1,7,{$field=>$pair->[0]});
                $h->{READINGS}{'.Device_Affected'}{VAL}=$row->[0];
                $h->{READINGS}{'.Device_Affected_Details_new'}{VAL}=MSwitch_Hex(join('#[NF]',@$row));
                my ($r,$attrs)=MSwitch_Diag_ConfigSnapshot($h);
                my (undef,$find)=MSwitch_Diag_ConfigScan($h,$r,$attrs);
                my @found=map {my ($severity,$code)=split / \| /,$_,3; "$severity|$code"}
                    grep { / \| DELAY_(?:FORMAT|NEGATIV|ZEIT) \| / } @$find;
                return @found?join(',',@found):'OK';
            });
        }
    }
    $probe->('Diagnose','Autofix Delay-Ueberlauf bei Warnung','00:02:15',sub {
        my $h=shift; my $row=MSwitch_Test_Row($a,1,7,{delay=>'00:01:75'});
        $h->{READINGS}{'.Device_Affected'}{VAL}=$row->[0];
        $h->{READINGS}{'.Device_Affected_Details_new'}{VAL}=MSwitch_Hex(join('#[NF]',@$row));
        my ($r,$attrs,$sig)=MSwitch_Diag_ConfigSnapshot($h);
        my $plan=MSwitch_Diag_RepairPlan($h,$r,$attrs,$sig);
        return $plan ? ($plan->{preview}{after}//'keine Korrektur'):'keine Korrektur';
    });
    $probe->('Generator','Assistent Dezimal-Delay ohne Rundung','0.2/1.5',sub {
        local $attr{$a}{setList}='on:noArg off:noArg'; # Nur fuer diese synchrone Generatorprobe.
        my $h=shift;
        my $payload=unpack('H*',JSON->new->encode({name=>$n,mode=>'Full',branches=>[
            {kind=>'manual',target=>$a,cmd=>'on',delay=>'0.2'},
            {kind=>'manual',target=>$a,cmd=>'off',delay=>'1.5'}]}));
        my $preview=MSwitch_Generator_Preview($h,$payload);
        return $preview->{error} if $preview->{error};
        my @fields=split /#\[NF\]/,MSwitch_Asc($preview->{config}{'.Device_Affected_Details_new'}),-1;
        return join '/',@fields[7,8];
    });
    $probe->('Generator','Assistent ungueltiger Dezimal-Delay','errDelay',sub {
        local $attr{$a}{setList}='on:noArg off:noArg'; # Nur fuer diese synchrone Generatorprobe.
        my $action=MSwitch_Generator_Action($n,{target=>$a,cmd=>'on',delay=>'0.2.3'});
        return $action->{error}//'OK';
    });
    # Erweiterte Regression: nur lokale Daten und isolierte Speicherverzeichnisse.
    $next=3499;
    my $audit=sub {my $x=MSwitch_Diag_Load() or die 'Diag8';return $x->{Audit}->(@_)};
    for my $mode(qw(delay0 delay1 delay2)){
      for my $row (
          ['0:00:00','00:00:00'],['1:02:03','01:02:03/3723'],['9:59:59','09:59:59/35999'],
          ['000:00:01','1'],['100:00:00','360000'],['999:59:59','3599999'],
          ['1,5','1.5'],['0,2','0.2'],[' 0.1','0.1'],['1 ','1'],[' 00:01:02 ','00:01:02'],
          ['01:2:03','01:02:03'],['12:59:1','12:59:01'],
          map {[$_,'']} ('0.2','1.5','0','-1','1,2,3','[random]','1:60:00','1:00:60','123:00:60','001:60:00','00:60:60','00:00:00','[a:b]','{x}','1e3','1.','+1','-0.1','1:2:3','00:00:01.5')){
        my ($raw,$want)=@$row;
        $probe->('Lernregeln',"$mode Lernoption <$raw>",$want,sub {join '/',map {$_->[1]} @{$audit->('options',$raw,$mode)}});
      }
    }
    for my $mode(qw(at0 at1 at2 at01 at02 unbekannt)){
        for my $raw('1:02:03','123:01:02','1,5','12:2:30','02:01:2'){
          $probe->('Lernregeln',"Keine relative Regel $mode $raw",0,sub {scalar @{$audit->('options',$raw,$mode)}});
        }
    }
    for my $hour (0,1,12,23,98,99){
      for my $part ([0,0],[59,59],[60,0],[0,60],[1,75],[99,59],[59,99],[60,60],[99,99]){
        my ($min,$sec)=@$part;
        my $raw=sprintf('%02d:%02d:%02d',$hour,$min,$sec);
        my $want=$min<60 && $sec<60?'unchanged':$hour*3600+$min*60+$sec;
        $probe->('Autokorrektur',"Dauer invariant $raw",$want,sub {my $new=$audit->('delay',$raw);return defined $new?MSwitch_Delay_Duration($new):'unchanged'});
      }
    }
    for my $cmp(qw(== != < <= > >=)){
      for my $val ('0','-1','0.5','-1.25','[B:r:d]'){
        my $expr="[A:x:d] $cmp $val";
        for my $case (["($expr","($expr)"],["($expr))","($expr)"],["($expr)",''],["($expr AND $expr OR $expr",''],["(($expr",'']){
          my ($raw,$want)=@$case;
          $probe->('Klammern',"Klammerregel $raw",$want,sub {$audit->('condition',$raw)//''});
        }
      }
    }
    for my $clock(qw(00:00 00:01 06:15 12:00 18:59 23:59 12:01:59)){
        my $v="TIME=$clock";
        for my $p ([$v,$v,$v],["$v|ID=3","$v|ID=3","$v|ID=3"],["$v|ID=1","$v|ID=2",''],[$v,"$v|ARG=x",''],[$v,"RANDOM=01:00-03:00",''],[$v,'TIME={x}',''],[$v,'TIME=24:00',''],[$v,'','']){
            my $x=$p->[0].'[NEXTTIMER]'.$p->[1];
            $probe->('Zeitplanung',"Doppelprüfung $x",$p->[2],sub {$audit->('timer',$x)//''});
        }
    }
    for my $key(qw(temperature STATE Dimmer Hue_Lampe read.1 set-mode EVTPART3 RGB volume DesiredTemp)){
        my $alt=lc($key) eq $key?uc($key):lc($key);
        for my $p ([$alt,[$key],$key],[$alt,[$alt,$key],''],[$alt,[$key,$key],''],["$key ",[$key],''],[$alt,[$key.'2'],''],[$alt,['other',$key],$key]){
            $probe->('Zuordnung',"Schreibweise $p->[0] in ".join(',',@{$p->[1]}),$p->[2],sub {$audit->('case',$p->[0],@{$p->[1]})//''});
        }
    }
    for my $k(qw(accepted rejected returned checked disabled)){
        for my $value (0,1,2,99999999,100000000,'-1','0.5','x',[],{}){
            my $want=!ref($value) && $value=~/^\d+$/ && $value<=($k eq 'disabled'?1:99999999)?1:0;
            $probe->('Lernspeicher',"Import $k ".(ref($value)||$value),$want,sub {eval {$audit->('clean',{delay=>{$k=>$value}});1}||0});
        }
    }
    for my $k(qw(target condition reading command argument storage timer delay)){
        for my $op(qw(pairs watch)){
            for my $size (63,64,65){
                $probe->('Lernspeicher',"$k $op Hashlänge $size",$size==64?1:0,sub {eval {$audit->('clean',{$k=>{$op=>{('a'x$size)=>('b'x64)}}});1}||0});
            }
        }
    }
    for my $count (1,2,5,21,32){
        for my $side (1,2){
            for my $pos ('first','last','stale'){
                $probe->('Auswahl',"CMD$side $count Kandidaten $pos",1,sub {
                    my $h=shift;
                    local $main::mswRepairStore={};
                    my @rows=map {MSwitch_Test_Row($a,$_,7,{$side==1?'delay':'delay2'=>'00:01:75'})} 1..$count;
                    $h->{READINGS}{'.Device_Affected'}{VAL}=join(',',map {$_->[0]} @rows);
                    $h->{READINGS}{'.Device_Affected_Details_new'}{VAL}=MSwitch_Hex(join('#[ND]',map {join('#[NF]',@$_)} @rows));
                    my ($rr,$aa,$sig)=MSwitch_Diag_ConfigSnapshot($h);
                    my @menu;
                    my $p=$audit->('choose',$h,$rr,$aa,$sig,'',\@menu);
                    return 0 unless @menu==$count && $p && $p->{preview}{remaining}==$count;
                    my $i=$pos eq 'first'?0:$#menu;
                    my $q=$audit->('choose',$h,$rr,$aa,$sig.($pos eq 'stale'?'x':''),$menu[$i]{pick});
                    return !$q?1:0 if $pos eq 'stale';
                    return 0 unless $q && $q->{preview}{branch} eq $rows[$i][0] && $q->{preview}{cmd}==$side;
                    $rows[$i][6+$side]='00:02:15';
                    return MSwitch_Asc($q->{hex}) eq join('#[ND]',map {join('#[NF]',@$_)} @rows)?1:0;
                });
            }
        }
    }
    for my $i (1..5){
        for my $flags (0,1,2,3){
            $probe->('Lernspeicher',"Isolierter Regelspeicher $i Modus $flags",1,sub {
                my $h=shift;
                require File::Temp;my $dir=File::Temp->newdir();
                mkdir "$dir/log" or die 'Testpfad';
                my $api=MSwitch_Diag_Load() or die 'Diagnose fehlt';
                local $attr{global}{modpath}="$dir";
            local $main::mswIsolatedLearningTest=1;
                my $manage=$api->{Manage};
                my $old=JSON::decode_json($manage->('list'));
                my $kind=(qw(delay target reading command timer))[$i-1];
                $manage->('disable',$kind,$old->{revision});
                my $x=JSON::decode_json($manage->('list'));
                return 0 unless grep {$_->{id} eq $kind && $_->{disabled}} @{$x->{rows}};
                if($flags==1){return eval {$manage->('enable',$kind,$old->{revision});1}?0:1}
                if($flags==2){return eval {$manage->('delete','not_a_rule',$x->{revision});1}?0:1}
                $manage->($flags?'delete':'enable',$kind,$x->{revision});
                my $z=JSON::decode_json($manage->('list'));
                return (grep {$_->{id} eq $kind && !$_->{disabled}} @{$z->{rows}})?1:0;
            });
        }
    }


    # Neu: synthetische Muster ohne Zielzugriff und erlernte Regressionen.
    $next=4096;
    for my $i(1..10){
        my $n="Dev$i";
        for my $test(
            ['condition','[A:x] = "on"','[A:x] eq "on"',qq{[$n:x] = "off"},qq{[$n:x] eq "off"}],
            ['condition','([A:x] = 4','([A:x] == 4)',"([$n:x] = $i","([$n:x] == $i)"],
            ['condition','[A:x] = 4','[A:x] == 4',qq{[$n:x] = "on"},'blocked'],
            ['condition','[A:x] = 4','[A:x] == 5',"[$n:x] = $i",'blocked'],
            ['condition','[A:x] = 4','[A:x] == 4',"{return $i}",'blocked'],
            ['condition','[A:x] = 4','[A:x] == 4',"[$n:x] = $i;set A on",'blocked'],
            ['condition','[A:xx] == 4','[A:x] == 4',"[$n:xx] == $i","[$n:x] == $i"],
            ['delay','1:2:3','01:02:03','1:2:'.($i%10),'01:02:0'.($i%10)],
            ['command','switch','on','switch','on'],
            ['argument','start','on',"start$i",'blocked']){
            my $want=pop @$test;
            $probe->('Level 8',"Muster $i T".($next+1),$want,sub {
                my $api=MSwitch_Diag_Load();
                return $api->{Audit}->('transform',@$test)//'blocked';
            });
        }
    }
    for my $mode(qw(unchanged evidence runtime silent error rollback reject disable delete perl replay legacy19 legacy20 legacy21 legacy22 legacy23)){
        $probe->('Level 8',"Lernzyklus $mode",1,sub {
            require File::Temp;
            my $dir=File::Temp->newdir();
            mkdir "$dir/log" or die 'log';
            my $api=MSwitch_Diag_Load();
            local $attr{global}{modpath}="$dir";
            local $main::mswIsolatedLearningTest=1;
            my $name='MSW_LearnProbe';
            local $defs{$name}={NAME=>$name,TYPE=>'MSwitch',FUUID=>'isolated',helper=>{}};
            local $attr{$name}={};
            local $defs{MSW_ProbeLamp}={NAME=>'MSW_ProbeLamp',TYPE=>'dummy',READINGS=>{state=>{VAL=>'on'}}};
            local $attr{MSW_ProbeLamp}={};
            my $h=$defs{$name};
            my $audit=$api->{Audit};
            my $scan=sub {
                my $v=shift;
                my @f=('MSW_ProbeLamp-AbsCmd1','on','off',('')x6,"[MSW_ProbeLamp:state] $v",('')x4,1,('')x8);
                if($mode=~/legacy(\d+)/){
                    splice @f,$1;
                    $f[9]=~s/ /#[sp]/g;$f[9]=~s/:/#[dp]/g;
                    $f[15]='x#[dp]y';
                }
                $h->{READINGS}{'.Device_Affected'}{VAL}=$f[0];
                $h->{READINGS}{'.Device_Affected_Details_new'}{VAL}=MSwitch_Hex(join('#[NF]',@f));
                my ($r,$a,$s)=MSwitch_Diag_ConfigSnapshot($h);
                $audit->('observe',$h,$r,$a,$s);return $s;
            };
            my $sig;
            for('= "on"','= "on"','eq "on"','= "off"','eq "off"'){
                $sig=$scan->($_);
                last if $mode eq 'unchanged' && $_ eq 'eq "on"';
            }
            my $db=$audit->('database');
            my ($id)=keys %{$db->{patterns}};
            return 0 unless $id;
            my $e=$db->{patterns}{$id};
            my $ex=keys %{$e->{proof}};
            return $ex==1?1:0 if $mode eq 'unchanged';
            return 0 unless $ex==2;
            if($mode=~/^legacy/){
                $scan->('= "open"');
                my $plan=MSwitch_Diag_RepairPlan($h,MSwitch_Diag_ConfigSnapshot($h));
                my $expected=pack('H*',$h->{READINGS}{'.Device_Affected_Details_new'}{VAL});
                $expected=~s/\]=#/\]eq#/;
                return $plan && $plan->{hex} eq MSwitch_Hex($expected)?1:0;
            }
            if($mode eq 'evidence'){
                $scan->('= "open"');
                my $plan=MSwitch_Diag_RepairPlan($h,MSwitch_Diag_ConfigSnapshot($h));
                return $plan && $plan->{preview}{after} eq '[MSW_ProbeLamp:state] eq "open"'?1:0;
            }
            if($mode eq 'replay'){
                my $fx=$audit->('fixtures');return @$fx==1 && $audit->('replay',$fx->[0]) eq $fx->[0]{output}?1:0;
            }
            if($mode eq 'rollback'){$scan->('= "off"');return $audit->('database')->{patterns}{$id}{returned}}
            if($mode eq 'reject'){$e->{rejected}=1;return $audit->('rank',$e)<75?1:0}
            if($mode eq 'perl'){return $api->{Manage}->('perl',$id,'preview')=~/sub correct_R_/ && !eval {$api->{Manage}->('perl',$id,'no');1}?1:0}
            if($mode eq 'disable'||$mode eq 'delete'){
                my $x=JSON::decode_json($api->{Manage}->('list'));
                $api->{Manage}->($mode,$id,$x->{revision});
                return @{$audit->('fixtures')}?0:1;
            }
            my ($sample)=values %{$db->{samples}};
            return 0 unless $sample->{match};
            my $r={device=>$name,signature=>$sig,phase=>'observe',executed=>{$name=>{($mode eq 'silent'?'bad':$sample->{match})=>1}}};
            $r->{firstRuntimeError}{$name}={count=>1} if $mode eq 'error';
            $audit->('finish',$r);
            my $updated=$audit->('database')->{patterns}{$id};
            return $updated->{checked}==($mode eq 'runtime'?1:0) && $updated->{errors}==($mode eq 'error'?1:0)?1:0;
        });
    }
    # Nur bei vorhandenem Speicher und im geladenen Testmodul.
    our $mswLearningLabPath;
    if((main::MSwitch_C2Learning("mode",'off') eq 'on') && -f ($mswLearningLabPath // (AttrVal('global','modpath','.').'/log/MSwitch_Diag8_Rules.json'))){
        my $cases=eval {MSwitch_Diag_Load()->{Audit}->('fixtures')};
        if(!$cases){$probe->('Level 8','Regelspeicher',1,sub {0})}
        else{
            for my $ex(@$cases){
                $probe->('Level 8',"Replay $ex->{id}",1,sub {
                    my $actual=MSwitch_Diag_Load()->{Audit}->('replay',$ex);
                    return defined($actual) && $actual eq $ex->{output}?1:0;
                });
            }
        }
    }
    # Neu: Perl-Replays nach den normalen Fällen, deren IDs stabil bleiben.
    if(!$main::mswIsolatedLearningTest && main::MSwitch_C2Learning("perl",'off') eq 'on'
        && main::MSwitch_C2Learning('mode','off') eq 'on'){
        my $fixtures=MSwitch_Diag_Load()->{Audit}->('fixtures');
        $next=4299;
        for my $item(@$fixtures){
            next unless $item->{perl};
            my $id=$item->{id};
            $probe->('Level 8',"Perl $id",1,sub {MSwitch_Diag_Load()->{Audit}->('perlReplay',$id)});
        }
    }
    # T4401 ff. Developer permission and optional synthesis; no real rule writes.
    $next=4400;
    $probe->('Entwicklerfunktionen','Hardware-Sperre: Direktaufrufe und gespeicherter Modus',1,sub {MSwitch_Diag_Load()->{Audit}->('devDenied')});
    $probe->('Entwicklerfunktionen','Hardware-Sperre: normale Transformation bleibt nutzbar',1,sub {
        local $main::mswDevForcedDeny=1;
        return (MSwitch_Diag_Load()->{Audit}->('transform','condition','[Test:state] = "on"','[Test:state] eq "on"','[Test:state] = "off"')//'') eq '[Test:state] eq "off"'?1:0;
    });
    $probe->('Entwicklerfunktionen','Optionale Intelligenz: Beispielvarianten und Testplan (wenn freigegeben)',1,sub {MSwitch_Diag_Load()->{Audit}->('intelProbe')});
    $probe->('Entwicklerfunktionen','Fehlende optionale Dateien: sichere Sperre',1,sub {MSwitch_Diag_Load()->{Audit}->('devMissing')});
    $probe->('Entwicklerfunktionen','Entwickler-Viewer: Hardware-Sperre und fehlende Freigabe',1,sub {MSwitch_Diag_Load()->{Audit}->('viewerGate')});
    $probe->('Entwicklerfunktionen','Live-Viewer: Hardware-Sperre und fehlende Freigabe',1,sub {MSwitch_Diag_Load()->{Audit}->('liveViewerGate')});
    # T5001 ff. Nur lokale Lese- und Funktionspruefungen ohne Shell oder Netz.
    $next=5000;
    $probe->('Umgebung',"Perl $^V · Sprachfunktionen",1,sub {
        return $] >= 5.010 && eval q{my $v; ($v // 7)==7 && "ab" =~ /a\Kb/} ? 1:0;
    });
    $probe->('Umgebung',"Perl-Module · JSON ".JSON->VERSION,'OK',sub {
        my @missing=grep {!exists $INC{$_}} qw(JSON.pm Time/Local.pm POSIX.pm SetExtensions.pm LWP/Simple.pm HttpUtils.pm Color.pm);
        return @missing?join(',',@missing):'OK';
    });
    $probe->('Umgebung','JSON und UTF-8','OK',sub {
        my $v="x\x{20ac}\x{1f642}";my $j=JSON->new->utf8;
        return $j->decode($j->encode([$v]))->[0] eq $v?'OK':'Fehler';
    });
    $probe->('Umgebung','MSwitch geladen / Moduldatei',$data{MSwitch}{version}//'?',sub {
        open(my $f,'<',AttrVal('global','modpath','.').'/FHEM/98_MSwitch.pm') or return 'Datei fehlt';
        while(<$f>){return $1 if /^my \$version\s*=\s*'([^']+)'/}return 'Version fehlt';
    });
    for my $pair ([Web=>"Web"],[Regression=>"Diagnose"],[Wizard=>"Wizard"],[Learning=>"Diagnose"]) {
        my ($label,$file)=@$pair;
        $probe->('Umgebung',"JavaScript $label (MSwitch_$file.js)",($data{MSwitch}{assetBuild}//'Build fehlt'),sub {
            open(my $f,'<',AttrVal('global','modpath','.')."/www/pgm2/MSwitch_$file.js") or return 'Datei fehlt';
            while(<$f>){return $1 if /MSwitch_(?:ClientBuild|AssetBuild)='([a-z0-9]+)'/}return 'Build fehlt';
        });
    }
    $probe->('Umgebung','AJAX v2 · acht Triggerfelder','MSW_TRIGGER_OK',sub {
        my ($h)=@_;
        my @v=($n,(map {"time $_"} 1..5),'a#[sp]b','X Y');
        my $wire='v2.'.join('.',map {unpack('H*',$_)} @v);
        $v[6]=MSwitch_Hex($v[6]);
        for my $key ('device',(map {"time_$_"} 1..5),'condition','Whitelist'){$h->{READINGS}{'.Trigger_'.$key}{VAL}=shift @v}
        return MSwitch_UI_TriggerCheck($n,$wire);
    });
    $probe->('Umgebung','AJAX · defekte Daten','MSW_TRIGGER_INVALID',sub {MSwitch_UI_TriggerCheck($n,'v2.00.ff')});
    $probe->('Umgebung','AJAX · fehlende Felder','MSW_TRIGGER_MISMATCH:device,time_3',sub {
        MSwitch_UI_TriggerCheck($n,unpack('H*','test NoTimer NoTimer timer NoTimer NoTimer NoCondition'));
    });
    # T5012 ff. Read-only host checks. No shell, no JVM startup in FHEM.
    $probe->('Umgebung','CPU / OS / Perl ABI','OK',sub {
        require Config;
        my $arch=$Config::Config{archname};
        return 'ABI' unless $arch && $Config::Config{ptrsize} =~ /^(4|8)$/;
        my $cores=0;
        if(open my $fh,'<','/proc/cpuinfo'){while(<$fh>){++$cores if /^processor\s*:/}}
        return "INFO $^O $arch ".(8*$Config::Config{ptrsize})." bit CPU=".($cores||'?');
    });
    $probe->('Umgebung','RAM / MemAvailable','OK',sub {
        open my $fh,'<','/proc/meminfo' or return 'SKIP /proc/meminfo';
        my %m;while(<$fh>){$m{$1}=$2 if /^(MemTotal|MemAvailable):\s+(\d+)/}
        return 'RAM' unless $m{MemTotal} && defined $m{MemAvailable} && $m{MemAvailable}<=$m{MemTotal};
        return 'INFO MiB '.int($m{MemAvailable}/1024).' / '.int($m{MemTotal}/1024);
    });
    $probe->('Umgebung','Java / JVM (optional)','OK',sub {
        require Cwd;
        for my $bin ('/usr/bin/java','/usr/local/bin/java',glob('/usr/lib/jvm/*/bin/java')){
            next unless -f $bin && -x _;
            my $path=Cwd::abs_path($bin) or next;
            $path=~s{/bin/java$}{/release} or next;
            if(open my $fh,'<',$path){while(<$fh>){return "INFO Java $1" if /^JAVA_VERSION="([^"]+)"/}}
            return 'SKIP Java version ?';
        }
        return 'SKIP Java optional (not found)';
    });
    $probe->('Umgebung','Perl / Interpreter / Config','OK',sub {
        require Config;
        return -x $^X && $Config::Config{version} eq sprintf('%vd',$^V) ? "INFO $^X $^V" : "Config $Config::Config{version} / $^X $^V";
    });
    $probe->('Umgebung','Perl / Worker dependencies','OK',sub {
        my @bad;
        for my $lib (qw(Config.pm Fcntl.pm File/Spec.pm File/Temp.pm JSON/PP.pm POSIX.pm Time/HiRes.pm syscall.ph)){
            eval {require $lib;1} or push @bad,"$lib: $@";
        }
        return @bad?join(', ',@bad):'OK';
    });
    $probe->('Umgebung','Perl / Worker files','OK',sub {
        my $dir=AttrVal('global','modpath','.').'/FHEM/MSwitch/';
        for(qw(MSwitch_PerlAsync.pm MSwitch_DevLearning.pm MSwitch_PerlWorker.pl)){
            return $_ unless -f "$dir$_" && -r _ && -s _;
        }
        return 'OK';
    });
    $probe->('Umgebung','Perl / warnings / strict / exceptions','OK',sub {
        my @w;local $SIG{__WARN__}=sub {push @w,@_};
        my $ok=eval q{use strict;use warnings;my $n;my $x=$n+1;die "msw-check\n"};
        return 'exception' unless $@ eq "msw-check\n" && @w==1;
        eval q{use strict; $mswUndeclaredEnvTest=1};
        return $@?'OK':'strict';
    });
    $probe->('Umgebung','Perl / UTF-8 / JSON::PP / time','OK',sub {
        require JSON::PP;require Time::HiRes;
        my $s="\x{20ac}\x{1f642}";my $j=JSON::PP->new->utf8;
        return $j->decode($j->encode([$s]))->[0] eq $s && abs(Time::HiRes::time()-time)<2?'OK':'UTF-8/time';
    });
    $next=5019;
    $probe->('Umgebung','CSRF / Adapter DE','OK',sub {
        for my $lang (qw(DE)){
            my $js=MSwitch_UI_CsrfJS($lang);
            return $lang unless $js=~/MSwitchTransport=/ && $js=~/X-FHEM-csrfToken/ && $js!~/MSW_AUTH_MESSAGE/;
        }
        return 'OK';
    });
    $probe->('Umgebung','CSRF / MSwitch JS integration','OK',sub {
        for my $file (qw(Web Diagnose Wizard)){
            open(my $fh,'<',AttrVal('global','modpath','.')."/www/pgm2/MSwitch_$file.js") or return $file;
            local $/;my $js=<$fh>;
            return $file if $js!~/MSwitchTransport\./ || $js=~/\bFW_cmd\s*\(|\bfetch\s*\(/;
        }
        return 'OK';
    });
    $probe->('Umgebung','CSRF / report masking','OK',sub {
        return MSwitch_UI_MaskCsrf('a&fwcsrf=sample42&b=1 X-FHEM-csrfToken: sample42') eq 'a&fwcsrf=***&b=1 X-FHEM-csrfToken: ***'?'OK':'FAIL';
    });
    # Gruppenpläne in isolierter Konfiguration, ohne Schreibzugriff.
    $next=5099;
    for my $example(
        ['drei fehlende Mitglieder','MSWLive,MSWMiss1,MSWMiss2,MSWMiss3',3],
        ['vorhandene Mitglieder','MSWLive',0],
        ['ein Mitglied fehlt','MSWLive,MSWMiss1',1],
        ['dynamische Liste','TYPE=dummy,MSWMiss1',0],
        ['doppelte Einträge','MSWMiss1,MSWMiss1',0],
        ['letztes Mitglied nur ersetzen','MSWMiss1',1],
        ['Untergruppe',"MSWChild\nMSWChild->MSWLive",0],
        ['doppelte Gruppendefinition',"MSWLive\nMSWSet->MSWMiss1",0],
        ['anderer Gruppenname',"MSWLive\nMSWOther->MSWMiss1",0]
    ){
        my ($label,$members,$want)=@$example;
        $probe->('Gruppen',$label,$want,sub {
            my $h=shift;
            local $defs{MSWLive}={NAME=>'MSWLive',TYPE=>'dummy'};
            my $r={'.Device_Affected'=>'MSWSet-AbsCmd1'};
            my $a={MSwitch_Device_Groups=>"MSWSet->$members"};
            my @menu;
            MSwitch_Diag_Load()->{RepairPlan}->($h,$r,$a,'group-test','',\@menu);
            return scalar grep {$_->{field} eq 'group' && $_->{branch} eq 'MSWSet'} @menu;
        });
    }
    # Geführte Korrekturen: echte Planer, ausschließlich temporäre Testdaten.
    $next=5199;
    for my $example(
      ['DISTRIBUTOR_DOPPELT','X=>cmd1 ID 7'."\n".'X=>cmd2 ID 7'],
      ['DISTRIBUTOR_ID_FEHLT','X=>cmd2 ID 99'],
      ['TIMER_FELD_DOPPELT','TIME=06:15|TIME=07:30'],
      ['TIMER_ID_FEHLT','TIME=06:15|ID=99'],
      ['TIMER_ID_FORMAT','TIME=06:15|ID=x'],
      ['SNIPPET_DOPPELT',"[Snippet:1]\na\n[Snippet:1]\nb"],
      ['ZWEIG_DOPPELT','list'],['ZWEIG_DOPPELT','details'],
      ['ZWEIG_ID_FORMAT','x'],['ZWEIG_ID_FEHLT',''],['Gemeinsame ID','7'],
      ['GRUPPE_UNGENUTZT','GFree->MSWFixTest'],
      ['COMMAND_UNKNOWN','typo'],['ARGUMENT_UNKNOWN','bad'],
      ['none','kein Duplikat'],['none','dynamischer Timer'],['none','verschachtelte Gruppe'],['Gemeinsame ID','0']
    ){
        my ($code,$value)=@$example;
        $probe->('Korrekturwahl',"$code $value"=~s/\n/ /gr,1,sub {
            my $h=shift;my $n=$h->{NAME};
            local $defs{MSWFixTest}={NAME=>'MSWFixTest',TYPE=>'dummy'};
            local $attr{MSWFixTest}={setList=>'scene:red,blue on:noArg'};
            my ($r,$a)=MSwitch_Diag_ConfigSnapshot($h);
            my $one=MSwitch_Test_Row('MSWFixTest',1,7,{on=>'on',off=>'no_action'});
            my @lines=($one);
            if($code eq 'Gemeinsame ID'){
                $one->[14]=$value;
                push @lines,MSwitch_Test_Row('MSWFixTest',2,$value,{on=>'on',off=>'no_action'});
                $r->{'.Distributor'}="X=>cmd1 ID $value";
            }
            if($code=~/^ZWEIG_ID/){
                push @lines,MSwitch_Test_Row('MSWFixTest',2,$value,{on=>'on',off=>'no_action'});
            }
            push @lines,[@$one] if $value eq 'details';
            $one->[1]=$value if $code eq 'COMMAND_UNKNOWN';
            if($code eq 'ARGUMENT_UNKNOWN'){$one->[1]='scene';$one->[3]=$value}
            $r->{'.Device_Affected'}=join(',',map {$_->[0]} @lines);
            $r->{'.Device_Affected'}.=','.$one->[0] if $value eq 'list';
            $r->{'.Device_Affected'}=$one->[0] if $value eq 'details';
            $r->{'.Device_Affected_Details_new'}=MSwitch_Hex(join('#[ND]',map {join('#[NF]',@$_)} @lines));
            $r->{'.Distributor'}=$value if $code=~/^DISTRIBUTOR/;
            $r->{'.Trigger_time_3'}=$value if $code=~/^TIMER/;
            $a->{MSwitch_Snippet}=$value if $code eq 'SNIPPET_DOPPELT';
            $a->{MSwitch_Device_Groups}=$value if $code eq 'GRUPPE_UNGENUTZT';
            $r->{'.Trigger_time_3'}='TIME=[day:time]|TIME=07:00' if $value eq 'dynamischer Timer';
            if($value eq 'verschachtelte Gruppe'){
                $a->{MSwitch_Device_Groups}="GroupA->GroupB\nGroupB->MSWFixTest";
                $r->{'.Trigger_condition'}=MSwitch_Hex('[GroupA:state]');
            }
            my @menu;
            my $api=MSwitch_Diag_Load();
            $api->{RepairPlan}->($h,$r,$a,'qa','',\@menu);
            my @found=grep {$_->{field} eq 'guided'} @menu;
            if($code eq 'Gemeinsame ID' || $code=~/^ZWEIG_ID/){
                my %meta;
                my (undef,$lines)=MSwitch_Diag_ConfigScan($h,$r,$a,undef,\%meta);
                if($code eq 'Gemeinsame ID'){
                    return 0 if @found || $meta{review} || grep { / \| (?:ZWEIG_ID_\w+|DISTRIBUTOR_ID_FEHLT|ZWEIG_DOPPELT) \| / } @$lines;
                    return 1;
                }
                my $sev=$code eq 'ZWEIG_ID_FEHLT'?'WARNUNG':'FEHLER';
                return 0 unless grep { /^\Q$sev | $code |\E/ } @$lines;
            }
            return @found?0:1 if $code eq 'none';
            my ($v)=grep {$_->{code} eq $code} @found;
            return 0 unless $v;
            my $p=$api->{RepairPlan}->($h,$r,$a,'qa',$v->{pick});
            return $p && $p->{preview}{code} eq $code && defined($p->{hex}) && !exists($p->{preview}{_value})?1:0;
        });
    }
    $next=5299;
    for my $example(
        ['ConfigDB','skip',1,0,'detached',1,1,0],
        ['Start mit Include','keep',0,1,'detached',0,1,0],
        ['Dauerhaft verknuepft','keep',0,0,'linked',1,1,0],
        ['Unklarer Include-Pfad','review',0,0,'unknown',1,1,0],
        ['Datei gemeinsam genutzt','review',0,0,'detached',1,1,1],
        ['Einzelimport','auto',0,0,'detached',1,1,0],
        ['Bestehendes Device','confirm',0,0,'detached',0,1,0],
        ['Mehrere Definitionen','confirm',0,0,'detached',1,0,0]){
        my ($label,$expected,@args)=@$example;
        $probe->('Importsicherheit',$label,$expected,sub {return MSwitch_ImportPolicy(@args)});
    }
    for my $ex (['Einzeldatei',1,"define Solo MSwitch\nattr Solo room Test\n"],
                ['Fremdes Device',0,"define Solo MSwitch\ndefine Other dummy\n"],
                ['Verschachtelter Import',0,"include other.cfg\ndefine Solo MSwitch\n"]){
        my ($label,$expected,$text)=@$ex;
        $probe->('Importsicherheit',$label,$expected,sub {return MSwitch_ImportSingle('Solo',$text)});
    }
    for my $kind(qw(Fehlend Schreibschutz Temporaer Neustart Include)){
        $probe->('Importsicherheit',"Dateipruefung $kind",1,sub {
            require File::Temp;
            my $dir=File::Temp->newdir();
            my $path="$dir/device.cfg";
            my $root="$dir/main.cfg";
            for my $p($root,$path){
                open my $fh,'>',$p or return 0;
                print {$fh} ($p eq $path?"define Solo MSwitch\n":$kind eq 'Include'?"include $path\n":"# Test\n");
                close $fh or return 0;
            }
            if($kind eq 'Include'){return MSwitch_ImportLink($root,$path) eq 'linked'?1:0}
            return 0 unless MSwitch_ImportLink($root,$path) eq 'detached';
            unlink $path if $kind eq 'Fehlend';
            chmod 0444,$path if $kind eq 'Schreibschutz';
            my $info=MSwitch_ImportInfo({NAME=>'Solo',CFGFN=>$path},0,[$root,0]);
            my %expected=(Fehlend=>'CONFIG_DATEI_FEHLT',Schreibschutz=>'CONFIG_DATEI_SCHREIBSCHUTZ',Temporaer=>'CONFIG_IMPORT_TEMPORAER',Neustart=>'CONFIG_NEUSTART_RISIKO');
            return scalar(grep {$_ eq $expected{$kind}} @{$info->{codes}});
        });
    }
    # T5501 ff. Read-only structure/locale tests.
    $next=5500;
    $probe->('Dateipakete','Deutsch als einzige effektive Sprache',1,sub {
        local $attr{$n}{MSwitch_Language}='EN';
        return MSwitch_UI_Language($n) eq 'DE' && MSwitch_UI_Texts('EN')->{js_help} eq MSwitch_UI_Texts('DE')->{js_help}?1:0;
    });
    $probe->('Dateipakete','Deutsche Hilfe nur fuer angefragtes Thema',1,sub {
        my $a=MSwitch_UI_HelpTopic('DE','resources');
        my $b=MSwitch_UI_HelpTopic('EN','resources');
        return defined($a) && length($a)>20 && $a eq $b && !defined(MSwitch_UI_HelpTopic('DE','MSW-ABSENT-TEST'))?1:0;
    });
    $probe->('Dateipakete','Gebündelte JavaScript-Oberfläche',1,sub {
        open(my $fh,'<',AttrVal('global','modpath','.').'/www/pgm2/MSwitch_Diagnose.js') or return 0;
        local $/;my $js=<$fh>;
        return $js =~ /export const openRegressionPanel=/ && $js =~ /export const openReport=/ && $js =~ /export const attach=/ && $js =~ /export const bindLive=/ ? 1:0;
    });
    $probe->('Dateipakete','Optionale Perl-Erweiterungen getrennt',1,sub {
        my $d=AttrVal('global','modpath','.').'/FHEM/MSwitch/';
        return !grep {!-f "$d$_"} qw(MSwitch_DevLearning.pm MSwitch_Regression.pm MSwitch_Diag8.pm MSwitch_DevHardware.pm MSwitch_PerlAsync.pm MSwitch_PerlWorker.pl);
    });
    $probe->('Dateipakete','Vollständiger Dateistatus ohne Nachladen oder Friständerung',1,sub {
        my $old=MSwitch_Ext_Status();
        my $a=MSwitch_FileStatus(); my $b=MSwitch_FileStatus();
        my %file=map {$_->{path}=>$_} @{$a->{files}};
        my @module=grep {$_->{where} ne 'data'} @{$a->{files}};
        return 0 unless $file{'FHEM/MSwitch/MSwitch_Config2.pm'} && $file{'FHEM/MSwitch/MSwitch_Config2Tools.pm'}
            && !exists($file{'www/MSwitch/MSwitch_Conf.txt'}) && keys(%file)==@{$a->{files}}
            && $file{'FHEM/98_MSwitch.pm'}{state} eq 'permanent'
            && $file{'FHEM/MSwitch/MSwitch_Regression.pm'}{state} eq ($old->{test} eq 'active' ? 'active' : 'loaded')
            && $file{'www/pgm2/MSwitch_Web.css'}{state} eq 'browser'
            && $file{'www/pgm2/MSwitch_Config2.js'}{state} eq 'browser'
            && $file{'www/pgm2/MSwitch_Diagnose.js'}{state} eq 'browser'
            && $file{'www/MSwitch/MSwitch_Language_DE.txt'}{state} eq 'language'
            && !grep {!$_->{present}} @module;
        my $now=MSwitch_Ext_Status();
        for my $k (qw(diag test undo)) {
            return 0 if ($old->{$k} eq 'off' || $old->{$k} eq 'active') && $old->{$k} ne $now->{$k};
        }
        my %before=map {$_->{path}=>($_->{until}//'')} @{$a->{files}};
        return !grep {($before{$_->{path}}//'') ne ($_->{until}//'')} @{$b->{files}};
    });
    $probe->('Dateipakete','Vollsicherung mit einstelligem Tag','01012027_120304',sub {
        require Time::Local; MSwitch_FullStamp(Time::Local::timelocal(4,3,12,1,0,2027))
    });
    $probe->('Dateipakete','Leeres Neugerät im Export',1,sub {MSwitch_BackupFresh({state=>{VAL=>'off'}})?1:0});
    $probe->('Dateipakete','Keine Umversionierung alter Daten',0,sub {MSwitch_BackupFresh({'.Device_Affected'=>{}})?1:0});
    $probe->('Dateipakete','Frühes Layout für Detail, Assistenten, Diagnose und MSw Global',1,sub {
        my $base=AttrVal('global','modpath','.');
        open my $in,'<:raw',"$base/www/pgm2/MSwitch_Web.css" or return 0;
        local $/;my $css=<$in>;
        return 0 if grep {index($css,$_)<0} qw(msw-modern-root msw-device-generator msw-config2 msw-reg msw-import-card);
        local $main::FW_ME='/test-fhem';
        my $html=MSwitch_UI_Styles();
        return 1 if $html =~ /<style .*msw-modern-root/s;
        return 0 unless $html =~ m{href="/test-fhem/pgm2/MSwitch_Web\.css\?v=};
        local $main::FW_ME='/fhem/';
        return MSwitch_UI_Styles() =~ m{href="/fhem/pgm2/MSwitch_Web\.css\?v=} ? 1:0;
    });
    $probe->('Dateipakete','Detail neu laden erhält den FHEMWEB-Pfad',1,sub {
        my $base=AttrVal('global','modpath','.');
        open my $in,'<:raw',"$base/www/pgm2/MSwitch_Web.js" or return 0;
        local $/;my $js=<$in>;
        my ($body)=$js=~/function reload\(\)\s*\{(.*?)\n\}/s;
        return 0 unless defined $body && $body=~/window\.location\.pathname/ && $body=~/searchParams\.set\('detail', devicename\)/;
        return index($body,'/fhem')<0 ? 1:0;
    });
    $probe->('Dateipakete','Update-Dateiliste: vollständige Pfade und Bytegrößen',1,sub {
        my $base=AttrVal('global','modpath','.');
        open my $in,'<:raw',"$base/FHEM/controls_mswitch.txt" or return 0;
        my %seen;
        while(my $line=<$in>){
            next unless $line=~/^UPD\b/;
            return 0 unless $line=~m{^UPD\s+\S+\s+([0-9]+)\s+((?:FHEM|www)/[\w./-]+)\s*$};
            my ($size,$path)=($1,$2);
            return 0 if $path=~/\.\./ || $seen{$path}++ || !-f "$base/$path" || (-s "$base/$path")!=$size;
        }
        for my $file (@{MSwitch_FileStatus()->{files}}){
            my $p=$file->{path};
            next if $p eq 'FHEM/controls_mswitch.txt' || $p!~m{^(?:www|FHEM)/};
            return 0 unless $seen{$p};
        }
        return 1;
    });
    $probe->('Dateipakete','Frühe Palette vor Kopfzeile und erneute Theme-Prüfung',1,sub {
        my $base=AttrVal('global','modpath','.');
        open my $in,'<:raw',"$base/FHEM/98_MSwitch.pm" or return 0;
        local $/;my $pm=<$in>;
        my $start=index($pm,'MSW_THEME_START');
        return $start>=0 && index($pm,'msw-modern-header',$start)>$start &&
            $pm=~/id===signature\(\)/ && $pm=~/localStorage\.setItem/ ? 1:0;
    });
    $probe->('Dateipakete','Native Übersicht und Mobilfelder ohne zeitgesteuerte Wiederholungen',1,sub {
        my $base=AttrVal('global','modpath','.');
        open my $in,'<:raw',"$base/www/pgm2/MSwitch_Web.js" or return 0;
        local $/;my $js=<$in>;
        return $js=~/bindNativeLayout\(content,tryMove/ && $js=~/bindNativeLayout\(content,sync/ &&
            $js=~/root\.mswSavePalette\(\)/ && $js=~/prefers-color-scheme/ &&
            $js!~/\[0,\s*200,\s*800,\s*1800\]/ ? 1:0;
    });
    $probe->('Dateipakete','Dauerhafte Farbpalette: Stylebindung, Prüfung und Tababgleich',1,sub {
        my $base=AttrVal('global','modpath','.');
        local $/;
        open my $in,'<:raw',"$base/FHEM/98_MSwitch.pm" or return 0;
        my $pm=<$in>;
        open my $web,'<:raw',"$base/www/pgm2/MSwitch_Web.js" or return 0;
        my $js=<$web>;
        return $pm=~/MSwitch\.theme\.v2:/ && $pm=~/event\.key!==slot/ && $pm=~/event\.newValue!==raw/ &&
            $pm=~/Number\(v\)<=255/ && $js=~/mswListen\(window,'storage',root\.mswReadPalette\)/ ? 1:0;
    });
    for my $case (
        ['Eine gemeinsame Zielauswahl',sub {my $js=shift; my @n=$js=~/3\. Zielger/g; return @n==1 && $js!~/data-target|targetList/}],
        ['Gespeicherte und bearbeitete Vorgaben getrennt',sub {$_[0]=~/key==='draft'\?defs\.currentDefaults\(\):savedAttrs\(\)/ && $_[0]=~/if\(name===id\)continue/}],
        ['Kachelbezogen speichern, ohne globale Aktionsleiste',sub {$_[0]=~/const obj=\{\.\.\.state\.values\}/ && $_[0]=~/localActions\(defs/ && $_[0]!~/c2actions/}],
        ['Zielauswahl erst nach Feldwahl und Bestätigung vor Kopie',sub {$_[0]=~/pickTargets\.hidden=pickAttrs\.hidden\|\|!selectedFields\(\)\.length/ && $_[0]=~/await ask\(question\).*?api\('copy'/s}]
    ){
        $probe->('Dateipakete',$case->[0],1,sub {
            my $base=AttrVal('global','modpath','.');
            open my $in,'<:raw',"$base/www/pgm2/MSwitch_Config2.js" or return 0;
            local $/;my $js=<$in>;
            return $case->[1]->($js)?1:0;
        });
    }
    $next=5600;
    $probe->('Undo/Redo','Persistenz, Limit, zwei Rück- und Vorwärtsschritte, Neuverzweigung, Absturzprüfung und Archivlöschung',1,sub {
        my $api=MSwitch_Undo_Load() or return 0;
        return $api->{selftest}->();
    });
    $probe->('Undo/Redo','Undo-Paket im Dateistatus',1,sub {
        my $api=MSwitch_Undo_Load() or return 0;
        my @u=grep {$_->{path} eq 'FHEM/MSwitch/MSwitch_Undo.pm'} @{MSwitch_FileStatus()->{files}};
        return @u==1 && $u[0]{state} eq 'loaded' && $u[0]{until}>gettimeofday()?1:0;
    });
    $probe->('Undo/Redo','Schreibadapter im normalen Geräte-HTML (CSRF, POST, Bestätigung)',1,sub {
        my $js=MSwitch_UI_DeviceClientJS('DE',{});
        my $transport=index($js,'window.MSwitchTransport={request');
        my $writer=index($js,'window.MSwitch_AjaxWrite=async function');
        return $transport>=0 && $writer>$transport
            && index($js,"method:'POST'",$writer)>$writer
            && index($js,'uiSaveCheck',$writer)>$writer
            && index($js,'MSW_WRITE_OK',$writer)>$writer ? 1:0;
    });
    $probe->('Undo/Redo','Direkter Historienwechsel, ein Apply, Zielgrenzen, veralteter Token und Eventlisten-Schutz',1,sub {
        my $api=MSwitch_Undo_Load() or return 0;
        return $api->{jumpSelftest}->();
    });
    $next=5700;
    for my $p (['V6.3',0],['V6.2',1],['V6.0',1],['V5.9',1],['V6.4',1],['',1]) {
        $probe->('Datenstruktur',"Einzelimport ".($p->[0]||'ohne Version'),$p->[1],sub {
            my $raw="#T -> Einzelrestore\n#N -> QA\n";
            $raw.="#S .V_Check -> $p->[0]\n" if length($p->[0]);
            return MSwitch_Structure_Error(MSwitch_Hex($raw),0)?1:0;
        });
    }
    for my $p (['Doppelte Version',"#S .V_Check -> V6.3\n#S .V_Check -> V6.3\n",0,1],
               ['Veraltete Zweigfelder',"#S .V_Check -> V6.3\n#S .Device_Affected_Details -> x\n",0,1],
               ['Wizard V6.3',"#VS V6.3\n#S .V_Check -> V6.3\n",0,0],
               ['Wizard widersprüchlich',"#VS V6.0\n#S .V_Check -> V6.3\n",0,1],
               ['Gesamt V6.3',"#N -> A\n#S .V_Check -> V6.3\n#N -> B\n#S .V_Check -> V6.3\n",1,0],
               ['Gesamt gemischt',"#N -> A\n#S .V_Check -> V6.3\n#N -> B\n#S .V_Check -> V6.2\n",1,1],
               ['Gesamt fehlend',"#N -> A\n#S .V_Check -> V6.3\n#N -> B\n#S state -> on\n",1,1]) {
        $probe->('Datenstruktur',$p->[0],$p->[3],sub {return MSwitch_Structure_Error(MSwitch_Hex($p->[1]),$p->[2])?1:0});
    }
    $probe->('Datenstruktur','Altes saveconfig ohne Datenänderung',1,sub {
        my ($h)=@_;my $before=$h->{READINGS};
        my $ret=MSwitch_Config_Save($h,MSwitch_Hex("#S .V_Check -> V6.2\n"));
        return $ret && $ret=~/V6\.3/ && $h->{READINGS}==$before?1:0;
    });
    $probe->('Datenstruktur','Gesamtrestore mit Altversion ohne Reset',1,sub {
        my ($h)=@_;my $before=$h->{READINGS};
        my $ret=MSwitch_Backup_RestoreAll($h,'extract',MSwitch_Hex("#N -> $n\n#S .V_Check -> V6.2\n"));
        return $ret && $ret=~/V6\.3/ && $h->{READINGS}==$before?1:0;
    });
    $probe->('Datenstruktur','Versionskonflikt im Laufbetrieb',1,sub {
        my $h={READINGS=>{'.V_Check'=>{VAL=>'V6.2'},'.First_init'=>{VAL=>'done'}}};
        return MSwitch_Structure_DeviceError($h,1)?1:0;
    });
    $probe->('Datenstruktur','HEX-Definition weist Altversion vor Änderung ab',1,sub {
        my $h={NAME=>'MSW_QA_Altstruktur'};
        my $ret=MSwitch_Define($h,'MSW_QA_Altstruktur MSwitch HEX '.MSwitch_Hex("#S .V_Check -> V6.0\n"));
        return $ret && $ret=~/V6\.3/ && !exists($h->{MSwitch_Datenstruktur})?1:0;
    });
    $probe->('Datenstruktur','Export des Testdevices gültig',1,sub {
        my ($h)=@_;
        $h->{READINGS}{'.V_Check'}={VAL=>'V6.3'};
        my ($raw)=split /\n/, MSwitch_Backup_SaveDevice($h,'getraw'),2;
        return MSwitch_Structure_Error($raw,0)?0:1;
    });
    for my $count (18..24) {
        $probe->('Datenstruktur',"V6.3 Zweig $count Felder (19-23 eindeutig)",($count>=19 && $count<=23)?1:0,sub {
            my @base=split /#\[NF\]/,MSwitch_Structure_BlankRow('QA-AbsCmd1'),-1;
            push @base,'x' if $count>23;
            my $raw=join('#[NF]',@base[0..$count-1]);
            my ($next,$changed,$error)=MSwitch_Structure_Rows($raw,1);
            return 0 if $error;
            my @f=split /#\[NF\]/,$next,-1;
            return @f==23 && join('#[NF]',@f[0..$count-1]) eq $raw?1:0;
        });
    }
    $probe->('Datenstruktur','V6.3 Import ergänzt nur fehlende Endfelder',1,sub {
        my @f=split /#\[NF\]/,MSwitch_Structure_BlankRow('QA-AbsCmd1'),-1;
        my $row=join('#[NF]',@f[0..19]);
        my $raw="#S .V_Check -> V6.3\n#S .Device_Affected_Details_new -> $row\n";
        return 0 if MSwitch_Structure_RawError($raw,0);
        my $next=MSwitch_Structure_CompleteRaw($raw);
        return $next eq "$raw" ? 0 : $next eq MSwitch_Structure_CompleteRaw($next)?1:0;
    });
    $probe->('Datenstruktur','V6.3 Import weist nicht eindeutig reparierbare Zweige ab',1,sub {
        return MSwitch_Structure_RawError("#S .V_Check -> V6.3\n#S .Device_Affected_Details_new -> QA#[NF]x\n",0)?1:0;
    });
    $probe->('Datenstruktur','V6.3 vollständige HEX-Zeile bytegleich und idempotent',1,sub {
        my $row=MSwitch_Structure_BlankRow('QA-AbsCmd1');
        my $hex=unpack('H*',$row);
        my ($next,$n,$error)=MSwitch_Structure_StoredRows($hex,1);
        return !$error && !$n && $next eq $hex?1:0;
    });
    $probe->('Datenstruktur','V6.3 HEX-Ergänzung erhält Escapes und ursprüngliche Bytes',1,sub {
        my @f=split /#\[NF\]/,MSwitch_Structure_BlankRow('QA-AbsCmd1'),-1;
        $f[3]='A#[se]B#[dp]C';
        my $raw=join('#[NF]',@f[0..18]);my $hex=unpack('H*',$raw);
        my ($next,$n,$error)=MSwitch_Structure_StoredRows($hex,1);
        return !$error && $n==1 && index($next,$hex)==0 && scalar(split(/#\[NF\]/,pack('H*',$next),-1))==23?1:0;
    });
    $probe->('Datenstruktur','Level 8 erkennt verkürzte Zweigzeile',1,sub {
        my ($h)=@_;my @f=split /#\[NF\]/,MSwitch_Structure_BlankRow('QA-AbsCmd1'),-1;
        my $rr={'.V_Check'=>'V6.3','.Device_Affected'=>'QA-AbsCmd1','.Device_Affected_Details_new'=>MSwitch_Hex(join('#[NF]',@f[0..19]))};
        my (undef,$lines)=MSwitch_Diag_ConfigScan($h,$rr,{});
        return grep(/FELDANZAHL/,@$lines)?1:0;
    });
    $next=6199;
    $probe->('ID-Schutz','Auswahl behält hohe und gemeinsame IDs','0,1,2,417',sub {
        my @rows=map {join('#[NF]',@{MSwitch_Test_Row('FreeCmd',$_,417,{})})} 1,2;
        return join(',',MSwitch_BranchIDs(2,\@rows));
    });
    for my $sample (
        ['Experte aus','417','417','',0,''],
        ['Experte an','417','417','',1,''],
        ['ID 0 beibehalten','0','0','',0,''],
        ['Andere ID ausdrücklich gewählt','417','1','1',1,''],
        ['Bewusst auf null','417','0','0',1,''],
        ['Versteckter Wechsel','417','0','0',0,'MSW_ID_UNCONFIRMED'],
        ['Keine Auswahl','417','0','',1,'MSW_ID_UNCONFIRMED'],
        ['Veraltete Seite','3','3','',1,'MSW_ID_STALE'],
        ['Auswahl fehlt','417','undefined','',1,'MSW_ID_INVALID'],
        ['ID leer','417','','',1,'MSW_ID_INVALID'],
        ['ID negativ','417','-1','',1,'MSW_ID_INVALID'],
        ['Alte Oberfläche','417','0','',1,'MSW_ID_UNCONFIRMED'],
        ['Defekte Daten','417','417','',1,'MSW_BRANCH_STRUCTURE'],
        ['Defekte Anfrage','417','417','',1,'MSW_ID_REQUEST']
    ) {
        my ($label,$old,$new,$chosen,$expert,$want)=@$sample;
        $probe->('ID-Schutz',$label,$want||'OK',sub {
            my $h=shift;my $n=$h->{NAME};my $key='FreeCmd-AbsCmd1';
            local $attr{$n}{MSwitch_Expert}=$expert;
            my @f=split /#\[NF\]/,MSwitch_Structure_BlankRow($key),-1;
            shift @f;$f[13]=$old eq '0'?'0':'417';
            my $stored=$label eq 'Defekte Daten'?'xx':MSwitch_Hex(join('#[NF]',$key,@f));
            local $h->{READINGS}={'.Device_Affected'=>{VAL=>$key},'.Device_Affected_Details_new'=>{VAL=>$stored}};
            $f[13]=$new;
            my $proof=$label eq 'Alte Oberfläche'?undef:$label eq 'Defekte Anfrage'?'[':MSwitch_UI_JSON([[$key,$old,$chosen]]);
            return MSwitch_BranchGuard($n,'detailsrawsingle',join('#[DN]',$key,join('#[NF]',@f),''),$proof)||'OK';
        });
    }
    $probe->('ID-Schutz','Level 8 hohe ID und passender Timer',1,sub {
        my $h=shift;my ($r,$a)=MSwitch_Diag_ConfigSnapshot($h);
        $r->{'.Device_Affected'}='FreeCmd-AbsCmd1';
        $r->{'.Device_Affected_Details_new'}=MSwitch_Hex(join('#[NF]',@{MSwitch_Test_Row('FreeCmd',1,417,{})}));
        $r->{'.Trigger_time_3'}='TIME=12:00|ID=417';
        my (undef,$lines)=MSwitch_Diag_ConfigScan($h,$r,$a);
        return (grep {/ \| ID_BESTAND \| /} @$lines) && !(grep {/ \| TIMER_ID_FEHLT \| /} @$lines)?1:0;
    });
    for my $check (
        ['Historie prüfen','MSW_UNDO_CONFLICT'],['Zweigdaten','MSW_UNDO_STRUCTURE'],
        ['Undo-Format','MSW_UNDO_DATA'],['Datei nicht lesbar','MSW_UNDO_STORAGE'],
        ['Paket nicht verfügbar','MSW_UNDO_MODULE']
    ) {
        $probe->('ID-Schutz',"Undo-Fehler $check->[1]",$check->[1],sub {MSwitch_Undo_SaveCode($check->[0])});
    }
    $probe->('ID-Schutz','Alle Zweige bei veralteter zweiter ID schützen','MSW_ID_STALE',sub {
        my $h=shift;my $n=$h->{NAME};
        my @rows=map {MSwitch_Test_Row('FreeCmd',$_,417,{})} 1,2;
        my $raw=join('#[ND]',map {join('#[NF]',@$_)} @rows);
        local $h->{READINGS}={'.Device_Affected'=>{VAL=>join(',',map {$_->[0]} @rows)},'.Device_Affected_Details_new'=>{VAL=>MSwitch_Hex($raw)}};
        my $wire=join('',map {$_->[0].'#[DN]'.join('#[NF]',@$_[1..22]).'#[DN]'} @rows);
        my $proof=MSwitch_UI_JSON([[$rows[0][0],'417',''],[$rows[1][0],'1','']]);
        return MSwitch_BranchGuard($n,'detailsrawall',$wire,$proof);
    });
    # Reale Vergleiche und Vorschau auf einem flüchtigen Gerät des Testplans.
    # Keine Schreibvorgänge oder Sperren auf Geräten der Installation.
    $next=6299;
    for my $case (
        ['Geänderten Zweig bei gleicher ID ablehnen','same','MSW_EDIT_CONFLICT'],
        ['Fremden Zweig bei Gesamtspeicherung erhalten','other','OK'],
        ['Ganzer Auftrag bei einem Konflikt abgewiesen','batch','MSW_EDIT_CONFLICT'],
        ['Zwei geänderte Zweige zusammen übernehmen','both','OK'],
        ['Reihenfolge der Zweige erhalten','order','OK'],
        ['Fehlender Ausgangsstand','absent','MSW_BASE_INVALID'],
        ['Beschädigter Ausgangsstand','bad','MSW_BASE_INVALID'],
        ['Fremde Prüfsumme','wrong','MSW_EDIT_CONFLICT'],
        ['Änderung der Geräteliste','layout','MSW_EDIT_CONFLICT'],
        ['Einzelzweig bei fremder Änderung speichern','single','OK'],
        ['Doppelter Zweig abgelehnt','dup','MSW_SAVE_ERROR: unknown branch'],
        ['Erneutes Speichern mit altem Stand','again','MSW_EDIT_CONFLICT']
    ){
        my ($title,$mode,$want)=@$case;
        $probe->('Speicherkonflikte',$title,$want,sub {
            no warnings 'once';
            my $h=shift; my $n=$h->{NAME};
            local $h->{MSwitch_Init}='ready';
            my @rows=map {MSwitch_Test_Row('FreeCmd',$_,417,{})} 1,2;
            my ($a,$b)=map {$_->[0]} @rows;
            my $pack=sub {MSwitch_Hex(join('#[ND]',map {join('#[NF]',@$_)} @rows))};
            local $h->{READINGS}={'.Device_Affected'=>{VAL=>"$a,$b"},'.Device_Affected_Details_new'=>{VAL=>$pack->()}};
            my $v=MSwitch_EditState($n,qw(layout rows));
            my @indices=$mode=~/^(batch|both)$/?(0,1):$mode eq 'dup'?(0,0):(0);
            delete $v->{rows}{$b} if @indices==1;
            $v->{rows}{$a}='wrong' if $mode eq 'wrong';
            my $base=$mode eq 'absent'?'':$mode eq 'bad'?'{':MSwitch_UI_JSON($v);
            my $proof=MSwitch_UI_JSON([map {[$rows[$_][0],'417','']} @indices]);
            my $wire='';
            for my $i (@indices) {
                my @f=@{$rows[$i]};$f[9]='2==2';
                $wire.=$f[0].'#[DN]'.join('#[NF]',@f[1..22]).'#[DN]';
            }
            $rows[0][10]='9==9' if $mode eq 'same';
            $rows[1][10]='8==8' if $mode=~/^(other|single|batch)$/;
            @rows=reverse @rows if $mode eq 'order';
            $h->{READINGS}{'.Device_Affected'}{VAL}="$b,$a" if $mode eq 'layout';
            $h->{READINGS}{'.Device_Affected_Details_new'}{VAL}=$pack->();
            my $cmd=$mode=~/^(single|same)$/?'detailsrawsingle':'detailsrawall';
            my $check=sub {MSwitch_EditGuard($n,$cmd,$wire,$base,$proof)};
            my $plan=$check->();
            return $plan unless ref $plan;
            local $main::MSwitch_UI_Patch=$cmd eq 'detailsrawall';
            local $main::MSwitch_PreviewOnly=1;
            my $preview=MSwitch_Set_DetailsRaw($h,$n,$cmd,$wire);
            return 'Vorschau fehlt' unless ref $preview;
            my @got=split /#\[ND\]/,$preview->{raw};
            return 'Anzahl' unless @got==2;
            for my $i (0,1) {
                my @f=split /#\[NF\]/,$got[$i],-1;
                return 'Reihenfolge' unless $f[0] eq $rows[$i][0];
                if($f[0] eq $a || $mode eq 'both'){return 'Auswahl' unless $f[9] eq '2==2'}
                else{return 'Fremder Zweig' unless $got[$i] eq join('#[NF]',@{$rows[$i]})}
            }
            if($mode eq 'again'){
                $h->{READINGS}{'.Device_Affected_Details_new'}{VAL}=MSwitch_Hex($preview->{raw});
                return $check->();
            }
            return 'OK';
        });
    }
    for my $item (
        (map {['set_trigger_ajax',".Trigger_$_"]} qw(device condition time_1 time_2 time_3 time_4 time_5 Whitelist)),
        (map {['trigger',".Trigger_$_"]} qw(on off cmd_on cmd_off device)),
        ['setbridge','.Distributor'],['devices','.Device_Affected'],['sort_device','.sortby'],
        ['mswRecordEvents','.Trigger_log'],['del_trigger','.Device_Events'],['addevent','.Trigger_device'],
        ['set_trigger_ajax','.Distributor','Wechsel'],['set_trigger_ajax','.Device_Events','Wechsel'],
        ['set_trigger_ajax','.Trigger_on','Wechsel'],['set_trigger_ajax','.Trigger_log','Wechsel']
    ){
        my ($cmd,$field,$switch)=@$item;
        $probe->('Speicherkonflikte',"$cmd $field".($switch?' bei Quellenwechsel':''),'MSW_EDIT_CONFLICT',sub {
            my $h=shift;my $n=$h->{NAME};
            local $h->{READINGS}={'.Trigger_device'=>{VAL=>'Quelle'}};
            my $base=MSwitch_UI_JSON(MSwitch_EditState($n));
            my $arg=MSwitch_Hex(join(' ',$switch?'Neu':'Quelle',('NoTimer')x5,'NoCondition'));
            my $ok=MSwitch_EditGuard($n,$cmd,$arg,$base);
            return 'Ausgangsstand abgewiesen' unless ref $ok;
            $h->{READINGS}{$field}{VAL}='parallel';
            return MSwitch_EditGuard($n,$cmd,$arg,$base);
        });
    }


    $next=6109;
    for my $mode (qw(REGRESSION BACKUP BOOT OBSERVE DIAG FREE)) {
        $probe->('Speicherbestätigung',"Speichersperre $mode",$mode eq 'FREE'?'':'MSW_SAVE_LOCK_'.$mode,sub {
            no warnings qw(once redefine);
            local *main::MSwitch_Ext_Active=sub {return $mode eq 'REGRESSION'};
            local *main::MSwitch_Diag_OnceLocked=sub {return $mode=~/^(BOOT|OBSERVE|DIAG)$/};
            local $main::MSwitch_Diag_OnceRun={phase=>lc $mode};
            local $data{MSwitch}{runningbackup}=$mode eq 'BACKUP'?'ja':'nein';
            return MSwitch_UI_SaveLock();
        });
    }
    $next=6099;
    for my $i (0..7) {
        my @fields=('device',(map {"time_$_"} 1..5),'condition','Whitelist');
        $probe->('Speicherbestätigung',"AJAX Vergleich $fields[$i]",1,sub {
            my ($h)=@_;
            local $h->{READINGS}={};
            my @v=('src',(map {"12:0$_"} 1..5),"[src:state]#[sp]eq#[sp]'A&B'","src,Raum'1");
            my $wire='v2.'.join('.',map {unpack('H*',$_)} @v);
            for my $k (0..7) {
                my $val=$i==$k?'anders':$v[$k];
                $h->{READINGS}{'.Trigger_'.$fields[$k]}={VAL=>$k==6?MSwitch_Hex($val):$val};
            }
            my $res=JSON->new->decode(MSwitch_UI_TriggerCheck($n,$wire,1));
            my $want=$v[$i]; $want=~s/#\[sp\]/ /g;
            my $d=$res->{diff};
            return @$d==1 && $d->[0][0] eq $fields[$i] && $d->[0][1] eq $want && $d->[0][2] eq 'anders' ? 1:0;
        });
    }
    $probe->('Speicherbestätigung','HTML-Sonderzeichen','a&#39;&amp;&quot;&lt;&gt;',sub { MSwitch_Modern_Escape(q{a'&"<>}) });
    $probe->('Speicherbestätigung','Leere Whitelist und Timer','MSW_TRIGGER_OK',sub {
        my ($h)=@_;local $h->{READINGS}={'.Trigger_device'=>{VAL=>'all_events'}};
        my $wire='v2.'.join('.',map {unpack('H*',$_)} ('all_events',('NoTimer')x5,'NoCondition',''));
        return MSwitch_UI_TriggerCheck($n,$wire,1);
    });
    $next=6000;
    for my $p (['Einzelquelle',$in,'','global',$in],
               ['fehlendes Internal',$in,'',undef,$in],
               ['Selbsttrigger','MSwitch_Self','','no_trigger',$n],
               ['alle Quellen','all_events','','global',undef],
               ['Whitelist','all_events',"$in,$a",'global',"$in,$a"],
               ['dynamische Liste','all_events','[$SELF:mswProbe]','global',$a],
               ['kein Trigger','no_trigger','',$in,'no_trigger'],
               ['unvollständig',$in,'','global','global','warn'],
               ['Dummy',$in,'','global','global','skip'],
               ['deaktiviert',$in,'','no_trigger','no_trigger','skip'],
               ['Wizard',$in,'','global','global','skip'],
               ['Safemode',$in,'','no_trigger','no_trigger','skip'],
               ['stabil',$in,'',$in,$in,'ok']) {
        $probe->('Triggerprüfung',$p->[0],1,sub {
            my ($h)=@_;
            my $key=$h->{NAME};
            local $attr{$key}={MSwitch_Mode=>'Notify'};
            local $h->{helper}={};
            local $h->{READINGS}={};
            local $h->{NOTIFYDEV}=$p->[3];
            my %r=('.Trigger_device'=>$p->[1],'.Trigger_Whitelist'=>$p->[2],
                '.First_init'=>'done','.V_Check'=>'V6.3',mswProbe=>$a);
            delete $r{'.First_init'} if $p->[0] eq 'unvollständig';
            $attr{$key}{MSwitch_Mode}='Dummy' if $p->[0] eq 'Dummy';
            $attr{$key}{disable}=1 if $p->[0] eq 'deaktiviert';
            $h->{helper}{mode}='absorb' if $p->[0] eq 'Wizard';
            if ($p->[0] eq 'Safemode') { $r{waiting}=$h->{helper}{mswSafemodeUntil}=time+60; }
            $h->{READINGS}{$_}={VAL=>$r{$_}} for keys %r;
            no warnings "once"; local %main::ntfyHash;
            my ($result)=MSwitch_Notify_Inspect($h,1);
            return ($result eq ($p->[5]//'fixed') && ($h->{NOTIFYDEV}//'-') eq ($p->[4]//'-')
                && $h->{READINGS}{'.Trigger_device'}{VAL} eq $p->[1]) ? 1:0;
        });
    }

    $next=6013;
    # T6014–T6016: echte FHEM-Verteilung, isolierte Geräte und virtuelle Uhr.
    for my $signal (qw(INITIALIZED REREADCFG Fallback)) {
        $probe->('Triggerprüfung',"Startkontrolle $signal, 5/30 s und Eventzustellung",'OK',sub {
            no warnings qw(once redefine prototype);
            my ($h)=@_;
            my $dyn=$n.'_Dyn';
            my $src={NAME=>$in,TYPE=>'dummy',READINGS=>{},STATE=>'off'};
            local %defs=(global=>{NAME=>'global',TYPE=>'Global',CHANGED=>[$signal]},
                         $n=>$h,$in=>$src,$dyn=>{NAME=>$dyn,TYPE=>'MSwitch',helper=>{}});
            local %attr=(global=>{verbose=>0});
            local %main::ntfyHash;
            local %main::inform;
            local $data{MSwitch}={warning=>{debug=>1}};
            local $main::init_done=1;
            my ($now,$blocked)=(1000,0);
            my (@pending,@received);
            local *main::gettimeofday=sub {return $now};
            local *main::InternalTimer=sub {push @pending,[@_]};
            local *main::RemoveInternalTimer=sub {@pending=grep {$_->[2] ne $_[0]} @pending};
            local *main::MSwitch_Undo_Blocked=sub {return $blocked};
            local *main::Log3=sub {};
            local *main::MSwitch_Log_Enabled=sub {0};
            local *main::MSwitch_LoadHelper=sub {MSwitch_Notify_SetDevice($_[0])};
            my $allowed=\&MSwitch_Notify_SourceAllowed;
            local *main::MSwitch_Notify_SourceAllowed=sub {
                push @received,$_[0]{NAME} if $_[1] eq $in && $allowed->(@_);
                return 0; # Keine Aktionen ausführen.
            };
            for my $key ($n,$dyn) {
                my $d=$defs{$key};
                $d->{NTFY_ORDER}="50-$key";
                $d->{NOTIFYDEV}='global';
                my %r=('.V_Check'=>'V6.3','.First_init'=>'done',
                       '.Trigger_device'=>($key eq $n?$in:'all_events'),
                       '.Trigger_Whitelist'=>($key eq $n?'':"[$in:list]"));
                $d->{READINGS}{$_}={VAL=>$r{$_}} for keys %r;
                if ($signal ne 'Fallback') {CallFn($key,'NotifyFn',$d,$defs{global})}
            }
            MSwitch_Notify_Arm('define') if $signal eq 'Fallback';
            my $tick=sub {
                my ($when)=@_;
                die "Timeranzahl bei $when" unless @pending==1;
                my ($at,$fn,$arg)=@{shift @pending};
                die "Timer falsch: $at / $fn" unless $at==$when && $fn eq 'MSwitch_Notify_CheckTimer' && $arg eq 'MSwitch.notify.start';
                $now=$at;
                MSwitch_Notify_CheckTimer($arg);
            };
            MSwitch_NotifyDev_Set($h,'global');
            DoTrigger($in,'state: off');
            return 'Vorzeitig zugestellt' if @received;
            if ($signal eq 'Fallback') {
                $blocked=1; $tick->(1005);
                return 'Testsperre missachtet' unless $h->{NOTIFYDEV} eq 'global';
                $blocked=0;
            }
            $tick->($now+5);
            DoTrigger($in,'state: on');
            return 'Erste Zustellung fehlerhaft' unless "@received" eq $n;
            @received=();
            $src->{READINGS}{list}={VAL=>$in};
            $tick->(1030);
            DoTrigger($in,'state: off');
            return 'Nachprüfung fehlerhaft' unless "@received" eq "$n $dyn";
            return 'Resttimer' if @pending || $data{MSwitch}{notifyStartup};
            return 'OK';
        });
    }

    $next=6016;
    $case->('Isolierter FHEM-Neustart mit Zustandsdatei, Toggle und automatischer Freigabe der Triggersperren (Safemode 1 und Diagnosepause)',{group=>'Startprüfung',action=>'boot',expected=>'PASS',count=>0,wait=>36});
    for my $old (qw(on off)){
        my $want=$old eq 'on'?'off':'on';
        $case->("Toggle nach inactive und active aus $old",{group=>'Toggle',mode=>'Toggle',action=>'eventToggle',rowid=>0,initial=>$old,expected=>$want,deviceState=>$want});
    }
    for my $expert (0,1) {
        for my $mode (qw(Notify Full Toggle)) {
            $probe->('Modusschutz',"$mode mit Trigger, Expert $expert",1,sub {
                my $h=shift;
                @{$attr{$n}}{qw(MSwitch_Mode MSwitch_Expert)}=($mode,$expert);
                $h->{READINGS}{'.Trigger_device'}{VAL}=$in;
                $h->{NOTIFYDEV}=$in;
                my $error=MSwitch_Attr('set',$n,'MSwitch_Mode','Dummy');
                return ($error//'') =~ /^MSwitch_Mode:/ && ReadingsVal($n,'.Trigger_device','') eq $in && $h->{NOTIFYDEV} eq $in ? 1:0;
            });
        }
        $case->("Toggle Doppelimpuls mit Wait, Expert $expert",{group=>'Toggle',mode=>'Toggle',action=>'eventToggle',rowid=>0,initial=>'off',expected=>'on',deviceState=>'on',double=>1,expert=>$expert});
    }
    $probe->('Modusschutz','Dummy bleibt Dummy',1,sub {
        my $h=shift;
        $attr{$n}{MSwitch_Mode}='Dummy';
        $h->{READINGS}{'.Trigger_device'}{VAL}=$in;
        return 0 if MSwitch_Attr('set',$n,'MSwitch_Mode','Dummy');
        return 0 unless MSwitch_Attr('del',$n,'MSwitch_Mode') && MSwitch_Attr('set',$n,'MSwitch_Mode','Full');
        return ReadingsVal($n,'.Trigger_device','') eq $in ? 1:0;
    });
    for my $delay ('Standard',0,30) {
        $probe->('Modusschutz',"Startverzögerung $delay",$delay eq 'Standard'?10:$delay,sub {
            $attr{$n}{MSwitch_Startdelay}=$delay unless $delay eq 'Standard';
            return MSwitch_StartSeconds($n);
        });
    }
    $probe->('Modusschutz','Leeres Gerät erlaubt Dummy','OK',sub {
        return MSwitch_ModeError($_[0],'set','Dummy') || 'OK';
    });
    for my $field (qw(.Trigger_time_1 .Trigger_time_5 .Trigger_condition .Device_Affected .Distributor)) {
        $probe->('Modusschutz',"Dummy gesperrt bei $field",1,sub {
            $_[0]{READINGS}{$field}{VAL}='Test';
            return MSwitch_ModeError($_[0],'set','Dummy') ? 1:0;
        });
    }
    $probe->('Modusschutz','Transfer vor Änderung weiterer Attribute abbrechen',1,sub {
        my $h=shift;
        $h->{READINGS}{'.Trigger_device'}{VAL}=$in;
        my $answer=MSwitch_ConfigAttr_Transfer($h,{devices=>[$n],confirmed=>'yes',
            fields=>[{name=>'disable',value=>'1'},{name=>'MSwitch_Mode',value=>'Dummy'}]});
        return ($answer->{error}//'') =~ /^MSwitch_Mode:/ && !$attr{$n}{disable} ? 1:0;
    });
    $next=6499;
    for my $v (
        ['Einzelfolge','A B A','A B A',5,'001'],
        ['Falsche Reihenfolge','A B','B A',5,'00'],
        ['Doppelklick','A A','A A A A',5,'0101'],
        ['Andere Ereignisse','A B','A X B',5,'001'],
        ['Alternativen','A B /C D','C D A B',5,'0201'],
        ['Leerzeichen','A B / C D','C D',5,'02'],
        ['Dritte Folge','A/B/C','C',5,'3'],
        ['Erste hat Vorrang','A/A','A',5,'1'],
        ['Keine Teiltreffer','on off','on offsite',5,'00'],
        ['Explizites Muster','on off.*','on offsite',5,'01'],
        ['Ablauf','A B','A B',0.5,'00'],
        ['Grenzwert','A B','A B',1,'01'],
        ['Gesamtdauer','A B C','A B C',1.5,'000'],
        ['Null Sekunden','A B','A B',0,'00'],
        ['Überschneidung','A A B','A A A B',5,'0001'],
        ['Neue Folge','A B','A B X',5,'010'],
        ['Unabhängige Puffer','A B /C D','A C B D',5,'0012']
    ) {
        my ($label,$spec,$events,$span,$want)=@$v;
        $probe->('Sequenz',$label,$want,sub {
            my $h=shift; my $time=1; my $got='';
            for my $e (split ' ',$events) {
                my $num=MSwitch_SeqFeed($h,$spec,$span,$e,$time++);
                die 'Reading' unless ReadingsVal($n,'SEQUENCE_Number','-') eq "$num"
                    && ReadingsVal($n,'SEQUENCE','-') eq ($num?'match':'no_match');
                $got.=$num;
            }
            return $got;
        });
    }
    for my $limit (0,1,3,10) {
        $probe->('Sequenz',"Eventlog maximal $limit",$limit,sub {
            my $h=shift;
            for (1..12) { MSwitch_SeqRecord($h,"T:state:$_",1,$limit) }
            return scalar keys %{$h->{helper}{eventlog}};
        });
    }
    for my $key (qw(MSwitch_Sequenz MSwitch_Sequenz_time)) {
        for my $cmd (qw(set del)) {
            $probe->('Sequenz',"$cmd $key löscht Zustand",'no_match/0/0',sub {
                my $h=shift;
                MSwitch_SeqFeed($h,'A',5,'A',1);
                MSwitch_Attr_Core($cmd,$n,$key,$key eq 'MSwitch_Sequenz'?'A B':2);
                return join '/',ReadingsVal($n,'SEQUENCE','-'),ReadingsVal($n,'SEQUENCE_Number','-'),exists($h->{helper}{sequenz})?1:0;
            });
        }
    }
    $probe->('Sequenz','Vorschau fehlt','alt/7',sub {
        my $h=shift;@{$attr{$n}}{qw(MSwitch_Sequenz MSwitch_Sequenz_time)}=('alt',7);
        return 'Fehler fehlt' unless MSwitch_Sequence_Write($h);
        return join '/',@{$attr{$n}}{qw(MSwitch_Sequenz MSwitch_Sequenz_time)};
    });
    $probe->('Sequenz','Vorschau, Schreiben, Wiedergabe','2/01',sub {
        my $h=shift;
        MSwitch_SeqRecord($h,'T:x:a.b',1,10);
        MSwitch_SeqRecord($h,'T:x:off',2.2,10);
        MSwitch_Eventlog($h,'sequenzformated');
        return 'Übernahme' if MSwitch_Sequence_Write($h);
        return 'Doppelt' unless MSwitch_Sequence_Write($h);
        my $q=$attr{$n}{MSwitch_Sequenz};
        return 'Teiltreffer' if MSwitch_SeqFeed($h,$q,2,'T:x:axb',1) || MSwitch_SeqFeed($h,$q,2,'T:x:off',2);
        return $attr{$n}{MSwitch_Sequenz_time}.'/'.MSwitch_SeqFeed($h,$q,2,'T:x:a.b',3).MSwitch_SeqFeed($h,$q,2,'T:x:off',4);
    });
    $probe->('Sequenz','Alte Teilfolge beim Schreiben verwerfen',0,sub {
        my $h=shift;MSwitch_SeqFeed($h,'A B',5,'A',1);
        $h->{helper}{tmp}={sequenz=>'A B',sequenztime=>5};
        MSwitch_Sequence_Write($h);
        return MSwitch_SeqFeed($h,'A B',5,'B',2);
    });
    $probe->('Sequenz','Ungültiges Muster abweisen',1,sub {
        return !MSwitch_SeqCompile('A [') && !MSwitch_SeqCompile('A //B') ? 1:0;
    });
    $probe->('Sequenz','Trigger und alter Hilfetext','on/on/undef',sub {
        my $h=shift;
        $attr{$n}{MSwitch_Sequenz}='A';
        $h->{helper}{evtparts}={evtfull=>'T:x:A',parts=>3,device=>'T'};
        MSwitch_SeqFeed($h,'A',5,'A',1);
        my @v=map {MSwitch_Trigger_Check($h,$_,'on')} qw(match_sequenz match-sequenz);
        delete $attr{$n}{MSwitch_Sequenz};
        return join '/',@v,MSwitch_Trigger_Check($h,'match_sequenz','on');
    });
    $probe->('Sequenz','Timeline löschen und Vorschau erneuern','1/2/A C',sub {
        my $h=shift;
        for my $e (qw(A B C)) { MSwitch_SeqRecord($h,$e,1,3) }
        MSwitch_Eventlog($h,'timeline');MSwitch_Eventlog($h,'sequenzformated');
        MSwitch_Log_DeleteSingle($h,'2,');
        my $blocked=MSwitch_Sequence_Write($h)?1:0;
        MSwitch_Eventlog($h,'sequenzformated');
        return join '/',$blocked,scalar(keys %{$h->{helper}{eventlog}}),$h->{helper}{tmp}{sequenz};
    });
    $probe->('Sequenz','Leeren löscht Teilfolge und Vorschau','0/1',sub {
        my $h=shift;
        MSwitch_SeqFeed($h,'A B',5,'A',1);
        MSwitch_SeqRecord($h,'A',1,10);
        MSwitch_Eventlog($h,'sequenzformated');
        MSwitch_Eventlog($h,'clear');
        return MSwitch_SeqFeed($h,'A B',5,'B',2).'/'.(MSwitch_Sequence_Write($h)?1:0);
    });
    for my $key (qw(SEQUENCE_Number SEQUENCE_NUMBER)) {
        $probe->('Sequenz',"Bedingung $key",'true',sub {
            my $h=shift;local $modules{MSwitch}{defptr}{$n}=$h;
            MSwitch_SeqFeed($h,'A',5,'A',1);
            return MSwitch_Condition_Check('[$SELF:'.$key."] eq '1'",$n,'T:state:A','Sequenz');
        });
    }
    $next=5800;
    for my $pair (['1 == 2','FALSCH'],['1 == 1','WAHR'],['-2 > 3','FALSCH'],['"on" eq "off"','FALSCH'],['[A:x:d] > 25 AND [A:x:d] < 20','FALSCH'],['[A:x:d] > 25 OR [A:x:d] <= 25','WAHR'],['[A:x] eq "on" AND [A:x] eq "off"','FALSCH'],['[A:x:d] >= 2 AND [A:x:d] <= 2',''],['[A:x:d] > 2 AND [B:x:d] < 1',''],['1 == 2 OR [A:x:d] > 1',''],['([A:x:d] > 1 OR [B:x:d] < 3) AND 1 == 2','FALSCH'],['{ die }',''],['[A:x:d] > 2 AND [A:x:d] > 2','DOPPELT']){
        my ($x,$want)=@$pair;
        $probe->('Regelpruefung',"Logik $x",$want||'offen',sub {my $a=$audit->('logic',$x);return @$a?($a->[-1][1]=~/([^_]+)$/)[0]:'offen'});
    }
    for my $p (['duration','1:2:3','01:02:03'],['duration','500ms','0.5'],['duration','2 min','120'],['duration','1 h 2 min 3 s','3723'],['duration','1:02:03,5','3723.5'],['duration','-1',''],['duration','1:60:00',''],['repeat','1,5','1.5'],['repeat','00:01:30','90'],['count','3.0','3'],['clock','6:5','06:05:00'],['clock','24:01',''],['clock','7:2:9','07:02:09']){
        my ($k,$x,$want)=@$p;$probe->('Regelpruefung',"$k $x",$want||'offen',sub {my $v=$audit->('baseFix',$k,$x);return $v?$v->[1]:'offen'});
    }
    # Eigener Nummernbereich, damit gespeicherte Testnummern stabil bleiben.
    $next=6599;
    for my $scenario (
        ['pause','Stufe 1: nur Laufzeitsperre, kein disable oder persistenter Schutzstatus'],
        ['events','Stufe 1: externe und interne Ereignisse sowie Neuanmeldung blockieren'],
        ['button','Kopfzeile: Trigger wieder registrieren und Ereignis empfangen'],
        ['save','Trigger speichern: unveränderte Quelle wieder registrieren'],
        ['change','Trigger speichern: nur die neu gewählte Quelle empfangen'],
        ['invalid','Fehler beim Speichern löst die Sperre nicht'],
        ['stale','Alte Bestätigung löst keine neuere Sperre'],
        ['whitelist','Kopfzeile: all_events mit eingeschränkter Whitelist wiederherstellen']
    ) {
        my ($kind,$title)=@$scenario;
        $probe->('Safemode',$title,'OK',sub {
            no warnings qw(once redefine prototype);
            my ($h)=@_;
            local %defs=(global=>{NAME=>'global',TYPE=>'Global'},$n=>$h);
            for my $src ($in,$gate) {
                $defs{$src}={NAME=>$src,TYPE=>'dummy',STATE=>'off',READINGS=>{}};
            }
            local %attr=(global=>{verbose=>0},$n=>{MSwitch_Safemode=>1,MSwitch_Debug=>0,
                MSwitch_Mode=>'Full',MSwitch_generate_Events=>0});
            $attr{$n}{disable}=0 if $kind eq 'save';
            local %main::ntfyHash;
            local %main::inform;
            local %main::FW_webArgs;
            local $main::init_done=1;
            local $data{MSwitch}={warning=>{debug=>1}};
            local *main::InternalTimer=sub {};
            local *main::RemoveInternalTimer=sub {};
            local *main::Log3=sub {};
            local *main::MSwitch_Log_Enabled=sub {0};
            local *main::MSwitch_Runtime_Queue=sub {};
            local *main::MSwitch_Timer_Create=sub {};
            local *main::MSwitch_UpdateAssociations=sub {};
            my $clock=time;
            local *main::gettimeofday=sub {return $clock+=0.001};
            my $source=$kind eq 'whitelist'?'all_events':$in;
            $h->{NTFY_ORDER}="50-$n";
            my %r=('.V_Check'=>'V6.3','.First_init'=>'done',state=>'on',
                '.Trigger_device'=>$source,'.Trigger_Whitelist'=>($source eq 'all_events'?$in:''));
            $h->{READINGS}{$_}={VAL=>$r{$_}} for keys %r;
            $h->{STATE}='on';
            my (@seen,$dispatch);
            my $allowed=\&MSwitch_Notify_SourceAllowed;
            local *main::MSwitch_Notify_SourceAllowed=sub {
                ++$dispatch;
                push @seen,$_[1] if $allowed->(@_);
                return 0; # Keine Aktionen ausführen.
            };
            my $trip=sub {
                MSwitch_Safemode_Track($h,'Regression') for 1..61;
                die 'Sperre zu früh' if MSwitch_Safemode_Is1($h);
                MSwitch_Safemode_Track($h,'Regression');
                my %s=MSwitch_Safemode_Status($h);
                die 'Stufe 1 fehlt' unless $s{safeStage} eq '1' && length $s{safeToken};
                return $s{safeToken};
            };
            MSwitch_Notify_SetDevice($h);
            DoTrigger($in,'probe: vorher');
            return 'Ausgangsregistrierung fehlt' unless "@seen" eq $in;
            @seen=(); $dispatch=0;
            my $token=$trip->();
            my $intact=sub {
                return 'disable verändert' unless ($attr{$n}{disable}//'-') eq ($kind eq 'save'?'0':'-');
                return 'Status verändert' unless $h->{STATE} eq 'on' && ReadingsVal($n,'state','') eq 'on';
                return 'Schutzstatus gespeichert' if grep {exists $h->{READINGS}{$_}} qw(Safemode .mswSafeTrip);
                return 'OK';
            };
            my $paused=sub {
                my %s=MSwitch_Safemode_Status($h);
                return 'Sperre verloren' unless $s{safeStage} eq '1' && $s{safeToken} eq $token;
                return 'Empfang aktiv' unless ($h->{NOTIFYDEV}//'') eq 'no_trigger';
                return 'Trigger verloren' unless ReadingsVal($n,'.Trigger_device','') eq $source;
                return $intact->();
            };
            my $check=$paused->();
            return $check if $check ne 'OK' || $kind eq 'pause';
            my $set=sub {MSwitch_Set_DiagImpl($h,$n,@_)};
            if ($kind eq 'events') {
                MSwitch_Notify_SetDevice($h);
                MSwitch_NotifyDev_Set($h,undef);
                DoTrigger($in,'probe: gesperrt');
                MSwitch_Check_Event($h,'probe:test');
                MSwitch_Notify_Dispatch($h,$h,1);
                MSwitch_Log_Event($h,'probe:log',$n);
                return 'Ereignis verarbeitet' if $dispatch || @seen;
                return $paused->();
            }
            if ($kind eq 'invalid') {
                return 'Fehlende Ablehnung' unless $set->('set_trigger_ajax','v2.zz') eq 'MSW_TRIGGER_INVALID';
                return $paused->();
            }
            my $want=$kind eq 'change'?$gate:$in;
            if ($kind eq 'save' || $kind eq 'change') {
                my $wire='v2.'.join('.',map {unpack('H*',$_)} ($want,('NoTimer')x5,'NoCondition',''));
                my $ack=$set->('set_trigger_ajax',$wire);
                return "Speicherfehler: $ack" unless ($ack//'') eq 'MSW_TRIGGER_OK';
            } else {
                my $reply=JSON->new->decode($set->('safemodeReset',1,$token));
                return 'Freigabe nicht bestätigt' unless ($reply->{safeStage}//'-') eq '0';
                if ($kind eq 'stale') {
                    my $old=$token;
                    $token=$trip->();
                    my $answer=JSON->new->decode($set->('safemodeReset',1,$old));
                    return 'Alte Bestätigung akzeptiert' unless ($answer->{error}//'') eq 'MSW_SAFE_STALE';
                    return $paused->();
                }
            }
            my %after=MSwitch_Safemode_Status($h);
            return 'Sperre noch aktiv' unless $after{safeStage} eq '0' && !$after{safeToken};
            return 'Falsche Registrierung' unless ($h->{NOTIFYDEV}//'') eq $want;
            return 'Zähler nicht geleert' if keys %{$h->{helper}{savemode}//{}};
            DoTrigger($in,'probe: nachher');
            DoTrigger($gate,'probe: nachher');
            return "Ereigniszustellung: @seen" unless "@seen" eq $want;
            return $intact->();
        });
    }
    $next=6607;
    for my $stage (0,1,2) {
        $probe->('Safemode',"Level 8: tatsächliche Schutzstufe $stage in Einzel- und Gesamtprüfung",'OK',sub {
            my ($h)=@_;
            MSwitch_Diag_Load() or die 'Diag8 fehlt';
            $attr{$n}{MSwitch_Safemode}=$stage||1;
            $h->{READINGS}{'.V_Check'}{VAL}='V6.3';
            $h->{READINGS}{'.First_init'}{VAL}='done';
            $h->{helper}{mswNotifyPaused}='123' if $stage==1;
            if ($stage==2) {
                my $until=time+60;
                $h->{helper}{mswSafemodeUntil}=$until;
                $h->{READINGS}{waiting}{VAL}="$until";
            }
            my ($r,$a)=MSwitch_Diag_ConfigSnapshot($h);
            my %meta;
            my (undef,$lines)=MSwitch_Diag_ConfigScan($h,$r,$a,undef,\%meta);
            my @codes=map {$_->{code}} grep {$_->{severity} eq 'FEHLER' && $_->{code}=~/^SAFEMODE_/} @{$meta{issues}||[]};
            my @single=map {/^FEHLER \| (SAFEMODE_\d+) \|/} @$lines;
            my $want=$stage?"SAFEMODE_$stage":'';
            return "Befund @single / @codes" unless "@single" eq $want && "@codes" eq $want;
            my $run={batch=>{$n=>'ok'}};
            MSwitch_Diag_SafeScan($run);
            return 'Fehlergruppe falsch' unless $run->{batch}{$n} eq ($stage?'error':'ok');
            return 'Stufe falsch' unless ($run->{safeHits}{$n}//0)==$stage;
            return 'OK';
        });
    }
    $next=6699;
    for my $spec (
        ['Einzelgerät','only','A','A'],
        ['Mehrfachauswahl','only','AC','AC'],
        ['Alle außer einem','except','B','AC'],
        ['Alle außer mehreren','except','AB','C'],
        ['Alle Geräte','all','','ABC'],
        ['Gerätebutton und veraltete Freigabe','button','AB','AB'],
        ['Leere Auswahl','only','','-'],
        ['Leere Ausnahmeliste','except','','-'],
        ['Unbekanntes Gerät','only','AX','-'],
        ['Alle ausgenommen','except','ABC','-'],
    ) {
        my ($label,$scope,$pick,$want)=@$spec;
        $probe->('Diagnosepause',$label,'OK',sub {
            no warnings qw(once redefine prototype);
            my $base=AttrVal('global','modpath','.');
            my $tools=do "$base/FHEM/MSwitch/MSwitch_Config2Tools.pm" or die $@||$!;
            # Sämtliche Sammelaktionen sehen nur diese lokalen Geräte.
            local %defs=(global=>{NAME=>'global',TYPE=>'Global'},PauseSrc=>{NAME=>'PauseSrc',TYPE=>'dummy'});
            local %attr=(global=>{modpath=>$base,verbose=>0});
            local %main::ntfyHash; local %main::inform; local %main::FW_webArgs;
            local $main::init_done=1;
            local $data{MSwitch}={warning=>{debug=>1}};
            local *main::MSwitch_Undo_Blocked=sub {0};
            local *main::InternalTimer=sub {}; local *main::RemoveInternalTimer=sub {};
            local *main::Log3=sub {}; local *main::MSwitch_Log_Enabled=sub {0};
            local *main::MSwitch_Runtime_Queue=sub {};
            for my $n (qw(PauseA PauseB PauseC MSwitch_Config)) {
                $defs{$n}={NAME=>$n,TYPE=>'MSwitch',FUUID=>$n,NTFY_ORDER=>"50-$n",
                    STATE=>'on',helper=>{},NOTIFYDEV=>'PauseSrc',READINGS=>{
                    '.V_Check'=>{VAL=>'V6.3'},'.First_init'=>{VAL=>'done'},
                    '.Trigger_device'=>{VAL=>'PauseSrc'},state=>{VAL=>'on'}}};
            }
            my $cfg=$defs{MSwitch_Config};
            my $list=$tools->($cfg,undef,'get',{action=>'triggerList'});
            die 'Geräteliste' unless join(' ',map {$_->{name}} @{$list->{items}}) eq 'PauseA PauseB PauseC';
            my $apply=sub {
                return $tools->($cfg,undef,'set',{action=>'triggerPause',arg=>$_[0],
                    scope=>$scope eq 'button'?'only':$scope,proof=>$list->{proof},
                    selected=>[map {"Pause$_"} split //,$pick]});
            };
            my $check=sub {
                my ($expected)=@_;
                my $now=$tools->($cfg,undef,'get',{action=>'triggerList'});
                die 'Statusliste' unless join('',map {substr($_->{name},-1)} grep {$_->{paused}} @{$now->{items}}) eq $expected;
                for my $key (qw(A B C)) {
                    my $n="Pause$key"; my $h=$defs{$n};
                    my $paused=index($expected,$key)>=0;
                    die "$n Registrierung" unless ($h->{NOTIFYDEV}//'') eq ($paused?'no_trigger':'PauseSrc');
                    die "$n Quelle" if !!MSwitch_Notify_SourceAllowed($h,'PauseSrc',0)==!!$paused;
                    die "$n Konfiguration" if exists $attr{$n}{disable} || ReadingsVal($n,'.Trigger_device','') ne 'PauseSrc';
                }
            };
            if ($want eq '-') {
                eval {$apply->('pause')};
                die 'Auswahl akzeptiert' unless $@ =~ /^C2:/;
                $check->('');
                return 'OK';
            }
            $list=$apply->('pause');
            die 'Anzahl pausiert' unless $list->{changed}==length $want;
            $check->($want);
            if ($scope eq 'button') {
                my $h=$defs{PauseA};
                my $token=MSwitch_Runtime_Snapshot($h)->{triggerPause} or die 'Button fehlt';
                my $send=sub { MSwitch_Set_Checked($h,'PauseA','mswResumeTrigger',$_[0]) };
                die 'Falscher Token akzeptiert' unless $send->($token.'0') =~ /"error"/;
                $check->('AB');
                my $reply=$send->($token);
                die "Gerätebutton $reply" unless $reply =~ /"triggerPause"\s*:\s*""/;
                $check->('B');
                eval {$apply->('resume')};
                die 'Veraltete Liste akzeptiert' unless $@ =~ /^C2:/;
                $check->('B');
            } else {
                $list=$apply->('resume');
                die 'Anzahl freigegeben' unless $list->{changed}==length $want;
                $check->('');
            }
            return 'OK';
        });
    }
    $next=6719;
    for my $v (7,8){
        my $target=$v==7?'7.8':'8.0.33';
        $case->("Versionswechsel auf $target und zurück (mit und ohne Config-Device)",{group=>'Versionswechsel',action=>'boot',versions=>$v,expected=>'PASS',count=>0,wait=>110});
    }
    return (\@cases,\@rows);
};
$api->{Config}=sub {
    # Vorher: MSwitch_Test_Config
    my ($h,$c)=@_; my $n=$h->{NAME}; my ($in,$gate,$a,$b,$other)=MSwitch_Test_Names($n);
    # Reuse the current plan; activate only the baseline and selected branches.
    my $rows=defined($c->{id}) && $h->{helper}{mswTestRun} ? $h->{helper}{mswTestRun}{rows} : undef;
    $rows//=[MSwitch_Test_Row($a,1,0,{comment=>'Event/Timer Standard CMD1/CMD2'})];
    my %index;
    $rows=[map { my @row=@$_; my ($base)=split /-AbsCmd/,$row[0];
        $row[18]=++$index{$base}; $row[0]=$base.'-AbsCmd'.$row[18]; \@row }
        grep { !$_->[14] || $_->[14]==($c->{rowid}//0) } @$rows];
    my $action=$c->{action}//'idle';
    my $event=$action =~ /^event/;
    my $white=$action =~ /^eventWhite/;
    my $clock=$action =~ /^timer/;
    my $route=$action =~ /^eventRoute/;
    my $onpattern=$action eq 'eventRegex' ? "$in:probe:go.*" :
      $white ? "(?:$in|$other):probe:go" : "$in:probe:go";
    my ($dataVersion)=MSwitch_Test_ModuleDefaults();
    my %r=('.V_Check'=>$dataVersion,'.First_init'=>'done',
       '.Device_Affected'=>join(',',map { $_->[0] } @$rows),
       '.Device_Affected_Details_new'=>MSwitch_Hex(join('#[ND]',map { join('#[NF]',@$_) } @$rows)),
       '.Trigger_device'=>$event?($white?'all_events':$in):'no_trigger',
       '.Trigger_Whitelist'=>$white?$in:'',
       '.Device_Events'=>$event?join('#[tr]',"$in:probe:go","$in:probe:stop","$in:probe:go42"):'no_trigger',
       '.Trigger_on'=>'no_trigger','.Trigger_off'=>'no_trigger',
       '.Trigger_cmd_on'=>($event && !$route)?$onpattern.'\z':'no_trigger',
       '.Trigger_cmd_off'=>($event && !$route)?"$in:probe:stop".'\z':'no_trigger',
       '.Trigger_condition'=>MSwitch_Hex($c->{triggercond}//''),
       '.Trigger_log'=>'off','.Distributor'=>($route?"$in:probe:go=>".($action eq 'eventRouteOff'?'cmd2':'cmd1')." ID ".$c->{rowid}:''), 'timer'=>'on');
    if ($action eq 'eventToggle'){
        $r{'.Trigger_on'}=$onpattern;
        $r{'.Trigger_cmd_on'}=$r{'.Trigger_cmd_off'}='no_trigger';
        $r{state}=$c->{initial};
    }
    $r{'.Trigger_time_'.$_}='' for 1..5;
    if ($clock) {
        my $now=time;
        # Avoid rollover into a different date (explicit SKIP handled by driver).
        my $clocktext=POSIX::strftime('%H:%M:%S',localtime($now+3));
        my @date=localtime($now);
        my ($d,$m,$w)=($date[3],$date[4]+1,$date[6]||7);
        my $filter=$c->{filter}//'';
        my %suffix=(heute=>"|WDAY=$w",andererTag=>'|WDAY='.($w%7+1),
            monat=>"|CMONTH=$m",andererMonat=>'|CMONTH='.($m%12+1),
            kalender=>"|WDAY=$w|CDAY=$d|CMONTH=$m",konflikt=>'|RANDOM=06:00-06:30');
        my $spec='TIME='.$clocktext.($suffix{$filter}//'');
        $spec='TIME='.$clocktext.'|RANDOM=06:00-06:30[NEXTTIMER]'.$spec if $filter eq 'separat';
        $r{'.Trigger_time_'.($action eq 'timer1'?3:4)}=$c->{invalid}//$spec;
    }
    readingsBeginUpdate($h);
    readingsBulkUpdate($h,$_,$r{$_},0) for sort keys %r;
    readingsEndUpdate($h,0);
    delete $data{MSwitch}{$n}{Device_Affected_Details};
    delete $data{MSwitch}{$n}{TCond};
    delete $h->{helper}{$_} for qw(config eventtoid events lastexecute argbridge aktevent evtparts trigwrite);
    MSwitch_LoadDistributor($h,$n);
    MSwitch_Notify_SetDevice($h);
    MSwitch_UpdateAssociations($h);
    return;
};
my $readReport=sub {
    # Neu: nur den letzten Bericht lesen, keine Gerätekonfiguration laden.
    require JSON::PP;
    my $path=MSwitch_Test_ReportPath();
    return {} unless -e $path;
    die 'Ungültige Berichtsdatei' if -l $path || !-f $path || -s $path > 32000000;
    open my $fh,'<:raw',$path or die "Bericht: $!";
    local $/;
    my $obj=JSON::PP->new->utf8->max_depth(12)->decode(<$fh>);
    die 'Ungültiger Bericht' unless ref($obj) eq 'HASH' && ref($obj->{view}) eq 'HASH' && ref($obj->{results}) eq 'HASH';
    return $obj;
};
$api->{Retire}=sub {
    # Neu: Bericht zuerst verifiziert sichern, nur markierte Testgeräte löschen.
    my $n='MSwitch_Test';
    my $h=$defs{$n};
    return if $h && $h->{helper}{mswTestRun};
    my @owned=grep {exists $defs{$_} && ($defs{$_}{TYPE}//'') eq ($_ eq $n?'MSwitch':'dummy')
        && AttrVal($_,'room','') eq '00_Testlauf' && ReadingsVal($_,'.MSwitch_TestOwner','') eq $MSW_TEST_MARK}
        ($n,MSwitch_Test_Names($n));
    if ($h && MSwitch_Test_IsDevice($h)) {
        my $view=$h->{helper}{mswTestView};
        my %results=map {$_=>ReadingsVal($n,$_,'')} grep {/^test_(?:result_\d+|status|total|current|failed_ids|warnings|passed|failed|skipped|run_id|selected)$/} keys %{$h->{READINGS}};
        if (!$view && $results{test_run_id} && !-e MSwitch_Test_ReportPath()) {
            my @items;
            for my $k (sort keys %results) {
                next unless $k =~ /^test_result_(\d+)$/;
                my $id=$1;my ($state,undef,$detail)=split / \| /,$results{$k},3;
                push @items,[$id,$state,$detail//''];
            }
            $view={items=>\@items,total=>scalar @items,id=>$results{test_run_id},status=>'Wiederhergestellte Einzelergebnisse'};
        }
        if ($view && $view->{id}) {
            require JSON::PP;require File::Temp;
            $view->{status}='Unterbrochen' if ($view->{status}//'') eq 'aktiv';
            my $path=MSwitch_Test_ReportPath();
            my $json=JSON::PP->new->utf8->canonical;
            my $raw=$json->encode({view=>$view,results=>\%results});
            die 'Bericht zu groß' if length($raw)>32000000;
            my $tmp=File::Temp->new(TEMPLATE=>$path.'.XXXXXX',UNLINK=>1);
            binmode $tmp; print {$tmp} $raw or die "Bericht schreiben: $!";
            close $tmp or die "Bericht schließen: $!";
            rename($tmp->filename,$path) or die "Bericht sichern: $!";
            die 'Berichtsprüfung fehlgeschlagen' unless $json->encode($readReport->()) eq $raw;
        }
    }
    for my $d (@owned) {
        next unless exists $defs{$d} && AttrVal($d,'room','') eq '00_Testlauf'
          && ReadingsVal($d,'.MSwitch_TestOwner','') eq $MSW_TEST_MARK && ($defs{$d}{TYPE}//'') eq ($d eq $n?'MSwitch':'dummy');
        MSwitch_Test_Cmd("delete $d");
    }
};
$api->{Install_Impl}=sub {
    # Vorher: MSwitch_Test_Install_Impl
    return 'Verwendung: MSwitch_Test_Install()' if @_;
    my @main=('MSwitch_Test');
    my @create;
    # Prevent any accidental overwrite or adoption of existing devices.
    for my $n (@main) {
        return "INSTALL ABGEBROCHEN: Name ${n}_Missing bereits vergeben" if exists $defs{${n}.'_Missing'};
        for my $dev ($n,MSwitch_Test_Names($n)) {
            return "INSTALL ABGEBROCHEN: Name $dev bereits vergeben" if exists $defs{$dev};
            push @create,$dev;
        }
    }
    my @done;
    my $ok=eval {
        for my $n (@main) {
            for my $d (MSwitch_Test_Names($n)) {
                MSwitch_Test_Cmd("define -temporary $d dummy"); push @done,$d;
                MSwitch_Test_Cmd("attr $d room 00_Testlauf");
                MSwitch_Test_Reading($d,'.MSwitch_TestOwner',$MSW_TEST_MARK);
                MSwitch_Test_Reading($d,'state','off');
            }
            MSwitch_Test_Cmd("define -temporary $n MSwitch"); push @done,$n;
            MSwitch_Test_Cmd("attr $n room 00_Testlauf");
            MSwitch_Test_Reading($n,'.MSwitch_TestOwner',$MSW_TEST_MARK);
            my $h=$defs{$n};
            MSwitch_Test_Attr($h,'disable',1);
            MSwitch_Test_Attr($h,'MSwitch_Mode','Notify');
            MSwitch_Test_Attr($h,'MSwitch_Expert',1);
            MSwitch_Test_Attr($h,'MSwitch_Selftrigger_always',0);
            MSwitch_Test_Attr($h,'MSwitch_Extensions',0);


            MSwitch_Test_Attr($h,'MSwitch_Include_Devicecmds',1);
            my (undef,$ignoreTypes)=MSwitch_Test_ModuleDefaults();
            MSwitch_Test_Attr($h,'MSwitch_Ignore_Types',$ignoreTypes);
            MSwitch_Test_Attr($h,'MSwitch_Debug',3);
            MSwitch_Test_Attr($h,'MSwitch_Startdelay',0);
            MSwitch_Test_Attr($h,'MSwitch_Safemode',1);
            MSwitch_Test_Attr($h,'MSwitch_Delete_Delays',0);
            MSwitch_Test_Attr($h,'MSwitch_Switching_once',0);
            MSwitch_Test_Attr($h,'MSwitch_CMD_processing','block');
            MSwitch_Test_Attr($h,'MSwitch_Condition_Time',0);
            MSwitch_Test_Config($h,{});
            my ($plan)=MSwitch_Test_Plan($n);
            MSwitch_Test_Reading($n,'test_total',scalar @$plan);
            MSwitch_Test_Reading($n,'test_status','bereit (deaktiviert)');
        }
        1;
    };
    if (!$ok) {
        my $e=$@;
        # Roll back only devices created in this call, never existing devices.
        for my $d (reverse @done) { eval { MSwitch_Test_Cmd("delete $d") }; }
        return "INSTALL FEHLER: $e";
    }
    return 'Installiert: '.join(', ',@main).', Raum 00_Testlauf; deaktiviert. Kein save ausgefuehrt.';
};
$api->{Observe_Impl}=sub {
    # Vorher: MSwitch_Test_Observe_Impl
    my ($h,$type,$message,$source)=@_;
    my $run=$h->{helper}{mswTestRun} or return;
    return unless $run->{current} && $run->{phase} eq 'execute';
    my $c=$run->{capture};
    if ($type eq 'dispatch') {
        push @{$c->{times}},scalar gettimeofday() if $run->{current}{timing} || $run->{current}{delaySec};
        if ($run->{current}{delaySec}) {
            push @{$c->{sources}},$source//'?';
            # Der Delay legt die Wiederholungen erst bei Faelligkeit an.
            $c->{due}=[sort {$main::a <=> $main::b} keys %{$h->{helper}{repeats}//{}}] unless $c->{count};
        }
        $c->{count}++; $c->{lastSource}=$source//'?';
    } elsif ($type eq 'error' || $type eq 'response') {
        $c->{diagnostic}++;
    }
    if (@{$c->{trace}} < 30) { push @{$c->{trace}}, "$type: $message"; }
};
$api->{Log}=sub {
    # Vorher: MSwitch_Test_Log
    my ($h,$msg)=@_;
    MSwitch_LOG($h->{NAME},8,$msg);
};
$api->{Queue}=sub {
    # Vorher: MSwitch_Test_Queue
    my ($h,$delay)=@_; my $r=$h->{helper}{mswTestRun};
    my $token=[$h->{NAME},$r->{id}];
    $r->{token}=$token;
    my $now=scalar gettimeofday();
    my $due=$now+$delay;
    if ($r->{phase} eq 'execute' && ($r->{current}{timing} || $r->{current}{delaySec}) && $r->{current}{count}) {
        $r->{capture}{end}=$due;
        $due=$now+0.1 if $delay>0.1;
        $token->[2]=$due;
    }
    InternalTimer($due,'MSwitch_Test_Tick',$token,0);
};
$api->{Cleanup}=sub {
    # Vorher: MSwitch_Test_Cleanup
    my ($h)=@_;
    # Explicitly cancel each registered delay BEFORE disable (AttrFn itself calls native deletion).
    my @args=map { $_->{arg} } values %{$h->{helper}{delaydetails}//{}};
    RemoveInternalTimer($_) for grep { defined $_ } @args;
    # Prevent a buggy delete-all from losing still-needed timer arguments during harness cleanup.
    # The explicit cancellation test, unlike cleanup, invokes the unmodified public command.
    delete $h->{helper}{delaydetails};
    MSwitch_Test_Attr($h,'disable',1);
    MSwitch_Delete_Delay($h,'all');
    MSwitch_DeleteRepeats($h);
    MSwitch_Timer_Clear($h);
    MSwitch_NotifyDev_Set($h,'no_trigger');
};
$api->{Finish}=sub {
    # Vorher: MSwitch_Test_Finish
    my ($h,$status)=@_; my $n=$h->{NAME}; my $r=$h->{helper}{mswTestRun} or return;
    if(my $job=delete $r->{bootJob}){ $job->{cancel}=1; delete $job->{done} }
    if(my $job=delete $r->{perlJob}){MSwitch_Diag_Load()->{Audit}->('perlCancel',$job)}
    $r->{phase}='finish';
    RemoveInternalTimer($r->{token}) if $r->{token};
    my $err='';
    eval {
        MSwitch_Test_Cleanup($h);
        MSwitch_Test_Attr($h,'MSwitch_Debug',3);
        MSwitch_Test_Attr($h,'MSwitch_Mode','Notify');
        MSwitch_Test_Attr($h,'MSwitch_Switching_once',0);
        MSwitch_Test_Attr($h,'MSwitch_CMD_processing','block');
        MSwitch_Test_Attr($h,'MSwitch_Condition_Time',0);
        MSwitch_Test_Attr($h,'MSwitch_Eventhistory',0);
        MSwitch_Test_Config($h,{});
        1;
    } or $err=$@;
    $status.="; Bereinigung FEHLER: $err" if $err;
    my ($plan)=MSwitch_Test_Plan($n);
    my @allfailed=map { $_->{id} } grep { ReadingsVal($n,'test_result_'.$_->{id},'') =~ /^FAIL / } @$plan;
    MSwitch_Test_Reading($n,'test_failed_ids',join(',',@allfailed));
    $h->{helper}{mswTestView}{status}=$status;
    MSwitch_Test_Reading($n,'test_status',$status);
    MSwitch_Test_Reading($n,'test_current','-');
    MSwitch_Test_Log($h,"TESTLAUF ENDE | Lauf $r->{id} | $status | PASS $r->{pass} | WARN $r->{warn} | FAIL ".scalar(@{$r->{failed}})." | SKIP $r->{skip}");
    delete $h->{helper}{mswTestRun};
    InternalTimer(gettimeofday()+0.1,'MSwitch_Test_Retire','finished',0);
    MSwitch_Ext_Touch('test');
    return;
};
# Nur laufende Testfälle auswerten. Keine globalen Aufruf-Hooks installieren.
my $timingCause=sub {
    my ($cap,$late)=@_;
    return 'MSwitch-Zeitabweichung' if $cap->{badPlan};
    return '' unless $late;
    for my $window (@{$cap->{stalls}//[]}) {
        my ($from,$to)=@$window;
        next unless grep { my ($due,$actual)=@$_;
            $actual-$due>0.5 && $from<=$due+0.12 && $to>=$due && abs($to-$actual)<=0.25
        } @{$cap->{lateDispatch}//[]};
        my ($candidate,$longest)=('',0);
        if (defined &main::apptime_getTiming) {
            require POSIX;
            my %stamp=map {POSIX::strftime('%d.%m. %H:%M:%S',localtime($_))=>1}
                (int($from)..int($to));
            for my $name (keys %defs) {
                my $helper=$defs{$name}{helper};
                next unless ref($helper) eq 'HASH' && ref($helper->{bm}) eq 'HASH';
                my $bm=$helper->{bm};
                for my $fn (keys %$bm) {
                    my $entry=$bm->{$fn};
                    next unless ref($entry) eq 'HASH' && $stamp{$entry->{mTS}//''};
                    my $duration=$entry->{max}//0;
                    next if $duration<0.25 || $duration<($to-$from)*0.5 || $duration<=$longest;
                    my ($call)=split /;/,$fn,2;
                    next unless $call =~ /\A[\w:.-]+\z/ && $call !~ /MSwitch_Test_Tick/;
                    $longest=$duration;
                    $candidate=sprintf('%s · %s (%.0f ms)',$name,$call,1000*$duration);
                }
            }
        }
        $cap->{attribution}=$candidate ne ''
            ? "Möglicher Aufruf laut apptime (sekundengenau, kein Nachweis): $candidate"
            : 'Kein Aufruf zuordenbar. Für weitere Messungen apptime vor dem Test aktivieren.';
        return 'FHEM-Systemverzögerung';
    }
    return 'Zeitabweichung ungeklärt';
};
$api->{Result}=sub {
    # Vorher: MSwitch_Test_Result
    my ($h,$status,$detail)=@_; my $r=$h->{helper}{mswTestRun}; my $c=$r->{current}; my $n=$h->{NAME};
    my $category=$r->{capture}{timingCategory}//'';
    if (my $first=delete $r->{firstTiming}) {
        my $prior=$first->[2]//'';
        if ($category eq 'MSwitch-Zeitabweichung' || $prior eq 'MSwitch-Zeitabweichung') {
            $category='MSwitch-Zeitabweichung';
        } elsif ($prior eq 'FHEM-Systemverzögerung' || $category eq 'FHEM-Systemverzögerung') {
            $category='FHEM-Systemverzögerung';
        } elsif ($status eq 'PASS' && $first->[0] eq 'WARN') {
            $category='Einmalige Zeitabweichung';
        } else { $category ||= $prior }
        $detail="Erstlauf $first->[0]: $first->[1] | Kontrolllauf $status: $detail";
        $status='FAIL' if $first->[0] eq 'FAIL' || $status ne 'PASS' && $status ne 'WARN';
        $status='WARN' if $status eq 'PASS';
    }
    $detail="$category | $detail" if $category;
    ++$r->{warn} if $status eq 'WARN';
    $r->{pass}++ if $status eq 'PASS'; $r->{skip}++ if $status eq 'SKIP';
    push @{$r->{failed}},$c->{id} if $status eq 'FAIL';
    my $msg="TEST $status | Lauf $r->{id} | T$c->{id} | $c->{label} | $detail";
    $msg.=" | Ursache nicht abschliessend ermittelt; Entscheidungslogs derselben Test-ID pruefen" if $status eq 'FAIL' && !$r->{capture}{diagnostic};
    $msg.="\n  Verlauf: ".join("\n  ",@{$r->{capture}{trace}//[]}) if $status eq 'FAIL';
    MSwitch_Test_Log($h,$msg);
    push @{$h->{helper}{mswTestView}{items}},[$c->{id},$status,substr($detail,0,2400)];
    MSwitch_Test_Reading($n,'test_result_'.$c->{id},"$status | $c->{label} | $detail");
    MSwitch_Test_Reading($n,'test_warnings',$r->{warn}) if $status eq 'WARN';
    MSwitch_Test_Reading($n,'test_passed',$r->{pass});
    MSwitch_Test_Reading($n,'test_failed',scalar @{$r->{failed}});
    MSwitch_Test_Reading($n,'test_skipped',$r->{skip});
    $r->{current}=undef; $r->{phase}='next'; MSwitch_Test_Queue($h,0.12);
};
$api->{Tick}=sub {
    # Vorher: MSwitch_Test_Tick
    my ($token)=@_;
    my ($n,$id)=@$token; my $h=$defs{$n} or return;
    my $r=$h->{helper}{mswTestRun} or return;
    return if $r->{id} ne $id || $r->{token} != $token;
    # Testtimer zugleich als Messpunkt verwenden. Kein Hintergrundtimer.
    if (defined $token->[2]) {
        my $cap=$r->{capture};
        my $now=scalar gettimeofday();
        my $lag=$now-$token->[2];
        $cap->{lag}=$lag if $lag>($cap->{lag}//0);
        push @{$cap->{stalls}},[$token->[2],$now] if $lag>=0.35;
        ++$cap->{samples};
        my $end=$cap->{end};
        # Bei noch fehlendem Dispatch die Warnspanne abwarten.
        $end+=0.85 if $cap->{count}<$r->{current}{count};
        if ($now<$end) {
            my $next=$now+0.1;
            $token->[2]=$next<$end?$next:$end;
            InternalTimer($token->[2],'MSwitch_Test_Tick',$token,0);
            return;
        }
    }
    my $ok=eval { MSwitch_Test_CheckIsolation($h); 1 };
    if (!$ok) {
        my $error=$@;
        if (MSwitch_Test_IsDevice($h)) { MSwitch_Test_Finish($h,"ABBRUCH: $error"); }
        else { delete $h->{helper}{mswTestRun}; }
        return;
    }
    if (!MSwitch_Log_Enabled($n,8)) {
        Log3($n,1,"MSwitch TESTLAUF ABBRUCH: Debug 8 nicht mehr aktiv");
        MSwitch_Test_Finish($h,'abgebrochen: Debug 8 deaktiviert');
        return;
    }
    my ($in,$gate,$a,$b,$other)=MSwitch_Test_Names($n);
    if ($r->{phase} eq 'next') {
        my $c=shift @{$r->{queue}};
        if (!$c) { MSwitch_Test_Finish($h,@{$r->{failed}}?'fehlgeschlagen':$r->{skip}?'unvollstaendig (SKIP)':$r->{warn}?'mit Zeitwarnung':'bestanden'); return; }
        $r->{current}=$c; $r->{capture}={count=>0,diagnostic=>0,trace=>[]}; $r->{phase}='setup';
        MSwitch_Test_Reading($n,'test_current',($r->{firstTiming}?'Kontrolllauf ':'')."T$c->{id} $c->{label}");
        MSwitch_Test_Log($h,"TEST START | Lauf $id | T$c->{id} | $c->{label} | Soll Ziel A=$c->{expected}; Dispatch=$c->{count}");
        if ($c->{action} eq 'boot') {
            $r->{phase}='boot';
            $r->{bootJob}=MSwitch_Test_Boot(sub {
                return unless ($h->{helper}{mswTestRun}||{})==$r && $r->{phase} eq 'boot';
                delete $r->{bootJob};
                MSwitch_Test_Result($h,@_);
            },$c->{versions});
            return;
        }
        if (my $probe=$c->{probe}) {
            if($c->{label}=~/\APerl (R_[a-f0-9]{24})\z/){
                my $rule=$1;
                $r->{phase}='perl';
                my $job=eval {MSwitch_Diag_Load()->{Audit}->('perlReplay',$rule,sub {
                    my ($ok,$err)=@_;
                    return unless ($h->{helper}{mswTestRun}||{})==$r && $r->{phase} eq 'perl' && $r->{current}==$c;
                    delete $r->{perlJob};
                    MSwitch_Test_Result($h,$ok?'PASS':'FAIL',$err||"Perl $rule = $ok");
                })};
                if($job){$r->{perlJob}=$job}
                else{MSwitch_Test_Result($h,'FAIL',"Perl $rule")}
                return;
            }
            # Nur synchron. Keine echten Attribute, Timer oder Sperren umschalten.
            my $got;
            my $ran=eval {
                MSwitch_Test_Cleanup($h) unless $r->{probing};
                $r->{probing}=1;
                local $defs{$n}={NAME=>$n,TYPE=>'MSwitch',FUUID=>'test',STATE=>'active',READINGS=>{},helper=>{}};
                local $attr{$n}={MSwitch_Debug=>0,MSwitch_generate_Events=>0,disable=>0};
                local $data{MSwitch}{$n}={};
                $got=$probe->($defs{$n});
                1;
            };
            my $err=$@;
            $got='<undef>' unless defined $got;
            if($ran && $c->{group} eq 'Umgebung' && $c->{id}>=5012 && $got =~ /^(INFO|SKIP) (.*)$/){
                MSwitch_Test_Result($h,$1 eq 'INFO'?'PASS':'SKIP',$2);
                return;
            }
            MSwitch_Test_Result($h,$ran && "$got" eq "$c->{expected}"?'PASS':'FAIL',
                $ran?"Soll=[$c->{expected}] Ist=[$got]":"Ausnahme: $err");
            return;
        }
        delete $r->{probing};
        if ($c->{action}=~/^timer/ && POSIX::strftime('%Y%m%d',localtime(time)) ne POSIX::strftime('%Y%m%d',localtime(time+8))) {
            MSwitch_Test_Result($h,'SKIP','Zeitwechsel: bitte nach Mitternacht wiederholen'); return;
        }
        $ok=eval {
            MSwitch_Test_Cleanup($h);
            MSwitch_Test_Attr($h,'MSwitch_Debug',$c->{simulation}?2:3);
            MSwitch_Test_Attr($h,'MSwitch_Mode',$c->{mode}//'Notify');
            MSwitch_Test_Attr($h,'MSwitch_Switching_once',$c->{once}//0);
            MSwitch_Test_Attr($h,'MSwitch_CMD_processing',$c->{line}?'line':'block');
            MSwitch_Test_Attr($h,'MSwitch_Condition_Time',$c->{timecond}//0);
            MSwitch_Test_Attr($h,'MSwitch_Eventhistory',$c->{history}?10:0);
            delete $h->{helper}{eventlog};
            MSwitch_Test_Reading($a,'state',$c->{initial}//'off');
            MSwitch_Test_Reading($b,'state','off');
            MSwitch_Test_Reading($gate,'state',$c->{gate}//'open');
            MSwitch_Test_Reading($gate,'number','42 units');
            MSwitch_Test_Reading($gate,'delay_ms',$c->{delayReading}) if defined $c->{delayReading};
            MSwitch_Test_Reading($in,'probe','reset');
            MSwitch_Test_Reading($other,'probe','reset');
            MSwitch_Test_Config($h,$c);
            MSwitch_Test_Attr($h,'disable',0) unless $c->{disabled};
            $r->{phase}='execute';
            $r->{capture}{start}=scalar gettimeofday() if $c->{delaySec};
            if ($c->{action}=~/^cmd([12])$/) {
                my $cmd="set $n exec_cmd_$1 ID ".$c->{rowid};
                MSwitch_Test_Cmd($cmd); MSwitch_Test_Cmd($cmd) if $c->{twice};
            } elsif ($c->{action}=~/^event/) {
                if($c->{action} eq 'eventToggle'){
                    MSwitch_Test_Cmd("set $n inactive");
                    MSwitch_Test_Reading($in,'probe','go',1);
                    die 'Toggle inaktiv' unless ReadingsVal($n,'state','') eq 'inactive' && !$r->{capture}{count};
                    MSwitch_Test_Cmd("set $n active");
                    die 'Toggle reaktiviert' unless ReadingsVal($n,'state','') eq $c->{initial} && !$r->{capture}{count};
                }
                my $sender=$c->{action}=~/Other$/?$other:$in;
                my $value=$c->{action} eq 'eventOff'?'stop':$c->{action} eq 'eventMiss'?'miss':$c->{action} eq 'eventRegex'?'go42':'go';
                if ($c->{double}) {
                    local $attr{$n}{MSwitch_Wait}=10;
                    local $attr{$n}{MSwitch_Expert}=$c->{expert};
                    local $data{MSwitch}{$n}{setdata}{waiting};
                    local $h->{READINGS}{waiting};
                    delete $h->{READINGS}{waiting};
                    MSwitch_Test_Reading($sender,'probe',$value,1);
                    MSwitch_Test_Reading($sender,'probe',$value,1);
                } else {
                    MSwitch_Test_Reading($sender,'probe',$value,1);
                }
            } elsif ($c->{action}=~/^state(On|Off)$/) {
                MSwitch_Test_Cmd("set $n ".lc($1));
            } elsif ($c->{action}=~/^timer/) {
                MSwitch_Timer_Create($h);
            } else { die "Unbekannte Testaktion"; }
            if ($c->{verifyDelayPlan} || ($c->{delaySec} && $c->{count})) {
                $r->{capture}{plannedAt}=scalar gettimeofday();
                $r->{capture}{delayDue}=[sort {$main::a <=> $main::b} keys %{$h->{helper}{delaydetails}//{}}];
            }
            if ($c->{timing} && !$c->{delaySec}) {
                # Vor einem absichtlichen Abbruch auch die Planung pruefen.
                $r->{capture}{due}=[sort {$main::a <=> $main::b} keys %{$h->{helper}{repeats}//{}}];
            }
            if (defined $c->{early}) { $r->{earlyGot}=ReadingsVal($a,'state','<undef>'); }
            MSwitch_Test_Reading($gate,'state',$c->{change}) if defined $c->{change};
            MSwitch_Test_Cmd("set $n del_delays") if ($c->{cancel}//'') eq 'delay';
            MSwitch_Test_Cmd("set $n del_repeats") if ($c->{cancel}//'') eq 'repeat';
            MSwitch_Test_Queue($h,$c->{wait});
            1;
        };
        if (!$ok) { MSwitch_Test_Result($h,'FAIL',"Ausnahme bei Setup/Aktion: $@"); }
        return;
    }
    return unless $r->{phase} eq 'execute';
    my $c=$r->{current}; my $cap=$r->{capture}; my (@mismatch,@observed);
    my @checks= (['Ziel A',$c->{expected},ReadingsVal($a,'state','<undef>')],
      ['Ziel B',$c->{b}//'off',ReadingsVal($b,'state','<undef>')],
      ['Dispatch-Anzahl',$c->{count},$cap->{count}]);
    push @checks,['vor Faelligkeit',$c->{early},$r->{earlyGot}//'<undef>'] if defined $c->{early};
    push @checks,['Quelle',$c->{source},$cap->{lastSource}//'<undef>'] if defined $c->{source};
    push @checks,['MSwitch state',$c->{deviceState},ReadingsVal($n,'state','<undef>')] if defined $c->{deviceState};
    push @checks,['Eventhistorie','1',(grep { $_ eq "$in:probe:go" } values %{$h->{helper}{eventlog}//{}})?1:0] if $c->{history};
    push @checks,['Diagnose vorhanden',$c->{diagnostic}?1:0,$cap->{diagnostic}?1:0];
    if ($c->{invalid}) {
        my ($key)=split /=/,$c->{invalid};
        push @checks,['Timerfehler',$key,($h->{helper}{wrongtimespec}//'') =~ /\((\w+)\)/ ? $1 : '-'];
    }
    for my $check (@checks) {
        my ($what,$want,$got)=@$check; $want//=0;
        push @observed,"$what: Soll=$want Ist=$got";
        push @mismatch,$what if "$want" ne "$got";
    }
    my @timing;
    my $measure=sub {
        my ($what,@diff)=@_;
        my $max=0;
        for (@diff) { $max=abs($_) if abs($_)>$max }
        return if $max<=0.5000005;
        push @timing,$what;
        push @mismatch,$what if $max>1.5000005;
    };
    if ($c->{verifyDelayPlan} || ($c->{delaySec} && $c->{count})) {
        my @due=@{$cap->{delayDue}//[]};
        my $seconds=$c->{delaySec};
        # The real plan must fall between start+duration and end+duration.
        # Tolerance covers timer representation, not a 0.2->0 or 1.5->1 rounding.
        my $ok=@due==1 && $due[0]>=$cap->{start}+$seconds-0.00005
            && $due[0]<=$cap->{plannedAt}+$seconds+0.00005;
        push @observed,'Delay-Plan Soll='.$seconds.' s Ist='.
            (@due==1?sprintf('%.6f s ab Aufruf',$due[0]-$cap->{start}):'Timeranzahl '.scalar(@due));
        if (!$ok) {
            $cap->{badPlan}=1;
            push @mismatch,'Delay-Plan';
        } elsif (defined $cap->{times}[0]) {
            push @{$cap->{lateDispatch}},[$due[0],$cap->{times}[0]];
        }
    }
    if ($c->{delaySec} && $c->{count}) {
        my $elapsed=defined $cap->{times}[0] ? $cap->{times}[0]-$cap->{start} : undef;
        push @observed,'Delay Soll='.$c->{delaySec}.' s Ist='.(defined $elapsed?sprintf('%.3f s',$elapsed):'fehlt');
        if (defined $elapsed) { $measure->('Delay',$elapsed-$c->{delaySec}) }
        else { push @mismatch,'Delay fehlt' }
        my $sources=join(',',@{$cap->{sources}//[]});
        push @observed,"Quellen=$sources";
        push @mismatch,'Reihenfolge' unless $sources eq ('delay'.(',repeat' x ($c->{count}-1)));
    }
    if ($c->{timing} && $c->{count}) {
        my $t=$c->{timing};
        my @times=@{$cap->{times}//[]};
        my @due=@{$cap->{due}//[]};
        if (@due != $t->{n}) { $cap->{badPlan}=1; push @mismatch,'Timeranzahl' }
        for my $i (1..$t->{n}) {
            my $want=$i*$t->{step};
            my $plan=defined $due[$i-1] && @times ? $due[$i-1]-$times[0] : undef;
            push @observed,sprintf('Plan %d ab Erstbefehl Soll=%.3f s Ist=%s',$i,$want,
                defined $plan?sprintf('%.3f s',$plan):'fehlt');
            if (!defined $plan || abs($plan-$want)>0.25) {
                $cap->{badPlan}=1;
                push @mismatch,"Plan $i";
            } elsif (defined $times[$i]) {
                push @{$cap->{lateDispatch}},[$due[$i-1],$times[$i]];
            }
            next if $i >= $c->{count};
            if (!defined $times[$i]) { push @mismatch,"Wiederholung $i fehlt"; next; }
            my $gap=$times[$i]-$times[$i-1];
            push @observed,sprintf('Abstand %d Soll=%.3f s Ist=%.3f s',$i,$t->{step},$gap);
            $measure->("Laufzeit $i",$gap-$t->{step},$times[$i]-$times[0]-$want);
        }
    }
    if ($cap->{samples}) {
        push @observed,sprintf("FHEM-Ereignisschleife: max. %.1f ms Verzug (%d Messpunkte)",1000*($cap->{lag}//0),$cap->{samples});
    }
    my $status=@mismatch?'FAIL':@timing?'WARN':'PASS';
    my $category=$cap->{timingCategory}=$timingCause->($cap,scalar @timing);
    push @observed,$cap->{attribution} if $cap->{attribution};
    push @observed,'Zeitabweichung: '.join(', ',@timing) if @timing;
    push @observed,'Abweichung: '.join(', ',@mismatch) if @mismatch;
    push @observed,'erwarteter Fehler erkannt' if !@mismatch && $c->{diagnostic};
    my $detail=join(' | ',@observed);
    if (@timing && !$r->{firstTiming}) {
        $r->{firstTiming}=[$status,$detail,$category];
        MSwitch_Test_Log($h,"T$c->{id} Erstlauf $status | $detail | Kontrolllauf folgt");
        unshift @{$r->{queue}},$c;
        $r->{current}=undef; $r->{phase}='next';
        MSwitch_Test_Queue($h,0.12);
        return;
    }
    MSwitch_Test_Result($h,$status,$detail);
};
$api->{Set_Impl}=sub {
    # Vorher: MSwitch_Test_Set_Impl
    my ($h,$cmd,@args)=@_;
    if ((($h->{NAME}//'') eq 'MSwitch_Config' || $main::MSwitch_C2Regression) && $cmd =~ /\Aregression(?:Plan|Start)\z/) {
        # FHEM separates command words. Keep the final confirmation argument distinct.
        if ($cmd eq 'regressionStart' && @args>2 && $args[0]=~/\Agroup_/){
            my $confirm=pop @args;
            @args=(join(' ',@args),$confirm);
        }
        my ($scope,$policy)=@args;
        my $name='MSwitch_Test';
        return 'Testansicht aktualisieren' if $cmd eq 'regressionPlan' && @args;
        my $device=$defs{$name};
        return 'Name bereits belegt. Testgeraet und Raum pruefen.' if $device && !MSwitch_Test_IsDevice($device);
        return MSwitch_Test_Set_Impl($device,'testList','ui') if $device && $cmd eq 'regressionPlan';
        my ($cases)=MSwitch_Test_Plan($name);
        my $saved=$device?{}:$readReport->();
        if ($cmd eq 'regressionPlan') {
            if (my $v=$saved->{view}) {
                return MSwitch_UI_JSON({%$v,missing=>1,running=>0,offset=>0,current=>'-',failed=>$saved->{results}{test_failed_ids}//'',
                    plan=>[map { [$_->{id},$_->{group},$_->{label},$_->{wait}] } @$cases]});
            }
            return MSwitch_UI_JSON({missing=>1,id=>'',running=>0,total=>0,items=>[],offset=>0,
                status=>'Erst nach Bestätigung wird das Testgerät angelegt.',
                plan=>[map { [$_->{id},$_->{group},$_->{label},$_->{wait}] } @$cases]});
        }
        return 'Start nicht bestaetigt' unless @args==2 && ($policy//'') =~ /\A(?:create|existing)\z/;
        return 'Testumfang ungueltig' unless $scope eq 'allBoot' || $scope eq 'standardBoot' || $scope eq 'all' || $scope eq 'standard' || (($device || $saved->{results}{test_failed_ids}) && $scope eq 'failed')
            || grep { $scope eq 'T'.$_->{id} || $scope eq 'group_'.$_->{group} } @$cases;
        return 'Ein Test oder eine Sicherung ist aktiv' if MSwitch_Diag_OnceLocked() || MSwitch_Ext_Active('test')
            || ($data{MSwitch}{runningbackup}//'') eq 'ja';
        if (!$device) {
            return 'Testgeraet fehlt. Bitte aktualisieren.' unless $policy eq 'create';
            my $reply=MSwitch_Test_Install();
            return $reply unless ($reply//'') =~ /^Installiert:/;
            $device=$defs{$name};
            for my $k (keys %{$saved->{results}||{}}) {
                next unless $k =~ /\Atest_(?:result_\d+|failed_ids)\z/;
                MSwitch_Test_Reading($name,$k,$saved->{results}{$k});
            }
        }
        return 'Testgeraet nicht bereit' unless $device && MSwitch_Test_IsDevice($device);
        my $out=$scope eq 'failed' ? MSwitch_Test_Set($device,'testFailed') : MSwitch_Test_Set($device,'testRun',$scope);
        InternalTimer(gettimeofday()+0.1,'MSwitch_Test_Retire','notStarted',0) unless $device->{helper}{mswTestRun};
        return $out;
    }
    return 'Nur fuer installierte Testdevices in 00_Testlauf' unless MSwitch_Test_IsDevice($h);
    my $n=$h->{NAME};
    if ($cmd eq 'testList' && @args && $args[0] =~ /\A(?:ui|status)\z/) {
        my $run=$h->{helper}{mswTestRun};
        my $last=$h->{helper}{mswTestView}//{};
        if (!$run && ($last->{status}//'') eq 'aktiv') {
            $last->{status}='Lauf unterbrochen - Protokoll und Testgeraet pruefen';
        }
        my $from=defined($args[1]) && $args[1] eq ($last->{id}//'') &&
            ($args[2]//'') =~ /\A\d{1,4}\z/ ? int($args[2]):0;
        my $items=$last->{items}//[];
        $from=0 if $from>@$items;
        my $out={id=>$last->{id}//'',running=>$run?1:0,status=>$last->{status}//'Bereit',
            total=>$last->{total}//0,current=>$run?ReadingsVal($n,'test_current','-'):'-',
            offset=>$from,items=>[@$items[$from..$#$items]]};
        if ($args[0] eq 'ui') {
            my ($list)=MSwitch_Test_Plan($n);
            $out->{plan}=[map { [$_->{id},$_->{group},$_->{label},$_->{wait}] } @$list];
        }
        return MSwitch_UI_JSON($out);
    }
    my ($plan,$rows)=MSwitch_Test_Plan($n);
    return join("\n",map { "T$_->{id} $_->{label}" } @$plan) if $cmd eq 'testList';
    if ($cmd eq 'testStop') {
        my $run=$h->{helper}{mswTestRun} or return 'Kein aktiver Testlauf';
        return 'Lauf-ID passt nicht' if @args && $args[0] ne $run->{id};
        MSwitch_Test_Finish($h,'abgebrochen'); return;
    }
    return 'Level 8 oder Sicherung aktiv' if MSwitch_Diag_OnceLocked() || ($data{MSwitch}{runningbackup}//'') eq 'ja';
    return 'Ein Testlauf ist bereits aktiv' if MSwitch_Ext_Active('test');
    return 'Testlaeuft bereits' if $h->{helper}{mswTestRun};
    my $ok=eval { MSwitch_Test_CheckIsolation($h); 1 };
    return "$@" unless $ok;
    return 'Debug 8 nicht aktiv: MSwitch_Debug auf 2 oder 3 setzen'
        unless MSwitch_Log_Enabled($n,8);
    @args=(join(' ',@args)) if $cmd eq 'testRun' && @args>1 && $args[0]=~/\Agroup_/;
    return 'Verwendung: testRun all, standard, group_<Gruppe> oder T<Nummer>' if $cmd eq 'testRun' && @args>1;
    my $includeBoot=($args[0]//'') =~ /\A(?:T?6017|T?672[01]|group_Versionswechsel|group_Startprüfung|allBoot|standardBoot)\z/;
    $args[0]=~s/Boot$// if $includeBoot;
    my @queue=grep {$_->{action} ne 'boot' || $includeBoot} @$plan;
    if ($cmd eq 'testFailed') {
        my %failed=map { $_=>1 } split /,/,ReadingsVal($n,'test_failed_ids','');
        @queue=grep { $failed{$_->{id}} } @queue;
    } elsif (@args && $args[0] eq 'standard') {
        @queue=grep { $_->{group} ne 'FreeCmd' } @queue;
    } elsif (@args && $args[0] =~ /\Agroup_(.+)\z/) {
        my $g=$1; @queue=grep { $_->{group} eq $g } @queue;
    } elsif (@args && $args[0] ne 'all') {
        my $tid=$args[0]; $tid=~s/^T//;
        return 'Verwendung: testRun all, standard, group_<Gruppe> oder T<Nummer>' unless @args==1 && $tid =~ /^\d+$/;
        @queue=grep { $_->{id} eq $tid } @queue;
    }
    return 'Keine passenden Testfaelle' unless @queue;
    my $id='test-'.sprintf('%.6f',scalar gettimeofday()).'-'.(++$mswTestSerial);
    $h->{helper}{mswTestView}={id=>$id,total=>scalar @queue,status=>'aktiv',items=>[]};
    MSwitch_Test_Reading($n,'test_total',scalar @$plan);
    MSwitch_Test_Reading($n,'test_current','-');
    $h->{helper}{mswTestRun}={rows=>$rows,id=>$id,queue=>\@queue,phase=>'next',pass=>0,warn=>0,skip=>0,failed=>[]};
    MSwitch_Test_Reading($n,'test_status','laeuft');
    MSwitch_Test_Reading($n,'test_run_id',$id);
    MSwitch_Test_Reading($n,'test_selected',scalar @queue);
    MSwitch_Test_Reading($n,$_,'0') for qw(test_passed test_failed test_skipped test_warnings);
    MSwitch_Test_Log($h,"TESTLAUF START | Lauf $id | ".scalar(@queue)." Testfaelle");
    MSwitch_Test_Queue($h,0.15);
    return;
};
# END MSW_TESTLAUF_20261225

return $api;
