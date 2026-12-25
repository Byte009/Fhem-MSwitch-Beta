# MSwitch Level 8. Nur beim ersten Bedarf je Modulstand geladen.
package main;
use strict;
use warnings;
our (%defs,%attr,%data,$MSwitch_Diag_OnceRun,$MSwitch_Diag_OnceLast,$MSwitch_Diag_OnceSerial);
my ($vupdate)=MSwitch_Test_ModuleDefaults();
my $MSwitch_Diag_OnceLimit=524288;
our ($MSwitch_Diag_Repair,$MSwitch_Diag_Cause);
my $api={version=>2};

$api->{SetBlocked}=sub {
    # Vorher: MSwitch_Diag_OnceSetBlocked
    my ($h,$cmd)=@_;
    my $observe=$MSwitch_Diag_OnceRun->{phase} eq 'observe';
    return 1 unless defined $cmd;
    return 1 if defined($h->{CL}) && !$observe;
    return !$observe if $cmd eq '?';
    return 1 if $observe && ($h->{NAME}//'') eq 'MSwitch_Config';
    if (defined($h->{CL}) && $cmd =~ /\Aexec_cmd_[12]\z/) {
        return !(@_==2 || (@_==4 && ($_[2]//'') eq 'ID' && ($_[3]//'') =~ /\A[0-9]+\z/));
    }
    # Konfigurationspfade sperren, normale setList- und readingList-Pruefung im Set-Handler belassen.
    return 1 if $cmd =~ /\A(?:diag8\w*|del_function_data|del_history_data|testRun|testFailed|testStop|testList|refreshConfig|configAttr\w+|generator\w+|extractbackup\w*|deletefiles|createconf|wizard\w*|showgroup|undo|savetemplate|loadreadings|template|groupreload|notifyset|fullrestore\w*|uploadlocal|getbackup\w*|fullbackup|getdevices|getraw|whitelist|loadnotify|reload_Assoziations|loadat|clearlog|setbridge|logging|reset_device|Writesequenz|VUpdate|deletesinglelog|sort_device|set_trigger\w*|trigger|devices|details\w*|change_renamed|search_free|addevent|backup_MSwitch|saveconfig|savesys|delcmds|add_device|del_device|del_trigger|Dynsetlist\w*)\z/;
    return;
};

$api->{Apply}=sub {
    # Vorher: neu
        my ($h,$n,undef,$id)=@_;
        my $last=$MSwitch_Diag_OnceLast;
        my $err=MSwitch_UI_JSON({device=>$n,status=>'stale'});
        return $err unless @_==4 && !MSwitch_Diag_OnceLocked() && $last && $MSwitch_Diag_Repair
            && $last->{repair} && $last->{device} eq $n && ($last->{repair}{token}//$last->{runId}) eq $id
            && $defs{$n}==$h && MSwitch_Diag_OnceEligible($n)
            && ($data{MSwitch}{runningbackup}//'') ne 'ja' && !$h->{helper}{mswTestRun}
            && !$h->{helper}{mswRefreshBusy} && ($h->{helper}{mode}//'') ne 'absorb';
        my ($r,$attrs,$sig)=MSwitch_Diag_ConfigSnapshot($h);
        return $err unless $sig eq $MSwitch_Diag_Repair->{sig};
        my $key='.Device_Affected_Details_new';
        my $plan=$last->{repair};
        my $new=$MSwitch_Diag_Repair->{hex};
        my $step=($MSwitch_Diag_Repair->{step}//0)+1;
        $MSwitch_Diag_Repair=undef;
        delete $last->{repair};
        # Nur die Klammer aendert sich. Keine Events oder neuen Assoziationen.
        my $ok=eval {
            readingsSingleUpdate($h,$key,$new,0);
            die unless ReadingsVal($n,$key,'') eq $new;
            1;
        };
        if (!$ok) {
            eval { readingsSingleUpdate($h,$key,$r->{$key},0) } if ReadingsVal($n,$key,'') eq $new;
            return MSwitch_UI_JSON({device=>$n,status=>'failed'});
        }
        delete $data{MSwitch}{$n}{Device_Affected_Details};
        delete $data{MSwitch}{$n}{TCond};
        delete $h->{helper}{mswConfigDiag};
        # Jeder Schritt bekommt eine eigene Kennung. Alte Klicks bleiben wirkungslos.
        my $next=eval {
            my ($current,$a,$signature)=MSwitch_Diag_ConfigSnapshot($h);
            my %expected=%$r;
            $expected{$key}=$new;
            my $unchanged=1;
            for my $pair ([\%expected,$current],[$attrs,$a]) {
                my ($old,$now)=@$pair;
                $unchanged=0 if keys(%$old)!=keys(%$now) || grep { !exists $now->{$_} || ($old->{$_}//'') ne ($now->{$_}//'') } keys %$old;
            }
            $unchanged ? MSwitch_Diag_RepairPlan($h,$current,$a,$signature) : undef;
        };
        if ($next) {
            $next->{step}=$step;
            $next->{preview}{token}=$last->{runId}.'.fix'.$step;
            $MSwitch_Diag_Repair=$next;
            $last->{repair}=$next->{preview};
        }
        # Erst nach verifiziertem Schreiben protokollieren. Der Browser zeigt
        # den Eintrag aus der Antwort an, auch bei ausgeschalteter Liveansicht.
        my @now=localtime;
        my $stamp=sprintf('%04d-%02d-%02d %02d:%02d:%02d',$now[5]+1900,$now[4]+1,$now[3],@now[2,1,0]);
        my $entry="$stamp [8] AUTOKORREKTUR $step | $n | $last->{runId} | Zweig $plan->{branch} (ID $plan->{id}) CMD$plan->{cmd} | gespeichert".
            "\n  Vorher: $plan->{before}\n  Nachher: $plan->{after}\n  Weitere sichere Korrekturen: ".($next ? $next->{preview}{remaining} : 0);
        my $logged=eval {
            local $data{MSwitch}{Log}=$n;
            local $h->{helper}{aktivelog}='off';
            MSwitch_Log_WriteDevice($h,$entry);
        };
        $entry.="\n  WARNUNG: Schreiben ins Device-Log fehlgeschlagen." unless $logged;
        $last->{report}.="\n$entry\n";
        return MSwitch_UI_JSON({device=>$n,status=>'applied',repair=>$last->{repair},entry=>$entry,report=>$last->{report}});
};

$api->{RepairPlan}=sub {
    # Vorher: neu
    my ($h,$r,$a,$sig)=@_;
    my $hex=$r->{'.Device_Affected_Details_new'}//'';
    return unless $hex =~ /\A(?:[0-9a-f]{2})+\z/;
    my @rows=split /#\[ND\]/,MSwitch_Asc($hex),-1;
    my (%listed,%found);
    $listed{$_}++ for split /,/,($r->{'.Device_Affected'}//'');
    for (@rows) {my ($key)=split /#\[NF\]/,$_,2; $found{$key}++ if defined $key;}
    my ($plan,$count);
    for my $row (@rows) {
        next unless length $row;
        my @f=split /#\[NF\]/,$row,-1;
        next unless @f==23 && $f[0]=~/\A[\w.-]+-AbsCmd\d+\z/ && $f[14]=~/\A\d+\z/;
        next unless ($listed{$f[0]}//0)==1 && $found{$f[0]}==1;
        for my $j (9,10) {
            my $x=$f[$j];
            next unless length($x)<=1000 && $x=~/\A\(/ && ($x=~tr/(//)==1+($x=~tr/)//);
            # Nur numerische Vergleiche mit genau einer Verknuepfungsart.
            my $atom=qr/\[[A-Za-z0-9_.-]+:[A-Za-z0-9_.-]+:d\] *(?:==|!=|>=|<=|>|<) *-?[0-9]+(?:\.[0-9]+)?/;
            my ($depth,$operator,$valid)=(0,'',1);
            pos($x)=0;
            while (1) {
                if ($x !~ /\G *((?:\( *)*)$atom *((?:\) *)*)/gc) { $valid=0; last; }
                my ($left,$right)=($1,$2);
                $depth+=($left=~tr/(//);
                $depth-=($right=~tr/)//);
                if ($depth<1) { $valid=0; last; }
                last if pos($x)==length($x);
                unless ($x =~ /\G(AND|OR) +/gc && (!$operator || $operator eq $1)) { $valid=0; last; }
                $operator=$1;
            }
            next unless $valid && $depth==1;
            ++$count;
            next if $plan;
            $plan={branch=>$f[0],id=>$f[14],cmd=>$j-8,before=>$x,after=>$x.')'};
            $f[$j]=$plan->{after};
            $row=join('#[NF]',@f);
        }
    }
    return unless $plan;
    my %next=%$r;
    $next{'.Device_Affected_Details_new'}=MSwitch_Hex(join('#[ND]',@rows));
    # Nur eine Klammer aendern. Fremde Befunde duerfen bestehen bleiben.
    my ($before)=MSwitch_Diag_ConfigScan($h,$r,$a);
    my ($after)=MSwitch_Diag_ConfigScan($h,\%next,$a);
    my ($errors,$warnings,$notes)=$before =~ /FEHLER (\d+) \| WARNUNG (\d+) \| HINWEIS (\d+)\z/;
    return unless $errors;
    --$errors;
    return unless $after =~ /FEHLER $errors \| WARNUNG $warnings \| HINWEIS $notes\z/;
    $plan->{remaining}=$count;
    return {sig=>$sig,preview=>$plan,hex=>$next{'.Device_Affected_Details_new'}};
};

$api->{OnceCapture}=sub {
    # Vorher: MSwitch_Diag_OnceCapture
    my ($name,$entry)=@_;
    my $r=$MSwitch_Diag_OnceRun or return;
    return unless $name eq $r->{device};
    $r->{runtimeEntries}++ if $r->{phase} eq 'observe';
    my $len=length($entry)+1;
    my $remain=$MSwitch_Diag_OnceLimit-$r->{chars};
    if ($remain >= $len) {
        push @{$r->{lines}},$entry;
        $r->{chars}+=$len;
    } else {
        ++$r->{omitted};
    }
    return;
};

$api->{OncePush}=sub {
    # Vorher: MSwitch_Diag_OncePush
    # No report data in notifications. Clients fetch their authorized device status.
    # FHEMWEB can deliver this also to a standalone Config Debug panel or a
    # room view without the modern device UI. Check the recipient before calling.
    my $js=q{(function(){if(typeof window.mswitchDiag8Lock==="function"){window.mswitchDiag8Lock();return;}var panel=document.getElementById("msw-all-debug");if(panel&&typeof panel.refreshStatus==="function"){panel.refreshStatus();}})()};
    for my $n (keys %defs) {
        next unless ($defs{$n}{TYPE}//'') eq 'MSwitch';
        eval { FW_directNotify("FILTER=$n","#FHEMWEB:WEB",$js,""); };
    }
    return;
};

# Gemeinsames Zeitfenster. Nur Status je Device speichern, keine Befehle,
# Detailprotokolle, Korrekturplaene oder Aenderungen an Device-Attributen.
my $eventReading=qr/\A(?:EVENT|EVTFULL|EVTPART[123])\z/;
$api->{ReadingUse}=sub {
    # Vorher: neu. Vor dem nativen Zugriff pruefen, auch vor der ersten Scan-Gruppe.
    my ($name,$rd,$context)=@_;
    return unless $rd =~ $eventReading;
    my $run=$MSwitch_Diag_OnceRun or return;
    return unless $run->{batch} ? exists $run->{batch}{$name}
        : ($run->{device} eq $name && $run->{phase} eq 'observe');
    my $reading=($defs{$name}{READINGS}||{})->{$rd};
    return if ref($reading) eq 'HASH' && defined $reading->{VAL};
    my $warning="WARNUNG | LAUFZEITREADING_FEHLT | $name:$rd fehlt beim Zugriff ($context)";
    return if $run->{missingEvent}{$name}{$rd};
    $run->{missingEvent}{$name}{$rd}=$warning;
    if ($run->{batch}) {
        $run->{batch}{$name}='warning' unless $run->{batch}{$name} eq 'error';
    } else {
        MSwitch_LOG($name,8,$warning);
    }
};

$api->{RuntimeError}=sub {
    # Vorher: neu. Erster und bis zu neun weitere Fehler je Device, keine Vollprotokolle.
    my ($name,$message)=@_;
    my $r=$MSwitch_Diag_OnceRun;
    my $now=gettimeofday();
    my $elapsed=$now-$r->{started};
    return if $elapsed>$r->{duration} || $elapsed<0;
    $r->{batch}{$name}='error' if $r->{batch};
    my $cause=$MSwitch_Diag_Cause || {};
    my $clean=sub {
        my ($text)=@_;
        return '' unless defined $text && !ref $text;
        $text =~ s/[\x00-\x1f\x7f]+/ /g;
        $text =~ s/\b(?:password|passwd|passwort|secret|token|api[_-]?key|authorization|bearer)\b.*/[vertraulich]/ig;
        return length($text)>240 ? substr($text,0,237).'...' : $text;
    };
    my @lines=split /\n/,$message,4;
    my $entry={at=>sprintf('%.1f',$elapsed),source=>$clean->($cause->{source} || 'Laufzeit'),
        event=>$clean->($cause->{event}),reason=>$clean->($lines[0])};
    unless ($r->{batch}) {
        my @t=localtime($now);
        $entry->{stamp}=sprintf('%04d-%02d-%02d %02d:%02d:%02d',$t[5]+1900,$t[4]+1,$t[3],@t[2,1,0]);
    }
    for my $l (@lines[1..$#lines]) {
        $entry->{command}=$clean->($1) if $l =~ /^  Befehl: (.*)/;
        $entry->{detail}=$clean->($1) if $l =~ /^  (?:Rueckgabe|Perl-Ausnahme): (.*)/;
    }
    my $item=$r->{firstRuntimeError}{$name} //= {first=>$entry,count=>0};
    if (++$item->{count}>1) {
        push @{$item->{recent}},$entry;
        shift @{$item->{recent}} if @{$item->{recent}}>9;
    }
};

$api->{BatchStep}=sub {
    # Vorher: neu
    my ($token)=@_;
    my $r=$MSwitch_Diag_OnceRun or return;
    return unless $r->{batch} && $token == $r->{stepToken};
    # Vorher: zeitlich gestreckter Scan. Kurze Arbeitspakete geben FHEM die Kontrolle zurueck.
    return unless $r->{phase} eq 'batch';
    my $end=gettimeofday()+0.012;
    my $target=$r->{index}+12;
    while ($r->{index}<@{$r->{names}} && gettimeofday()<$r->{until}) {
        my $n=$r->{names}[$r->{index}++];
        my $state=eval {
            my $h=$defs{$n};
            die unless $h && $h->{TYPE} eq 'MSwitch';
            my ($snapshot,$attrs)=MSwitch_Diag_ConfigSnapshot($h);
            my %meta;
            my ($summary)=MSwitch_Diag_ConfigScan($h,$snapshot,$attrs,undef,\%meta);
            $r->{analysis}{$n}=\%meta if %meta;
            die unless $summary =~ /FEHLER (\d+) \| WARNUNG (\d+)/;
            $1 ? 'error' : $2 ? 'warning' : 'ok';
        };
        $state='warning' if ($state//'') eq 'ok' && $r->{missingEvent}{$n};
        $r->{batch}{$n}=$state || 'unknown' unless $r->{batch}{$n} eq 'error';
        last if $r->{index}>=$target || gettimeofday()>=$end;
    }
    if ($r->{index}<@{$r->{names}} && gettimeofday()<$r->{until}) {
        InternalTimer(gettimeofday()+0.02,'MSwitch_Diag_BatchStep',$token,0);
    } elsif ($r->{index} == @{$r->{names}}) {
        $r->{phase}='observe';
        MSwitch_Diag_OncePush();
    }
};

$api->{OnceStart}=sub {
    # Vorher: MSwitch_Diag_OnceStart
    my ($h,$batch,$seconds)=@_;
    my $name=$h->{NAME};
    return MSwitch_Diag_OnceStatus($name) if MSwitch_Diag_OnceLocked();
    return {device=>$name,status=>'error',error=>'MSwitch_Debug 2/3 und MSwitch_LogLevel 7 oder 6+7 erforderlich.'}
        unless $batch || MSwitch_Diag_OnceEligible($name);
    return {device=>$name,status=>'error',error=>'Nicht waehrend eines allgemeinen Testlaufs oder Backups starten.'}
        if ($data{MSwitch}{runningbackup}//'') eq 'ja' || grep {
            ($defs{$_}{TYPE}//'') eq 'MSwitch' && ($defs{$_}{helper}{mswTestRun} || $defs{$_}{helper}{mswRefreshBusy}
                || ($defs{$_}{helper}{mode}//'') eq 'absorb')
        } keys %defs;
    my $duration=defined($seconds) ? $seconds : MSwitch_Diag_OnceWindow();
    return {device=>$name,status=>'error',error=>'Diagnosedauer in ganzen Sekunden von 60 bis 86400 angeben.'} unless $duration =~ /\A[0-9]{2,5}\z/ && $duration>=60 && $duration<=86400;
    $duration=0+$duration;
    my $now=gettimeofday();
    my $id='diag8-'.sprintf('%.6f',$now).'-'.(++$MSwitch_Diag_OnceSerial);
    my $run={device=>$name,id=>$id,token=>[$id],started=>$now,until=>$now+$duration,duration=>$duration,
        level=>MSwitch_Diag_Level($name) eq '6+7'?'6+8':'8',phase=>'setup',lines=>[],chars=>0,omitted=>0,blocked=>{},runtimeEntries=>0,fileErrors=>0};
    if ($batch) {
        my @names=sort grep { ($defs{$_}{TYPE}//'') eq 'MSwitch' && $_ ne $name } keys %defs;
        return {status=>'error',error=>'Keine MSwitch-Devices vorhanden.'} unless @names;
        $run->{analysis}={};
        $run->{batch}={map {$_=>'pending'} @names};
        $run->{firstRuntimeError}={};
        $run->{names}=\@names;
        $run->{index}=0;
        $run->{phase}='batch';
        $run->{stepToken}=[$id,'batch'];
        $MSwitch_Diag_OnceRun=$run;
        eval {
            InternalTimer($run->{until},'MSwitch_Diag_OnceFinish',$run->{token},0);
            MSwitch_Diag_BatchStep($run->{stepToken});
            MSwitch_Diag_OncePush();
            1;
        } or MSwitch_Diag_OnceAbort('Start fehlgeschlagen');
        return MSwitch_Diag_BatchStatus();
    }
    $MSwitch_Diag_Repair=undef;
    delete $MSwitch_Diag_OnceLast->{repair} if $MSwitch_Diag_OnceLast;
    $MSwitch_Diag_OnceRun=$run;
    my $ok=eval {
        InternalTimer($run->{until},'MSwitch_Diag_OnceFinish',$run->{token},0);
        my (undef,undef,$signature)=MSwitch_Diag_ConfigSnapshot($h);
        $run->{signature}=$signature;
        MSwitch_LOG($name,8,"EINMALDIAGNOSE START | $id | $duration Sekunden | Device $name | temporaere Logstufe $run->{level} | Konfigurationspruefung | MSwitch-Bedienung gesperrt");
        my $text=MSwitch_Diag_ConfigMaybe($name,undef,1,'Einmaldiagnose Start');
        die 'Konfigurationspruefung nicht ausgefuehrt' unless defined($text);
        MSwitch_LOG($name,8,'LAUFZEITBEOBACHTUNG | Bedienung freigegeben | MSwitch-Konfiguration gesperrt');
        $run->{phase}='observe';
        MSwitch_Diag_OncePush();
        1;
    };
    if (!$ok) {
        my $err=$@;
        $run->{abort}='Start fehlgeschlagen: '.MSwitch_Condition_LogValue($err);
        $run->{until}=gettimeofday();
        MSwitch_Diag_OnceFinish($run->{token});
    }
    return MSwitch_Diag_OnceStatus($name,$id);
};

my $runtimeSummary=sub {
    # Vorher: neu. Dieselbe Zusammenfassung fuer Liveanzeige, Logdatei und Download.
    my ($r)=@_;
    my $item=$r->{firstRuntimeError}{$r->{device}};
    my $count=$item ? $item->{count} : 0;
    my $rule='=' x 54;
    my $text="\n\n$rule\n  FEHLERZUSAMMENFASSUNG | LAUFZEIT | Meldungen: $count\n$rule";
    $text.="\n  Erfassung unvollstaendig. Detailprotokoll pruefen." if $r->{captureFailed};
    return $text."\n  Keine Laufzeitfehler protokolliert." unless $count;
    $text.="\n  Erste und neun neueste Meldungen. ".($count-10)." weitere im Detailprotokoll." if $count>10;
    my $number=0;
    for my $e ($item->{first},@{$item->{recent}||[]}) {
        ++$number;
        $number=$count-8 if $number==2 && $count>10;
        $text.="\n\n  $number. $e->{stamp} | +$e->{at} s seit Start | Quelle: $e->{source}";
        $text.="\n     Event: ".(length($e->{event}) ? $e->{event} : 'Kein Event zugeordnet');
        $text.="\n     $e->{reason}";
        $text.="\n     Befehl: $e->{command}" if defined $e->{command};
        $text.="\n     Meldung: $e->{detail}" if defined $e->{detail};
    }
    return $text;
};

$api->{OnceFinish}=sub {
    # Vorher: MSwitch_Diag_OnceFinish
    my ($token)=@_;
    my $r=$MSwitch_Diag_OnceRun or return;
    return unless ref($token) eq 'ARRAY' && $token->[0] eq $r->{id};
    return if $r->{finishing};
    if (!$r->{manual} && !$r->{abort} && gettimeofday() < $r->{until}-0.02) {
        InternalTimer($r->{until},'MSwitch_Diag_OnceFinish',$token,0);
        return;
    }
    $r->{finishing}=1;
    if ($r->{batch}) {
        eval { RemoveInternalTimer($_) } for ($r->{stepToken},$token);
        for (values %{$r->{batch}}) { $_='unknown' if $_ eq 'pending'; }
        $main::MSwitch_Diag_BatchLast={status=>$r->{abort}?'aborted':'done',rows=>$r->{batch},analysis=>$r->{analysis},firstRuntimeError=>$r->{firstRuntimeError}};
        $MSwitch_Diag_OnceRun=undef;
        MSwitch_Ext_Touch('diag');
        eval { InternalTimer(gettimeofday()+1,'MSwitch_RefreshConfig','postdiagnose',0) } if $r->{refreshPending};
        MSwitch_Diag_OncePush();
        return;
    }
    $r->{phase}='finish';
    my $name=$r->{device};
    my $h=$defs{$name};
    my $elapsed=sprintf('%.2f',gettimeofday()-$r->{started});
    my $end="EINMALDIAGNOSE ENDE | $r->{id} | Dauer $elapsed s | Laufzeiteintraege $r->{runtimeEntries}";
    $end.=" | MANUELL BEENDET" if $r->{manual};
    $end.=" | ABBRUCH: $r->{abort}" if $r->{abort};
    $end.=" | Kein protokollierter Laufzeitaufruf im Zeitfenster; nur statischer Befund." unless $r->{runtimeEntries};
    $end.="\n  Gesperrte Zugriffe: ".join(', ',map { "$_=$r->{blocked}{$_}" } sort keys %{$r->{blocked}}) if keys %{$r->{blocked}};
    my $ok=eval {
        $end.=$runtimeSummary->($r);
        if (my $missing=$r->{missingEvent}{$name}) {
            $end.="\n\n  WARNUNGEN BEIM LESEN\n  ".join("\n  ",map { $missing->{$_} } sort keys %$missing);
        }
        if (ref($h) eq 'HASH' && ($h->{TYPE}//'') eq 'MSwitch') {
            my (undef,undef,$s)=MSwitch_Diag_ConfigSnapshot($h);
            if (!defined($r->{signature}) || $s ne $r->{signature}) {
                MSwitch_LOG($name,8,'WARNUNG | Konfiguration waehrend Diagnose geaendert (z.B. native Schutzfunktion oder FHEM-Kern); Ergebnis eingeschraenkt.');
                MSwitch_Diag_ConfigMaybe($name,undef,1,'Einmaldiagnose Ende');
            }
            $end.=$r->{footer}//'';
            if (MSwitch_Log_Enabled($name,8)) { MSwitch_LOG($name,8,$end); }
            else {
                $r->{abort}//='Device-Debug wurde waehrend des Laufs deaktiviert';
                push @{$r->{lines}},$end.' | Debug-Ausgabe deaktiviert';
            }
        } else {
            $r->{abort}//='Device nicht mehr vorhanden';
            push @{$r->{lines}},$end.' | Device nicht mehr vorhanden';
        }
        1;
    };
    $r->{abort}//='Abschlussfehler: '.MSwitch_Condition_LogValue($@) unless $ok;
    eval { RemoveInternalTimer($token); };
    # Always release the module-wide lock before serving the report.
    $MSwitch_Diag_OnceRun=undef;
    MSwitch_Ext_Touch('diag');
    eval { InternalTimer(gettimeofday()+1,'MSwitch_RefreshConfig','postdiagnose',0); } if $r->{refreshPending};
    my $report=join("\n",@{$r->{lines}})."\n";
    if ($r->{omitted}) {
        $report.="\nHINWEIS: Berichtgroesse begrenzt; $r->{omitted} Eintraege ausgelassen. Vollstaendiges Device-Debuglog pruefen.\n";
        $report.="$end\n" if index($report,$end)<0;
    }
    $report.="\nWARNUNG: $r->{fileErrors} Fehler beim Schreiben des Device-Logs; Download enthaelt verfuegbare Eintraege.\n" if $r->{fileErrors};
    $report.="\nABBRUCH: $r->{abort}\n" if $r->{abort};
    $MSwitch_Diag_OnceLast={device=>$name,status=>$r->{abort}?'aborted':'done',runId=>$r->{id},duration=>$r->{duration},elapsed=>$elapsed,
        runtimeEntries=>$r->{runtimeEntries},report=>$report};
    if (!$r->{abort} && $r->{candidate}) {
        $MSwitch_Diag_Repair=$r->{candidate};
        $MSwitch_Diag_OnceLast->{repair}=$MSwitch_Diag_Repair->{preview};
    }
    MSwitch_Diag_OncePush();
    return;
};

$api->{OnceAbort}=sub {
    # Vorher: MSwitch_Diag_OnceAbort
    my ($reason)=@_;
    my $r=$MSwitch_Diag_OnceRun or return;
    $r->{abort}=$reason;
    MSwitch_Diag_OnceFinish($r->{token});
    return;
};

$api->{ConfigSnapshot}=sub {
    # Vorher: MSwitch_Diag_ConfigSnapshot
    my ($h)=@_;
    my $n=$h->{NAME};
    my $rh=$h->{READINGS}//{};
    my %r=map { $_ => (exists($rh->{$_}) && ref($rh->{$_}) eq 'HASH' ? ($rh->{$_}{VAL}//'') : '') }
        qw(.V_Check .Trigger_device .Trigger_Whitelist .Trigger_on .Trigger_off
           .Trigger_cmd_on .Trigger_cmd_off .Trigger_condition .Trigger_time_1
           .Trigger_time_2 .Trigger_time_3 .Trigger_time_4 .Trigger_time_5
           .Device_Affected .Device_Affected_Details_new .Device_Affected_Details .Distributor);
    my %a=map { $_ => $attr{$n}{$_} }
        grep { /\A(?:MSwitch_|MSwitchcmd\z|disable\z|disabledForIntervals\z|readingList\z|setList\z)/ }
        keys %{$attr{$n}//{}};
    # Length-framing prevents delimiter collisions; only configuration, not reading values/events.
    my $sig=join '',map { my $v=$_->[1]//''; length($_->[0]).':'.$_->[0].length($v).':'.$v }
        (map { ["R:$_",$r{$_}] } sort keys %r),(map { ["A:$_",$a{$_}] } sort keys %a);
    return (\%r,\%a,$sig);
};

# Nur Metadaten lesen. Keine Set-/Get-Abfragen, keine Aenderung von Devices.
my $referenceText=sub {
    # Vorher: neu
    my ($r,$a)=@_;
    my @parts;
    for my $key (keys %$r) {
        next unless $key =~ /^\.(?:Device_Affected|Trigger_|Distributor)/;
        my $v=$r->{$key}//'';
        $v=pack('H*',$v) if $key =~ /^(?:\.Device_Affected_Details_new|\.Trigger_condition)$/ && length($v)%2==0 && $v =~ /\A[0-9A-Fa-f]+\z/;
        push @parts,$v;
    }
    push @parts,map { $a->{$_}//'' } grep { /^(?:MSwitch_Snippet|MSwitch_Condition|MSwitch_Sequenz|MSwitch_Eventmap)/ } keys %$a;
    my $text=join("\n",@parts);
    $text =~ s/#\[sp\]/ /g;
    $text =~ s/#\[dp\]/:/g;
    return $text;
};
my $used=sub {
    # Vorher: neu
    my ($text,$key)=@_;
    return $text =~ /(?<![A-Za-z0-9_.-])\Q$key\E(?:-AbsCmd\d+)?(?![A-Za-z0-9_.-])/ ? 1:0;
};
my $normalize=sub {
    # Vorher: neu
    my $v=shift;
    $v =~ s/\xC3\xBC/ue/g; $v =~ s/\xC3\xB6/oe/g; $v =~ s/\xC3\xA4/ae/g;
    $v=lc $v;
    $v =~ s/\xFC/ue/g; $v =~ s/\xF6/oe/g; $v =~ s/\xE4/ae/g;
    return $v;
};
my $words=sub {
    # Vorher: neu
    my $v=$normalize->($_[0]//'');
    $v =~ s/(?:off|on)$// if $_[0] =~ /(?:Off|On)$/;
    return grep { length($_)>=3 && !/^(?:device|wlan|echo|mqtt2|zigbee|self|mswitch|cmd|off|set|hue|status|unifi|switch|sensor|temp|gast|\d+)$/ } split /[^a-z0-9]+/,$v;
};
my $replacement=sub {
    # Vorher: neu. Einstufung ist eine Heuristik, keine Identitaetspruefung.
    my ($old,$owner,$needed,$commands,$index)=@_;
    my @need=sort keys %$needed;
    my @specific=grep { !/^(?:state|status|pct|power|presence|temperature|occupancy|battery|onoff)$/i } @need;
    my @tokens=$words->($old);
    my @room=$words->($owner);
    my $family=$old =~ /^ECHO_/i ? 'echodevice' : $old =~ /^HUEDevice/i ? 'HUEDevice'
              : $old =~ /^MQTT2_/i ? 'MQTT2_DEVICE' : $old =~ /^HM_/ ? 'CUL_HM' : '';
    my @hits;
    for my $id (keys %defs) {
        next if $id eq $owner || $id eq 'global' || $id eq 'MSwitch_Config';
        my $h=$defs{$id};
        next unless ref($h) eq 'HASH' && defined $h->{TYPE} && $h->{TYPE} ne 'FHEMWEB';
        my $type=$h->{TYPE};
        next if $type =~ /\A(?:FileLog|DbLog|SVG|weblink|readingsGroup)\z/i;
        my $same=$family && lc($type) eq lc($family);
        next if $family && !$same && !$index->{$id};
        my $read=$h->{READINGS}||{};
        my $alias=($attr{$id}||{})->{alias}//'';
        my $near=lc($id) eq lc($old) || lc($alias) eq lc($old);
        my $prefix=length($old)>=5 && $id =~ /^\Q$old\E[_.-]/i;
        my $strong=grep {exists $read->{$_}} @specific;
        my $volume=$commands->{volume} && exists $read->{volume} && $type =~ /TV/i && $old =~ /TV/i;
        my $tv=$old =~ /(?:^|_)TV$/i && $type =~ /TV/i && $id =~ /TV/i && (substr(lc($id),0,2) eq substr(lc($old),0,2));
        my $phone=$type =~ /CALLMONITOR/i && ($needed->{external_number} || $needed->{external_name});
        my $context=$index->{$id} && @need && !grep { !exists $read->{$_} } @need;
        my $words=$normalize->("$id $alias");
        my $match=grep {length($_)>=4 && $words =~ /(?<![a-z0-9])\Q$_\E(?![a-z0-9])/} @tokens;
        my $room=$same && ($family eq 'echodevice' || @specific || $needed->{occupancy}) && grep {length($_)>=4 && index($words,$_)>=0} @room;
        next unless $near || $prefix || $phone || $volume || $tv || $match || $room || $context || $strong>=2;
        my @absent=grep {!exists $read->{$_}} @need;
        my @present=grep {exists $read->{$_}} @need;
        next if @absent && !$near && !$prefix && !$phone && !($needed->{state} && exists $read->{fhem_state});
        my $score=($near?5:0)+($prefix?5:0)+($phone?6:0)+($tv?4:0)+($volume?2:0)+($match?3:0)+($room?3:0)+($context?2:0)+($same?1:0)+$strong*2+(@present?1:0)-scalar(@absent);
        next if $score<2;
        my @why;
        push @why,'Name oder Alias passt' if $near || $prefix || $match;
        if ($room) {
            my $title=substr($alias,0,55);
            $title =~ s/[\x00-\x1f|]/ /g;
            push @why,'Raumbezug'.(length($title)?" (Alias: $title)":' im Namen');
        }
        push @why,'TV-Typ und Namenskuerzel passen' if $tv;
        push @why,'im selben Zweig referenziert' if $context;
        push @why,'Readings: '.join(', ',@present) if @present;
        push @why,'fehlt: '.join(', ',@absent) if @absent;
        push @why,'Lautstaerke-Reading vorhanden' if $volume;
        push @why,'Anrufmonitor' if $phone;
        my $extra='';
        if ($needed->{state} && !exists $read->{state} && exists $read->{fhem_state}) {
            $extra=' Alternative fhem_state und deren Werte pruefen.';
        }
        my $priority=($attr{$id}||{})->{clientstate_priority}//'';
        if ($priority =~ /\A[\w| -]{1,120}\z/) { $extra.=" Zustandsgruppen: $priority. Triggerwerte abgleichen."; }
        push @hits,[$score,$id,$type,join('; ',@why),$extra,scalar @absent];
    }
    @hits=sort { $b->[0]<=>$a->[0] || $a->[1] cmp $b->[1] } @hits;
    return 'Zuordnung offen: Kein belastbarer Ersatz gefunden. Namen und Zuordnung manuell pruefen.' unless @hits;
    my $tie=@hits>1 && $hits[0][0]-$hits[1][0]<2;
    return 'Zuordnung offen: Mehrere gleich plausible Ziele. Namen, Raum und Readings pruefen.' if @hits>2 && $hits[0][0]-$hits[2][0]<2;
    my @result;
    for my $hit (@hits) {
        last if @result>=2 || $hit->[0]<$hits[0][0]-1;
        my ($score,$id,$type,$why,$extra,$missing)=@$hit;
        my $level=$tie || $missing || $score<4 ? 'niedrig' : $score>=7 && @specific ? 'hoch' : 'mittel';
        push @result,"$id ($type), Zuordnung $level: $why.$extra";
    }
    return join(' / ',@result).' Ziel, Befehle und Werte vor einer Aenderung pruefen.';
};

$api->{ConfigScan}=sub {
    # Vorher: MSwitch_Diag_ConfigScan
    my ($h,$r,$a,$tips,$meta)=@_;
    my (%missing,%needs,%cmds,%context,%settings,@notes);
    my $refs=$referenceText->($r,$a);
    my $disabled=($a->{disable}//0) eq '1' || (defined(&IsDisabled) && IsDisabled($h->{NAME}));
    for my $item (split /\s+/,($a->{setList}//'')) {
        my ($key,$spec)=split /:/,$item,2;
        next unless defined $key && length $key;
        $settings{$key}=$spec//'';
    }
    for my $key (split /\s+/,($a->{readingList}//'')) { $settings{$key}//=''; }
    my $name=$h->{NAME};
    my (@findings,%count,%seen,%groups,%snippets,%rows,%listed);
    my %advice=(
        ZWEIG_NICHT_GELISTET=>'Vermutung: Nach einer Aenderung der Zielauswahl ist ein alter Zweig erhalten geblieben. Auswahl und ID vergleichen.',
        ZWEIG_DOPPELT=>'Vermutung: Beim Kopieren wurde dieselbe Zweigkennung zweimal uebernommen. Beide Aktionen vor einer Aenderung vergleichen.',
        ALTFORMAT=>'Vermutung: Die Konfiguration stammt aus einer anderen Datenversion. Vor einer Migration eine Sicherung anlegen.',

        READING_FEHLT=>'Vermutung: Schreibweise oder Initialisierung pruefen. Das Reading kann erst nach dem ersten Ereignis entstehen.',
        DELAY_ZEIT=>'Verzoegerung in Sekunden oder HH:MM:SS eintragen. Minuten und Sekunden muessen zwischen 00 und 59 liegen.',
        AT_ZEIT=>'Bei einer festen Uhrzeit die Stunde auf 00 bis 23 setzen. Bei einer Dauer den Delay-Modus pruefen.',
        DELAY_MODUS=>'Im betroffenen CMD den Zeitmodus neu aus der Auswahlliste waehlen.',
        REPEAT_ANZAHL=>'Als Anzahl eine ganze Zahl ab 0 eintragen.',
        REPEAT_ABSTAND=>'Einen positiven Abstand setzen oder die Wiederholungsanzahl auf 0 stellen.',
        FREECMD_LEER=>'Einen Befehl eintragen oder die Aktion deaktivieren.',
        SNIPPET_FEHLT=>'Die Snippet-ID mit MSwitch_Snippet abgleichen und die Referenz korrigieren.',
        ZWEIGDETAIL_FEHLT=>'Den aufgefuehrten Zweig im Aktionseditor auf fehlende Befehlsdaten pruefen.'
    );
    my $add=sub {
        my ($sev,$code,$where,$msg,$value,$tip)=@_;
        my $line="$sev | $code | $where | $msg";
        $line .= " | Ausdruck: ".MSwitch_Condition_LogValue($value) if defined $value;
        return if $seen{$line}++;
        $count{$sev}++;
        return if @findings>=200;
        push @findings,$line;
        $tip //= $advice{$code};
        if ($tip && ref($tips) eq 'ARRAY' && @$tips<20) {
            my $entry="$where | $code | $tip";
            $entry =~ s/([\x00-\x1f\x7f])/sprintf("\\x%02X",ord($1))/ge;
            push @$tips,$entry;
        }
    };
    my $literal=qr/\A[A-Za-z0-9_.-]+\z/;
    my $device=sub {
        my ($dev,$where,$sev,$value)=@_;
        return if !defined($dev) || $dev eq '' || $dev eq 'MSwitch_Self' || $dev eq '$SELF' || $dev eq 'FreeCmd' || exists($groups{$dev});
        return $add->('HINWEIS','DYNAMISCHES_ZIEL',$where,'Ziel erst zur Laufzeit aufloesbar') unless $dev =~ $literal;
        $missing{$dev}{$where}=1 unless exists $defs{$dev};
        $add->($sev//'FEHLER','DEVICE_FEHLT',$where,"Device $dev ist derzeit nicht definiert",$value) unless exists $defs{$dev};
    };
    if ($disabled) {
        $add->('HINWEIS','DEAKTIVIERT',$name,'Device deaktiviert. Konfiguration geprueft, regulaere Ausfuehrung eingeschraenkt.');
        $meta->{disabled}=1 if $meta;
    }
    for my $l (split /\r?\n/,($a->{MSwitch_Device_Groups}//'')) {
        next unless $l =~ /\S/;
        my ($key,$members)=split /->/,$l,2;
        if (!defined($members) || $key eq '' || $members eq '') {
            my $msg='Gruppenname oder Zielangabe fehlt. Format: Gruppe->Device1,Device2. Nicht benoetigte Zeile nach Pruefung entfernen.';
            push @notes,$msg;
            $add->('WARNUNG','GRUPPENFORMAT','MSwitch_Device_Groups',$msg,undef,$msg); next;
        }
        $groups{$key}=$members;
    }
    for my $key (sort keys %groups) {
        my $unused=!$used->($refs,$key) && !grep { $_ ne $key && $used->($groups{$_},$key) } keys %groups;
        if ($unused) {
            my @absent=grep { $_ =~ $literal && !exists $defs{$_} && !exists $groups{$_} } split /,/,$groups{$key};
            my $msg="Gruppe $key: keine direkte Verwendung gefunden.".(@absent?' Fehlende Mitglieder: '.join(', ',@absent).'.':'').' Dynamische Nutzung pruefen, ggf. Gruppe entfernen.';
            push @notes,$msg;
            $add->('HINWEIS','GRUPPE_UNGENUTZT','MSwitch_Device_Groups',$msg);
            next;
        }
        # Only unambiguous literal member lists; devspec expressions stay deferred.
        for my $m (split /,/, $groups{$key}) {
            $device->($m,"Gruppe $key",'WARNUNG');
        }
    }
    for my $l (split /\r?\n/,($a->{MSwitch_Snippet}//'')) {
        if ($l =~ /\A\[Snippet:([^\]]+)\]\z/) {
            $add->('WARNUNG','SNIPPET_DOPPELT','MSwitch_Snippet',"Snippet $1 mehrfach deklariert") if $snippets{$1}++;
        }
    }
    # EventBulk schreibt erst nach der Triggerbedingung, aber vor den Aktionen.
    my $eventPath=0;
    my $expr=sub {
        my ($text,$where,$condition,$perl)=@_;
        return unless defined($text) && length($text) && $text ne 'no_device';
        $text =~ s/#\[dp\]/:/g; $text =~ s/#\[sp\]/ /g; $text =~ s/#\[nl\]/\n/g;
        # No compiling/eval of configured Perl: BEGIN could execute even in a syntax check.
        if ($perl || $text =~ /[{}]/) {
            # Nur vollstaendig erkannte, einfache Zuweisungen. Kein eval.
            my $term=qr/(?:\$[A-Za-z_]\w*|\d+(?:\.\d+)?)/;
            my $arith=qr/[-+*\/]/;
            my $group=qr/(?:$term|\(\s*$term(?:\s*$arith\s*$term)*\s*\))/;
            if ($perl && length($text)<=2048 && $text =~ /\A\s*\{\s*(?:(?:my\s+)?\$[A-Za-z_]\w*\s*=\s*|return\s+)?$group(?:\s*$arith\s*$group)*\s*($arith)\s*;\s*\}\s*\z/) {
                my $op=$1;
                $add->('FEHLER','PERL_OPERAND',$where,"Nach '$op' fehlt vor dem Semikolon ein Operand",$text,
                    "Vermutung: Die Berechnung ist unvollstaendig. Rechts von '$op' einen Zahlenwert oder eine Variable ergaenzen oder den letzten Operator entfernen.");
            } else {
                $add->('HINWEIS','PERL_LAUFZEIT',$where,'Perl/FreeCmd nicht ausgefuehrt oder kompiliert; Ergebnis und Fehler nur beim nativen Aufruf pruefbar');
            }
        } elsif ($condition) {
            if ($text !~ /["'\\]/ && $text =~ /\[[\w.-]+:[\w.-]+:d\]\s*(>=|<=|==|!=|>|<)\s*(?=\)|AND\b|OR\b|\z)/) {
                my $op=$1;
                $add->('FEHLER','BEDINGUNG_OPERAND',$where,"Vergleich '$op' ohne rechten Wert",$text,
                    "Vermutung: Hinter '$op' fehlt ein Grenzwert oder ein Reading. Den Sollwert aus der Schaltlogik uebernehmen.");
            }
            # Same simple bracket-count test as native condition evaluator, never evaluate.
            my $p=($text =~ tr/(//)-($text =~ tr/)//);
            my $b=($text =~ tr/[//)-($text =~ tr/]//);
            if ($p || $b) {
                my $tip;
                # Keine Korrektur aus Zeichen innerhalb von Strings oder Escapes ableiten.
                if ($text !~ /["'\\]/) {
                    my @stack;
                    my $bad;
                    while ($text =~ /([()\[\]])/g) {
                        my $c=$1;
                        if ($c eq '(' || $c eq '[') { push @stack,[$c,pos($text)]; next; }
                        if (!@stack || $stack[-1][0] ne ($c eq ')' ? '(' : '[')) {
                            $bad=pos($text); last;
                        }
                        pop @stack;
                    }
                    if ($bad) {
                        $tip="Schliessende Klammer an Position $bad pruefen. Die passende Oeffnung fehlt oder die Reihenfolge stimmt nicht.";
                    } elsif (@stack) {
                        my ($open,$pos)=@{$stack[-1]};
                        my $close=$open eq '(' ? ')' : ']';
                        $tip="Offene Klammer '$open' an Position $pos. Passende '$close' am Ende der gemeinten Gruppe pruefen.";
                        if (@stack==1 && $open eq '(' && $pos==1 && $text =~ /\)\s*\z/ && length($text)<=1000) {
                            $tip.=" Vermutung: Falls die erste Klammer die gesamte Bedingung umfasst, am Ende ')' ergaenzen. Vorschlag: ".MSwitch_Condition_LogValue($text.')');
                        }
                    }
                }
                $tip //= 'Vermutung: Klammern ausserhalb von Textwerten paarweise pruefen. Zeichen innerhalb von Anfuehrungszeichen koennen die Bilanz beeinflussen.' unless $text =~ /["']/;
                $tip.=" Hinweis: Bei AND und OR die Gruppierung vor der Uebernahme pruefen." if defined($tip) && $text =~ /\bAND\b/ && $text =~ /\bOR\b/;
                $add->('FEHLER','BEDINGUNG_KLAMMERN',$where,"Klammerbilanz (auf minus zu): rund $p, eckig $b",$text,$tip);
            }
        }
        while ($text =~ /\[Snippet:([^\]\r\n]+)\]/g) {
            my $id=$1;
            $add->('WARNUNG','SNIPPET_FEHLT',$where,"Snippet $id nicht in MSwitch_Snippet definiert",$text) unless exists $snippets{$id};
        }
        # Only unambiguous literal [device:reading] / :d / :t / :s tokens.
        # Other native modifiers, complex expressions and runtime variables must not be guessed.
        while ($text =~ /\[(\$SELF|[A-Za-z_][A-Za-z0-9_.-]*):([A-Za-z_][A-Za-z0-9_.-]*)(?::[dts])?\]/g) {
            my ($d,$rd)=($1,$2);
            next if $d =~ /\A(?:Snippet|RAW|ReadingVal|AttrVal|InternalVal)\z/;
            $d=$name if $d eq '$SELF' || $d eq 'MSwitch_Self';
            if (!exists $defs{$d}) {
                $needs{$d}{$rd}=1;
                $device->($d,$where,'WARNUNG',$condition ? $text : undef);
            } elsif ($d eq $name && $eventPath && $rd =~ $eventReading) {
                my $reading=($defs{$d}{READINGS}||{})->{$rd};
                $add->('HINWEIS','LAUFZEITREADING','Eventverarbeitung',"$d:$rd wird beim Event vor der Aktion geschrieben. Ohne Event ist der Wert nicht garantiert.")
                    unless ref($reading) eq 'HASH' && defined $reading->{VAL};
            } elsif (!exists(($defs{$d}{READINGS}//{})->{$rd}) && !exists($defs{$d}{$rd})) {
                if ($d eq $name && exists $settings{$rd}) {
                    my $spec=$settings{$rd};
                    my $options=$spec =~ /\Aselectnumbers,([\d.-]+),([\d.-]+),([\d.-]+)(?:,.*)?\z/ ? "Bereich $1 bis $3, Schritt $2"
                        : $spec =~ /\A[\w.+-]+(?:,[\w.+-]+)+\z/ ? "Werte: ".join(' / ',split /,/,$spec) : 'Wert laut Device-Konfiguration waehlen';
                    my $note="$name:$rd fehlt in $where. $options. Einstellung pruefen und Wert bewusst setzen.";
                    push @notes,$note;
                    $add->('WARNUNG','KONFIGREADING_FEHLT',$where,$note,undef,$note);
                    next;
                }
                push @notes,"$d:$rd fehlt in $where. Reading und Initialisierung pruefen.";
                $add->('WARNUNG','READING_FEHLT',$where,"$d:$rd derzeit nicht vorhanden (kann spaeter entstehen)",$condition ? $text : undef);
            }
        }
        if ($text =~ /\$(?:NAME|EVENT|EVTFULL|EVTPART[123]|ALIAS|Parameter\w*)\b/) {
            $add->('HINWEIS','VARIABLE_LAUFZEIT',$where,'Event-/Parameterwert erst zur Laufzeit bestimmt');
        }
    };
    my $decode=sub {
        my ($raw,$where)=@_;
        return '' if !defined($raw) || $raw eq '' || $raw eq 'no_device';
        return MSwitch_Asc($raw) if $raw =~ /\A(?:[0-9a-fA-F]{2})+\z/;
        if ($raw =~ /\A[0-9a-fA-F]+\z/) {
            $add->('FEHLER','HEX_FORMAT',$where,'Ungerade Anzahl HEX-Zeichen'); return '';
        }
        $add->('WARNUNG','ALTFORMAT',$where,'Nicht im erwarteten HEX-Format; statische Sichtpruefung, Migration kontrollieren');
        return $raw;
    };
    $add->('WARNUNG','DATENVERSION','.V_Check',"Erwartet $vupdate, gespeichert ".($r->{'.V_Check'}||'(fehlt)')) if ($r->{'.V_Check'}//'') ne $vupdate;
    my $trigger=$r->{'.Trigger_device'};
    if (!exists $defs{$trigger} && !MSwitch_Trigger_IsEmpty($trigger)) {
        for my $k (qw(.Trigger_on .Trigger_off .Trigger_cmd_on .Trigger_cmd_off)) {
            my $pattern=$r->{$k}//'';
            $needs{$trigger}{$1}=1 if $pattern =~ /\A(?:\Q$trigger\E:)?([\w.-]+):/;
        }
    }
    $device->($trigger,'.Trigger_device','WARNUNG') unless MSwitch_Trigger_IsEmpty($trigger) || $trigger eq 'all_events';
    if ($trigger eq 'all_events' && ($r->{'.Trigger_Whitelist'}//'') ne '') {
        $add->('HINWEIS','WHITELIST','.Trigger_Whitelist','Devspec/Regex bzw. dynamische Filter werden nur beim nativen Aufruf aufgeloest');
        $expr->($r->{'.Trigger_Whitelist'},'.Trigger_Whitelist',0,0);
    }
    $expr->($decode->($r->{'.Trigger_condition'},'.Trigger_condition'),'.Trigger_condition',1,0);
    for my $i (1..5) {
        my $time=$r->{".Trigger_time_$i"}//'';
        $expr->($time,".Trigger_time_$i",0,0);
        $time =~ s/#\[dp\]/:/g;
        my $idx=0;
        for my $spec (split /\[NEXTTIMER\]/,$time) {
            my $loc=".Trigger_time_$i Timer ".++$idx;
            next if $spec =~ /[{}\[\]\$]/;
            my %mode;
            for my $part (split /\|/,$spec) {
                next unless $part =~ /\A(TIME|RANDOM|REPEAT)=(.+)\z/;
                $mode{$1}=$2;
            }
            if (keys(%mode)>1) {
                my $list=join(' und ',sort keys %mode);
                $add->('FEHLER','TIMER_KONFLIKT',$loc,"$list im selben Timer. MSwitch ueberspringt diesen Eintrag.",$spec,
                    'Vermutung: Zwei Zeitvorgaben wurden zusammengefasst. Nur eine behalten oder getrennte Timer mit den jeweils passenden Filtern anlegen.');
            }
            if (defined $mode{TIME} && $mode{TIME} =~ /\A(\d{1,2}):(\d\d)(?::(\d\d))?\z/ && ($1>23 || $2>59 || ($3//0)>59)) {
                $add->('FEHLER','TIMER_UHRZEIT',$loc,'Feste Uhrzeit ausserhalb des Tages',$spec,
                    'Stunde 00 bis 23, Minuten und Sekunden 00 bis 59 verwenden. Den beabsichtigten Zeitpunkt pruefen.');
            }
        }
    }
    for my $b (split /,/,($r->{'.Device_Affected'}//'')) {
        next if $b eq '' || $b eq 'no_device';
        $add->('WARNUNG','ZWEIG_DOPPELT','.Device_Affected',$b) if $listed{$b}++;
    }
    my $details=$decode->($r->{'.Device_Affected_Details_new'},'.Device_Affected_Details_new');
    if ($details eq '' && ($r->{'.Device_Affected_Details'}//'') !~ /\A(?:|no_device)\z/) {
        $add->('WARNUNG','ALTE_ZWEIGDATEN','.Device_Affected_Details','Nur Altformat vorhanden; keine automatische Migration durch Diagnose');
    }
    my $nrows=0;
    for my $row (split /#\[ND\]/,$details) {
        next if $row eq '';
        my @f=split /#\[NF\]/,$row,-1;
        my $branch=$f[0]//'(leer)';
        ++$nrows;
        my $where="Zweig $branch (ID ".($f[14]//'fehlt').")";
        $add->('WARNUNG','FELDANZAHL',$where,"Erwartet 19 bis 23 Felder, gefunden ".scalar(@f)) if @f<19 || @f>23;
        $add->('FEHLER','ZWEIG_DOPPELT',$where,'Befehlszweig mehrfach in Detaildaten') if $rows{$branch}++;
        # Wie im Aktionspfad sind gelistete direkte Device-Namen ohne Suffix erlaubt.
        my $target;
        if ($branch =~ /\A(.+)-AbsCmd\d+\z/) { $target=$1; }
        elsif (exists $listed{$branch} && exists $defs{$branch} && $branch =~ $literal && $branch !~ /-AbsCmd/) {
            $target=$branch;
        } else {
            $add->('FEHLER','ZWEIG_KENNUNG',$where,'Ungueltige Befehlszweigkennung'); next;
        }
        for my $c (@f[1,2]) { $cmds{$target}{$c}=1 if defined $c && $c ne 'no_action'; }
        $device->($target,$where,'WARNUNG') if grep { defined($_) && $_ ne '' && $_ ne 'no_action' } @f[1,2];
        for my $i (0,1) {
            my $ctx=$where.' CMD'.($i+1);
            my $side=$i ? 'off' : 'on';
            $eventPath=(!MSwitch_Trigger_IsEmpty($trigger) || ($a->{MSwitch_Selftrigger_always}//0)>0)
                && grep { !MSwitch_Trigger_IsEmpty($r->{$_}) } ('.Trigger_'.$side,'.Trigger_cmd_'.$side);
            my ($cmd,$arg,$mode,$delay,$cond)=map { defined($_)?$_:'' } @f[1+$i,3+$i,5+$i,7+$i,9+$i];
            if (exists $defs{$target}) {
                while ($cond =~ /\[([\w.-]+):([\w.-]+)(?::[dts])?\]/g) {
                    my ($dev,$rd)=($1,$2);
                    $context{$dev}{$target}=1 if !exists $defs{$dev} && $cond =~ /\[\Q$target\E:\Q$rd\E(?:[:\]])/;
                }
            }
            $expr->($cond,"$ctx Bedingung",1,0);
            next if $cmd eq '' || $cmd eq 'no_action';
            my $free=$target eq 'FreeCmd' || $cmd eq '[FREECMD]';
            $add->('WARNUNG','FREECMD_LEER',$ctx,'FreeCmd ohne Anweisung') if $free && $arg eq ''
                && !($target eq 'FreeCmd' && $cmd eq 'cmd' && ($f[2-$i]//'') eq 'cmd' && ($f[4-$i]//'') =~ /\S/);
            $expr->($arg,"$ctx Argument",0,$free && $arg =~ /[{}]/);
            $expr->($cmd,"$ctx Befehl",0,0);
            if ($free && $arg =~ /\A\s*(?:set|get)\s+([A-Za-z_][A-Za-z0-9_.-]*)\s+[^;\r\n]+\z/) {
                $device->($1,"$ctx FreeCmd",'WARNUNG');
            }
            $add->('WARNUNG','DELAY_MODUS',$ctx,"Unbekannter Zeitmodus $mode",$mode) if $mode ne '' && $mode !~ /\A(?:delay[012]|at0[12]?|at1|at2)\z/;
            if ($delay =~ /\A(\d+):(\d\d):(\d\d)\z/) {
                my ($hh,$mm,$ss)=($1,$2,$3);
                if ($mm>59 || $ss>59) {
                    my $tip;
                    if ($mode =~ /\Adelay[012]\z/ && length($hh)<=3) {
                        my $seconds=$hh*3600+$mm*60+$ss;
                        my $fixed=sprintf('%02d:%02d:%02d',int($seconds/3600),int($seconds/60)%60,$seconds%60);
                        $tip="Vermutung: Falls die Gesamtdauer beabsichtigt ist, $delay in $fixed umrechnen. Sonst Eingabefehler pruefen.";
                    }
                    $add->('FEHLER','DELAY_ZEIT',$ctx,"Zeit $delay: Minuten/Sekunden ausserhalb 0..59",$delay,$tip);
                }
                $add->('WARNUNG','AT_ZEIT',$ctx,"Uhrzeit $delay: Stunden ausserhalb 0..23",$delay) if $mode =~ /\Aat/ && $hh>23;
            } elsif ($delay ne '' && $delay !~ /\A\d+(?:\.\d+)?\z/) {
                if ($delay =~ /[\[\{\$]/) { $expr->($delay,"$ctx Delay",0,0); }
                else { $add->('WARNUNG','DELAY_ZEIT',$ctx,"Zeitangabe nicht als Zahl oder HH:MM:SS erkennbar: ".MSwitch_Condition_LogValue($delay)); }
            }
        }
        my ($repeats,$interval)=map { $_//'' } @f[11,12];
        $repeats='0' if $repeats eq 'undefined';
        $add->('WARNUNG','REPEAT_ANZAHL',$where,'Wiederholungsanzahl ist keine nichtnegative Ganzzahl',$repeats) if $repeats ne '' && $repeats !~ /\A\d+\z/ && $repeats !~ /[\[\{\$]/;
        if ($repeats =~ /\A\d+\z/ && $repeats>0 && $interval =~ /\A(?:|0+|00:00:00)\z/) {
            $add->('WARNUNG','REPEAT_ABSTAND',$where,'Wiederholungen mit leerem/Null-Abstand; Zeitplanung kontrollieren',$interval);
        }
        $add->('WARNUNG','ZWEIG_NICHT_GELISTET',$where,'Detailzweig fehlt in .Device_Affected') unless exists $listed{$branch};
    }
    for my $branch (sort keys %listed) {
        $add->('WARNUNG','ZWEIGDETAIL_FEHLT','.Device_Affected',"Keine Detailzeile fuer $branch") unless exists $rows{$branch};
    }
    if (%missing && ($meta || ref($tips) eq 'ARRAY')) {
        my %others;
        # Im Einzeltest weitere statische Verweise nur lesen, nicht erneut ausfuehren.
        if (!$meta) {
            my %needle=map { $_=>unpack('H*',$_) } keys %missing;
            for my $other (sort keys %defs) {
                next if $other eq $name || $other eq 'MSwitch_Config' || ($defs{$other}{TYPE}//'') ne 'MSwitch';
                my $rh=$defs{$other}{READINGS}||{};
                my %rr=map { $_=>($rh->{$_}{VAL}//'') } grep { /^\.(?:Device_Affected|Trigger_|Distributor)/ } keys %$rh;
                my $oa=$attr{$other}||{};
                # Grosse HEX-Felder nur bei einem moeglichen Treffer dekodieren.
                my $raw=join("\n",values %rr,map { $oa->{$_}//'' } grep { /^MSwitch_(?:Snippet|Condition|Sequenz|Eventmap|Device_Groups)/ } keys %$oa);
                my $lower=lc $raw;
                next unless grep { index($raw,$_)>=0 || index($lower,$needle{$_})>=0 } keys %missing;
                my $text=$referenceText->(\%rr,$oa);
                for my $g (split /\r?\n/,($oa->{MSwitch_Device_Groups}//'')) {
                    my ($key,$v)=split /->/,$g,2;
                    $text.="\n$v" if defined $v && length($key) && $used->($text,$key);
                }
                for my $dev (keys %missing) {
                    push @{$others{$dev}},$other if $used->($text,$dev);
                }
            }
        }
        for my $dev (sort keys %missing) {
            my $hint=$replacement->($dev,$name,$needs{$dev}||{},$cmds{$dev}||{},$context{$dev}||{});
            my $msg="Fehlendes Device $dev (".join(', ',sort keys %{$missing{$dev}})."). $hint";
            push @notes,$msg;
            if (ref($tips) eq 'ARRAY') {
                $msg.=' Weitere MSwitch-Verweise: '.join(', ',@{$others{$dev}}).'.' if $others{$dev};
                push @$tips,"$dev | DEVICE_FEHLT | $msg";
            }
        }
    }
    if ($meta) {
        $meta->{missing}=[sort keys %missing] if %missing;
        $meta->{notes}=\@notes if @notes;
    }
    my $summary=sprintf('Zweige %d | FEHLER %d | WARNUNG %d | HINWEIS %d',$nrows,map {$count{$_}//0} qw(FEHLER WARNUNG HINWEIS));
    push @findings,'HINWEIS | AUSGABE_BEGRENZT | Weitere Befunde nur in Anzahl enthalten' if scalar(@findings)<($count{FEHLER}//0)+($count{WARNUNG}//0)+($count{HINWEIS}//0);
    return ($summary,\@findings);
};

$api->{ConfigMaybe}=sub {
    # Vorher: MSwitch_Diag_ConfigMaybe
    my ($name,$callid,$force,$reason,$recheck)=@_;
    return unless MSwitch_Log_Enabled($name,8);
    my $h=$defs{$name};
    return unless ref($h) eq 'HASH' && ($h->{TYPE}//'') eq 'MSwitch';
    return if !$force && MSwitch_Test_IsDevice($h); # separate regression suite has its own assertions
    local $@; local $!; local $?;
    return if $h->{helper}{mswConfigDiagBusy};
    local $h->{helper}{mswConfigDiagBusy}=1;
    my $cache=$h->{helper}{mswConfigDiag};
    return if $cache && !$force && !$recheck && defined($callid) && defined($cache->{call}) && $cache->{call} eq $callid;
    my ($summary,$lines,$sig,@tips);
    my $ok=eval {
        my ($r,$a,$s)=MSwitch_Diag_ConfigSnapshot($h);
        $sig=$s;
        if (!$force && $cache && ($cache->{sig}//'') eq $sig) {
            $cache->{call}=$callid;
        } else {
            ($summary,$lines)=MSwitch_Diag_ConfigScan($h,$r,$a,\@tips);
        }
        1;
    };
    if (!$ok) {
        my $err=$@;
        $summary='Interner Fehler der rein lesenden Konfigurationsanalyse: '.MSwitch_Condition_LogValue($err);
        $lines=[]; # do not propagate diagnosis failure to the original action
    }
    return unless defined $summary;
    $h->{helper}{mswConfigDiag}={sig=>$sig,call=>$callid} if $ok;
    my $why=$force?'manuell':$cache?'Konfiguration geaendert':'erste Debug-8-Ausgabe';
    $why=$reason if defined $reason;
    my $text="KONFIGURATIONSPRUEFUNG | $why | $summary";
    for my $line (@$lines) {
        $line =~ s/([\x00-\x1f\x7f])/sprintf("\\x%02X",ord($1))/ge;
        $text.="\n  $line";
    }
    $text.="\n  Rein lesend; keine Befehle/Perl-Auswertung. Keine vollstaendige Funktionsgarantie.";
    my $footer='';
    if ($ok && @tips) {
        my $rule='=' x 54;
        $footer="\n\n$rule\n  LOESUNGSVORSCHLAEGE\n$rule\nBitte vor dem Speichern pruefen.";
        my $number=0;
        for my $tip (@tips) {
            my ($where,$code,$hint)=split / \| /,$tip,3;
            $footer.="\n\n".(++$number).". $where | $code\n   $hint";
        }
        $footer.="\n".('-' x 54);
    }
    my $run=$MSwitch_Diag_OnceRun;
    if ($run && $run->{device} eq $name) {
        $run->{footer}=$footer;
        $run->{candidate}=undef;
        if ($ok && $run->{phase} eq 'setup' && $summary =~ /FEHLER [1-9]/) {
            $run->{candidate}=eval { MSwitch_Diag_RepairPlan($h,MSwitch_Diag_ConfigSnapshot($h)) };
            if ($run->{candidate}) {
                $run->{footer}.="\nSichere Korrekturen: ".$run->{candidate}{preview}{remaining}.". Jede Aenderung einzeln pruefen und bestaetigen.";
            }
        }
    } else {
        $text.=$footer;
    }
    eval { MSwitch_Log_WriteDevice($h,MSwitch_Log_Format($name,8,$text,'MSwitch_Diag_ConfigScan',$callid)); };
    return $text;
};

$api->{Invoke}=sub {
    # Vorher: MSwitch_Diag_Invoke
    my ($name,$routine,$origin,$code,@args)=@_;
    local $MSwitch_Diag_Cause;
    if ($MSwitch_Diag_OnceRun && ($MSwitch_Diag_OnceRun->{batch}
        || $MSwitch_Diag_OnceRun->{device} eq $name)) {
        my $ctx=$MSwitch_Diag_Cause={source=>$routine};
        if ($routine eq 'MSwitch_Notify_Dispatch') {
            $ctx->{source}='Event';
        } elsif ($routine eq 'MSwitch_Set') {
            $ctx->{source}='SET '.($args[2]//'');
        } elsif ($routine eq 'MSwitch_Execute_Timer') {
            $ctx->{source}='Zeittimer '.((split / /,$args[0])[2]//'?');
        } elsif ($routine eq 'MSwitch_Delay_Execute') {
            my ($t)=split /-/,$args[0],2;
            $ctx->{source}='Delay';
            $ctx->{event}=($defs{$name}{helper}{delaydetails}{$t}||{})->{Indikator};
        } elsif ($routine eq 'MSwitch_Repeat_Execute') {
            my $t=(MSwitch_Repeat_Unpack($args[0]))[2];
            $ctx->{source}='Wiederholung';
            $ctx->{event}=delete $MSwitch_Diag_OnceRun->{repeatEvents}{$name}{$t};
        }
    }
    my $want=wantarray;
    my ($value,@values,$ok,$exception);
    {
        local $@;
        $ok=eval {
            if (!defined($want)) { $code->(@args); }
            elsif ($want) { @values=$code->(@args); }
            else { $value=$code->(@args); }
            1;
        };
        $exception=$@ unless $ok;
    }
    if (!$ok) {
        # Log the exception without masking its original value, even if logging fails.
        local $@;
        eval {
            my $guard=MSwitch_Log_CallBegin($name,"LAUFZEITFEHLER $routine",1,$origin);
            MSwitch_LOG($name,8,"FEHLER | UNBEHANDELTE PERL-AUSNAHME | Routine $routine | ".MSwitch_Condition_LogValue($exception));
            MSwitch_Test_Observe($defs{$name},'error',"$routine: $exception",undef)
                if ref($defs{$name}) eq 'HASH' && $defs{$name}{helper}{mswTestRun};
        };
        die $exception;
    }
    return unless defined $want;
    return $want ? @values : $value;
};

$api->{CommandResult}=sub {
    # Vorher: MSwitch_Diag_CommandResult
    my ($hash,$cmd,$id,$source,$command,$ret) = @_;
    my ($name)=$hash->{NAME};
    return unless MSwitch_Log_Enabled($name,8);
    local $@; local $!; local $?;
    my $nonempty=defined($ret) && $ret ne '' && $ret ne 'OK';
    my $iserror=$nonempty && $ret =~ /(?:unknown (?:command|argument)|please define|not defined|syntax error|\berror\b|\bfehler\b|usage:)/i;
    my $result=$nonempty
        ? ($command =~ /\A\s*get\b/i ? 'FHEM-ANTWORT (get; nicht automatisch Fehler)' : $iserror ? 'FEHLER | FHEM-BEFEHLSFEHLER (Originalmeldung)' : 'FHEM-RUECKGABE (nicht leer; Fehler oder Hinweis pruefen)')
        : 'FHEM OHNE FEHLERRUECKGABE (keine Bestaetigung des Zielzustands)';
    MSwitch_Test_Observe($hash,'response',"$result: $ret",$source)
        if $iserror && $command !~ /\A\s*get\b/i && $hash->{helper}{mswTestRun};
    MSwitch_LOG($name,8,MSwitch_Log_Branch($cmd)." | $result | Zweig-ID ".($id // "-")." | Quelle $source".
        "\n  Befehl: ".MSwitch_Condition_LogValue($command).
        "\n  Rueckgabe: ".MSwitch_Condition_LogValue($ret));
};

$api->{PerlResult}=sub {
    # Vorher: MSwitch_Diag_PerlResult
    my ($hash,$cmd,$id,$source,$command,$exception,$hasResult,$result)=@_;
    my $name=$hash->{NAME};
    return unless MSwitch_Log_Enabled($name,8);
    local $@; local $!; local $?;
    my $failed=ref($exception) || (defined($exception) && $exception ne '');
    MSwitch_LOG($name,8,MSwitch_Log_Branch($cmd)." | ".($failed?"FEHLER | PERL-AUSNAHME":"PERL OHNE AUSNAHME")." | Zweig-ID ".($id//"-")." | Quelle $source".
        "\n  Befehl: ".MSwitch_Condition_LogValue($command).
        "\n  Perl-Ausnahme: ".MSwitch_Condition_LogValue($exception).
        "\n  Rueckgabe: ".($hasResult?MSwitch_Condition_LogValue($result):"nicht abgefragt (urspruenglicher Ausfuehrungskontext unveraendert)"));
};

$api->{Timer}=sub {
    # Vorher: MSwitch_Diag_Timer
    my ($hash,$kind,$planned,$origin)=@_;
    my $name=$hash->{NAME};
    return unless MSwitch_Log_Enabled($name,8);
    return unless defined($planned) && $planned =~ /\A\d+(?:\.\d+)?\z/;
    my $actual=gettimeofday();
    MSwitch_LOG($name,8,sprintf("TIMER-FAELLIG | %s | Soll %.6f | Ist %.6f | Abweichung %+.3f s | Ursprungs-Aufruf %s",
        $kind,$planned,$actual,$actual-$planned,$origin//"nicht erfasst"));
};

return $api;
