# MSW_TESTLAUF_20261225 -- regression harness, package main.
# Only the two explicitly installed, marked devices may use these commands.
package main;
use strict;
use warnings;
our (%defs,%attr,%data);

my $api={version=>2};
# API version must match the small loader in 98_MSwitch.pm.
$api->{External_Version}=sub {
    # Vorher: MSwitch_Test_External_Version
    return '2';
};
my $MSW_TEST_MARK = 'MSwitchRegressionV1';
my $mswTestSerial = 0;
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
        my $rowid=$opts->{rowid}//$id;
        push @cases,{ id=>$id,label=>$label, action=>'cmd1', expected=>'on', count=>1, wait=>0.15,
          %$opts, rowid=>$rowid };
        for my $act (@actions) {
            my ($target,$arg)=@$act;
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
    $case->('Wiederholung einmal',{count=>2,wait=>2.8,source=>'repeat'},[$a,{repeat=>1,interval=>1}]);
    $case->('Wiederholung zweimal',{count=>3,wait=>3.8,source=>'repeat'},[$a,{repeat=>2,interval=>1}]);
    $case->('Wiederholung Bedingung sperrt',{change=>'closed',wait=>2.8,count=>1},[$a,{repeat=>1,interval=>1,cond=>$yes,recheck=>1}]);
    $case->('Wiederholung loeschen',{cancel=>'repeat',wait=>2.8,count=>1},[$a,{repeat=>1,interval=>1}]);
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
    if ($n eq 'MSwitch_Test_FreeCmd') {
        $case->('FreeCmd FHEM Block',{},['FreeCmd',{on=>'cmd',arg=>"set $a on"}]);
        $case->('FreeCmd Perl direkt',{},['FreeCmd',{on=>'cmd',arg=>"{fhem(\"set $a on\")}"}]);
        $case->('FreeCmd CMD2 Perl',{action=>'cmd2',initial=>'on',expected=>'off'},['FreeCmd',{off=>'cmd',offarg=>"{fhem(\"set $a off\")}"}]);
        $case->('FreeCmd mehrzeilig Block',{b=>'on'},['FreeCmd',{on=>'cmd',arg=>"set $a on;set $b on"}]);
        $case->('FreeCmd mehrzeilig Line',{line=>1,b=>'on',count=>2},['FreeCmd',{on=>'cmd',arg=>"set $a on;set $b on"}]);
        $case->('FreeCmd Perl Eventvariable',{action=>'eventRoute',source=>'event',expected=>'go'},['FreeCmd',{on=>'cmd',arg=>'{fhem("set '.$a.' ".$EVTPART3)}'}]);
        $case->('FreeCmd Perl Delay mit Eventvariable',{action=>'eventRoute',early=>'off',wait=>2.8,source=>'delay',expected=>'go'},['FreeCmd',{on=>'cmd',arg=>'{fhem("set '.$a.' ".$EVTPART3)}',delay=>'00:00:02'}]);
        $case->('FreeCmd Perl Delay',{early=>'off',wait=>2.8,source=>'delay'},['FreeCmd',{on=>'cmd',arg=>"{fhem(\"set $a on\")}",delay=>'00:00:02'}]);
        $case->('FreeCmd Perl Repeat',{wait=>2.8,count=>2,source=>'repeat'},['FreeCmd',{on=>'cmd',arg=>"{fhem(\"set $a on\")}",repeat=>1,interval=>1}]);
        $case->('FreeCmd Perl Ausnahme (Soll-Fehler)',{expected=>'off',diagnostic=>1},['FreeCmd',{on=>'cmd',arg=>'{die("MSW_TEST_INTENTIONAL_PERL") }'}]);
        $case->('FreeCmd Fehler im FHEM-Befehl (Soll-Fehler)',{expected=>'off',diagnostic=>1},['FreeCmd',{on=>'cmd',arg=>'MSW_TEST_INTENTIONAL_UNKNOWN_COMMAND'}]);
        $case->('FreeCmd Fehler im Delay (Soll-Fehler)',{expected=>'off',diagnostic=>1,wait=>2.8,source=>'delay'},['FreeCmd',{on=>'cmd',arg=>'{die("MSW_TEST_INTENTIONAL_DELAY")}',delay=>'00:00:02'}]);
        $case->('FreeCmd Fehler im Repeat (Soll-Fehler)',{expected=>'off',diagnostic=>1,count=>2,wait=>2.8,source=>'repeat'},['FreeCmd',{on=>'cmd',arg=>'{die("MSW_TEST_INTENTIONAL_REPEAT")}',repeat=>1,interval=>1}]);
    }
    return (\@cases,\@rows);
};
$api->{Config}=sub {
    # Vorher: MSwitch_Test_Config
    my ($h,$c)=@_; my $n=$h->{NAME}; my ($in,$gate,$a,$b,$other)=MSwitch_Test_Names($n);
    my ($cases,$rows)=MSwitch_Test_Plan($n);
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
    $r{'.Trigger_time_'.$_}='' for 1..5;
    if ($clock) {
        my $now=time;
        # Avoid rollover into a different date (explicit SKIP handled by driver).
        my $clocktext=POSIX::strftime('%H:%M:%S',localtime($now+3));
        $r{'.Trigger_time_'.($action eq 'timer1'?3:4)}="TIME=$clocktext";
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
$api->{Install_Impl}=sub {
    # Vorher: MSwitch_Test_Install_Impl
    my ($which)=@_;
    $which //= 'all';
    return 'Verwendung: MSwitch_Test_Install(all|Standard|FreeCmd)' unless $which =~ /\A(?:all|Standard|FreeCmd)\z/;
    my @main=$which eq 'all' ? qw(MSwitch_Test_Standard MSwitch_Test_FreeCmd) : ("MSwitch_Test_$which");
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
                MSwitch_Test_Cmd("define $d dummy"); push @done,$d;
                MSwitch_Test_Cmd("attr $d room 00_Testlauf");
                MSwitch_Test_Reading($d,'.MSwitch_TestOwner',$MSW_TEST_MARK);
                MSwitch_Test_Reading($d,'state','off');
            }
            MSwitch_Test_Cmd("define $n MSwitch"); push @done,$n;
            MSwitch_Test_Cmd("attr $n room 00_Testlauf");
            MSwitch_Test_Reading($n,'.MSwitch_TestOwner',$MSW_TEST_MARK);
            my $h=$defs{$n};
            MSwitch_Test_Attr($h,'disable',1);
            MSwitch_Test_Attr($h,'MSwitch_Mode','Notify');
            MSwitch_Test_Attr($h,'MSwitch_Expert',1);
            MSwitch_Test_Attr($h,'MSwitch_Selftrigger_always',0);
            MSwitch_Test_Attr($h,'MSwitch_Extensions',0);
            MSwitch_Test_Attr($h,'MSwitch_Include_MSwitchcmds',0);
            MSwitch_Test_Attr($h,'MSwitch_Include_Webcmds',0);
            MSwitch_Test_Attr($h,'MSwitch_Include_Devicecmds',1);
            my (undef,$ignoreTypes)=MSwitch_Test_ModuleDefaults();
            MSwitch_Test_Attr($h,'MSwitch_Ignore_Types',$ignoreTypes);
            MSwitch_Test_Attr($h,'MSwitch_Debug',3);
            MSwitch_Test_Attr($h,'MSwitch_LogLevel',8);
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
    InternalTimer(gettimeofday()+$delay,'MSwitch_Test_Tick',$token,0);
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
    MSwitch_Test_Reading($n,'test_status',$status);
    MSwitch_Test_Reading($n,'test_current','-');
    MSwitch_Test_Log($h,"TESTLAUF ENDE | Lauf $r->{id} | $status | PASS $r->{pass} | FAIL ".scalar(@{$r->{failed}})." | SKIP $r->{skip}");
    delete $h->{helper}{mswTestRun};
    MSwitch_Ext_Touch('test');
    return;
};
$api->{Result}=sub {
    # Vorher: MSwitch_Test_Result
    my ($h,$status,$detail)=@_; my $r=$h->{helper}{mswTestRun}; my $c=$r->{current}; my $n=$h->{NAME};
    $r->{pass}++ if $status eq 'PASS'; $r->{skip}++ if $status eq 'SKIP';
    push @{$r->{failed}},$c->{id} if $status eq 'FAIL';
    my $msg="TEST $status | Lauf $r->{id} | T$c->{id} | $c->{label} | $detail";
    $msg.=" | Ursache nicht abschliessend ermittelt; Entscheidungslogs derselben Test-ID pruefen" if $status eq 'FAIL' && !$r->{capture}{diagnostic};
    $msg.="\n  Verlauf: ".join("\n  ",@{$r->{capture}{trace}//[]}) if $status eq 'FAIL';
    MSwitch_Test_Log($h,$msg);
    MSwitch_Test_Reading($n,'test_result_'.$c->{id},"$status | $c->{label} | $detail");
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
        if (!$c) { MSwitch_Test_Finish($h,@{$r->{failed}}?'fehlgeschlagen':$r->{skip}?'unvollstaendig (SKIP)':'bestanden'); return; }
        $r->{current}=$c; $r->{capture}={count=>0,diagnostic=>0,trace=>[]}; $r->{phase}='setup';
        MSwitch_Test_Reading($n,'test_current',"T$c->{id} $c->{label}");
        MSwitch_Test_Log($h,"TEST START | Lauf $id | T$c->{id} | $c->{label} | Soll Ziel A=$c->{expected}; Dispatch=$c->{count}");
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
            MSwitch_Test_Reading($in,'probe','reset');
            MSwitch_Test_Reading($other,'probe','reset');
            MSwitch_Test_Config($h,$c);
            MSwitch_Test_Attr($h,'disable',0) unless $c->{disabled};
            $r->{phase}='execute';
            if ($c->{action}=~/^cmd([12])$/) {
                my $cmd="set $n exec_cmd_$1 ID ".$c->{rowid};
                MSwitch_Test_Cmd($cmd); MSwitch_Test_Cmd($cmd) if $c->{twice};
            } elsif ($c->{action}=~/^event/) {
                my $sender=$c->{action}=~/Other$/?$other:$in;
                my $value=$c->{action} eq 'eventOff'?'stop':$c->{action} eq 'eventMiss'?'miss':$c->{action} eq 'eventRegex'?'go42':'go';
                MSwitch_Test_Reading($sender,'probe',$value,1);
            } elsif ($c->{action}=~/^state(On|Off)$/) {
                MSwitch_Test_Cmd("set $n ".lc($1));
            } elsif ($c->{action}=~/^timer/) {
                MSwitch_Timer_Create($h);
            } else { die "Unbekannte Testaktion"; }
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
    for my $check (@checks) {
        my ($what,$want,$got)=@$check; $want//=0;
        push @observed,"$what: Soll=$want Ist=$got";
        push @mismatch,$what if "$want" ne "$got";
    }
    MSwitch_Test_Result($h,@mismatch?'FAIL':'PASS',join(' | ',@observed).(@mismatch?' | Abweichung: '.join(', ',@mismatch):($c->{diagnostic}?' | erwarteter Fehler erkannt':'')));
};
$api->{Set_Impl}=sub {
    # Vorher: MSwitch_Test_Set_Impl
    my ($h,$cmd,@args)=@_;
    return 'Nur fuer installierte Testdevices in 00_Testlauf' unless MSwitch_Test_IsDevice($h);
    my $n=$h->{NAME}; my ($plan)=MSwitch_Test_Plan($n);
    return join("\n",map { "T$_->{id} $_->{label}" } @$plan) if $cmd eq 'testList';
    if ($cmd eq 'testStop') { MSwitch_Test_Finish($h,'abgebrochen'); return; }
    return 'Testlaeuft bereits' if $h->{helper}{mswTestRun};
    my $ok=eval { MSwitch_Test_CheckIsolation($h); 1 };
    return "$@" unless $ok;
    return 'Debug 8 nicht aktiv: Device MSwitch_LogLevel auf 8 oder 6+8 stellen und MSwitch_Debug auf 3 setzen'
        unless MSwitch_Log_Enabled($n,8);
    return 'Verwendung: testRun all oder T<Nummer>' if $cmd eq 'testRun' && @args>1;
    my @queue=@$plan;
    if ($cmd eq 'testFailed') {
        my %failed=map { $_=>1 } split /,/,ReadingsVal($n,'test_failed_ids','');
        @queue=grep { $failed{$_->{id}} } @queue;
    } elsif (@args && $args[0] ne 'all') {
        my $tid=$args[0]; $tid=~s/^T//;
        return 'Verwendung: testRun all oder T<Nummer>' unless @args==1 && $tid =~ /^\d+$/;
        @queue=grep { $_->{id} eq $tid } @queue;
    }
    return 'Keine passenden Testfaelle' unless @queue;
    my $id='test-'.sprintf('%.6f',gettimeofday()).'-'.(++$mswTestSerial);
    $h->{helper}{mswTestRun}={id=>$id,queue=>\@queue,phase=>'next',pass=>0,skip=>0,failed=>[]};
    MSwitch_Test_Reading($n,'test_status','laeuft');
    MSwitch_Test_Reading($n,'test_run_id',$id);
    MSwitch_Test_Reading($n,'test_selected',scalar @queue);
    MSwitch_Test_Reading($n,$_,'0') for qw(test_passed test_failed test_skipped);
    MSwitch_Test_Log($h,"TESTLAUF START | Lauf $id | ".scalar(@queue)." Testfaelle");
    MSwitch_Test_Queue($h,0.15);
    return;
};
# END MSW_TESTLAUF_20261225

return $api;
